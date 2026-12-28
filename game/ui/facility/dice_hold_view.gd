# 酒馆留骰。流程每次切换后重发菜单，保留与锁定一律以本次选项为准。
class_name DiceHoldView
extends UiScreen

const Haptics := preload("res://game/input/mobile_haptics.gd")
const DONE := 5
const BACK := 6

var buttons: Array[Button] = []
var _menu: MenuSpec
var _table: GambleTable
var _cursor := 0
var _finger := -1
var _pressed := -1
var _start: Vector2


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()
	visibility_changed.connect(_closed)
	resized.connect(_layout)
	UiScale.listen(_layout)


func covers_dialogue() -> bool:
	return true


func hides_dialogue() -> bool:
	return true


func present(menu: MenuSpec) -> bool:
	if menu.id != &"pub.dice.hold" or menu.options.size() != DONE + 1:
		return false
	_table = host.facility_view.gamble
	if not _table.is_visible_in_tree() or _table.mode != &"dice" or not _table.dice_rows.has(2):
		return false
	var row: Array = _table.dice_rows[2]
	var values: Array[int] = row[0]
	if values.size() != DONE:
		return false
	var flags: Array[int] = []
	for i: int in DONE:
		var option: MenuOption = menu.options[i]
		if option.label.id != &"ui:pub.dice.hold" or option.label.args.is_empty():
			return false
		flags.append(option.label.args[0])
	if buttons.is_empty():
		_build()
	_menu = menu
	row[1] = flags
	for i: int in DONE:
		buttons[i].disabled = flags[i] == 2 or not menu.options[i].enabled
		buttons[i].accessibility_name = host.label(menu.options[i].label)
	buttons[DONE].disabled = not menu.options[DONE].enabled
	buttons[BACK].visible = menu.cancellable
	buttons[BACK].text = host.label(TextRef.ui("common.back"))
	host.facility_view.current_menu = menu.id
	host.facility_view.set_submenu(false)
	show()
	_layout()
	if menu.initial_focus >= 0:
		_cursor = clampi(menu.initial_focus, 0, DONE)
	if buttons[_cursor].disabled or not buttons[_cursor].visible:
		_step(1, false)
	if host.current_device() in [&"keyboard", &"controller"]:
		buttons[_cursor].grab_focus()
	return true


func _build() -> void:
	for i: int in BACK + 1:
		var button := Button.new()
		if i < DONE:
			button.name = "Die%d" % (i + 1)
			for event: Signal in [
				button.focus_entered, button.focus_exited, button.mouse_entered, button.mouse_exited
			]:
				event.connect(_table.queue_redraw)
			for state: StringName in [
				&"normal", &"hover", &"pressed", &"disabled", &"focus", &"hover_pressed"
			]:
				button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		else:
			# HdKeyHints 据可见的 Back 决定是否还需要左下角的触控出口。
			button.name = "Reroll" if i == DONE else "Back"
			# 简繁共用这一短标题，流程的“结束选择”仍返回原选项值。
			button.text = "重投"
		button.gui_input.connect(_touch.bind(i))
		button.pressed.connect(_answer.bind(i))
		button.focus_entered.connect(_focused.bind(i))
		add_child(button)
		buttons.append(button)


func _notification(what: int) -> void:
	super._notification(what)
	if (
		what
		in [
			NOTIFICATION_APPLICATION_FOCUS_OUT,
			NOTIFICATION_WM_WINDOW_FOCUS_OUT,
			NOTIFICATION_APPLICATION_PAUSED
		]
	):
		_reset_touch()


func _reset_touch() -> void:
	_finger = -1
	_pressed = -1
	_start = Vector2.ZERO


func _closed() -> void:
	if is_visible_in_tree():
		return
	_reset_touch()
	if is_instance_valid(_table):
		_table.hold_rows.clear()
		_table.hold_buttons.clear()
		_table.queue_redraw()
	_menu = null


func _layout() -> void:
	if not visible or _menu == null:
		return
	var safe := DisplayLayout.control_safe_rect(size)
	var dp := UiScale.ui_unit()
	var room := _table._room(safe)
	var height := ceilf(maxf(UiScale.target(), (48 if UiScale.mobile_layout else 44) * dp))
	var gap := ceilf(8 * dp)
	# 玩家行与重投共用中线。短屏动作靠右，较高屏幕在骰盘正下方成组。
	var below := not UiScale.is_compact()
	var top := maxf(room.position.y, _table.plaque_rect().end.y) + gap
	var span := room.end.y - top
	var tail := height + gap if below else 0.0
	var side := floorf(clampf((span - tail - 4 * gap) / 2.6, 48 * dp, 78 * dp))
	var small := floorf(minf(side * 0.78, (span - tail - side - 3 * gap) * 0.5))
	for i: int in [DONE, BACK]:
		var button := buttons[i]
		HdWidgets.dress_action(
			button, _table._art, &"brass" if i == DONE else &"ivory", ParchmentSkin.type_px(16)
		)
		var ratio := 3.2 if below else (2.8 if i == DONE else 2.25)
		var width := ParchmentSkin.action_width(button, roundi(height), Vector2(ratio, ratio))
		button.size = Vector2(width, height)
	var middle := safe.get_center().x
	if not below:
		# 左边留出骰盘人名，右边的重投紧邻玩家行。返回放在左上角。
		var right := safe.end.x - safe.size.x * 0.06 - buttons[DONE].size.x - 2 * gap
		side = maxf(
			ceilf(48 * dp), minf(side, floorf((right - safe.position.x - 76 * dp - 4 * gap) / 5))
		)
		middle = minf(middle, right - (5 * side + 4 * gap) * 0.5)
	var count := int(_table.dice_rows.has(0)) + int(_table.dice_rows.has(1))
	var others := count * (small + gap) + (gap if count > 0 else 0.0)
	var y := top + (span - tail - side - others) * 0.5
	_table.hold_rows.clear()
	for role: int in 3:
		if not _table.dice_rows.has(role):
			_table.hold_rows.append(Rect2())
			continue
		var edge := side if role == 2 else small
		var width := 5 * edge + 4 * gap
		var row := Rect2(roundf(middle - width * 0.5), roundf(y), width, edge)
		_table.hold_rows.append(row)
		y += edge + gap
		if role != 2 and (role == 1 or not _table.dice_rows.has(1)):
			y += gap
	var player := _table.hold_rows[2]
	_table.hold_buttons.assign(buttons.slice(0, DONE))
	for i: int in DONE:
		buttons[i].position = player.position + Vector2(i * (side + gap), 0)
		buttons[i].size = Vector2.ONE * side
	_table.queue_redraw()
	var roll := buttons[DONE]
	var back := buttons[BACK]
	if below:
		var x := middle - (roll.size.x + (back.size.x + gap if back.visible else 0.0)) / 2
		roll.position = Vector2(x, player.end.y + gap).round()
		back.position = roll.position + Vector2.RIGHT * (roll.size.x + gap)
	else:
		roll.position = Vector2(player.end.x + 2 * gap, player.get_center().y - height / 2).round()
		back.position = Vector2(safe.position.x + safe.size.x * 0.06, room.position.y).ceil()


func _active() -> bool:
	return is_visible_in_tree() and host.active and _menu != null and host.menu_id == _menu.id


func _focused(i: int) -> void:
	_cursor = i


func _step(delta: int, focus: bool = true) -> void:
	for offset: int in buttons.size():
		var index := posmod(_cursor + delta * (offset + 1), buttons.size())
		if buttons[index].visible and not buttons[index].disabled:
			_cursor = index
			if focus:
				buttons[index].grab_focus()
			return


func handle_input(event: InputEvent) -> bool:
	if not _active() or event is InputEventMouse:
		return false
	for action: StringName in [&"app_left", &"app_right", &"app_up", &"app_down"]:
		if GameInputActions.pressed(event, action, true):
			_step(-1 if action in [&"app_left", &"app_up"] else 1)
			return true
	if GameInputActions.pressed(event, &"app_confirm"):
		_answer(_cursor)
		return true
	return false


# GUI 拾取后才接手，设置等上层窗口照常拦截。触摸及模拟鼠标不能各交一次。
func _touch(event: InputEvent, i: int) -> void:
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		accept_event()
		return
	if event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _finger and drag.position.distance_to(_start) > 8 * UiScale.device_factor:
			_pressed = -1
		accept_event()
		return
	if not event is InputEventScreenTouch:
		return
	accept_event()
	var touch := event as InputEventScreenTouch
	if touch.pressed and not touch.canceled:
		if _finger != -1:
			_pressed = -1
			return
		_finger = touch.index
		_start = touch.position
		_pressed = i
	elif touch.index == _finger:
		_finger = -1
		var fire := (
			not touch.canceled
			and _pressed == i
			and Rect2(Vector2.ZERO, buttons[i].size).has_point(touch.position)
		)
		_pressed = -1
		if fire and touch.position.distance_to(_start) <= 8 * UiScale.device_factor:
			_answer(i)


func _answer(i: int) -> void:
	if not _active() or buttons[i].disabled or not buttons[i].visible:
		return
	if i == BACK:
		_cursor = 0
		host.cancel()
	else:
		_cursor = i if i < DONE else 0
		host.submit(Choice.answer(_menu.options[i].value))
		if i == DONE:
			Haptics.medium()
		else:
			Haptics.light()
