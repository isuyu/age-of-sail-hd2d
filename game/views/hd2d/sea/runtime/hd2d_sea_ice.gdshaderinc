// 浮冰、移动端烘焙和界外冰原共用。仅航海极区传世界宽度；其他场景保留原有坐标。
uniform float world_width = 0.0;

// 与地表浮冰同一散列。只折返采样点的编号，保留未折返的距离，跨 0 经线仍连续。
float ice_hash(vec2 cell, float period) {
	if (period > 0.0) {
		cell.x = mod(cell.x, period);
	}
	uvec2 q = uvec2(ivec2(cell) + ivec2(65536));
	uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u);
	h *= 2654435769u;
	h ^= h >> 15u;
	h *= 2246822519u;
	h ^= h >> 13u;
	return float(h >> 8u) / 16777216.0;
}

float snow(vec2 p, float frequency) {
	float period = world_width * frequency;
	vec2 i = floor(p * frequency);
	vec2 f = fract(p * frequency);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(ice_hash(i, period), ice_hash(i + vec2(1, 0), period), f.x),
		mix(ice_hash(i + vec2(0, 1), period), ice_hash(i + vec2(1, 1), period), f.x), f.y);
}

// 接续地表和烘焙图的 0.75 格频率。只在近景找最近两片冰，远处跳过九宫格。
vec3 ice_plate(vec2 p, float pack, vec3 plate, vec3 seam) {
	vec2 g = p * 0.75;
	vec2 base = floor(g);
	float period = world_width * 0.75;
	vec2 nearest = vec2(9.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 cell = base + vec2(float(x), float(y));
			vec2 delta = g - cell - vec2(ice_hash(cell, period), ice_hash(cell + 7.0, period));
			float d = dot(delta, delta);
			nearest.y = min(nearest.y, max(nearest.x, d));
			nearest.x = min(nearest.x, d);
		}
	}
	nearest = sqrt(nearest);
	float width = (0.15 + 0.08 * ice_hash(base, period)) * (1.0 - pack);
	float gap = nearest.y - nearest.x;
	plate *= 1.0 + 0.08 * (1.0 - smoothstep(0.2, 0.34, gap));
	return mix(seam, plate, smoothstep(width - 0.05, width + 0.05, gap));
}
