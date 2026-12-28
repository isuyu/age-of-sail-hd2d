## 队形的两栏各自翻动。整段手势由栏接管，只有原地抬起才选船，仿鼠标回声不重复作答。
extends Control

signal picked(index: int)
signal settled(first: int)
signal moved

const MOUSE := -2

var rows := VBoxContainer.new()
var first := 0
var capacity: int
var pitch: int
var _limit: int
var _gap: int
var _start: Vector2
var _finger := -1
var _slid := false
var _bar: VScrollBar


func setup(area: Rect2, count: int, shown: int, row: int, gap: int) -> void:
	clip_contents = true
	position = area.position
	size = area.size
	capacity = shown
	pitch = row + gap
	_gap = gap
	_limit = maxi(0, count - shown)
	rows.mouse_filter = MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override(&"separation", gap)
	rows.size = Vector2(size.x, maxi(0, count * pitch - gap))
	add_child(rows)


func install_bar(art: ArtResolver) -> void:
	if _limit == 0:
		return
	_bar = VScrollBar.new()
	FrameScrollController.dress_bar(_bar, art)
	_bar.max_value = (_limit + capacity) * pitch
	_bar.page = capacity * pitch
	add_child(_bar)
	_bar.size = Vector2(_bar.get_combined_minimum_size().x, size.y)
	_bar.position.x = size.x - _bar.size.x
	rows.size.x = _bar.position.x - UiScale.ui_px(8)
	_refresh()


func _refresh() -> void:
	if _bar != null:
		_bar.value = -rows.position.y


func _turn(direction: int) -> void:
	if _finger == -1:
		_snap(first + direction * capacity)


func reveal(index: int) -> void:
	_snap(clampi(first, index - capacity + 1, index), false)


func _snap(index: int, notify: bool = true) -> void:
	first = clampi(index, 0, _limit)
	rows.position.y = -first * pitch
	_refresh()
	if notify:
		settled.emit(first)
	moved.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if _finger != -1:
			_finger = -1
			_snap(first, false)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var finger: InputEventScreenTouch = event
		_edge(finger.index, finger.position, finger.pressed, finger.canceled)
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		_move(drag.index, drag.position)
	elif event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		pass
	elif event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
		_move(MOUSE, motion.position)
	elif event is InputEventMouseButton:
		var click: InputEventMouseButton = event
		if click.button_index == MOUSE_BUTTON_LEFT:
			_edge(MOUSE, click.position, click.pressed, click.canceled)
		elif (
			click.pressed and click.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]
		):
			_turn(-1 if click.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		else:
			return
	else:
		return
	accept_event()


func _move(id: int, at: Vector2) -> void:
	if id != _finger:
		return
	if at.distance_to(_start) > 6 * UiScale.device_factor:
		_slid = true
	if _slid:
		rows.position.y = clampf(roundf(at.y - _start.y) - first * pitch, -_limit * pitch, 0.0)
		_refresh()
		moved.emit()


func _edge(id: int, at: Vector2, pressed: bool, canceled: bool) -> void:
	if pressed and not canceled:
		if _finger != -1:
			_slid = true
			return
		_start = at
		_finger = id
		_slid = false
		return
	if id != _finger:
		return
	_move(id, at)
	_finger = -1
	if canceled:
		_snap(first, false)
	elif _slid:
		_snap(roundi(-rows.position.y / pitch))
	elif Rect2(Vector2.ZERO, Vector2(rows.size.x, size.y)).has_point(at):
		var row := floori(at.y / pitch)
		if (
			row == floori(_start.y / pitch)
			and fmod(at.y, pitch) < pitch - _gap
			and fmod(_start.y, pitch) < pitch - _gap
		):
			picked.emit(first + row)
