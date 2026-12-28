// 港灯只画局部接收面。按灯到海平面的三维距离衰减，边缘自然降到零。
shader_type spatial;
render_mode blend_add, depth_draw_never, unshaded, shadows_disabled, fog_disabled;

uniform float lamp_range = 3.0;
uniform float lamp_height = 1.0;
uniform vec3 lamp_color;
uniform float night_amount = 0.0;

void fragment() {
	vec2 offset = (UV * 2.0 - 1.0) * lamp_range;
	float d = length(vec3(offset, lamp_height));
	float r2 = d * d / (lamp_range * lamp_range);
	float window = max(1.0 - r2 * r2, 0.0);
	float falloff = window * window / max(d, 0.35);
	// 用近岸平均反照率和水平面的入射余弦代替读取屏幕颜色。
	ALBEDO = lamp_color * night_amount * falloff * (0.18 * lamp_height / max(d, 0.35));
	ALPHA = 1.0;
}
