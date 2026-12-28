// 树冠梯度和 MultiMesh 的冷暖、明暗都是线性乘数，COLOR 已包含两者的乘积。
shader_type spatial;
render_mode vertex_lighting, diffuse_lambert, specular_disabled, shadows_disabled;

// 每个群系的底色来自原材质，由引擎在上传时转为线性；不对顶点梯度二次解码。
uniform vec4 tint : source_color = vec4(1.0);

void vertex() {
	COLOR.rgb *= tint.rgb;
}

void fragment() {
	ALBEDO = COLOR.rgb;
}
