# RC-284（主导 2026-11-12 定方案 c）：挡住主角的房子用真正的透明混合，不再网点抖动。
# 房子网格按材质合批（Hd2dCityHouseMesh），没法单给一栋换材质：每个房子网格节点下挂一个同网格的“幽灵”子节点，
# 材质换成 hd2d_occluder_ghost.gdshader（只画淡出盒内的部分，按 ghost_alpha 混合，不写深度、不投影）；
# 不透明材质置 blend_boxes，盒内整片不画（阴影遍不受影响，地上的影子照常）。淡入淡出沿用 Hd2dCityFadeRamp 的权重。
class_name Hd2dCityGhost
extends RefCounted

const SHADER: Shader = preload("res://game/views/hd2d/common/hd2d_occluder_ghost.gdshader")
## 整栋保持 70%，UX-044 圆心降到 15%，减轻多层檐面叠色。
const ALPHA: float = 0.70
## 幽灵子节点名。
const GHOST_NAME: String = "Ghost"
const CORE: float = 0.15

# 模型、合批墙面、树和挂牌共用这套筛选。每个城市各自持有，不把节点放进跨城材质缓存。
var _parts: Array[Part] = []
var _root: Node
var _sign: ShaderMaterial


class Part:
	var ghost: GeometryInstance3D
	var bounds: AABB
	var tree: bool
	var sign: bool
	var circle: bool


## 给 node（不透明材质 material）挂幽灵子节点；同一材质的幽灵材质在 cache 里共用。node 是网格或合批的
## MultiMesh（城里的盒体墙、门窗贴花，RC-285：没挂幽灵时主角周围按网点丢像素，屋面上露出成片白点）。
## 返回新建的幽灵材质（调用方登记进 fade_materials 等列表）；已建过时返回 null。
static func attach(
	node: GeometryInstance3D,
	material: ShaderMaterial,
	cache: Dictionary,
	alpha: float = ALPHA,
	core: float = CORE
) -> ShaderMaterial:
	var created: ShaderMaterial = null
	if not cache.has(material):
		created = ShaderMaterial.new()
		created.shader = SHADER
		for uniform: Dictionary in material.shader.get_shader_uniform_list():
			var text: String = uniform["name"]
			var key: StringName = StringName(text)
			var value: Variant = material.get_shader_parameter(key)
			if value != null:
				created.set_shader_parameter(key, value)
		created.set_shader_parameter(&"ghost_alpha", alpha)
		created.set_shader_parameter(&"ghost_core", core)
		material.set_shader_parameter(&"blend_boxes", true)
		cache[material] = created
	var ghost: GeometryInstance3D
	if node is MultiMeshInstance3D:
		var multi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		multi.multimesh = (node as MultiMeshInstance3D).multimesh
		ghost = multi
	else:
		var single: MeshInstance3D = MeshInstance3D.new()
		single.mesh = (node as MeshInstance3D).mesh
		ghost = single
	# 子节点统一叫 GHOST_NAME：不带父节点名前缀，按名字前缀找房子网格（Houses_wall*）的地方不会把它算进去。
	ghost.name = GHOST_NAME
	ghost.material_override = cache[material]
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(ghost)
	return created


## 给 root 之下所有用 registry 里材质（淡出着色器）的网格节点补挂幽灵子节点（挂牌、立面贴花、小件、围墙等）；
## 已挂过的（房子网格、烟囱）跳过。新建的幽灵材质追加进 registry，随主角位置一起更新。
## alpha、core 为幽灵整片与主角周围的不透明度（树另给，见 Hd2dCityGeometry.TREE_BOX_FADE）。
static func attach_all(
	root: Node, registry: Array[ShaderMaterial], alpha: float = ALPHA, core: float = CORE
) -> void:
	var known: Dictionary = {}
	for material: ShaderMaterial in registry:
		known[material] = true
	var nodes: Array[GeometryInstance3D] = []
	_collect(root, known, nodes)
	var cache: Dictionary = {}
	for node: GeometryInstance3D in nodes:
		var material: ShaderMaterial = node.material_override as ShaderMaterial
		var created: ShaderMaterial = attach(node, material, cache, alpha, core)
		if created != null:
			registry.append(created)


## 整城搭好后：RC-284 其余随主角淡出的构件（root 下、挂牌 signs 下）挂幽灵子节点，平滑半透明、不抖网点；
## 挡人的树（#1434 前景树半透明规则不变）也挂，不透明度同原网点丢掉的比例（主导 2026-11-21 A2 重核：树露棋盘网点）。
static func attach_city(
	root: Node, signs: Node, geometry: Hd2dCityGeometry, sign_registry: Array[ShaderMaterial]
) -> void:
	attach_all(root, geometry.fade_materials)
	attach_all(signs, sign_registry)
	var tree_alpha: float = 1.0 - Hd2dCityGeometry.TREE_BOX_FADE
	attach_all(root, geometry.tree_fade_materials, tree_alpha, tree_alpha)
	geometry.ghosts._root = root
	geometry.ghosts._parts.clear()
	geometry.ghosts._sign = null
	geometry.ghosts._register(root, geometry.tree_fade_materials, false)
	geometry.ghosts._register(signs, [], true)


## 盒子已包含渐隐中的旧遮挡物，权重归零并移出列表才隐藏。树还需响应房屋盒，挂牌只看头顶圆。
func update(
	uv: Vector2, radius: float, depth: float, houses: Array[AABB], trees: Array[AABB]
) -> void:
	if _parts.is_empty() or not is_instance_valid(_root):
		return
	var camera: Camera3D = _root.get_viewport().get_camera_3d() if _root.is_inside_tree() else null
	var body: Array[Plane] = _planes(camera, uv, radius, depth)
	var head: Array[Plane] = []
	if _sign != null and _sign.get_shader_parameter(&"focus_uv") != null:
		var center: Vector2 = _sign.get_shader_parameter(&"focus_uv")
		var reach: float = _sign.get_shader_parameter(&"focus_radius")
		var distance: float = _sign.get_shader_parameter(&"focus_depth")
		head = _planes(camera, center, reach, distance)
	for part: Part in _parts:
		if not is_instance_valid(part.ghost):
			continue
		var hit: bool = part.circle and _circled(part.bounds, head if part.sign else body)
		var boxes: Array[AABB] = trees if part.tree else houses
		if part.sign:
			boxes = []
		Hd2dCityHouseModels._update_ghost(part, boxes, hit)


func _register(root: Node, trees: Array[ShaderMaterial], signs: bool) -> void:
	for node: GeometryInstance3D in root.find_children(
		GHOST_NAME, "GeometryInstance3D", true, false
	):
		var mat := node.material_override as ShaderMaterial
		if mat == null or mat.shader != SHADER:
			continue
		var part := Part.new()
		part.ghost = node
		part.tree = trees.has(mat)
		part.sign = signs
		part.circle = mat.get_shader_parameter(&"circle_fade") != false
		if signs:
			_sign = mat
		# 模型摆放已完成。包围盒略放宽，贴面与零厚度贴花在边界上也要算命中。
		var pose: Transform3D = node.global_transform if node.is_inside_tree() else node.transform
		part.bounds = (pose * node.get_aabb()).grow(0.005)
		node.hide()
		_parts.append(part)


## 屏幕圆外接正方形反投影成小视锥。保守剔除，精确的圆、深度余量和脚下 z 仍由原片元判定。
static func _planes(camera: Camera3D, uv: Vector2, radius: float, depth: float) -> Array[Plane]:
	var result: Array[Plane] = []
	if radius <= 0.0 or depth <= 0.0:
		return result
	if camera == null:
		# 相机还没切为 current，保留可能命中的圆形淡出。
		result.append(Plane())
		return result
	var size: Vector2 = camera.get_viewport().get_visible_rect().size
	var center: Vector2 = uv * size
	var reach: float = radius * size.y + 2.0
	var eye: Vector3 = camera.global_position
	var target: Vector3 = camera.project_position(center, depth)
	var corners: PackedVector3Array = []
	for offset: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		corners.append(camera.project_position(center + offset * reach, depth))
	for index: int in 4:
		var plane := Plane(eye, corners[index], corners[(index + 1) % 4])
		result.append(plane if plane.is_point_over(target) else -plane)
	result.append(Plane(camera.global_basis.z, target))
	return result


static func _circled(bounds: AABB, planes: Array[Plane]) -> bool:
	for plane: Plane in planes:
		if plane.distance_to(bounds.get_center()) < -plane.normal.abs().dot(bounds.size) * 0.5:
			return false
	return not planes.is_empty()


static func _collect(node: Node, known: Dictionary, out: Array[GeometryInstance3D]) -> void:
	for child: Node in node.get_children():
		_collect(child, known, out)
	var mesh: GeometryInstance3D = node as GeometryInstance3D
	if mesh == null or not _has_shape(mesh) or not known.has(mesh.material_override):
		return
	# 幽灵节点自己（材质已是幽灵着色器）不再挂一层，否则叠两层半透明。
	var material: ShaderMaterial = mesh.material_override as ShaderMaterial
	if material.shader == SHADER:
		return
	if mesh.has_node(NodePath(GHOST_NAME)):
		return
	out.append(mesh)


## 有可画的网格：MeshInstance3D 带 mesh，或 MultiMeshInstance3D 带 multimesh（RC-285 起盒体墙、贴花也挂幽灵）。
static func _has_shape(node: GeometryInstance3D) -> bool:
	if node is MultiMeshInstance3D:
		return (node as MultiMeshInstance3D).multimesh != null
	return node is MeshInstance3D and (node as MeshInstance3D).mesh != null
