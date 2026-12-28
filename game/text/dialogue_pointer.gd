# 每个对白框独有的按压状态。最后一句可能在按下时同步关闭，原始触点和松开仍归本次对白。
extends RefCounted

# 模拟左键先于原始触点分发。只配对紧随其后、坐标允许少量取整误差的同一次按下。
const PAIR_MSEC: int = 50
const PAIR_DISTANCE: float = 4.0
var _mouse_release: bool = false
var _touch_id: int = -1
var _emulated_pos: Vector2
var _emulated_msec: int = -1
var _emulated_frame: int = -1


func swallow_pair(event: InputEvent) -> bool:
	var click := event as InputEventMouseButton
	if click != null and click.button_index == MOUSE_BUTTON_LEFT:
		var release := _mouse_release and not click.pressed
		_mouse_release = false
		_emulated_msec = -1
		return release
	if event is InputEventScreenDrag:
		return _touch_id >= 0 and (event as InputEventScreenDrag).index == _touch_id
	var touch := event as InputEventScreenTouch
	if touch == null:
		return false
	if not touch.pressed or touch.canceled:
		var paired := _touch_id >= 0 and touch.index == _touch_id
		if paired:
			_touch_id = -1
		return paired
	if (
		_emulated_msec >= 0
		and (
			Engine.get_process_frames() == _emulated_frame
			or Time.get_ticks_msec() - _emulated_msec <= PAIR_MSEC
		)
		and touch.position.distance_to(_emulated_pos) < PAIR_DISTANCE
	):
		_touch_id = touch.index
		_emulated_msec = -1
		return true
	return false


## 只有已消费且在手势区外的左键按下才推进。裸触点只保护底沿，避免与模拟左键重复。
func take_press(event: InputEvent, body: RichTextLabel) -> bool:
	var click := event as InputEventMouseButton
	var touch := event as InputEventScreenTouch
	if (
		not event.is_pressed()
		or (touch == null and (click == null or click.button_index != MOUSE_BUTTON_LEFT))
	):
		return false
	var at := click.position if click != null else touch.position
	var bottom := (
		UiScale.mobile_layout
		and at.y >= DisplayLayout.control_safe_rect(body.get_viewport_rect().size).end.y
	)
	if not bottom and (click == null or _passthrough_hit(body, at)):
		return false
	body.get_viewport().set_input_as_handled()
	if touch != null:
		_touch_id = touch.index
	else:
		_mouse_release = true
		if click.device == InputEvent.DEVICE_ID_EMULATION:
			_emulated_pos = at
			_emulated_msec = Time.get_ticks_msec()
			_emulated_frame = Engine.get_process_frames()
	return not bottom


func _passthrough_hit(body: RichTextLabel, at: Vector2) -> bool:
	for node: Node in body.get_tree().get_nodes_in_group(GameTextBox.PASSTHROUGH_GROUP):
		var control := node as Control
		if control == null or not control.is_visible_in_tree():
			continue
		if control is BaseButton and (control as BaseButton).disabled:
			continue
		if control.get_global_rect().has_point(at):
			return true
	var bar := body.get_v_scroll_bar()
	return body.scroll_active and bar.is_visible_in_tree() and bar.get_global_rect().has_point(at)
