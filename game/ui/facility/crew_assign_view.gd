# 酒馆招募。总人数只在 L1 确认时作答，L2 每次松开滑轨或按步进即时写回。
# 同船重问复用栈与输入框，退出 L2 不撤销已经生效的岗位比例。
class_name CrewAssignView
extends UiScreen

const CrewMobile = preload("res://game/ui/facility/crew_assign_mobile.gd")

var stack := HdModalStack.new()
var _spec: CrewAssignSpec
var _total := 0
var _row := 0
var _reasking := false
var _balancing := false
var _ratio_preview: Array[int] = []
var _mobile: CrewMobile
var _confirm: Button
var _people: SpinBox
var _hints := HdKeyHints.new()


func covers_dialogue() -> bool:
	return true


func hides_dialogue() -> bool:
	return true


func owns_hints() -> bool:
	return visible


static func covers(menu: MenuSpec) -> bool:
	return menu is CrewAssignSpec and HdMenuLayout.art != null


## 1、2、5 × 10ⁿ 刻度，至多二十格。
static func tick_step(capacity: int) -> int:
	var base := 1
	while true:
		for factor: int in [1, 2, 5]:
			if capacity <= base * factor * 20:
				return base * factor
		base *= 10
	return base


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stack)
	stack.reflow_requested.connect(refresh_ui_scale, CONNECT_DEFERRED)
	stack.rejected.connect(func() -> void: host.ui_sound.emit(&"reject"))
	_hints.min_width = 0
	_hints.follows_input = true
	_hints.steady = true
	_hints.drawn_caps = true
	add_child(_hints)
	_hints.resized.connect(_dress_hints, CONNECT_DEFERRED)
	hide()


func present(menu: MenuSpec) -> bool:
	if not covers(menu):
		return false
	var next := menu as CrewAssignSpec
	var resume := _reasking and next.ship_uid == _spec.ship_uid and stack.depth() == 2
	_reasking = false
	_ratio_preview.clear()
	_spec = next
	show()
	move_to_front()
	if not resume:
		_balancing = false
		_row = 0
		_total = clampi(next.current, next.minimum, next.maximum)
		_rebuild()
	else:
		_total = clampi(_total, next.minimum, next.maximum)
		_mobile.refresh()
		_focus_row()
		if _balancing:
			# 宿主在 present 返回后才开始等 answered。
			_balance_next.call_deferred(next)
	return true


func spec() -> CrewAssignSpec:
	return _spec


func total() -> int:
	return _total


func selected_row() -> int:
	return _row


func refresh_ui_scale() -> void:
	if visible and _spec != null:
		_rebuild()


func _rebuild() -> void:
	stack.clear()
	_ratio_preview.clear()
	_show_hints()
	_mobile = CrewMobile.new(self)
	_people = HdEditableNumber.field(
		_spec.minimum, _spec.maximum, _total, ParchmentSkin.type_px(20), _preview_total
	)
	_people.name = "CrewTotal"
	_confirm = _mobile.overview(_people)
	HdEditableNumber.bind_submit(_people, null, _preview_total, [_confirm])
	if _row > 0:
		_open_jobs()


func handle_input(event: InputEvent) -> bool:
	if _row == 0 and HdEditableNumber.handle_digit(event, _people):
		return true
	if HdEditableNumber.digit_char(event) == "0" or stack.handle_input(event):
		return true
	for direction: int in [-1, 1]:
		if GameInputActions.pressed(event, &"app_left" if direction < 0 else &"app_right", true):
			if _row == 0:
				_step_total(direction)
			elif _row <= CrewAssignSpec.ROWS:
				_ratio(_row - 1, direction)
			return true
		if GameInputActions.pressed(event, &"app_up" if direction < 0 else &"app_down", true):
			if _row == 0:
				_open_jobs()
			elif _row == 1 and direction < 0:
				_close_jobs()
			else:
				_row = mini(_row + direction, CrewAssignSpec.ROWS + 1)
				_focus_row()
			return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		if _row > CrewAssignSpec.ROWS:
			_balance()
		elif _row > 0:
			_close_jobs()
		elif _mobile._entry.has_focus():
			_open_jobs()
		else:
			_submit_total()
		return true
	return false


func _open_jobs() -> void:
	if stack.depth() != 1 or not host.active:
		return
	HdEditableNumber.commit_edit(_people, null, _preview_total)
	_row = maxi(1, _row)
	_mobile.jobs()
	_mobile.refresh()
	_focus_row()
	_show_hints()


func _close_jobs() -> void:
	if stack.depth() != 2:
		return
	_row = 0
	_balancing = false
	_ratio_preview.clear()
	stack.pop()
	_mobile.refresh()
	_show_hints()


func _focus_row() -> void:
	_mobile.highlight()
	var card := stack.top()
	if _row > CrewAssignSpec.ROWS:
		_mobile.balance.grab_focus()
	else:
		card.initial_focus.grab_focus()
		card.scroll.ensure_control_visible.call_deferred(_mobile.sliders[_row - 1])


func _step_total(delta: int) -> void:
	_set_total(_total + delta)


func _set_total(value: float) -> void:
	if stack.depth() == 1:
		HdEditableNumber.adjust(_people, roundi(value), _preview_total)


func _preview_total(value: int) -> void:
	_total = clampi(value, _spec.minimum, _spec.maximum)
	_people.set_value_no_signal(_total)
	_mobile.refresh()


func _submit_total() -> void:
	if stack.depth() == 1 and not HdEditableNumber.consume_or_commit(_people, null, _preview_total):
		host.submit(Choice.answer(_total))


func _ratio(row: int, direction: int) -> void:
	var next := _spec.ratios[row] + direction
	if next >= 0 and next <= 100:
		_answer_ratio(row, CrewAssignSpec.ratio_answer(row, direction))


func _answer_ratio(row: int, code: int) -> void:
	if visible and host.active and stack.depth() == 2:
		_row = row + 1
		_reasking = true
		host.submit(Choice.answer(code))


func _preview_ratio(value: float, row: int) -> void:
	_row = row + 1
	_ratio_preview = CrewRules.preview_set_ratio(_spec.ratios, row, roundi(value))
	_mobile.refresh()


func _finish_ratio(_changed: bool, row: int) -> void:
	if _ratio_preview.is_empty():
		return
	var target := _ratio_preview[row]
	_ratio_preview.clear()
	if target != _spec.ratios[row]:
		_answer_ratio(row, CrewAssignSpec.ratio_set_answer(row, target))
	else:
		_mobile.refresh()


## 规则把差额优先转给下一岗。先定驾驶 34，再定瞭望 33，余下的 33 归甲板。
func _balance() -> void:
	if _spec.ratios[0] != 34:
		_balancing = true
		_answer_ratio(0, CrewAssignSpec.ratio_set_answer(0, 34))
	elif _spec.ratios[1] != 33:
		_answer_ratio(1, CrewAssignSpec.ratio_set_answer(1, 33))


func _balance_next(menu: CrewAssignSpec) -> void:
	if not _balancing or menu != _spec or not visible or not host.active:
		return
	_balancing = false
	if menu.ratios[0] == 34 and menu.ratios[1] != 33:
		_answer_ratio(1, CrewAssignSpec.ratio_set_answer(1, 33))


func _show_hints() -> void:
	stack.bottom_reserved = 0
	if UiScale.mobile_layout:
		_hints.clear()
		return
	var sets := HdKeyHints.detail_sets(host)
	for device: StringName in [&"keyboard", &"controller", &"mouse"]:
		var items: Array = sets[device]
		items[0][2] = host.label(TextRef.ui("hud.hint.confirm"))
		if device != &"mouse":
			var key := "archive.choose" if _row > 0 else "pub.crew.assign.ratio_card"
			items.push_front(["", "←→", host.label(TextRef.ui("archive.adjust"))])
			items.push_front(["", "↑↓", host.label(TextRef.ui(key))])
	_hints.set_art(HdMenuLayout.art)
	_hints.show_hints(sets)
	_dress_hints()


func _dress_hints() -> void:
	if not visible or not _hints.visible or UiScale.mobile_layout:
		return
	var safe := DisplayLayout.control_safe_rect(get_viewport_rect().size)
	var k := UiScale.factor / 1.5
	_hints.fit(safe, k)
	FleetPanelShell.dress_hints(_hints, HdMenuLayout.art)
	_hints.get_theme_stylebox(&"panel").set_content_margin_all(UiScale.ui_px(8))
	_hints.fit(safe, k)
	stack.bottom_reserved = safe.end.y - _hints.position.y + UiScale.ui_px(8)
