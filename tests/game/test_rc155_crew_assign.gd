# 验收：无（RC-155 C 打磨 V2：酒馆水手分配画面，DEC-CREW-ASSIGN-SCREEN，效果图 11_C打磨_V2）
# HD 皮肤下 CrewAssignView 接管 CrewAssignSpec：总人数在本视图里调（夹在可设范围内），确认作答总人数；
# ↑↓ 选岗位行后 ←→ 只回比例作答，规则层再问同一条船时留住调到一半的总人数与选中行；
# 换一条船从现有人数起；取消照常；经典皮肤不接管（GameInteraction 退回原版面板加输数）。
extends HdReleaseTest

var host: GameUi
var view: CrewAssignView
var art: ArtResolver


func before_each() -> void:
	screen = Vector2i(1920, 1080)
	await super.before_each()
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	view = host.crew_assign


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	await super.after_each()


func test_takes_over_and_confirm_answers_current_total() -> void:
	var answer: Array[Choice] = []
	_open(_spec(7), answer)
	await wait_process_frames(2)
	assert_true(view.visible, "HD 皮肤下由分配画面接管")
	assert_false(host._panel.visible, "通用菜单收起")
	assert_eq(view.total(), 20, "从这条船现有人数起")
	assert_eq(view.selected_row(), 0, "默认选中总人数")
	assert_eq(get_viewport().gui_get_focus_owner(), view._confirm, "默认焦点在“确认”")
	_press(&"app_confirm")
	await wait_process_frames(1)
	assert_eq(answer.size(), 1)
	assert_false(answer[0].cancelled)
	assert_eq(answer[0].value, 20)


func test_left_right_adjust_total_within_range() -> void:
	var answer: Array[Choice] = []
	_open(_spec(7), answer)
	await wait_process_frames(2)
	_press(&"app_right")
	_press(&"app_right")
	assert_eq(view.total(), 22)
	for _i: int in 80:
		_press(&"app_right")
	assert_eq(view.total(), 60, "不超过 min(船容量, 现有 + 待分配)")
	for _i: int in 80:
		_press(&"app_left")
	assert_eq(view.total(), 0, "不低于下限")
	assert_true(answer.is_empty(), "调总人数不作答")


func test_ratio_arrow_answers_and_keeps_total_for_same_ship() -> void:
	var answer: Array[Choice] = []
	_open(_spec(7), answer)
	await wait_process_frames(2)
	_press(&"app_left")
	_press(&"app_down")
	_press(&"app_down")
	assert_eq(view.selected_row(), 2, "选到瞭望")
	_press(&"app_right")
	await wait_process_frames(1)
	assert_eq(answer.size(), 1)
	var decoded: Array[int] = CrewAssignSpec.ratio_of(answer[0].value)
	assert_eq(decoded, [1, 1] as Array[int], "瞭望 +1")
	var again: CrewAssignSpec = _spec(7)
	again.ratios.assign([49, 26, 25])
	_open(again, answer)
	await wait_process_frames(2)
	assert_eq(view.total(), 19, "同一条船再问时留住调到一半的人数")
	assert_eq(view.selected_row(), 2, "选中行不变")
	var ratios: Array[int] = view.spec().ratios
	assert_eq(ratios, [49, 26, 25] as Array[int])


func test_other_ship_starts_from_its_current_crew() -> void:
	var answer: Array[Choice] = []
	_open(_spec(7), answer)
	await wait_process_frames(2)
	_press(&"app_down")
	_press(&"app_right")
	await wait_process_frames(1)
	var other: CrewAssignSpec = _spec(8)
	other.current = 5
	_open(other, answer)
	await wait_process_frames(2)
	assert_eq(view.total(), 5)
	assert_eq(view.selected_row(), 0)


func test_cancel_answers_cancelled() -> void:
	var answer: Array[Choice] = []
	_open(_spec(7), answer)
	await wait_process_frames(2)
	_press(&"app_cancel")
	await wait_process_frames(1)
	assert_eq(answer.size(), 1)
	assert_true(answer[0].cancelled)
	assert_false(view.visible)


func test_covers_only_crew_assign_spec() -> void:
	assert_true(CrewAssignView.covers(_spec(7)))
	assert_false(CrewAssignView.covers(MenuSpec.make(&"pub.crew.ship")))


## §6.5.1：小刻度取 1、2、5 × 10ⁿ 里使“上限 ÷ 刻度 ≤ 20”的最小值。
func test_tick_step_keeps_at_most_twenty_ticks() -> void:
	for row: Array in [[200], [20], [60], [30], [8], [500], [1]]:
		var capacity: int = row[0]
		var step: int = CrewAssignView.tick_step(capacity)
		assert_lte(capacity, step * 20, str(row))
	assert_eq(CrewAssignView.tick_step(200), 10)
	assert_eq(CrewAssignView.tick_step(20), 1)
	assert_eq(CrewAssignView.tick_step(60), 5)
	assert_eq(CrewAssignView.tick_step(30), 2)
	assert_eq(CrewAssignView.tick_step(500), 50)


func test_ratio_slider_drag_previews_and_submits_preserving_total() -> void:
	var answer: Array[Choice] = []
	_open(_spec(7), answer)
	await wait_process_frames(2)
	for _i: int in 3:
		_press(&"app_right")
	await RealInput.press(self, view._mobile._entry)
	var slider := view._mobile.sliders[0]
	var rect := slider.get_global_rect()
	var start := rect.get_center()
	var end := (
		start + Vector2.RIGHT * (rect.size.x - slider.get_theme_icon("grabber").get_width()) * 0.3
	)
	await move(start)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.button_mask = MOUSE_BUTTON_MASK_LEFT
	down.position = start
	down.global_position = start
	get_viewport().push_input(down)
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.position = end
	motion.global_position = end
	motion.relative = end - start
	get_viewport().push_input(motion)
	await wait_process_frames(1)
	assert_true(answer.is_empty(), "拖动只预览")
	var target := CrewRules.preview_set_ratio([50, 25, 25], 0, 80)
	assert_eq(view._ratio_preview, target)
	assert_eq(view._mobile._counts[0].text, host.label(TextRef.ui("pub.crew.assign.people", [18])))
	down.pressed = false
	down.button_mask = 0
	down.position = end
	down.global_position = end
	get_viewport().push_input(down)
	await wait_process_frames(1)
	assert_eq(answer.size(), 1)
	if answer.is_empty():
		return
	assert_eq(CrewAssignSpec.ratio_set_of(answer[0].value), [0, 80] as Array[int])
	var again := _spec(7)
	again.ratios = target
	_open(again, answer)
	await wait_process_frames(2)
	assert_eq(view.total(), 23)
	assert_eq(view.selected_row(), 1)
	assert_eq(view.stack.depth(), 2)
	await RealInput.press(self, view.stack.top().initial_focus as Button)
	assert_eq(view.stack.depth(), 1)
	assert_true("80%" in view._mobile._entry.text)
	assert_eq(answer.size(), 1)
	await RealInput.press(self, view._confirm)
	assert_eq(answer[1].value, 23)


func test_ratio_arrow_and_slider_hitboxes_never_overlap() -> void:
	var answer: Array[Choice] = []
	_open(_spec(7), answer)
	await wait_process_frames(2)
	_press(&"app_down")
	await wait_process_frames(3)
	for row: int in CrewAssignSpec.ROWS:
		for direction: int in [-1, 1]:
			answer.clear()
			var button := view._mobile._minus[row] if direction < 0 else view._mobile._plus[row]
			var rect := button.get_global_rect()
			assert_false(rect.intersects(view._mobile.sliders[row].get_global_rect()))
			await RealInput.press(self, button, Vector2(0.98 if direction < 0 else 0.02, 0.5))
			assert_eq(answer.size(), 1)
			if answer.size() != 1:
				return
			assert_eq(CrewAssignSpec.ratio_of(answer[0].value), [row, direction] as Array[int])
			_open(_spec(7), answer)
			await wait_process_frames(1)


func test_balance_reasks_only_changed_ratios_and_keeps_total() -> void:
	var menu := _spec(7)
	menu.ratios.assign([0, 0, 100])
	var changes: Array[int] = []
	var run := func() -> void:
		while changes.size() < 3:
			var answer := await host.choose(menu)
			if answer.cancelled or answer.value >= 0:
				break
			changes.append(answer.value)
			var pair := CrewAssignSpec.ratio_set_of(answer.value)
			menu.ratios = CrewRules.preview_set_ratio(menu.ratios, pair[0], pair[1])
	run.call()
	await wait_process_frames(2)
	_press(&"app_right")
	_press(&"app_down")
	await RealInput.press(self, view._mobile.balance)
	await wait_process_frames(3)
	assert_eq(changes.size(), 2)
	assert_eq(menu.ratios, [34, 33, 33] as Array[int])
	await RealInput.press(self, view._mobile.balance)
	assert_eq(changes.size(), 2)
	await click(view.stack.top().get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	assert_eq(view.stack.depth(), 1)
	assert_eq(view.total(), 21)
	assert_true("34%" in view._mobile._entry.text)
	assert_true(host.active)
	_press(&"app_cancel")
	assert_false(host.active)


func test_boundaries_disabled_and_covered_layer_cannot_submit() -> void:
	var answers: Array[Choice] = []
	var menu := _spec(7)
	menu.minimum = 5
	menu.maximum = 5
	menu.current = 5
	menu.pool = 0
	_open(menu, answers)
	await wait_process_frames(3)
	assert_false(view._people.editable)
	assert_false(view._mobile._gauge.editable)
	for button: Button in view._mobile._steps:
		assert_true(button.disabled)
	_press(&"app_down")
	await wait_process_frames(3)
	var at := view._confirm.get_global_rect().end - Vector2(8, 8)
	await click(at)
	await RealInput.wheel(get_tree(), get_viewport(), at, true)
	assert_eq(view.stack.depth(), 2)
	assert_true(answers.is_empty())
	_press(&"app_cancel")
	_press(&"app_confirm")
	assert_eq(answers[0].value, 5)


func test_wheel_reflow_and_back_preserve_the_unsubmitted_total() -> void:
	var answers: Array[Choice] = []
	_open(_spec(7), answers)
	await wait_process_frames(3)
	await RealInput.wheel(
		get_tree(), get_viewport(), view._mobile._gauge.get_global_rect().get_center(), true
	)
	assert_eq(view.total(), 21)
	_press(&"app_down")
	_press(&"app_down")
	await wait_process_frames(2)
	UiScale.configure(1, 125, Vector2(screen))
	UiScale.announce()
	await wait_process_frames(4)
	assert_eq(view.selected_row(), 2)
	assert_eq(view.stack.depth(), 2)
	assert_true(view.stack.top().subtitle.visible)
	await RealInput.press(self, view.stack.top().close_button)
	assert_eq(view.total(), 21)
	assert_true(answers.is_empty())
	assert_true(view.stack.top().subtitle.visible)
	await RealInput.press(self, view._confirm)
	assert_eq(answers[0].value, 21)


func _spec(uid: int) -> CrewAssignSpec:
	var spec: CrewAssignSpec = CrewAssignSpec.make_assign(TextRef.ui("shipyard.detail_cargo"))
	spec.ship_uid = uid
	spec.ship_type = 10
	spec.ship_type_name = TextRef.ui("shipyard.detail_cargo")
	spec.captain = TextRef.ui("common.confirm")
	spec.current = 20
	spec.minimum = 0
	spec.maximum = 60
	spec.capacity = 200
	spec.required = 45
	spec.pool = 40
	spec.ratios.assign([50, 25, 25])
	spec.prompt = TextRef.ui("common.back")
	return spec


func _open(spec: CrewAssignSpec, sink: Array[Choice]) -> void:
	var task: Callable = func() -> void:
		var choice: Choice = await host.choose(spec)
		sink.append(choice)
	task.call()


func _press(action: StringName) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	host._unhandled_input(event)


func test_keyboard_zero_then_direct_total() -> void:
	var answers: Array[Choice] = []
	_open(_spec(7), answers)
	await wait_process_frames(2)
	var zero: InputEventKey = InputEventKey.new()
	zero.keycode = KEY_0
	zero.unicode = 48
	zero.pressed = true
	get_viewport().push_input(zero)
	await wait_process_frames(2)
	assert_true(host.active, "数字 0 不触发取消")
	assert_eq(view.total(), 0)
	var edit: LineEdit = view._people.get_line_edit()
	edit.text = "47"
	edit.text_changed.emit(edit.text)
	assert_eq(view.total(), 47)
	view._submit_total()
	assert_eq(answers[0].value, 47)


func test_confirm_crew_step_after_overflow() -> void:
	var answers: Array[Choice] = []
	_open(_spec(7), answers)
	await wait_process_frames(2)
	var box: SpinBox = view._people
	var edit: LineEdit = box.get_line_edit()
	var ink: Color = edit.get_theme_color(&"font_color")
	await RealInput.type_digits(box, "999")
	assert_true(box.has_meta(&"dirty_text"))
	assert_ne(edit.get_theme_color(&"font_color"), ink)
	view._step_total(-10)
	await wait_process_frames(2)
	assert_false(box.has_meta(&"dirty_text"))
	assert_eq(edit.get_theme_color(&"font_color"), ink)
	await RealInput.press(self, view._confirm)
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_false(answers[0].cancelled)
		assert_eq(answers[0].value, 50)
