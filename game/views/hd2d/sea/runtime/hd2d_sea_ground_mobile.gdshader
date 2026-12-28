// 航海移动端：高度、顶点法线与原扇区一致。环形图仅替代静态反照率，保留林冠法线和动态光照。
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, shadows_disabled;

uniform sampler2D clipmap : source_color, filter_linear, repeat_enable;
uniform vec2 ring_offset;
uniform float density;
uniform sampler2DArray canopy_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec2 region_size = vec2(320.0, 215.0);
uniform float canopy_strength = 1.7;
uniform bool canopy_lit = true;  // 低档关：树冠法线贴图那一层光照
uniform vec3 tile_off = vec3(0.0);
uniform sampler2D hmap : filter_nearest, repeat_disable;  // 16 位高度：R 高字节、G 低字节，映射到 hrange
uniform vec2 hgrid = vec2(2561.0, 1721.0);
uniform vec2 hrange = vec2(-1.0, 3.0);
uniform float hscale = 0.9;
varying vec3 wpos;
varying vec3 wnrm;

float hm(ivec2 t) {
	vec2 rg = texelFetch(hmap, clamp(t, ivec2(0), ivec2(hgrid) - 1), 0).rg;
	return mix(hrange.x, hrange.y, (rg.r * 65280.0 + rg.g * 255.0) / 65535.0) * hscale;
}

void vertex() {
	vec2 l = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz - tile_off.xz;
	// 扇区只有平移。超出区块的格点折到最后一行/列，边界恰落在整数格，不改变内侧三角形。
	VERTEX.xz += clamp(l, vec2(0.0), region_size) - l;
	vec2 st = region_size / (hgrid - 1.0);
	ivec2 t = ivec2(round(l / st));
	VERTEX.y = hm(t);
	NORMAL = normalize(vec3(hm(t - ivec2(1, 0)) - hm(t + ivec2(1, 0)), 2.0 * st.x, hm(t - ivec2(0, 1)) - hm(t + ivec2(0, 1))));
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 q = wpos.xz;
	vec4 baked = texture(clipmap, (q * density + ring_offset) / 2048.0);
	vec2 dx = dFdx(q) * 0.5;
	vec2 dy = dFdy(q) * 0.5;
	if (canopy_lit && baked.a > 0.25) {
		float cv = step(0.75, baked.a);
		vec3 nm = textureGrad(canopy_normal, vec3(q * 0.5, cv), dx, dy).rgb * 2.0 - 1.0;
		vec3 nw = normalize(wnrm + vec3(nm.x, 0.0, nm.y) * canopy_strength / max(nm.z, 0.2));
		NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	}
	ALBEDO = baked.rgb;
	ROUGHNESS = 1.0;
}
