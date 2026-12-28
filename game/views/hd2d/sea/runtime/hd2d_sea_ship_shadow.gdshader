// 海面本身不再整屏读阴影图。仅船周围接收太阳投影，沿边缘柔化至透明。
shader_type spatial;
render_mode blend_mix, depth_draw_never, ambient_light_disabled, specular_disabled, fog_disabled;

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float edge = 1.0 - smoothstep(0.39, 0.5, length(UV - 0.5));
		ALPHA = edge * (1.0 - ATTENUATION) * 0.48;
	}
}
