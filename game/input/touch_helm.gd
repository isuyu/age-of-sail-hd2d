# 浮舵只绘制已由世界接收的手势。走跑阈值与画面半径无关。
extends Control

const Trim = preload("res://game/ui/hud/nautical_trim.gd")
const RADIUS: float = 68.0
const DIAMETER: float = 116.0
var axis: Vector2 = Vector2.ZERO
var running: bool = false
var moved: bool = false
var _sea: bool
var _origin: Vector2
var _unit: float
var _base := Node2D.new()
var _light := Node2D.new()
var _knob := Node2D.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for layer: Node2D in [_base, _light, _knob]:
		add_child(layer)
		layer.modulate.a = .68 if layer == _base else .92
	_base.draw.connect(_wheel)
	_light.draw.connect(_sector)
	_knob.draw.connect(_handle)
	hide()


func begin(origin: Vector2, sea: bool) -> void:
	_origin = origin
	if sea != _sea:
		_sea = sea
		_base.queue_redraw()
	var safe := DisplayLayout.control_safe_rect(get_viewport_rect().size)
	_unit = minf(UiScale.device_factor, minf(safe.size.x, safe.size.y) / 220.0)
	var inset := Vector2.ONE * (DIAMETER * .5 + 3) * _unit
	position = origin.clamp(safe.position + inset, safe.end - inset)
	if sea:
		# 沿最短方向挪动图案，操纵向量仍相对原始落指点。
		for block: Rect2 in GameHud.reserved_rects(true):
			var obstacle := block.grow(inset.x)
			if not obstacle.has_point(position):
				continue
			var best := INF
			for candidate: Vector2 in [
				Vector2(position.x, obstacle.position.y),
				Vector2(position.x, obstacle.end.y),
				Vector2(obstacle.end.x, position.y),
				Vector2(obstacle.position.x, position.y)
			]:
				if (
					safe.grow(-inset.x).has_point(candidate)
					and candidate.distance_to(origin) < best
				):
					position = candidate
					best = candidate.distance_to(origin)
	scale = Vector2.ONE * _unit
	_light.hide()
	_knob.position = Vector2.ZERO
	show()


func steer(point: Vector2) -> void:
	moved = true
	var delta: Vector2 = (point - _origin) / (UiScale.device_factor * RADIUS)
	axis = delta.limit_length() if delta.length() >= TravelInput.STICK_DEAD_ZONE else Vector2.ZERO
	running = axis.length() >= (TravelInput.STICK_RUN_OFF if running else TravelInput.STICK_RUN_ON)
	_light.visible = not axis.is_zero_approx()
	_light.rotation = axis.angle()
	_knob.position = axis * 36
	_knob.modulate = Color(1, .64, .46, .92) if running and not _sea else Color(1, 1, 1, .92)


func release() -> void:
	moved = false
	axis = Vector2.ZERO
	running = false
	hide()


func _wheel() -> void:
	var p := Vector2.ZERO
	Trim.disk(_base, Vector2(0, 1), 47, Color("170f0aaa"))
	if not _sea:
		Trim.dial(_base, p, 46)
		for i: int in 8:
			Trim.needle(
				_base, p, i, Color("d0532d") if i == 0 else Trim.BRASS, 31 if i % 2 == 0 else 21
			)
		return
	for i: int in 8:
		var ray := Vector2.UP.rotated(i * PI / 4)
		var edge := ray.orthogonal()
		# 车削木辐条：木芯两侧压暗，中间错开一条细亮纹。
		for j: int in 5:
			var ink: Color = [
				Trim.SHADE, Color("633319"), Color("99542c"), Color("c78246"), Color("edb568")
			][j]
			var off := edge * (j * .4)
			_base.draw_line(off, ray * 54 + off, ink, 8 - j * 1.8, true)
		for h: float in [15., 32., 49.]:
			_base.draw_line(ray * h - edge * 4, ray * h + edge * 4, Trim.BRASS, 1.4, true)
		Trim.pin(_base, ray * 53.6, 4.4)
	for j: int in 13:
		var grain := .45 + .14 * cos(j * 4.4) + .36 * cos((j - 4) * .43)
		_base.draw_arc(
			p, 35 + j, 0, TAU, 128, Color("351807").lerp(Color("b86e38"), grain), 1.5, true
		)
	for r: float in [35., 46.]:
		Trim.ring(_base, p, r, 3.4)
	for j: int in 64:
		var ray := Vector2.UP.rotated(j * TAU / 64)
		if j % 8 == 0:
			Trim.pin(_base, ray * 40.5, 3.4)
		else:
			_base.draw_line(
				ray * 37,
				ray * (44 if j % 4 == 0 else 41),
				Trim.GLINT,
				1.0 if j % 4 == 0 else .65,
				true
			)
	Trim.disk(_base, p, 15, Trim.WOOD)
	Trim.ring(_base, p, 13, 3.5)
	Trim.pin(_base, p, 7)


func _sector() -> void:
	for i: int in 6:
		_light.draw_arc(Vector2.ZERO, 41, -.43, .43, 32, Color("ffbb3530"), 16 - 2 * i, true)
	_light.draw_arc(Vector2.ZERO, 45, -.38, .38, 32, Trim.GLINT, 3, true)


func _handle() -> void:
	Trim.disk(_knob, Vector2(0, 2), 16, Color("1b100ba0"))
	Trim.disk(_knob, Vector2.ZERO, 15, Trim.WOOD)
	Trim.ring(_knob, Vector2.ZERO, 14, 3)
	for i: int in 32:
		var t := i / 32.
		var metal := Color("66310e").lerp(Color("ffce65"), sin(t * PI * .66))
		Trim.disk(_knob, Vector2(-4, -5) * t, 11 * (1 - t), metal)
	Trim.disk(_knob, Vector2(-4, -5), 2.5, Trim.GLINT)
