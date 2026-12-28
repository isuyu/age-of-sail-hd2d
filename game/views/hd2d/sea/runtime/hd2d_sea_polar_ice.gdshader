// 南北极界外的静态冰原。Forward+、Mobile 烘焙地表和 Compatibility 共用，无水色钳制或动画。
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, shadows_disabled;

#include "hd2d_sea_ice.gdshaderinc"
uniform float pole;
varying vec2 world_cell;

void vertex() {
	world_cell = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = world_cell;
	float distance_out = abs(p.y - pole);
	float drift = snow(p, 0.125);
	float pack = smoothstep(0.0, 6.0, distance_out + (drift - 0.5) * min(distance_out, 4.0));
	// 风蚀纹沿东西向拉长，迎光侧窄、背光侧宽。只扰动南北坐标，保持东西向整周期。
	float flurry = snow(vec2(p.x + p.y, p.y * 2.0), 0.5);
	vec2 wind = vec2(p.x + p.y, p.y * 4.0 + 5.0 * drift + flurry);
	float fold = snow(wind, 0.25) * 0.72 + flurry * 0.28;
	float ridge = smoothstep(0.38, 0.55, fold) - smoothstep(0.55, 0.64, fold);
	float grain = snow(p, 3.0);
	vec3 field = mix(vec3(0.11, 0.25, 0.40), vec3(0.65, 0.78, 0.88),
		0.12 + 0.43 * drift + 0.26 * fold + 0.19 * ridge + 0.17 * flurry + 0.09 * grain);
	if (pack < 1.0) {
		vec3 plate = mix(vec3(0.46, 0.55, 0.67), vec3(0.65, 0.70, 0.78), grain);
		vec3 seam = mix(vec3(0.01, 0.07, 0.17), vec3(0.15, 0.41, 0.55), pack);
		field = mix(ice_plate(p, pack, plate, seam), field, pack);
	}
	float mist = smoothstep(6.0, 23.0, distance_out + 4.0 * (drift - 0.5));
	ALBEDO = mix(field, vec3(0.86, 0.94, 1.0), mist);
	ROUGHNESS = 1.0;
}
