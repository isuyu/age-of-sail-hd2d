# 海图触点分两层。全屏观察只负责判定是否多指，只有落在地图上的手指可以移动相机。
# 第二指即使按到按钮或纸面、随后先离开，第一指的抬起也不能成为一次新点击。
extends RefCounted

# 操作排上方留 20、下方留 24 个设计像素。与地图双线外框对齐。
const ROW_Y := SeaChartView.MAP.end.y + SeaChartView.FRAME_OUT + 20
const FOOT := 24.0

var row_y: float = ROW_Y
var blocked := false
var _down: Dictionary[int, bool] = {}


func clear() -> void:
	_down.clear()
	blocked = false


func observe(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and not touch.canceled:
			blocked = not _down.is_empty()
			_down[touch.index] = true
		else:
			_down.erase(touch.index)
			blocked = blocked or touch.canceled
	elif _down.is_empty() and event.is_pressed() and not echo(event):
		blocked = false


static func echo(event: InputEvent) -> bool:
	return event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION


static func minimum() -> float:
	return maxf(UiScale.target(), ceilf(48 * UiScale.device_factor))


static func font(control: Control, pixels: float) -> void:
	var size := ceili(maxf(12 * UiScale.device_factor, pixels))
	control.add_theme_font_size_override(&"font_size", size)
	control.set_meta(&"ui_logical_font", size / UiScale.factor)


## 纸面连同返回行一起居中，预留可见标题和底部纸边。按钮最小触高不随地图缩小。
func layout(safe: Rect2, view: SeaChartView) -> Vector2:
	var pad := maxf(ceilf(safe.size.x * 0.055), PreferenceGear.slot_width())
	view._scale = minf(
		(safe.size.x - 2 * pad) / SeaChartView.PANEL.size.x,
		(safe.size.y * 0.89 - minimum()) / (ROW_Y + FOOT)
	)
	# 速查与图例同排放不下时，在双线框与原操作排之间另留一行。
	var extra: float = view._drawer.extra_height(view._scale)
	if extra > 0.0:
		view._scale = minf(view._scale, (safe.size.y * 0.89 - minimum() - extra) / (ROW_Y + FOOT))
	row_y = ROW_Y + extra / view._scale
	var height := (
		row_y * view._scale
		+ maxf(minimum(), SeaChartView.BUTTON.size.y * view._scale)
		+ FOOT * view._scale
	)
	return safe.get_center() - Vector2(SeaChartView.DESIGN.x * view._scale, height) * 0.5


func map_event(view: SeaChartView, event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_contact(view, event as InputEventScreenTouch)
		return
	var drag := event as InputEventScreenDrag
	if not view._fingers.has(drag.index):
		return
	var old: Vector2 = view._fingers[drag.index]
	view._fingers[drag.index] = drag.position
	if view._fingers.size() == 1:
		view._panning = view._panning or drag.position.distance_to(view._press_at) > _slop()
		if view._panning and not view.is_detail():
			view.camera.pan(drag.position - old, view._overlay.size)
			view._refresh_camera()
	elif view._fingers.size() == 2 and not view.is_detail():
		var ids: Array[int] = view._fingers.keys()
		var other: Vector2 = view._fingers[ids[1] if ids[0] == drag.index else ids[0]]
		var span := old.distance_to(other)
		if span > 1.0:
			view.camera.zoom_at(
				drag.position.distance_to(other) / span, (old + other) * 0.5, view._overlay.size
			)
			view.camera.pan((drag.position - old) * 0.5, view._overlay.size)
			view._refresh_camera()


func _contact(view: SeaChartView, touch: InputEventScreenTouch) -> void:
	if touch.pressed and not touch.canceled:
		view._fingers[touch.index] = touch.position
		view._press_at = touch.position
		view._panning = view._panning or blocked or view._fingers.size() > 1
		view._pressed = true
		return
	if not view._fingers.erase(touch.index) or not view._fingers.is_empty():
		return
	var tap := not touch.canceled and not blocked and not view._panning
	tap = tap and view._press_at.distance_to(touch.position) <= _slop()
	tap = tap and Rect2(Vector2.ZERO, view._overlay.size).has_point(touch.position)
	# 回执可能同步换页；清理本页的触点时，保留仍在纸面或按钮上的另一指。
	view._pressed = false
	view._panning = false
	view._decor_dirty = true
	if tap:
		if view.is_detail():
			view._submit()
		else:
			view._select_cell(touch.position)


static func _slop() -> float:
	return ceilf(SeaChartView.DRAG_THRESHOLD * UiScale.device_factor)


## “全览”按钮的图形：四个角括号（不用文字，按钮只有图形）。
static func draw_fit_glyph(button: Button) -> void:
	var rect: Rect2 = Rect2(Vector2.ZERO, button.size).grow(-button.size.x * 0.28)
	var arm: float = rect.size.x * 0.32
	var width: float = maxf(2.0, button.size.x * 0.06)
	# 木钮上的图形用奶油色（深木底，同“+ −”的字色）。
	var ink: Color = UiSkinHd.CREAM
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var at: Vector2 = rect.position + rect.size * corner
		var sx: float = 1.0 if corner.x == 0.0 else -1.0
		var sy: float = 1.0 if corner.y == 0.0 else -1.0
		button.draw_polyline(
			PackedVector2Array([at + Vector2(sx * arm, 0), at, at + Vector2(0, sy * arm)]),
			ink,
			width
		)


## 点按热区不低于 44 像素（缩放钮 1280 档只有 40，按中线上下撑开）。
static func floor_touch(button: Button) -> void:
	var least: float = maxf(44, 44 * UiScale.device_factor) if UiScale.touch_probe.call() else 44.0
	if UiScale.mobile_layout:
		least = minimum()
	for axis: int in 2:
		if button.size[axis] < least:
			button.position[axis] -= roundf((least - button.size[axis]) * 0.5)
			button.size[axis] = least
