// 村落天光。与屋群使用同一朝向和锚点，保留深度测试，不写深度也不受灯光影响。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform float night = 0.0;
uniform float exposure_gain = 1.0;

void vertex() {
	vec4 view = VIEW_MATRIX * MODEL_MATRIX[3];
	view.xy += VERTEX.xy;
	// 俯角 55°。只把下端沿视线抬出地面，不让整片天光穿到前景。
	view.xyz -= normalize(view.xyz) * (0.32 + max(0.0, -VERTEX.y * 0.8));
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	// 以屋群宽度为单位。高处稍宽、向左轻倾，光丝沿光路延伸，静态无闪动。
	float h = (0.8 - UV.y) * 3.0;
	float x = (UV.x - 0.5) * 2.0;
	float u = (x + 0.14 * h) / (0.28 + 0.065 * max(h, 0.0));
	float strands = 0.93 + 0.10 * cos(6.0 * u + 0.7) + 0.06 * cos(13.0 * u - 1.0);
	float air = exp(-u * u) * strands * (1.0 - smoothstep(0.45, 2.36, h));
	air *= smoothstep(-0.21, 0.60, h);
	// 屋顶与地面只留连续的散射光，边缘淡入背景。
	float scatter = exp(-4.8 * x * x - 11.0 * h * h);
	float density = (air + 0.34 * scatter) * (1.0 - smoothstep(0.78, 1.0, abs(x)));
	// 夜间调色会压暗 3D，补偿空中的光，屋脚减弱以保留暖灯。兼容模式在 sRGB 中混合。
	float sky = smoothstep(0.0, 0.56, h);
	vec3 day_color = OUTPUT_IS_SRGB ? vec3(0.43, 1.0, 1.0) : vec3(0.19, 1.10, 1.27);
	vec3 night_color = OUTPUT_IS_SRGB ? vec3(0.18, 1.0, 1.0) : vec3(0.15, 2.8, 3.1);
	float strength = OUTPUT_IS_SRGB ? mix(0.33, 0.61, night) : mix(0.235, 0.36, night);
	ALBEDO = mix(day_color, night_color, night) * (OUTPUT_IS_SRGB ? 1.0 : exposure_gain);
	ALPHA = density * strength * mix(1.0, 0.45 + 0.55 * sky, night);
}
