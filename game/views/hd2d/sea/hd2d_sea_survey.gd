# 只读测绘参照。按本地偏好启用，随区块显隐、移位、回收，不参与航行或拾取。
class_name Hd2dSeaSurvey
extends Node

const SHADER := preload("hd2d_sea_survey.gdshader")
const COLS := SeaChartRules.COLUMNS
const ROWS := SeaChartRules.ROWS
const FADE_SECONDS := 0.5
var enabled := false

var texture: ImageTexture
var _bits := PackedByteArray()
var _world_id := 0
var _total := -1
var _cell := Vector2i(-1, -1)
var _planes: Array[MeshInstance3D] = []
var _pending: Array[int] = []
var _fade: Tween
var _phase := 1.0
var _storm := false


func set_enabled(view: Hd2dSeaView, value: bool) -> void:
	if enabled == value:
		return
	enabled = value
	if view.session != null and view.session.ctx != null:
		sync(view)


func reset() -> void:
	_world_id = 0
	_pending.clear()
	if _fade != null:
		_fade.kill()
	for plane: MeshInstance3D in _planes:
		plane.hide()


func sync(view: Hd2dSeaView) -> void:
	if not enabled:
		if _world_id != 0:
			reset()
		return
	var world := view.session.ctx.state.world
	var fresh := world.get_instance_id() != _world_id
	if fresh:
		reset()
		_world_id = world.get_instance_id()
		_bits.resize(COLS * ROWS)
		_bits.fill(0)
		for y: int in ROWS:
			for x: int in COLS:
				if _charted(world, x, y):
					_bits[y * COLS + x] = 255
		_upload()
		_set_phase(1.0)
		# 开关打开前已载入的区块也要覆盖，含下一步会切入的预载块。
		if view.ground.terrain != null:
			for child: Node in view.ground.terrain.get_children():
				if child is Hd2dSeaChunk:
					attach(child as Hd2dSeaChunk)
		for plane: MeshInstance3D in _planes:
			plane.show()
	var cell := view._position / SeaChartRules.CELL
	if not fresh and (_total != world.total_charted or cell != _cell):
		_update(world, cell)
	_cell = cell
	_total = world.total_charted


func _charted(world: WorldState, x: int, y: int) -> bool:
	var index := y * SeaChartRules.STRIDE + x
	return index < world.charted_cells.size() and world.charted_cells[index]


# 正常一步只核对九格。异地揭图或一次补记多批时才回看整张位图。
func _update(world: WorldState, cell: Vector2i) -> void:
	var added: Array[int] = []
	for y: int in range(maxi(0, cell.y - 1), mini(ROWS, cell.y + 2)):
		for dx: int in range(-1, 2):
			var x := posmod(cell.x + dx, COLS)
			if _bits[y * COLS + x] == 0 and _charted(world, x, y):
				added.append(y * COLS + x)
	if added.size() != world.total_charted - _total:
		added.clear()
		for y: int in ROWS:
			for x: int in COLS:
				if _bits[y * COLS + x] == 0 and _charted(world, x, y):
					added.append(y * COLS + x)
	if added.is_empty():
		return
	# R8 的 0 为未知、255 为已知，1..254 是本轮开始时已淡出的比例。
	# 极快航行时续接上轮，不把尚未淡完的一列瞬间清掉。
	if _fade != null:
		_fade.kill()
	for index: int in _pending:
		_bits[index] = mini(255, _bits[index] + roundi(254 * _phase))
		if _bits[index] < 255:
			added.append(index)
	for index: int in added:
		_bits[index] = maxi(1, _bits[index])
	_pending = added
	_upload()
	_set_phase(0.0)
	_fade = create_tween()
	_fade.tween_method(_set_phase, 0.0, 1.0, FADE_SECONDS)


func _upload() -> void:
	var image := Image.create_from_data(COLS, ROWS, false, Image.FORMAT_R8, _bits)
	if texture == null:
		texture = ImageTexture.create_from_image(image)
	else:
		texture.update(image)


func _set_phase(value: float) -> void:
	_phase = value
	for plane: MeshInstance3D in _planes:
		(plane.material_override as ShaderMaterial).set_shader_parameter(&"phase", value)


func weather(kind: StringName) -> void:
	if _storm == (kind == &"storm"):
		return
	_storm = kind == &"storm"
	for plane: MeshInstance3D in _planes:
		plane.position.y = _height()


# 浪峰理论上界为两倍振幅和（平日 0.193，暴风 0.952）。
func _height() -> float:
	return 0.99 if _storm else 0.22


func attach(chunk: Hd2dSeaChunk) -> void:
	if _world_id == 0 or chunk == null or chunk.has_node("Survey"):
		return
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.render_priority = -4
	material.set_shader_parameter(&"survey", texture)
	material.set_shader_parameter(&"phase", _phase)
	material.set_shader_parameter(&"shore", chunk.water_mat.get_shader_parameter(&"depth_tex"))
	var plane := MeshInstance3D.new()
	plane.name = "Survey"
	var sheet := PlaneMesh.new()
	sheet.size = chunk.rect.size
	plane.mesh = sheet
	plane.position = Vector3(sheet.size.x * 0.5, _height(), sheet.size.y * 0.5)
	plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plane.material_override = material
	chunk.add_child(plane)
	_planes.append(plane)
	plane.tree_exiting.connect(_planes.erase.bind(plane))
