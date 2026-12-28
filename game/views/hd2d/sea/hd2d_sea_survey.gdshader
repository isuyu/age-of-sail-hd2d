// 海雾从已测海域向未测海域渐浓。沿用区块离岸距离，接受深度测试，不写深度。
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled;

uniform sampler2D survey : filter_nearest, repeat_disable;
uniform sampler2D shore : filter_linear, repeat_disable;
uniform float phase = 1.0;
uniform vec3 mist : source_color = vec3(0.75, 0.87, 0.96);
varying vec2 point;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

// 先解码每格的揭图进度再混合，避免 R8 的未测标记 0 被滤成正在淡出的格子。
float known(vec2 cell) {
	vec2 uv = (vec2(mod(cell.x, 90.0), clamp(cell.y, 0.0, 44.0)) + 0.5) / vec2(90.0, 45.0);
	float mark = texture(survey, uv).r;
	return mark == 0.0 ? 0.0 : clamp((mark * 255.0 - 1.0) / 254.0 + phase, 0.0, 1.0);
}

// 每六个世界格取一个二维随机偏移。只在世界经线接缝处复用格点，避免跨区块跳变。
vec2 offset_at(vec2 p) {
	uvec2 q = uvec2(vec2(mod(p.x, 360.0), max(0.0, p.y)));
	uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u);
	h ^= h >> 15u;
	h *= 2246822519u;
	h ^= h >> 13u;
	return vec2(uvec2(h >> 16u, h & 65535u)) / 32767.5 - 1.0;
}

vec2 drift(vec2 p) {
	vec2 i = floor(p);
	vec2 t = smoothstep(vec2(0.0), vec2(1.0), p - i);
	return mix(mix(offset_at(i), offset_at(i + vec2(1.0, 0.0)), t.x),
			mix(offset_at(i + vec2(0.0, 1.0)), offset_at(i + vec2(1.0)), t.x), t.y);
}

float coverage(vec2 p) {
	// 以最近的测绘格交点为原点。羽化宽五个世界格，轮廓最多偏移一格，内部只读一次。
	vec2 corner = floor(p / 24.0 + 0.5);
	vec2 d = p - corner * 24.0;
	if (min(abs(d.x), abs(d.y)) >= 3.5) {
		return known(floor(p / 24.0));
	}
	vec2 t = smoothstep(vec2(-2.5), vec2(2.5), d + drift(p / 6.0));
	return mix(mix(known(corner - vec2(1.0)), known(corner - vec2(0.0, 1.0)), t.x),
			mix(known(corner - vec2(1.0, 0.0)), known(corner), t.x), t.y);
}

void fragment() {
	float coast = smoothstep(0.05, 0.38, texture(shore, UV).r);
	float pole = smoothstep(0.0, 5.0, min(point.y, 1080.0 - point.y));
	ALBEDO = mist;
	ALPHA = coast * pole * (1.0 - coverage(point)) * 0.13;
}
