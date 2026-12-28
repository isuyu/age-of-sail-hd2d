// RC-121：航海图的羊皮纸地图面（docs/art/world-map.md §4.1：程序绘制、限在羊皮纸色相内）。
// 地形码贴图每格一个字节（WorldMapDef 原样上传，最近点取样）；海陆界在着色器里按 2×2 双线性插值，
// 放大看细图时海岸是圆滑曲线而不是格子台阶。未测绘的测绘格平涂一块，没有轮廓（原版颜色 13）。
shader_type canvas_item;

uniform sampler2D terrain : filter_nearest, repeat_enable;
uniform sampler2D charted : filter_nearest, repeat_enable;
// 画面 UV → 世界 UV：xy 起点，zw 跨度。全图起点 x = -30/90（原版整图右移 30 列）。
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec2 cells = vec2(2160.0, 1080.0);
uniform vec2 chart_cells = vec2(90.0, 45.0);
// 细图：四象限 [左上, 右上, 左下, 右下] 是否已测绘；全图时不用。
uniform bool detail = false;
uniform bool survey_grid = false;
uniform vec4 quadrants = vec4(1.0);
uniform vec4 sea : source_color = vec4(0.91, 0.83, 0.68, 1.0);
uniform vec4 shallow : source_color = vec4(0.85, 0.75, 0.58, 1.0);
uniform vec4 land : source_color = vec4(0.79, 0.66, 0.48, 1.0);
uniform vec4 forest : source_color = vec4(0.71, 0.61, 0.43, 1.0);
uniform vec4 mountain : source_color = vec4(0.61, 0.48, 0.35, 1.0);
uniform vec4 desert : source_color = vec4(0.88, 0.74, 0.50, 1.0);
uniform vec4 ice : source_color = vec4(0.94, 0.92, 0.86, 1.0);
uniform vec4 ink : source_color = vec4(0.27, 0.19, 0.12, 1.0);
// A4（用户 11-18 选 图-1 A＋图-3 B）：未测绘区平涂暖黄褐纸色（取自定稿帧 图-02，214/194/152），界面在上面摆古海图纹样；与已测绘区交界描一道墨边。
uniform vec4 uncharted : source_color = vec4(0.839, 0.761, 0.596, 1.0);

float code_at(vec2 cell) {
	return floor(texture(terrain, (cell + 0.5) / cells).r * 255.0 + 0.5);
}

// 外海 1，海岸码（0x01..0x33，可航）偏水 0.6，陆地 0（MoveRules.passable：码 < 0x34 可航）。
float water_of(float code) {
	return code < 0.5 ? 1.0 : (code < 52.0 ? 0.6 : 0.0);
}

float water_smooth(vec2 position) {
	vec2 base = floor(position - 0.5);
	// 插值权重再过一次 smoothstep，等值线拐角圆一些，不是 45° 台阶。
	vec2 f = smoothstep(0.0, 1.0, position - 0.5 - base);
	float a = water_of(code_at(base));
	float b = water_of(code_at(base + vec2(1.0, 0.0)));
	float c = water_of(code_at(base + vec2(0.0, 1.0)));
	float d = water_of(code_at(base + vec2(1.0, 1.0)));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// 离岸晕线用的宽域平均：3×3 个平滑水量，间隔 2 格（不取整格，免得出方块残影）。
float water_wide(vec2 position, vec4 bounds) {
	float total = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 sample_at = position + vec2(float(x), float(y)) * 2.0;
			total += water_smooth(clamp(sample_at, bounds.xy, bounds.zw));
		}
	}
	return total / 9.0;
}

vec3 land_color(float code) {
	if (code >= 52.0 && code < 64.0) {
		return mountain.rgb;
	}
	if (code == 65.0 || code == 73.0) {
		return forest.rgb;
	}
	if (code == 81.0) {
		return ice.rgb;
	}
	if (code == 89.0 || (code >= 105.0 && code < 116.0)) {
		return desert.rgb;
	}
	return land.rgb;
}

// 只读测绘位；经度左右相接，南北图外沿用本格状态，不给世界上下沿补墨边。
bool neighbor_shown(vec2 probe, bool fallback) {
	probe.x = mod(probe.x, chart_cells.x);
	if (probe.y >= 0.0 && probe.y < chart_cells.y) {
		return texture(charted, (probe + 0.5) / chart_cells).r > 0.5;
	}
	return fallback;
}

void fragment() {
	vec2 world = region.xy + UV * region.zw;
	// 导数在经度取模前求，避免 89 ↔ 0 接缝处产生整格宽的边。
	vec2 footprint = fwidth(world * chart_cells);
	float pixel = length(fwidth(world * cells));
	world.x = fract(world.x);
	vec2 position = world * cells;
	vec4 bounds = vec4(-cells, cells * 2.0);
	float differ = 0.0;
	float mist = 0.0;
	float ruling = 0.0;
	bool shown;
	if (detail) {
		int quadrant = (UV.x < 0.5 ? 0 : 1) + (UV.y < 0.5 ? 0 : 2);
		shown = quadrants[quadrant] > 0.5;
	} else {
		bounds.y = 0.5;
		bounds.w = cells.y - 0.5;
		vec2 chart_position = world * chart_cells;
		vec2 unit = floor(chart_position);
		shown = neighbor_shown(unit, false);
		// 只需各轴最近的邻格。窄雾从墨边向已测绘一侧延伸，最多占 1/4 格。
		vec2 local = fract(chart_position);
		vec2 side = step(vec2(0.5), local) * 2.0 - 1.0;
		vec2 dist = min(local, 1.0 - local);
		vec2 px = dist / max(footprint, vec2(1e-5));
		if (survey_grid) {
			// 直接沿测绘位图的采样边界落笔，先求导，再折返经度。
			float zoom = smoothstep(14.0, 78.0, 1.0 / max(footprint.x, 1e-5));
			float weight = mix(0.85, 1.45, zoom);
			ruling = (1.0 - smoothstep(0.0, weight, min(px.x, px.y))) * mix(0.17, 0.41, zoom);
		}
		bool across_x = neighbor_shown(unit + vec2(side.x, 0.0), shown) != shown;
		bool across_y = neighbor_shown(unit + vec2(0.0, side.y), shown) != shown;
		if ((across_x && px.x <= 1.5) || (across_y && px.y <= 1.5)) {
			differ = 1.0;
		}
		if (shown) {
			vec2 fade = 1.0 - smoothstep(vec2(1.5), vec2(7.0), px);
			fade *= 1.0 - smoothstep(vec2(0.12), vec2(0.25), dist);
			mist = max(across_x ? fade.x : 0.0, across_y ? fade.y : 0.0);

			// 平滑和晕线最远会读到 2.5 个地形格外。紧贴未知边时只采已知侧，斜角也不借用未知岸线。
			vec2 span = cells / chart_cells;
			if (!across_x && !across_y && max(dist.x * span.x, dist.y * span.y) < 2.5) {
				across_x = !neighbor_shown(unit + side, true);
			}
			vec2 start = unit * span + 0.5;
			vec2 end_cell = (unit + 1.0) * span - 0.5;
			if (across_x) {
				bounds.x = start.x;
				bounds.z = end_cell.x;
			}
			if (across_y) {
				bounds.y = start.y;
				bounds.w = end_cell.y;
			}
		}
	}
	// 未测绘像素也不让地形参与相邻像素的水量导数。
	float water = shown ? water_smooth(clamp(position, bounds.xy, bounds.zw)) : 1.0;
	float edge = clamp(0.5 - (water - 0.5) / max(fwidth(water), 1e-4), 0.0, 1.0);
	float code = shown ? code_at(floor(position)) : 0.0;
	vec3 paper = land_color(code);
	// 河湖码（0x42..0x47、0x4A..0x4F）不挡船时已归水；挡船的内陆河道画一道淡水线。
	if ((code >= 66.0 && code < 72.0) || (code >= 74.0 && code < 80.0)) {
		paper = mix(paper, shallow.rgb, 0.7);
	}
	float wide = shown ? water_wide(position, bounds) : 1.0;
	vec3 water_color = mix(shallow.rgb, sea.rgb, smoothstep(0.55, 0.95, wide));
	// 近岸两道晕线：宽域水量的两个等值线（原 world-map.md 示意画法）。
	float rings = 0.0;
	for (int i = 0; i < 2; i++) {
		float level = 0.72 + float(i) * 0.12;
		float width = max(fwidth(wide), 1e-4);
		rings = max(rings, 1.0 - smoothstep(0.0, 1.2, abs(wide - level) / width));
	}
	water_color = mix(water_color, ink.rgb, rings * 0.22 * step(pixel, 0.6));
	vec3 color = mix(water_color, paper, edge);
	// 海岸墨线：在 0.5 等值线上画约 1.2 像素宽。
	float line = 1.0 - smoothstep(0.6, 1.4, abs(water - 0.5) / max(fwidth(water), 1e-4));
	color = mix(color, ink.rgb, line * 0.85);
	if (detail) {
		// 22924..22972：没测绘的象限平涂海色（原版颜色 9）。
		color = shown ? color : sea.rgb;
	} else {
		color = shown ? mix(color, uncharted.rgb, mist * 0.72) : uncharted.rgb;
		color = mix(color, ink.rgb, max(differ * 0.8, ruling));
	}
	COLOR = vec4(color, 1.0);
}
