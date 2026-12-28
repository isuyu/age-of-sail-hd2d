# 验收：无（#681 复验回归：关偏好面板的松手漏到城市被当成点地）
# 解除暂停后、本层收到下一次按下之前的松手不算点地；之后按下再松开照常选格。
extends GutTest


func _touch(controls: TravelInput, pressed: bool) -> void:
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.pressed = pressed
	controls._unhandled_input(touch)


func test_release_leaking_after_pause_is_not_a_target() -> void:
	var controls: TravelInput = TravelInput.new()
	add_child_autofree(controls)
	watch_signals(controls)
	controls.waiting = true
	controls.set_paused(true)
	controls.set_paused(false)
	_touch(controls, false)
	assert_signal_emit_count(controls, "target_selected", 0, "漏下来的松手不选格")
	_touch(controls, true)
	_touch(controls, false)
	assert_signal_emit_count(controls, "target_selected", 1, "按下再松开照常选格")


func _finger(controls: TravelInput, id: int, down: bool, canceled: bool = false) -> void:
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.index = id
	touch.pressed = down
	touch.canceled = canceled
	controls._input(touch)
	controls._unhandled_input(touch)


func test_touch_owns_one_release_and_cannot_be_reused_by_menu() -> void:
	var controls: TravelInput = TravelInput.new()
	add_child_autofree(controls)
	watch_signals(controls)
	controls.waiting = true
	_finger(controls, 1, true)
	_finger(controls, 2, true)
	_finger(controls, 2, false)
	assert_signal_emit_count(controls, "target_selected", 0)
	_finger(controls, 1, false)
	_finger(controls, 1, false)
	_finger(controls, 1, true)
	# 上次松手被界面吃掉。菜单复用同一编号，按下在 GUI 截止，松开漏到场景。
	var menu: InputEventScreenTouch = InputEventScreenTouch.new()
	menu.index = 1
	menu.pressed = true
	controls._input(menu)
	_finger(controls, 1, false)
	assert_signal_emit_count(controls, "target_selected", 1)


func test_drag_cancel_focus_loss_and_closed_gate_do_not_walk() -> void:
	var controls: TravelInput = TravelInput.new()
	add_child_autofree(controls)
	watch_signals(controls)
	_finger(controls, 0, true)
	controls.waiting = true
	_finger(controls, 0, false)
	_finger(controls, 0, true)
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.position = Vector2(400, 200)
	controls._unhandled_input(drag)
	_finger(controls, 0, false)
	_finger(controls, 0, true)
	_finger(controls, 0, false, true)
	_finger(controls, 0, true)
	controls.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_finger(controls, 0, false)
	assert_signal_emit_count(controls, "target_selected", 0)


func test_only_paired_sea_touch_queues_a_destination_between_ticks() -> void:
	var controls: TravelInput = TravelInput.new()
	controls.sea = true
	add_child_autofree(controls)
	watch_signals(controls)
	_finger(controls, 0, false)
	controls.waiting = true
	await get_tree().process_frame
	assert_signal_emit_count(controls, "target_selected", 0)
	controls.waiting = false
	_finger(controls, 0, true)
	_finger(controls, 0, false)
	controls.waiting = true
	await get_tree().process_frame
	assert_signal_emit_count(controls, "target_selected", 1)


func test_gui_consumed_emulated_press_precedes_raw_touch_on_android() -> void:
	var controls: TravelInput = TravelInput.new()
	add_child_autofree(controls)
	watch_signals(controls)
	var mouse: InputEventMouseButton = InputEventMouseButton.new()
	mouse.device = InputEvent.DEVICE_ID_EMULATION
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	controls._input(mouse)
	controls.waiting = true
	_finger(controls, 0, true)
	_finger(controls, 0, false)
	assert_signal_emit_count(controls, "target_selected", 0)
	controls._input(mouse)
	controls._unhandled_input(mouse)
	_finger(controls, 0, true)
	_finger(controls, 0, false)
	assert_signal_emit_count(controls, "target_selected", 1)


func test_floating_helm_captures_drag_and_resets_on_release_or_pause() -> void:
	var original: bool = UiScale.mobile_layout
	UiScale.mobile_layout = true
	var controls: TravelInput = TravelInput.new()
	controls.continuous = true
	add_child_autofree(controls)
	UiScale.mobile_layout = original
	watch_signals(controls)
	controls.waiting = true
	_finger(controls, 0, true)
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.position = Vector2(34, 0) * UiScale.device_factor
	controls._unhandled_input(drag)
	assert_eq(controls.move_vector(), Vector2.RIGHT)
	assert_false(controls.running())
	drag.position *= 2
	controls._unhandled_input(drag)
	assert_true(controls.running())
	_finger(controls, 1, false)
	assert_eq(controls.move_vector(), Vector2.RIGHT)
	_finger(controls, 0, false)
	assert_eq(controls.move_vector(), Vector2.ZERO)
	assert_signal_emit_count(controls, "target_selected", 0)
	controls.sea = true
	_finger(controls, 0, true)
	controls._unhandled_input(drag)
	assert_eq(controls.next_direction(Vector2i.ZERO), 2)
	assert_eq(controls.sea_goal(2), Vector2.RIGHT)
	controls.set_paused(true)
	controls.set_paused(false)
	assert_eq(controls.next_direction(Vector2i.ZERO), -1)
	assert_false(controls._helm.visible)


func test_tap_and_stick_preferences_do_not_capture_map_or_other_fingers() -> void:
	var old_mode: String = TravelInput.touch_mode
	var mobile: bool = UiScale.mobile_layout
	UiScale.mobile_layout = true
	var controls: TravelInput = TravelInput.new()
	controls.continuous = true
	add_child_autofree(controls)
	UiScale.mobile_layout = mobile
	controls.waiting = true
	watch_signals(controls)
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.position = Vector2(200, 0) * UiScale.device_factor
	TravelInput.touch_mode = "tap"
	_finger(controls, 0, true)
	controls._unhandled_input(drag)
	_finger(controls, 0, false)
	assert_false(controls._helm.visible)
	_finger(controls, 0, true)
	_finger(controls, 0, false)
	assert_signal_emit_count(controls, "target_selected", 1)
	TravelInput.touch_mode = "stick"
	_finger(controls, 0, true)
	_finger(controls, 0, false)
	assert_signal_emit_count(controls, "target_selected", 1)
	_finger(controls, 0, true)
	controls._unhandled_input(drag)
	assert_true(controls._helm.visible)
	controls._input(InputEventJoypadButton.new())
	assert_false(controls._helm.visible)
	controls.set_map_mode(true)
	_finger(controls, 0, true)
	_finger(controls, 0, false)
	assert_signal_emit_count(controls, "target_selected", 2)
	TravelInput.touch_mode = old_mode


func test_tap_feedback_waits_for_real_target_and_expires() -> void:
	var mobile: bool = UiScale.mobile_layout
	UiScale.mobile_layout = true
	var controls: TravelInput = TravelInput.new()
	controls.continuous = true
	add_child_autofree(controls)
	UiScale.mobile_layout = mobile
	controls.waiting = true
	_finger(controls, 0, true)
	assert_true(controls._feedback.held)
	assert_eq(controls._feedback.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	_finger(controls, 1, false)
	assert_true(controls._feedback.held)
	_finger(controls, 0, false)
	assert_true(controls._feedback.visible)
	assert_false(controls._feedback.held)
	assert_false(controls._feedback.accepted)
	controls.target_accepted.emit(Vector2(50, 80))
	assert_false(controls._feedback.accepted)
	controls.target_accepted.emit(Vector2.ZERO)
	assert_true(controls._feedback.accepted)
	controls._feedback._process(0.6)
	assert_false(controls._feedback.visible)
	assert_false(controls._feedback.is_processing())
	_finger(controls, 0, true)
	_finger(controls, 0, false, true)
	assert_false(controls._feedback.visible)
	_finger(controls, 0, true)
	controls._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_false(controls._feedback.visible)


func test_sea_queued_tap_and_drag_have_exclusive_feedback() -> void:
	var mobile: bool = UiScale.mobile_layout
	UiScale.mobile_layout = true
	var controls: TravelInput = TravelInput.new()
	controls.sea = true
	controls.steering.enabled = true
	add_child_autofree(controls)
	UiScale.mobile_layout = mobile
	watch_signals(controls)
	_finger(controls, 0, true)
	_finger(controls, 0, false)
	assert_true(controls._feedback.visible)
	assert_false(controls._feedback.accepted)
	assert_signal_not_emitted(controls, "target_selected")
	controls.waiting = true
	await get_tree().process_frame
	assert_signal_emit_count(controls, "target_selected", 1)
	_finger(controls, 0, true)
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.position = Vector2(110, 0) * UiScale.device_factor
	controls._unhandled_input(drag)
	assert_true(controls._helm.visible)
	assert_false(controls._feedback.visible)
	_finger(controls, 0, false)
	assert_signal_emit_count(controls, "target_selected", 1)
	controls.set_paused(true)
	assert_false(controls._feedback.visible)
	assert_false(controls._helm.visible)


func test_mouse_release_after_a_menu_requires_a_new_world_press() -> void:
	var controls: TravelInput = TravelInput.new()
	add_child_autofree(controls)
	watch_signals(controls)
	controls.waiting = true
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	controls._input(event)
	# 按下由菜单收走，只有松开到达世界。
	event.pressed = false
	controls._input(event)
	controls._unhandled_input(event)
	assert_signal_not_emitted(controls, "target_selected")
	for pressed: bool in [true, false, false]:
		event.pressed = pressed
		controls._input(event)
		controls._unhandled_input(event)
	assert_signal_emit_count(controls, "target_selected", 1)
