# U1-B 旅馆单屏选时。浮点位移只用于绘制，作答始终返回菜单中的整点值。
class_name LodgeRestWheelView
extends PanelContainer

signal selected(value: int)

const MOUSE := -1
const FREE := -2

var hour: int
var back: Button
var confirm: Button
var drum: Panel
var seal: Label
var preview: Label
var pitch: float
var _body: Control
var _host: GameUi
var _menu: MenuSpec
var _now: int
var _split: bool
var _ring: HdSurface
var _navigating: bool
var _digits: int
var _position: float
var _pointer: int = FREE
var _start: float
var _origin: float
var _dragging: bool
var _speed: float
var _stamp: int
var _snap: Tween
var _stick: int


func build(ui: GameUi, menu: MenuSpec, safe: Rect2, initial: int) -> void:
	name = "RestWheel"
	_host = ui
	_menu = menu
	_now = menu.context["now_tick"]
	var art := HdMenuLayout.art
	var paper := ParchmentSkin.panel(art, UiScale.ui_unit() / 1.5)
	paper.set_content_margin_all(0)
	add_theme_stylebox_override(&"panel", paper)
	_body = Control.new()
	add_child(_body)

	var heading := Label.new()
	heading.text = ui.label(menu.title)
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ParchmentSkin.text(heading, ParchmentSkin.HEADING, ParchmentSkin.type_px(20), true)
	_body.add_child(heading)
	back = Button.new()
	back.focus_mode = Control.FOCUS_NONE
	back.accessibility_name = ui.label(TextRef.ui("common.back"))
	HdWidgets.dress_close(back, art)
	back.size = back.custom_minimum_size
	back.pressed.connect(ui.cancel)
	_body.add_child(back)
	var divider := Panel.new()
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	divider.add_theme_stylebox_override(&"panel", ParchmentSkin.rule(art))
	_body.add_child(divider)

	drum = Panel.new()
	drum.name = "Hours"
	drum.clip_contents = true
	drum.add_theme_stylebox_override(&"panel", ParchmentSkin.well(art))
	_ring = FocusStyle.ring(false)
	drum.mouse_entered.connect(drum.queue_redraw)
	drum.mouse_exited.connect(drum.queue_redraw)
	drum.draw.connect(_draw_hours)
	drum.gui_input.connect(_pointer_input)
	_body.add_child(drum)
	seal = Label.new()
	seal.text = ui.label(TextRef.ui("lodge.rest_until.shop"))
	HdWidgets.dress_seal(seal, art, &"night")
	drum.add_child(seal)
	var seal_h := maxf(UiScale.ui_px(20), seal.get_minimum_size().y)
	# 小窗口保留字库完整行框，印面独立遵守 20–24 单位档。
	var face := minf(seal_h, UiScale.ui_px(24 * maxf(1, UiScale.user_factor)))
	seal.size = Vector2(roundf(face * 2.1), seal_h)
	if seal_h > face:
		var wax := seal.get_theme_stylebox(&"normal") as HdSurface
		wax.inset_skin(Vector2.DOWN * (seal_h - face) * 0.5)

	preview = Label.new()
	preview.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preview.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ParchmentSkin.text(
		preview, ParchmentSkin.BODY_INK, ParchmentSkin.type_px(13 if UiScale.is_compact() else 14)
	)
	_body.add_child(preview)
	confirm = Button.new()
	confirm.focus_mode = Control.FOCUS_NONE
	confirm.text = ui.label(TextRef.ui("lodge.rest_until.confirm"))
	var points := 16 if UiScale.mobile_layout else 19
	HdWidgets.dress_action(confirm, art, &"brass", ParchmentSkin.type_px(points), points)
	confirm.pressed.connect(_submit)
	_body.add_child(confirm)
	_layout(safe, heading, divider)
	_jump(initial)


func _layout(safe: Rect2, heading: Label, divider: Panel) -> void:
	var compact := UiScale.is_compact()
	var unit := UiScale.ui_unit()
	var facility := _host.facility_view
	var margin := ceilf(safe.size.y * 0.07) + 1
	var left := ceilf(safe.position.x + safe.size.x * HdChoiceRows.mobile_side())
	var right := safe.position.x + safe.size.x * 0.575
	var top := safe.position.y + margin
	if facility.visible:
		top = maxf(top, facility.hd_bar.get_global_rect().end.y + 5 * unit)
		if facility.clerk.visible:
			right = minf(right, facility.clerk.get_global_rect().position.x - 4 * unit)
	var limit := minf(safe.end.y - margin - top, safe.size.y * (0.84 if compact else 0.72))
	if not compact:
		limit = minf(limit, 520 * unit)
	var short := compact and limit < 250 * unit
	var pad := UiScale.ui_px(12 if compact else 20)
	var head := UiScale.ui_px(4 if short else (8 if compact else 20))
	var rule_y := head + back.size.y
	var wheel_y := rule_y + UiScale.ui_px(4 if short else (8 if compact else 16))
	var face_h := ceili(
		48 * unit if UiScale.mobile_layout else 45 * unit * maxf(1, UiScale.user_factor)
	)
	face_h = maxi(face_h, ceili(confirm.get_minimum_size().y))
	var hot := maxi(face_h, ceili(UiScale.target()))
	if UiScale.mobile_layout or UiScale.touch_probe.call():
		hot = maxi(hot, ceili(48 * UiScale.device_factor))
	confirm.size = Vector2(ParchmentSkin.action_width(confirm, face_h, Vector2(2.8, 3.8)), hot)
	if hot > face_h:
		for pair: Array in ParchmentSkin.STATES:
			var key: StringName = pair[0]
			var surface := confirm.get_theme_stylebox(key) as HdSurface
			surface.inset_skin(Vector2.DOWN * (hot - face_h) * 0.5)
	var note_h := UiScale.ui_px(36 if compact else 52)
	var target := 288 if compact else (364 if UiScale.mobile_layout else 360)
	var height := floorf(
		minf(limit, wheel_y + UiScale.ui_px(120 if compact else 240) + note_h + hot + pad)
	)
	var width := floorf(
		minf(minf(target * unit, right - left), height * (0.94 if compact else 0.78))
	)
	size = Vector2(width, height)
	position = Vector2(left, top + (safe.end.y - margin - top - height) * 0.5).round()
	var inner := width - 2 * pad
	heading.position = Vector2(pad, head)
	heading.size = Vector2(inner - back.size.x, back.size.y)
	back.position = Vector2(width - pad - back.size.x, head)
	divider.position = Vector2(pad, rule_y)
	divider.size = Vector2(inner, UiScale.ui_px(4))

	# 按实际字库测遍当天的二十四条预览，整次选择保留相同高度，避免拨动时跳行。
	var font := preview.get_theme_font(&"font")
	var px := preview.get_theme_font_size(&"font_size")
	for h: int in 24:
		if font.get_string_size(_caption(h), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > inner:
			_split = true
			break
	if _split:
		preview.add_theme_constant_override(&"line_spacing", 0)
		note_h = ceili(font.get_height(px) * 2) + UiScale.ui_px(4 if short else 8)
	var footer := height - pad - hot
	confirm.position = Vector2(roundf((width - confirm.size.x) * 0.5), footer)
	preview.position = Vector2(pad, footer - note_h)
	preview.size = Vector2(inner, note_h)
	drum.position = Vector2(pad, wheel_y)
	drum.size = Vector2(inner, footer - note_h - wheel_y)
	pitch = drum.size.y / 5.0
	_digits = mini(roundi(pitch * 0.86), ParchmentSkin.type_px(22 if compact else 36))
	var digits := UiSkinHd.font(true).get_string_size(
		"02:00", HORIZONTAL_ALIGNMENT_LEFT, -1, _digits
	)
	seal.position.x = roundf(
		minf((inner + digits.x) * 0.5 + UiScale.ui_px(12), inner - UiScale.ui_px(14) - seal.size.x)
	)


func _caption(h: int) -> String:
	var wake := LodgeRestUntilFlow._target(h, _now)
	return _host.label(TextRef.ui("lodge.rest_until.preview", [wake, _menu.options[h].note]))


func _refresh() -> void:
	var text := _caption(hour)
	preview.text = text.replace(" · ", "\n") if _split else text
	selected.emit(hour)


func _center(text: String, point: Vector2, px: int, color: Color) -> void:
	var font := UiSkinHd.font(true)
	var half := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5
	var baseline := (font.get_ascent(px) - font.get_descent(px)) * 0.5
	drum.draw_string(
		font,
		(point + Vector2(-half, baseline)).round(),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		px,
		color
	)


func _draw_hours() -> void:
	var mid := drum.size * 0.5
	var unit := UiScale.ui_unit()
	var ink := ParchmentSkin.HEADING
	for direction: int in [-1, 1]:
		_shade(direction)
		var edge := mid.y + direction * pitch * 0.52
		var a := Vector2(1, mid.y)
		var b := Vector2(drum.size.x - 1, mid.y)
		var glow := Color(ParchmentSkin.GOLD, 0.38)
		if _pointer != FREE:
			glow = Color(ParchmentSkin.COPPER, 0.29)
		elif not _navigating and drum.get_viewport().gui_get_hovered_control() == drum:
			glow = Color(ParchmentSkin.CREAM, 0.42)
		var rim := Color(ParchmentSkin.GOLD, 0.78)
		drum.draw_polygon(
			PackedVector2Array([a, b, Vector2(b.x, edge), Vector2(a.x, edge)]),
			PackedColorArray([glow, glow, rim, rim])
		)
		drum.draw_line(
			Vector2(a.x, edge), Vector2(b.x, edge), ParchmentSkin.WALNUT, maxf(1, unit * 0.6), true
		)
		var base := Vector2(mid.x + direction * (mid.x - 4 * unit), mid.y)
		var arm := Vector2.DOWN * minf(5 * unit, pitch * 0.24)
		var tip := base - Vector2.RIGHT * direction * arm.y * 1.3
		drum.draw_colored_polygon(
			PackedVector2Array([base - arm, tip, base + arm]), ParchmentSkin.WALNUT
		)
		drum.draw_line(base - arm, tip, ParchmentSkin.COPPER, 1, true)
	for i: int in range(-2, 3):
		var value := roundi(_position) + i
		var offset := value - _position
		var distance := absf(offset)
		var center := mid + Vector2.DOWN * offset * pitch
		var alpha := 1.0 - 0.30 * distance - 0.04 * maxf(0, distance - 1)
		var scale := 1.0 - 0.16 * distance + 0.02 * maxf(0, distance - 1)
		var px := roundi(_digits * scale)
		_center("%02d:00" % posmod(value, 24), center, px, Color(ink, alpha))
	if _navigating:
		drum.draw_style_box(_ring, Rect2(Vector2.ZERO, drum.size))


## 以连续的渐变四边形沿上下弧面收暗，保留凹槽下的纸纹。
func _shade(direction: int) -> void:
	var shadow := Color(ParchmentSkin.INK, 0.24)
	var clear := Color(ParchmentSkin.INK, 0)
	var edge := 2.0 if direction < 0 else drum.size.y - 2.0
	var a := Vector2(2, edge)
	var b := a - Vector2.DOWN * direction * pitch * 1.4
	for n: int in range(1, 17):
		var t := n / 16.0
		var c := Vector2(2 + t * (drum.size.x - 4), edge)
		var d := c - Vector2.DOWN * direction * pitch * (1.4 - 2.4 * t * (1 - t))
		drum.draw_polygon(
			PackedVector2Array([a, b, d, c]), PackedColorArray([shadow, clear, clear, shadow])
		)
		a = c
		b = d


func _submit() -> void:
	if is_visible_in_tree() and _host.active and _host.menu_id == _menu.id:
		_host.submit(Choice.answer(hour))


func handle_input(event: InputEvent) -> bool:
	var motion := event as InputEventJoypadMotion
	if motion != null and motion.axis == JOY_AXIS_LEFT_Y:
		var step := signi(roundi(motion.axis_value))
		if step != 0 and step != _stick:
			_navigating = true
			_jump(hour + step)
		_stick = step
		return true
	if GameInputActions.pressed(event, &"app_confirm"):
		_submit()
		return true
	for action: StringName in [&"app_up", &"app_down", &"app_page_up", &"app_page_down"]:
		if GameInputActions.pressed(event, action, true):
			var step := -1 if action in [&"app_up", &"app_page_up"] else 1
			_navigating = true
			_jump(hour + step * (6 if action in [&"app_page_up", &"app_page_down"] else 1))
			return true
	return false


func _jump(value: int) -> void:
	_stop()
	_pointer = FREE
	_move(posmod(value, 24))


func _move(value: float) -> void:
	_position = value
	var next := posmod(roundi(value), 24)
	if next != hour or preview.text.is_empty():
		hour = next
		_refresh()
	var offset := fposmod(2.0 - value + 12, 24) - 12
	seal.visible = absf(offset) <= 2.5
	if seal.visible:
		var center := drum.size.y * 0.5 + offset * pitch
		seal.position.y = roundf(
			clampf(center - seal.size.y * 0.5, 1, drum.size.y - seal.size.y - 1)
		)
	drum.queue_redraw()


func _stop() -> void:
	if _snap != null:
		_snap.kill()
		_snap = null


func _pointer_input(event: InputEvent) -> void:
	# 触摸与模拟鼠标只处理一份，手指离开滚轮后仍由最初按下的控件收尾。
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if _navigating:
		_navigating = false
		drum.queue_redraw()
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			_press(MOUSE, mouse.position.y, mouse.pressed)
		elif (
			mouse.pressed and mouse.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]
		):
			_jump(hour + (-1 if mouse.button_index == MOUSE_BUTTON_WHEEL_UP else 1))
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		_press(touch.index, touch.position.y, touch.pressed, touch.canceled)
	elif event is InputEventMouseMotion and _pointer == MOUSE:
		_drag((event as InputEventMouseMotion).position.y)
	elif event is InputEventScreenDrag and _pointer == (event as InputEventScreenDrag).index:
		_drag((event as InputEventScreenDrag).position.y)
	drum.accept_event()


func _press(id: int, y: float, down: bool, cancelled: bool = false) -> void:
	if down:
		if _pointer != FREE:
			return
		_stop()
		_pointer = id
		drum.queue_redraw()
		_start = y
		_origin = _position
		_stamp = Time.get_ticks_msec()
		_dragging = false
		_speed = 0
	elif _pointer == id:
		_pointer = FREE
		if cancelled:
			_jump(hour)
		elif not _dragging:
			_jump(roundi(_origin + (_start - drum.size.y * 0.5) / pitch))
		else:
			# 松手前已停稳则就近归位，轻拂最多再滚六格，避免跨过整日。
			var carry := (
				clampf(_speed * 0.14, -6, 6) if Time.get_ticks_msec() - _stamp < 90 else 0.0
			)
			var end := roundf(_position + carry)
			_snap = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_snap.tween_method(_move, _position, end, 0.14 + absf(carry) * 0.045)


func _drag(y: float) -> void:
	if not _dragging and absf(y - _start) < 6 * UiScale.ui_unit():
		return
	_dragging = true
	var value := _origin + (_start - y) / pitch
	var now := Time.get_ticks_msec()
	_speed = lerpf(_speed, (value - _position) * 1000 / maxi(12, now - _stamp), 0.55)
	_stamp = now
	_move(value)
