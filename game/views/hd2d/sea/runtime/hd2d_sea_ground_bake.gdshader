// 海面静态地貌。与 hd2d_sea_ground 的五种 land_col、岸线和浮冰公式同步。
// 非 HDR 的画布读写 sRGB，光照前的混合一律在线性空间做。A 存林冠，不能用透明混合。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform vec2 ring_start;
uniform vec2 window_pixel;
uniform float density;
uniform float segments;
uniform sampler2DArray ground : filter_nearest_mipmap, repeat_enable;  // 层 = 群系 × 2 + 变体（原型 BIOMES 顺序）
// 区块贴图一律 repeat_disable：重复采样时区块边缘的线性过滤会混进另一侧边缘（RC-146，大西洋接缝）。
uniform sampler2D biome : filter_linear, repeat_disable;  // 每格 4 像素：R 原版沙漠格，G 岩地，B 河岸湿土带
uniform sampler2D coast : filter_linear, repeat_disable;  // 每格 8 像素：R 离岸距离（1 为水边，coast_range 格内渐变到 0），G 浮冰
uniform bool river_on = false;
uniform sampler2D pg_tint : filter_linear, repeat_disable;  // RGB land_tint，A beach_scale/10
uniform sampler2D pg_a : filter_linear, repeat_disable;  // RGB land_a，A rock_ground
uniform sampler2D pg_b : filter_linear, repeat_disable;  // RGB land_b，A desert_dunes
uniform sampler2D pg_sand : filter_linear_mipmap, repeat_disable;
uniform sampler2D pg_ice_a : filter_linear_mipmap, repeat_disable;
uniform sampler2D pg_ice_b : filter_linear_mipmap, repeat_disable;
uniform sampler2D pg_rock : filter_linear_mipmap, repeat_disable;
uniform sampler2D pg_mode : filter_linear, repeat_disable;  // 地表模式 1–4 的权重（模式 0 = 1 − 合计）
uniform vec2 region_size = vec2(320.0, 215.0);
uniform float coast_range = 2.4;
uniform vec3 tile_off = vec3(0.0);
uniform sampler2D hmap : filter_nearest, repeat_disable;  // 16 位高度：R 高字节、G 低字节，映射到 hrange
uniform vec2 hgrid = vec2(2561.0, 1721.0);
uniform vec2 hrange = vec2(-1.0, 3.0);
uniform float hscale = 0.9;
// 烘焙（bake_region.py）时水边一带的高度 = shore_slope × 离岸距离 + shore_base（高度图原始单位，未乘 hscale），
// 离岸约 0.27 格以内成立（再往里取陆地起伏）
uniform float shore_slope = 0.35;
uniform float shore_base = -0.02;
uniform bool coast_from_height = true;

#include "../../common/hd2d_bake_color.gdshaderinc"

#include "hd2d_sea_ice.gdshaderinc"

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)) + ivec2(65536));
	uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u);
	h *= 2654435769u;
	h ^= h >> 15u;
	h *= 2246822519u;
	h ^= h >> 13u;
	return float(h >> 8u) / 16777216.0;
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float hm(ivec2 t) {
	vec2 rg = texelFetch(hmap, clamp(t, ivec2(0), ivec2(hgrid) - 1), 0).rg;
	return mix(hrange.x, hrange.y, (rg.r * 65280.0 + rg.g * 255.0) / 65535.0) * hscale;
}

// 重现 PlaneMesh 的三角形插值。高度图可能比移动端扇区网格密一倍。
// 只有水田用到插值后的法线 y，其他模式不额外读相邻高度。
float normal_y(ivec2 t) {
	vec2 d = vec2(hm(t - ivec2(1, 0)) - hm(t + ivec2(1, 0)), hm(t - ivec2(0, 1)) - hm(t + ivec2(0, 1)));
	return normalize(vec3(d, 2.0 * region_size.x / (hgrid.x - 1.0))).z;
}

vec2 surface_at(vec2 local, bool paddy) {
	vec2 grid = local * segments;
	vec2 f = fract(grid);
	float stride = (hgrid.x - 1.0) / (region_size.x * segments);
	ivec2 t = ivec2(round(floor(grid) * stride));
	ivec2 a = t + ivec2(int(stride), 0);
	ivec2 b = t + ivec2(0, int(stride));
	ivec2 c = f.x + f.y < 1.0 ? t : t + ivec2(int(stride));
	vec3 w = vec3(min(f.x, 1.0 - f.y), min(f.y, 1.0 - f.x), abs(1.0 - f.x - f.y));
	float y = dot(w, vec3(hm(a), hm(b), hm(c)));
	float ny = 1.0;
	if (paddy) {
		ny = dot(w, vec3(normal_y(a), normal_y(b), normal_y(c)));
	}
	return vec2(y, ny);
}

vec3 layer(int b, vec2 uv, float v) {
	return linear_rgb(texture(ground, vec3(uv * 0.5, float(b * 2) + v)).rgb);
}

// 地表模式取色：0 森林底色（base）、1 雪原、2 沙丘、3 草原、4 水田。fixed_desert：非沙漠档案里的原版沙漠格混入固定沙色的比例
vec3 land_col(int mode, vec2 q, vec3 base, vec3 land_a, vec3 land_b, float fixed_desert, vec2 surface) {
	vec3 col = base;
	if (mode == 1) {
		float n = vnoise(q * 1.7) * 0.6 + vnoise(q * 6.0) * 0.4;
		col = mix(land_b, land_a, smoothstep(0.25, 0.75, n));
		float rk = smoothstep(0.68, 0.74, vnoise(q * 9.0 + 3.0)) * step(0.35, vnoise(q * 2.2));
		col = mix(col, vec3(0.42, 0.41, 0.4), rk * 0.9);
		col *= 0.9 + 0.12 * vnoise(q * 20.0);
	} else if (mode == 2) {
		float dn = vnoise(q * 0.55) * 0.65 + vnoise(q * 1.6) * 0.35;
		float ridge = fract(q.x * 0.55 + q.y * 0.95 + dn * 2.2);
		float shade = smoothstep(0.0, 0.55, ridge) * (1.0 - smoothstep(0.62, 0.72, ridge));
		float rip = sin((q.x * 2.4 + q.y * 4.1 + dn * 6.0) * 6.2832) * 0.5 + 0.5;
		col = mix(land_b, land_a, clamp(0.45 + shade * 0.4 + (dn - 0.5) * 0.5 + (rip - 0.5) * 0.06, 0.0, 1.0));
		col *= 0.92 + 0.16 * vnoise(q * 9.0);
		col = mix(col, mix(vec3(0.5, 0.36, 0.22), vec3(0.66, 0.5, 0.31), clamp(dn * 0.7 + rip * 0.35, 0.0, 1.0)), fixed_desert);
	} else if (mode == 4) {
		// 印度水田：错开两层噪声的方向和尺度，沿缓坡晕开暖绿与翠绿，不描田埂。
		vec2 warp = vec2(vnoise(q * 0.52), vnoise(q * 0.83 + 5.0)) - 0.5;
		vec2 p = vec2(q.x * 0.8 + q.y * 0.6, q.y * 0.8 - q.x * 0.6) + warp * 0.85;
		float field = vnoise(p * 0.76) * 0.68 + vnoise((q + warp) * 2.15) * 0.32;
		float growth = smoothstep(0.18, 0.82, field);
		col = mix(land_b, land_a, 0.18 + 0.78 * growth);
		float terrace = smoothstep(0.26, 0.48, field) * (1.0 - smoothstep(0.48, 0.68, field));
		col *= mix(vec3(0.77, 1.03, 1.25), vec3(1.02, 1.0, 1.0), growth);
		col *= 1.0 + terrace * 0.06;

		// 溪涧仅在低缓处显露，湿土带比溪心更宽，向两侧淡出。
		float low = smoothstep(0.95, 0.995, surface.y) * (1.0 - smoothstep(0.32, 0.59, surface.x));
		float valley = low * (1.0 - smoothstep(0.38, 0.68, field));
		float stream = abs(vnoise(p * 0.38 + 9.0) - 0.5);
		float bank = 1.0 - smoothstep(0.01, 0.1, stream);
		float wet = 1.0 - smoothstep(0.0, 0.028, stream);
		col = mix(col, col * vec3(0.48, 0.79, 1.6), valley * bank);
		col = mix(col, vec3(0.009, 0.044, 0.032), valley * wet * 0.78);
		col *= 0.92 + 0.16 * vnoise(q * 14.0);
	} else if (mode == 3) {
		float n = vnoise(q * 0.8) * 0.55 + vnoise(q * 4.0) * 0.3 + vnoise(q * 15.0) * 0.15;
		col = mix(land_b, land_a, smoothstep(0.2, 0.8, n));
		col *= 0.9 + 0.2 * vnoise(q * 22.0);
	}
	return col;
}

void fragment() {
	// 先以整数纹素环绕，再转世界坐标，局部补条和整图烘焙的量化位置完全相同。
	vec2 pixel = window_pixel + mod(FRAGCOORD.xy - ring_start, 2048.0);
	vec2 q = pixel / density;
	vec2 lxz = q - tile_off.xz;
	// 两岸的块各自连续。跨过世界零点重新摆块时，噪声仍取同一组世界格。
	q.x = mod(pixel.x, 2160.0 * density) / density;
	vec2 puv = clamp(lxz / region_size, vec2(0.0), vec2(1.0));
	vec4 t0 = texture(pg_tint, puv);
	vec4 ta = texture(pg_a, puv);
	vec4 tb = texture(pg_b, puv);
	vec3 land_tint = linear_rgb(t0.rgb);
	float beach_scale = t0.a * 10.0;
	vec3 land_a = linear_rgb(ta.rgb);
	float rock_ground = ta.a;
	vec3 land_b = linear_rgb(tb.rgb);
	float dunes = tb.a;
	vec3 sand_tint = linear_rgb(texture(pg_sand, puv).rgb);
	vec3 ice_a = linear_rgb(texture(pg_ice_a, puv).rgb);
	vec3 ice_b = linear_rgb(texture(pg_ice_b, puv).rgb);
	vec3 rock_tint = linear_rgb(texture(pg_rock, puv).rgb);
	vec4 m = texture(pg_mode, puv);
	float mw[5] = {max(0.0, 1.0 - m.r - m.g - m.b - m.a), m.r, m.g, m.b, m.a};
	vec2 texel = (floor((lxz + tile_off.xz) * 64.0) + 0.5) / 64.0;
	vec2 buv = (texel - tile_off.xz) / region_size;
	vec4 a = texture(biome, buv);
	vec2 b = texture(coast, buv).rg;
	// 三种图集都在任何片元分支前以线性 UV 采样，避免非一致控制流中的隐式导数。
	float cv = step(0.5, vnoise(q * 0.33));
	vec3 col = layer(0, q, cv) * land_tint;
	vec3 rk3 = layer(3, q, step(0.5, vnoise(q * 0.33 + 3.0 * 7.13)));
	vec3 sand = layer(4, q, step(0.5, vnoise(q * 0.33 + 4.0 * 7.13)));
	// 沙漠格（原版 0x59）画沙丘；沙丘比例按沙漠层平滑过渡，阈值上叠低频噪声
	float dz = smoothstep(0.25, 0.75, a.r + (vnoise(q * 0.7 + 3.0) - 0.5) * 0.3) * dunes;
	float add_d = (mw[0] + mw[3] + mw[4]) * dz;
	float fixed_desert = add_d / max(mw[2] + add_d, 0.0001);
	float keep = 1.0 - dz;
	mw[2] += add_d;
	mw[0] *= keep;
	mw[3] *= keep;
	mw[4] *= keep;
	vec2 surface = surface_at(lxz, mw[4] > 0.004);
	vec3 base = col;
	col = vec3(0.0);
	if (mw[0] > 0.004) {
		col += mw[0] * base;
	}
	if (mw[1] > 0.004) {
		col += mw[1] * land_col(1, q, base, land_a, land_b, fixed_desert, surface);
	}
	if (mw[2] > 0.004) {
		col += mw[2] * land_col(2, q, base, land_a, land_b, fixed_desert, surface);
	}
	if (mw[3] > 0.004) {
		col += mw[3] * land_col(3, q, base, land_a, land_b, fixed_desert, surface);
	}
	if (mw[4] > 0.004) {
		col += mw[4] * land_col(4, q, base, land_a, land_b, fixed_desert, surface);
	}
	float rg = rock_ground * smoothstep(0.35, 0.75, a.g + (vnoise(q * 1.9) - 0.5) * 0.35);
	// 离岸距离（格）。烘焙贴图在陆地遮罩外（海里）写的是 0，按线性插值取时，水边每格 8 像素的阶梯处会从“贴水”
	// 跳成“离岸很远”，斜着走的海岸上沙滩断成一排锯齿（用户 2026-10-21）。水边 0.27 格以内改按地形高度反推：
	// 高度在网格里连续插值，等值线是平滑曲线；再往里用贴图
	float cb = texture(coast, lxz / region_size).r;
	float cd = cb > 0.001 ? (1.0 - cb) * coast_range : coast_range;
	if (coast_from_height) {
		float cd_h = max(surface.x / hscale - shore_base, 0.0) / shore_slope;
		cd = mix(cd_h, max(cd, cd_h), smoothstep(0.18, 0.27, cd_h));
	}
	float canopy = cd > 0.72 && mw[0] >= 0.5 && rg < 0.5 ? 0.5 + 0.5 * cv : 0.0;
	if (rg > 0.004) {
		col = mix(col, vec3(dot(rk3, vec3(0.3, 0.5, 0.2))) * rock_tint, rg);
	}
	// 海岸：水边 → 宽窄不一的沙滩 → 橄榄色草地 → 参差的林缘（照效果图 A0）
	if (cd < coast_range) {
		float ws = (0.05 + 0.12 * smoothstep(0.3, 0.8, vnoise(q * 0.9))) * beach_scale + (vnoise(q * 9.0) - 0.5) * 0.03;
		float wg = ws + 0.04 + 0.16 * vnoise(q * 1.3 + 4.0) + (vnoise(q * 11.0) - 0.5) * 0.05;
		vec3 sand_c = mix(sand * vec3(1.0, 0.92, 0.75), vec3(0.62, 0.5, 0.3), 0.45) * sand_tint;
		vec3 grass_c = mix(vec3(0.06, 0.1, 0.025), vec3(0.11, 0.14, 0.04), vnoise(q * 6.0)) * (0.8 + 0.4 * vnoise(q * 23.0));
		if (cd < ws) {
			col = sand_c * mix(0.78, 1.0, smoothstep(0.0, 0.06, cd));
		} else if (cd < wg && mw[0] >= 0.5) {
			col = mix(sand_c * 0.85, grass_c, smoothstep(ws, ws + 0.05, cd));
		}
	}
	// 浮冰（原版 0x51）：一块块白色冰板，板间蓝灰裂缝
	if (b.g > 0.5) {
		vec3 plate = mix(ice_b, ice_a, snow(q, 3.0));
		col = ice_plate(q, 0.0, plate, vec3(0.01, 0.07, 0.17));
	}
	// 水下（被海面遮住，只在岸线边缘露出）：压暗偏蓝
	if (surface.x < 0.0) {
		col = mix(col, vec3(0.2, 0.32, 0.36), clamp(-surface.x * 4.0, 0.0, 0.7));
	}
	if (river_on) {
		float rb = a.b * dunes;
		col = mix(col, col * vec3(0.58, 0.56, 0.48), rb * 0.55);
	}
	COLOR = vec4(srgb(col), canopy);
}
