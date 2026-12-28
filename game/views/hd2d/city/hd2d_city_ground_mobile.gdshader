// 反照率图存在sRGB 画布中。光照、阴影、雾仍由三维舞台实时计算。
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D baked : source_color, filter_linear, repeat_disable;
uniform float roughness = 0.9;

void fragment() {
	ALBEDO = texture(baked, UV).rgb;
	ROUGHNESS = roughness;
}
