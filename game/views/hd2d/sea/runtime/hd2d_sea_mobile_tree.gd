# 按 sea_demo_prep.gd 使用的 sea.gd::_crown_mesh 配方重建。只读原底色和包围盒，
# 不用 surface_get_arrays（显卡回读）或 PrimitiveMesh（后台线程可能等主线程）。
extends RefCounted

const SHADER: Shader = preload("hd2d_sea_tree_mobile.gdshader")
const DARK: Color = Color(0.12, 0.18, 0.1)
const LIT: Color = Color(1.15, 1.12, 0.85)
const TRUNK: Color = Color(0.32, 0.22, 0.14)

var _points: PackedVector3Array = PackedVector3Array()
var _normals: PackedVector3Array = PackedVector3Array()
var _colors: PackedColorArray = PackedColorArray()
var _indices: PackedInt32Array = PackedInt32Array()


func build(tree_name: String, source: Mesh) -> Mesh:
	if source == null:
		return null
	match tree_name.get_slice("_", tree_name.count("_")):
		"broadleaf":
			_dome(Vector3(0, 0.50, 0), 0.50, 0.48, 7)
			_dome(Vector3(0.29, 0.32, 0.11), 0.37, 0.35, 5)
			_dome(Vector3(-0.27, 0.30, -0.12), 0.38, 0.36, 5)
			_dome(Vector3(-0.04, 0.28, 0.31), 0.33, 0.33, 5)
		"bush":
			_dome(Vector3(0, 0.26, 0), 0.35, 0.33, 6)
			for i: int in 3:
				var a: float = i * TAU / 3.0 + 0.4
				_dome(Vector3(cos(a) * 0.26, 0.18, sin(a) * 0.26), 0.29, 0.24, 4)
		"canopy":
			_stem(Vector3.ZERO, Vector3.UP, 0.06)
			for i: int in 4:
				var a: float = i * PI / 2.0 + 0.31
				var c := Vector3(cos(a) * 0.31, 0.98 + 0.04 * sin(i * 4.3), sin(a) * 0.31)
				_dome(c, 0.36, 0.26, 4)
			_dome(Vector3(0, 1.11, 0), 0.43, 0.36, 5)
		"acacia2":
			_stem(Vector3.ZERO, Vector3(0.2, 0.94, 0), 0.05)
			_stem(Vector3.ZERO, Vector3(-0.23, 0.91, 0), 0.05)
			for i: int in 3:
				var a: float = i * TAU / 3.0 + 0.48
				var c := Vector3(cos(a) * 0.31, 0.86 + 0.03 * i, sin(a) * 0.28)
				_dome(c, 0.34, 0.14, 4, a)
			_dome(Vector3(0, 0.95, 0), 0.36, 0.16, 4, 0.21)
		"palm":
			_palm()
		"conifer2":
			_spruce()
		_:
			return source
	var bounds: AABB = AABB(_points[0], Vector3.ZERO)
	for point: Vector3 in _points:
		bounds = bounds.expand(point)
	var target: AABB = source.get_aabb()
	for i: int in _points.size():
		_points[i] = target.position + (_points[i] - bounds.position) * target.size / bounds.size
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := ShaderMaterial.new()
	material.shader = SHADER
	var original := source.surface_get_material(0) as BaseMaterial3D
	if original != null:
		material.set_shader_parameter("tint", original.albedo_color)
	mesh.surface_set_material(0, material)
	return mesh


func _vertex(point: Vector3, normal: Vector3, color: Color) -> void:
	_points.append(point)
	_normals.append(normal)
	_colors.append(Color(color.r, color.g, color.b))


func _stem(base: Vector3, tip: Vector3, radius: float) -> void:
	var start: int = _points.size()
	for i: int in 3:
		var n := Vector3(sin(i * TAU / 3), 0, cos(i * TAU / 3))
		_vertex(base + n * radius, n, TRUNK * 0.6)
		_vertex(tip + n * radius * 0.55, n, TRUNK)
		var a: int = start + i * 2
		var b: int = start + (i + 1) % 3 * 2
		_indices.append_array([a + 1, b + 1, a, b + 1, b, a])


## 55° 俯视只保留向上的扇面。边缘法线稍向上，团与团之间靠低处的暗色分层。
func _dome(base: Vector3, radius: float, height: float, sides: int, phase: float = 0.0) -> void:
	var start: int = _points.size()
	_vertex(base + Vector3.UP * height, Vector3.UP, LIT)
	for j: int in sides:
		var a: float = phase + TAU * j / sides
		var n := Vector3(sin(a), 0, cos(a))
		var edge: Vector3 = base + n * radius
		var shade: float = 0.30 + 0.07 * sin(3.0 * a)
		_vertex(edge, (n * height + Vector3.UP * radius * 0.55).normalized(), DARK.lerp(LIT, shade))
		_indices.append_array([start, start + 1 + (j + 1) % sides, start + 1 + j])


func _spruce() -> void:
	_stem(Vector3.ZERO, Vector3.UP * 0.32, 0.04)
	for i: int in 3:
		_dome(Vector3.UP * (0.21 + i * 0.35), 0.44 - i * 0.09, 0.59 - i * 0.04, 5, i * 0.7)


## 叶带从冠心上拱，再向叶尖下垂。左右肩共用，背面不封口。
func _palm() -> void:
	var root := Vector3(0.05, 0.92, 0)
	_stem(Vector3.ZERO, root, 0.06)
	for i: int in 5:
		var a: float = TAU * i / 5
		var along := Vector3(sin(a), 0, cos(a))
		var side: Vector3 = Vector3.UP.cross(along) * 0.19
		var mid: Vector3 = root + along * 0.34 + Vector3.UP * 0.20
		var outer: Vector3 = root + along * 0.66 + Vector3.UP * (0.14 + 0.06 * sin(3.0 * i))
		var n: int = _points.size()
		_vertex(root, Vector3.UP, DARK.lerp(LIT, 0.4))
		_vertex(mid + side, (Vector3.UP + side * 3).normalized(), LIT)
		_vertex(mid - side, (Vector3.UP - side * 3).normalized(), LIT)
		var normal := (Vector3.UP + along * 0.36).normalized()
		_vertex(outer + side * 0.68, normal, DARK.lerp(LIT, 0.7))
		_vertex(outer - side * 0.68, normal, DARK.lerp(LIT, 0.7))
		_vertex(root + along * 0.85, (Vector3.UP + along).normalized(), DARK)
		_indices.append_array([n, n + 1, n + 2, n + 2, n + 1, n + 3])
		_indices.append_array([n + 2, n + 3, n + 4, n + 4, n + 3, n + 5])
