# 交易所、舰队积载共用。摘要只承担打开全览和快速换船，弹窗浏览不写业务状态。
class_name ShipSelector
extends HBoxContainer

signal chosen(index: int)

var _host: GameUi
var _stack: HdModalStack
var _index: int
var _prefer_free: bool
var _rows: Array[Dictionary]
var _title: String
var _cards: Array[Button] = []
var _picker: HdOverlayCard
var _finger := -1
var _start := Vector2.ZERO
var _offset := 0
var _dragged := false


static func summary_height() -> float:
	return ceilf((50 if UiScale.is_compact() else 56) * UiScale.ui_unit())


func _init(
	ui: GameUi, layers: HdModalStack, rows: Array[Dictionary], selected: int, prefer_free := false
) -> void:
	name = "ShipSummary"
	_host = ui
	_stack = layers
	_rows = rows
	_index = maxi(0, selected)
	_prefer_free = prefer_free
	_title = ui.label(TextRef.ui("shipyard.pick.move"))
	size_flags_horizontal = SIZE_EXPAND_FILL
	add_theme_constant_override(&"separation", UiScale.ui_px(4))
	var summary := Button.new()
	summary.name = "Current"
	summary.focus_mode = FOCUS_NONE
	summary.size_flags_horizontal = SIZE_EXPAND_FILL
	summary.custom_minimum_size.y = summary_height()
	HdWidgets.dress_action(summary, HdMenuLayout.art, &"ivory", UiScale.ui_px(14))
	add_child(summary)
	_labels(summary, _index, true)
	summary.pressed.connect(open)
	_action("ShipChoose", "%s %d/%d" % [_title, _index + 1, rows.size()], &"brass", open)
	_action("ShipNext", ui.label(TextRef.ui("shipyard.detail_next")), &"wood", advance)


func _action(key: String, caption: String, role: StringName, callback: Callable) -> void:
	var button := Button.new()
	button.name = key
	button.focus_mode = FOCUS_NONE
	button.size_flags_vertical = SIZE_SHRINK_CENTER
	button.text = caption
	if role == &"brass":
		button.text += "　"
		button.draw.connect(_chevron.bind(button))
	var compact := UiScale.is_compact()
	HdWidgets.dress_action(
		button, HdMenuLayout.art, role, maxi(16, UiScale.ui_px(13 if compact else 15))
	)
	var side := ceilf(44 * UiScale.ui_unit())
	var width := 88 if role == &"brass" else 56
	button.custom_minimum_size = Vector2(UiScale.ui_px(width if compact else width + 16), side)
	button.pressed.connect(callback)
	add_child(button)


func _chevron(button: Button) -> void:
	var unit := UiScale.ui_unit()
	var center := Vector2(button.size.x - 10 * unit, button.size.y * 0.5)
	var points := PackedVector2Array(
		[
			center + Vector2(-4, -2) * unit,
			center + Vector2(4, -2) * unit,
			center + Vector2(0, 3) * unit
		]
	)
	button.draw_colored_polygon(points, ParchmentSkin.INK)


func _labels(button: Button, i: int, summary: bool) -> void:
	var row := _rows[i]
	var selected := not summary and i == _index
	var ink := ParchmentSkin.INK if row.available or not _prefer_free else Color("796f62")
	var title := ("#%d %s" if summary else "%d. %s") % [i + 1, row.title]
	var detail: String = row.detail
	var inset := (5 if UiScale.is_compact() else 9) if summary else 12
	if not row.available and _prefer_free:
		detail = "× " + detail
	for line: int in 2:
		var label := Label.new()
		label.name = "Detail" if line else "ShipName"
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.text = detail if line else title
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var font := (13 if line else 15) if summary else (15 if line else 18)
		ParchmentSkin.text(label, ink, maxi(16, UiScale.ui_px(font)), not line)
		button.add_child(label)
		label.anchor_left = 0
		label.anchor_right = 1
		label.anchor_top = line * 0.5
		label.anchor_bottom = label.anchor_top + 0.5
		if summary:
			label.offset_top = UiScale.ui_px(3) if not line else 0
			label.offset_bottom = -UiScale.ui_px(3) if line else 0
		label.offset_left = UiScale.ui_px(inset)
		label.offset_right = -UiScale.ui_px(32 if selected else inset)
		TextFit.apply(label, TextFit.Mode.SHRINK, 0.65)
	if selected:
		button.draw.connect(_mark.bind(button))


func _mark(button: Button) -> void:
	var edge := maxf(2, UiScale.ui_px(2))
	var center := Vector2(button.size.x - UiScale.ui_px(18), button.size.y * 0.5)
	var unit := UiScale.ui_unit()
	var points := PackedVector2Array(
		[
			center + Vector2(-7, 0) * unit,
			center + Vector2(-2, 5) * unit,
			center + Vector2(7, -6) * unit
		]
	)
	button.draw_rect(Rect2(Vector2.ZERO, button.size).grow(-edge), ParchmentSkin.GOLD, false, edge)
	button.draw_polyline(points, ParchmentSkin.COPPER, edge * 1.5, true)


func advance() -> void:
	for step: int in range(1, _rows.size() + 1):
		var i := (_index + step) % _rows.size()
		if not _prefer_free or _rows[i].available:
			if i != _index:
				chosen.emit(i)
			return
	chosen.emit((_index + 1) % _rows.size())


func opened() -> bool:
	return is_instance_valid(_picker) and _stack.top() == _picker


func open() -> void:
	if opened() or not is_visible_in_tree():
		return
	_picker = HdOverlayCard.new(
		HdMenuLayout.art,
		_title,
		_host.label(TextRef.ui("common.back")),
		HdOverlayCard.Role.OVERVIEW
	)
	_picker.name = "ShipPicker"
	_picker.slim = true
	_picker.compact_form = true
	_picker.paired = true
	_picker.close_on_backdrop = true
	_picker.preferred_units = 526 if UiScale.is_compact() else 596
	var available := 0
	var grid := GridContainer.new()
	grid.columns = 2
	_picker.grid_gap = UiScale.ui_px(5)
	grid.add_theme_constant_override(&"v_separation", _picker.grid_gap)
	grid.add_theme_constant_override(&"h_separation", UiScale.ui_px(8))
	_picker.content_root.add_child(grid)
	_cards.clear()
	for i: int in _rows.size():
		if _rows[i].available:
			available += 1
		var card := Button.new()
		card.name = "Ship%d" % (i + 1)
		card.size_flags_horizontal = SIZE_EXPAND_FILL
		card.custom_minimum_size.y = UiScale.ui_px(52 if UiScale.is_compact() else 60)
		card.mouse_filter = MOUSE_FILTER_PASS
		HdWidgets.dress_row(card, HdMenuLayout.art, i == _index)
		_labels(card, i, false)
		card.pressed.connect(_choose.bind(i))
		grid.add_child(card)
		_cards.append(card)
	_picker.subtitle.text = (
		"%s %d/%d" % [_host.label(TextRef.ui("sea.water.space")), available, _rows.size()]
	)
	_picker.initial_focus = _cards[_index]
	_finger = -1
	_stack.push(_picker)


func _choose(i: int) -> void:
	if not opened():
		return
	_stack.pop()
	if i != _index:
		chosen.emit(i)


func handle_input(event: InputEvent) -> bool:
	if opened():
		return _grid_input(event)
	if not is_visible_in_tree():
		return false
	if GameInputActions.pressed(event, &"app_menu"):
		open()
		return true
	var key := event as InputEventKey
	if (
		not _prefer_free
		and (
			GameInputActions.pressed(event, &"app_stop")
			or (key != null and key.pressed and not key.echo and key.keycode == KEY_Y)
		)
	):
		advance()
		return true
	return false


func _grid_input(event: InputEvent) -> bool:
	if _stack.handle_input(event):
		return true
	if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag:
		return false
	var i := _cards.find(get_viewport().gui_get_focus_owner())
	if i < 0:
		i = _index
	if GameInputActions.pressed(event, &"app_confirm"):
		_choose(i)
		return true
	var target := i
	if GameInputActions.pressed(event, &"app_up", true):
		target -= 2
	elif GameInputActions.pressed(event, &"app_down", true):
		target += 2
	elif GameInputActions.pressed(event, &"app_left", true):
		target -= i % 2
	elif GameInputActions.pressed(event, &"app_right", true):
		target += 1 - i % 2
	if target >= 0 and target < _cards.size() and target != i:
		_cards[target].grab_focus()
		_picker.scroll.ensure_control_visible(_cards[target])
	return true


# 手指滑过卡片只滚动，抬起不选船。未移动的触点交还原生按钮处理。
func _input(event: InputEvent) -> void:
	if not opened() or not is_visible_in_tree():
		return
	var scroll := _picker.scroll
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _finger < 0 and scroll.get_global_rect().has_point(touch.position):
			_finger = touch.index
			_start = touch.position
			_offset = scroll.scroll_vertical
			_dragged = false
		elif touch.index == _finger and (not touch.pressed or touch.canceled):
			_finger = -1
			if _dragged:
				scroll.propagate_notification(NOTIFICATION_SCROLL_END)
				get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index != _finger:
			return
		var delta := _start.y - drag.position.y
		if not _dragged:
			if absf(delta) <= scroll.scroll_deadzone:
				return
			_dragged = true
			scroll.propagate_notification(NOTIFICATION_SCROLL_BEGIN)
		scroll.scroll_vertical = _offset + roundi(delta)
		get_viewport().set_input_as_handled()
