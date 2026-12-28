# 航行管线首次提交。在首块到位且载入遮罩仍可见时执行。
# 用真实网格和材质，覆盖海上昼夜、天气及淡入淡出时不同的顶点格式和绘制通道。
class_name Hd2dSeaPipelinePrewarm
extends Node3D

const META: StringName = &"_sea_pipeline_prewarm"
const DRAW_FRAMES: int = 2
const FRAME_CAP: int = 90
const MARGIN: float = 16384.0

var _draws: int = 0
var _start: int = 0


## 内层遮罩在首块就绪后调用。保持到确实提交两帧，不能把加载时的脚本帧当成绘制帧。
static func hold(sea: Hd2dSeaView) -> bool:
	if (
		sea.presented
		or sea.has_meta(&"_sea_prewarmed")
		or sea._covered
		or not sea._active
		or not sea.cover.visible
	):
		return false
	if sea.has_meta(META):
		return pending(sea)
	if DisplayServer.get_name() == "headless":
		return false
	var terrain: Hd2dSeaTerrain = sea.ground.terrain
	if terrain == null or not sea.ground.shoal.can_render_3d(sea.ground.shoal):
		return false
	var chunk: Hd2dSeaChunk = terrain.chunk_node(terrain.current_chunk())
	if chunk == null:
		return false
	var rig := Hd2dSeaPipelinePrewarm.new()
	rig.mount(sea, chunk)
	return true


## 外层遮罩仍由 GameMain 统一等待管线计数稳定。兜底覆盖窗口停止绘制的情况。
static func pending(view: Node) -> bool:
	if not view is Hd2dSeaView or not view.has_meta(META):
		return false
	var rig: Hd2dSeaPipelinePrewarm = view.get_meta(META)
	if rig == null:
		return false
	if Engine.get_process_frames() - rig._start >= FRAME_CAP:
		finish(view)
		return false
	return rig._draws < DRAW_FRAMES


## 独立视图没有外层 LoadingCurtain，此时内层已多保持三帧。
static func revealed(sea: Hd2dSeaView) -> void:
	if not sea.stage_locked:
		finish(sea)


static func finish(view: Node) -> void:
	if not view is Hd2dSeaView or not view.has_meta(META):
		return
	var rig: Hd2dSeaPipelinePrewarm = view.get_meta(META)
	if is_instance_valid(rig):
		view.remove_meta(META)
		view.set_meta(&"_sea_prewarmed", true)
		Hd2dSeaShip.release(rig)


func mount(sea: Hd2dSeaView, chunk: Hd2dSeaChunk) -> void:
	name = "SeaWarmRig"
	_start = Engine.get_process_frames()
	sea.set_meta(META, self)
	var camera: Camera3D = sea.stage.camera()
	position = Vector3.FORWARD * (camera.near + 2.0)
	scale = Vector3.ONE * 0.01
	# 桌面端只补天气组合，地形与船模沿用真实场景的首帧提交。
	if chunk._shared.quality.mobile:
		_terrain(chunk)
		_markers(sea)
		_ships(sea)
	_weather(sea.weather_fx)
	for item: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		item.extra_cull_margin = MARGIN
	camera.add_child(self)
	# 复用建图时已经发起的批次，视口当时被关闭才补交，不重置航程或触发相遇。
	var water: Hd2dSeaGround = sea.ground
	if not water.shoal.is_warmed(true):
		water._warm_ambient(water.terrain.focus)
	RenderingServer.frame_post_draw.connect(_drawn)


func _exit_tree() -> void:
	if RenderingServer.frame_post_draw.is_connected(_drawn):
		RenderingServer.frame_post_draw.disconnect(_drawn)


func _drawn() -> void:
	if not is_visible_in_tree() or get_viewport().disable_3d:
		return
	_draws += 1
	if _draws == DRAW_FRAMES:
		# 两帧之后不再画样本，仍在遮罩下让正常场景和管线稳定。
		hide()
		for rain: GPUParticles3D in find_children("*", "GPUParticles3D", true, false):
			rain.emitting = false
		for canvas: CanvasItem in find_children("*", "CanvasItem", true, false):
			canvas.hide()


func _mesh(label: String, mesh: Mesh, material: Material) -> void:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)


func _batch(label: String, mesh: Mesh, colors: bool) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	if colors:
		mm.set_instance_color(0, Color.WHITE)
	var part := MultiMeshInstance3D.new()
	part.name = label
	part.multimesh = mm
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)


func _terrain(chunk: Hd2dSeaChunk) -> void:
	var shared: Hd2dSeaShared = chunk._shared
	# 首块挂载时环形图已在遮罩下提交真实的画布烘焙。保留原地面预热（海战），并绘制航海采样管线。
	_mesh("Ground", shared.terrain_mesh(chunk.tier), chunk.ground_mat)
	if chunk.mobile_mat != null:
		_mesh("MobileGround", shared.terrain_mesh(chunk.tier), chunk.mobile_mat)
	_mesh("Water", shared.water_mesh(chunk.tier), chunk.water_mat)
	_batch("Floes", shared.floe_mesh, false)
	# 大洋首块可能没有树或山。常驻树与山都带顶点色，但只有树的实例缓冲带颜色。
	var crown: Mesh = shared.tree_mesh("s1_broadleaf")
	if crown != null:
		_batch("Trees", crown, true)
	if not chunk._peaks.is_empty():
		_batch("Peaks", chunk._peaks[0].multimesh.mesh, false)
	else:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 1.0
		tool.set_material(mat)
		tool.set_normal(Vector3.UP)
		tool.set_color(Color.WHITE)
		for point: Vector3 in [Vector3.ZERO, Vector3.RIGHT, Vector3.BACK]:
			tool.add_vertex(point)
		_batch("Peaks", tool.commit(), false)


func _markers(sea: Hd2dSeaView) -> void:
	var layer: Hd2dSeaVillageLayer = sea.villages
	if not layer.variants.is_empty():
		var sprite: Node3D = layer.make_sprite(
			{"variant": 0, "surface": layer.default_surface, "local": Vector3.ZERO}
		)
		if sprite != null:
			sprite.name = "Village"
			add_child(sprite)
	var ports: Hd2dPortMarkerLayer = sea.ports
	var pool: MeshInstance3D = ports.make_pool()
	pool.visible = true
	add_child(pool)
	ports._add_lantern(self, Vector3.ZERO)
	if ports.resolver == null:
		return
	var scene: PackedScene = ports.resolver.resolve_model(ports.plaque_id)
	if scene != null:
		var plaque := scene.instantiate() as Node3D
		plaque.name = "Plaque"
		for part: MeshInstance3D in plaque.find_children("*", "MeshInstance3D", true, false):
			part.material_overlay = ports._glow_for(part)
		add_child(plaque)


func _ships(sea: Hd2dSeaView) -> void:
	# 普通国别旗和航行布旗都可能先以半透明状态进入视野。
	var ship_type: int = Hd2dSeaShip.type_of({}, sea._ships_desc)
	for faded: bool in [false, true]:
		var ship := Hd2dSeaShip.new()
		ship.name = "FadingShip" if faded else "Ship"
		ship.show_type(sea.resolver, sea._ships_desc, ship_type, Color.WHITE)
		ship.opacity = 0.5 if faded else 1.0
		add_child(ship)
		var flag := MeshInstance3D.new()
		flag.name = "Pennant"
		flag.mesh = WindPennant.strip(sea.wind.tier)
		flag.material_override = sea.wind.paint_for(Color.WHITE)
		flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flag.transparency = 1.0 - ship.opacity
		ship.add_child(flag)


func _weather(fx: Hd2dSeaWeatherFx) -> void:
	if fx._rain != null:
		var rain := fx._rain.duplicate() as GPUParticles3D
		rain.name = "Rain"
		rain.amount = 4
		rain.position = Vector3.ZERO
		rain.visible = true
		rain.emitting = true
		add_child(rain)
	if fx._bolt != null:
		var bolt := fx._bolt.duplicate() as Sprite3D
		bolt.name = "Lightning"
		bolt.visible = true
		bolt.position = Vector3.ZERO
		add_child(bolt)
	# 画布管线也得实际提交；限制到遮罩下两个像素，不动真实天气层。
	var layer := CanvasLayer.new()
	layer.layer = -11  # 低于海上遮罩（-9）及移轴（-10）。
	add_child(layer)
	for source: Control in [fx._sheet, fx._fog]:
		if source == null:
			continue
		var part := source.duplicate() as Control
		if part is TextureRect:
			(part as TextureRect).expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		part.set_anchors_preset(Control.PRESET_TOP_LEFT)
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		part.position = Vector2.ZERO
		part.size = Vector2(2, 1)
		part.visible = true
		layer.add_child(part)
