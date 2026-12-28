# 只给世界手势回音。落指是空心瞄圈，松指扩散，寻路接单才点亮中心。
# 目标格与拒绝的红叉仍由世界绘制。这里不拦输入，也不修改航向或计时。
extends Control

const SHADOW: Color = Color("27190fea")
const GOLD: Color = Color("ffda80")
const FOAM: Color = Color("b0f4ff")
const LIGHT: Color = Color("fff8d9")
const LIFE: float = 0.48
var held: bool = false
var accepted: bool = false
var _sea: bool
var _age: float
var _unit: float


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clear()


func press(point: Vector2, sea: bool) -> void:
	var safe: Rect2 = DisplayLayout.control_safe_rect(get_viewport_rect().size)
	_unit = minf(UiScale.device_factor, minf(safe.size.x, safe.size.y) / 300.0)
	_sea = sea
	position = point
	held = true
	accepted = false
	modulate.a = 1.0
	set_process(false)
	show()
	queue_redraw()


func pulse(point: Vector2) -> void:
	show()
	position = point
	held = false
	_age = 0.0
	set_process(true)
	queue_redraw()


func accept(point: Vector2) -> void:
	# 排队的旧目标不能点亮新手势。
	if visible and not held and position.is_equal_approx(point):
		accepted = true
		queue_redraw()


func clear() -> void:
	hide()
	held = false
	accepted = false
	set_process(false)


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFE:
		clear()
		return
	modulate.a = 1.0 - smoothstep(0.30, 1.0, _age / LIFE)
	queue_redraw()


func _ring(radius: float, ink: Color) -> void:
	draw_arc(Vector2.ZERO, radius, 0, TAU, 64, SHADOW, 4, true)
	draw_arc(Vector2.ZERO, radius, 0, TAU, 64, ink, 2, true)


func _draw() -> void:
	var t: float = 0.0 if held else _age / LIFE
	var radius: float = 22.0 + 21.0 * (1.0 - (1.0 - t) * (1.0 - t))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * _unit)
	_ring(radius, FOAM if _sea else GOLD)
	if _sea and not held:
		_ring(radius - 11, LIGHT)
	for i: int in 4:
		var ray: Vector2 = Vector2.UP.rotated(i * TAU / 4)
		var a: Vector2 = ray * (radius - 4)
		var b: Vector2 = ray * (radius + 5)
		draw_line(a, b, SHADOW, 5, true)
		draw_line(a, b, LIGHT, 2, true)
	if accepted:
		draw_circle(Vector2.ZERO, 7, SHADOW, true, -1, true)
		draw_circle(Vector2.ZERO, 5, FOAM if _sea else GOLD, true, -1, true)
		draw_circle(Vector2.ZERO, 2, LIGHT, true, -1, true)
