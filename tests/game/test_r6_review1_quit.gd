# 需求：DEC-REBIND / PR306原生确认漏口   验收：ACC-M13-INPUT、ACC-X-DEVICE
extends GutTest

var _snapshot: Dictionary = {}
var _answers: Array[bool] = []


func before_each() -> void:
	GameInputActions.register()
	for action: StringName in InputMap.get_actions():
		_snapshot[action] = InputMap.action_get_events(action)
	_answers.clear()


func after_each() -> void:
	for action: StringName in _snapshot:
		InputMap.action_erase_events(action)
		for event: InputEvent in _snapshot[action]:
			InputMap.action_add_event(action, event)
	await wait_process_frames(2)


## ACC-M13-INPUT-C04
func test_yes_focus_ignores_old_enter_space_and_new_q_answers_true_once() -> void:
	_bind_confirm(false)
	var prompt: QuitPrompt = _prompt()
	prompt.yes_button().grab_focus()
	await wait_process_frames(2)
	assert_eq(get_viewport().gui_get_focus_owner(), prompt.yes_button())
	var old_keys: Array[InputEventKey] = [
		_key(KEY_ENTER), _key(KEY_SPACE), _key(KEY_ENTER, false, true), _key(KEY_SPACE, true)
	]
	for event: InputEventKey in old_keys:
		Input.parse_input_event(event)
		await wait_process_frames(2)
		event.pressed = false
		Input.parse_input_event(event)
		await wait_process_frames(2)
		assert_true(prompt.visible, "旧原生ui_accept不得确认退出")
		assert_eq(_answers.size(), 0, "旧键不得发出退出回答")
		if not prompt.visible:
			return
	await _press_release(KEY_Q)
	assert_false(prompt.visible)
	assert_eq(_answers.size(), 1, "新确认键按下/释放只回答一次")
	if _answers.size() == 1:
		assert_true(_answers[0])


## ACC-X-DEVICE
func test_no_focus_ignores_old_enter_and_new_q_answers_false_once() -> void:
	_bind_confirm(false)
	var prompt: QuitPrompt = _prompt()
	await wait_process_frames(2)
	assert_eq(get_viewport().gui_get_focus_owner(), prompt.no_button())
	await _press_release(KEY_ENTER)
	assert_true(prompt.visible, "焦点否时旧Enter同样不得关闭弹窗")
	assert_eq(_answers.size(), 0)
	if not prompt.visible:
		return
	await _press_release(KEY_Q)
	assert_false(prompt.visible)
	assert_eq(_answers.size(), 1)
	if _answers.size() == 1:
		assert_false(_answers[0])


## ACC-M13-INPUT-C04
func test_modified_confirm_requires_exact_chord_without_extra_shift() -> void:
	_bind_confirm(true)
	var prompt: QuitPrompt = _prompt()
	prompt.yes_button().grab_focus()
	await wait_process_frames(2)
	await _press_release(KEY_Q)
	assert_true(prompt.visible, "普通Q不得命中Ctrl+Q")
	assert_eq(_answers.size(), 0)
	if not prompt.visible:
		return
	await _press_release(KEY_Q, true, true)
	assert_true(prompt.visible, "额外Shift不得命中Ctrl+Q")
	assert_eq(_answers.size(), 0)
	if not prompt.visible:
		return
	await _press_release(KEY_Q, true)
	assert_false(prompt.visible)
	assert_eq(_answers.size(), 1)
	if _answers.size() == 1:
		assert_true(_answers[0])


func test_quit_paper_and_gold_follow_direction_keys() -> void:
	var prompt := _prompt()
	await wait_process_frames(3)
	assert_not_null(prompt._paper)
	assert_not_null(prompt._seal)
	var veil := prompt._blocker.get_node(^"Veil") as ColorRect
	assert_eq(veil.color.a, 0.5)
	assert_eq(veil.get_global_rect(), get_viewport().get_visible_rect())
	assert_eq(prompt.no_button().get_theme_color(&"font_color"), ParchmentSkin.INK)
	await _press_release(KEY_LEFT)
	assert_true(prompt.yes_button().has_focus())
	assert_eq(prompt.yes_button().get_theme_color(&"font_color"), ParchmentSkin.INK)
	assert_eq(prompt.no_button().get_theme_color(&"font_color"), ParchmentSkin.WOOD_TEXT)
	await _press_release(KEY_RIGHT)
	assert_true(prompt.no_button().has_focus())
	assert_eq(prompt.no_button().get_theme_color(&"font_color"), ParchmentSkin.INK)
	assert_eq(prompt.yes_button().get_theme_color(&"font_color"), ParchmentSkin.WOOD_TEXT)


## 挡板挂在问句的同级，单独销毁仍开着的问句也要释放挡板。
func test_dispose_open_prompt_releases_sibling_blocker() -> void:
	var prompt: QuitPrompt = _prompt()
	var blocker: Control = prompt._blocker
	assert_true(blocker.is_visible_in_tree())
	prompt.queue_free()
	await wait_process_frames(2)
	assert_false(is_instance_valid(blocker))


func _bind_confirm(ctrl: bool) -> void:
	var result: Dictionary = GameInputBindings.rebind(
		{}, &"app_confirm", "keyboard", _key(KEY_Q, ctrl)
	)
	var accepted: bool = result.ok
	assert_true(accepted, "夹具必须成功改绑确认")
	GameInputBindings.apply(result.keymaps)


func _prompt() -> QuitPrompt:
	var prompt: QuitPrompt = QuitPrompt.new()
	add_child_autofree(prompt)
	prompt.answered.connect(func(quit: bool) -> void: _answers.append(quit))
	prompt.open(TextService.load_from("res://content/text"))
	prompt.fit_area(DisplayLayout.safe_rect(get_viewport().get_visible_rect().size))
	return prompt


func _key(code: Key, ctrl: bool = false, shift: bool = false) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	event.pressed = true
	return event


func _press_release(code: Key, ctrl: bool = false, shift: bool = false) -> void:
	var event: InputEventKey = _key(code, ctrl, shift)
	Input.parse_input_event(event)
	await wait_process_frames(2)
	event.pressed = false
	Input.parse_input_event(event)
	await wait_process_frames(2)
