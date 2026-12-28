# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
# 经视口分别投递触屏模拟左键与原始触点，固定复现 Android 先鼠标、后触点的分发次序。
extends HdReleaseTest

const BLANK := Vector2(340, 180)
const AREA := Rect2(220, 460, 840, 160)
const LINE := "海面有一艘商船"
var _box: GameTextBox
var _mobile: bool
var _art: ArtResolver


func before_each() -> void:
	_mobile = UiScale.mobile_layout
	_art = HdMenuLayout.art
	await super.before_each()
	UiScale.mobile_layout = false
	HdMenuLayout.art = ArtResolver.new()
	_box = GameTextBox.new()
	add_child_autofree(_box)
	_box.set_process(false)
	watch_signals(_box)


func after_each() -> void:
	DisplayLayout.reset_safe_area_source()
	UiScale.mobile_layout = _mobile
	HdMenuLayout.art = _art
	await super.after_each()


func _line(complete: bool = true, text: String = LINE) -> void:
	var message := FormattedText.new()
	message.text = text
	_box._start(message)
	if complete:
		_box.tick(10.0)


func _mouse(at: Vector2, down: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.device = InputEvent.DEVICE_ID_EMULATION
	event.position = at
	event.global_position = at
	event.pressed = down
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	return event


func _tap(at: Vector2, emulated: bool = true) -> void:
	if not emulated:
		await click(at)
		return
	await RealInput.move(get_tree(), get_viewport(), at)
	for down: bool in [true, false]:
		get_viewport().push_input(_mouse(at, down))
		var touch := InputEventScreenTouch.new()
		touch.index = 3
		touch.position = at
		touch.pressed = down
		get_viewport().push_input(touch)
		await get_tree().process_frame
	await get_tree().process_frame


func _story() -> StoryOverlay:
	var overlay := StoryOverlay.new()
	add_child_autofree(overlay)
	overlay.configure(HdMenuLayout.art, _box)
	overlay.time_scale = 0.0
	overlay.set_skip_label("跳过")
	overlay.begin_event("tap", StoryPresenterBase.TIER_A, true)
	overlay.select_window(1, [1] as Array[int])
	overlay.set_waiting(true)
	return overlay


func _ending() -> EndingView:
	var view := EndingView.new()
	add_child_autofree(view)
	view.attach_text_box(_box)
	view.playing = true
	view._root.show()
	view._hotspot.mouse_filter = Control.MOUSE_FILTER_STOP
	view._hint.story()
	view._layout_hints()
	_box.set_layout(&"ending_lower")
	return view


## 把真实城内或海上移动输入放在对白框之前。末句关闭同步恢复等待，原始按下此刻才能暴露穿透。
func _check_world(controls: TravelInput) -> void:
	move_child(controls.get_parent(), 0)
	controls.waiting = false
	watch_signals(controls)
	_box.finished.connect(func() -> void: controls.waiting = true, CONNECT_ONE_SHOT)
	_line(false)
	await _tap(BLANK)
	_box.tick(0.0)
	assert_eq(_box.rendered, LINE)
	assert_true(_box.active)
	assert_signal_not_emitted(_box, "finished")
	await _tap(BLANK)
	assert_false(_box.active)
	assert_signal_emit_count(_box, "finished", 1)
	assert_true(controls.waiting)
	await wait_process_frames(30)
	assert_signal_not_emitted(controls, "target_selected")
	assert_signal_not_emitted(controls, "answered")
	assert_signal_not_emitted(controls, "interrupted")
	assert_eq(controls.move_vector(), Vector2.ZERO)
	assert_false(controls.command_pending)


func _city() -> TravelInput:
	UiScale.mobile_layout = true
	var city := Hd2dCityView.new()
	add_child_autofree(city)
	return city.controls


func test_city_blank_completes_then_closes() -> void:
	await _check_world(_city())


func test_facility_blank_completes_then_closes() -> void:
	_box.presentation_area = AREA
	await _check_world(_city())


func test_sea_blank_completes_then_closes() -> void:
	UiScale.mobile_layout = true
	var sea := Hd2dSeaView.new()
	add_child_autofree(sea)
	_box.at_sea = func() -> bool: return true
	assert_true(_box._sea_paper())
	await _check_world(sea.controls)


func test_story_blank_completes_then_closes() -> void:
	_story()
	await _check_world(_city())


func test_ending_blank_completes_then_closes() -> void:
	_ending()
	await _check_world(_city())


func test_gear_suspends_same_line() -> void:
	var host := GameUi.new()
	var owner := GameUiCoordinator.new()
	add_child_autofree(host)
	add_child_autofree(owner)
	owner.platform = DesktopPlatformServices.new()
	var store := AppSettings.new(MemorySaveBackend.new())
	owner.configure(host, _box, store, store.load_settings(), "res://content", HdMenuLayout.art)
	owner.attach_view(null, GameFlow.Phase.PORT)
	_line()
	var token := _box.page_token()
	await wait_process_frames(3)
	for touch: bool in [false, true]:
		assert_true(owner.preference_button.is_visible_in_tree())
		await _tap(owner.preference_button.get_global_rect().get_center(), touch)
		assert_true(owner.preferences_panel.visible)
		assert_false(_box.active)
		owner.preferences_panel._close()
		await wait_process_frames(2)
		assert_eq(_box.page_token(), token)
		assert_signal_not_emitted(_box, "finished")


func test_skip_buttons_and_modal_take_priority() -> void:
	var story := _story()
	watch_signals(story)
	_line()
	await wait_process_frames(3)
	for touch: bool in [false, true]:
		assert_true(story._skip.is_visible_in_tree())
		await _tap(story._skip.get_global_rect().get_center(), touch)
		assert_signal_emit_count(story, "skip_requested", 2 if touch else 1)
		assert_true(_box.active)
	story.end_event()
	var ending := _ending()
	_line()
	for touch: bool in [false, true]:
		await wait_process_frames(3)
		assert_true(ending._skip.is_visible_in_tree())
		await _tap(ending._skip.get_global_rect().get_center(), touch)
		assert_true(ending.skip_prompt.is_open())
		assert_true(_box.active)
		assert_true(ending.skip_prompt._dim.is_in_group(GameTextBox.PASSTHROUGH_GROUP))
		await _tap(BLANK, touch)
		assert_true(ending.skip_prompt.is_open())
		assert_true(_box.active)
		ending.skip_prompt._answer(EndingSkipPrompt.CONTINUE)
		assert_signal_not_emitted(_box, "finished")


func test_facility_scroll_and_bottom_gesture_strip() -> void:
	UiScale.mobile_layout = true
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [Rect2i(0, 0, 1280, 670), screen, true]
	)
	_box.presentation_area = AREA
	_line(true, "行情\n".repeat(18))
	await wait_process_frames(3)
	var bar := _box._body.get_v_scroll_bar()
	assert_true(bar.is_visible_in_tree())
	var bottom := DisplayLayout.control_safe_rect(Vector2(screen)).end.y
	assert_lt(bottom, float(screen.y))
	for touch: bool in [false, true]:
		await _tap(bar.get_global_rect().get_center(), touch)
		assert_true(_box.active)
		await _tap(Vector2(640, bottom), touch)
		assert_true(_box.active)
	await RealInput.wheel(get_tree(), get_viewport(), BLANK, false)
	assert_true(_box.active)
	await _tap(Vector2(640, bottom - 1))
	assert_false(_box.active)


func test_combat_boards_and_lingering_ledger_cannot_intercept() -> void:
	var battle := Hd2dBattleView.new()
	add_child_autofree(battle)
	battle.enter(null)
	watch_signals(battle)
	assert_same(Hd2dOverlayViewport.top_shown(), battle.board)
	for touch: bool in [false, true]:
		_line()
		await _tap(battle.board.get_global_rect().get_center(), touch)
		assert_false(_box.active)
	assert_signal_not_emitted(battle, "answered")
	assert_signal_not_emitted(battle, "picked")
	var duel := Hd2dDuelView.new()
	add_child_autofree(duel)
	duel.enter(null)
	watch_signals(duel)
	assert_same(Hd2dOverlayViewport.top_shown(), duel.board)
	for touch: bool in [false, true]:
		_line()
		await _tap(duel.board.get_global_rect().get_center(), touch)
		assert_false(_box.active)
	assert_signal_not_emitted(duel, "answered")
	duel.overlay.hide()
	battle.overlay.hide()
	var ledger := HdLedgerView.new()
	add_child_autofree(ledger)
	ledger.show()
	await wait_process_frames(2)
	assert_true(ledger.get_global_rect().has_point(BLANK))
	for touch: bool in [false, true]:
		_line()
		await _tap(BLANK, touch)
		assert_false(_box.active)
		assert_true(ledger.visible)


func test_goal_and_anchor_advance_but_busy_anchor_never_opens() -> void:
	var hud := GameHud.new()
	add_child_autofree(hud)
	hud.set_skin(Theme.new(), HdMenuLayout.art)
	hud.set_phase(GameFlow.Phase.PORT)
	hud.city_menu.busy = func() -> bool: return true
	hud.set_goal(func(_ref: TextRef) -> String: return "目标", TextRef.ui("goal.caption"))
	await wait_process_frames(3)
	for target: Control in [hud.goal_strip, hud.city_menu.button]:
		assert_true(target.is_visible_in_tree())
		for touch: bool in [false, true]:
			_line()
			await _tap(target.get_global_rect().get_center(), touch)
			assert_false(_box.active)
			assert_false(hud.city_menu.open)
	await RealInput.press(self, hud.city_menu.button)
	assert_false(hud.city_menu.open)


func test_lingering_and_shift_click() -> void:
	_line()
	_box.linger()
	await _tap(BLANK)
	await click(BLANK)
	assert_true(_box.active and _box.lingering)
	_line()
	for down: bool in [true, false]:
		var event := _mouse(BLANK, down)
		event.device = InputEvent.DEVICE_ID_MOUSE
		event.shift_pressed = true
		get_viewport().push_input(event)
	assert_false(_box.active)
	assert_signal_emit_count(_box, "finished", 1)


func test_mouse_action_maps_but_does_not_confirm_focus() -> void:
	var bag := ItemBagView.new()
	var departure := DeparturePanel.new()
	var card := EndingCareerCard.new()
	add_child_autofree(bag)
	add_child_autofree(departure)
	add_child_autofree(card.build(null, Callable(), {}, "", 1.0))
	watch_signals(card)
	departure.show()
	for device: int in [InputEvent.DEVICE_ID_EMULATION, InputEvent.DEVICE_ID_MOUSE, 0]:
		var event := _mouse(BLANK, true)
		event.device = device
		assert_true(GameInputActions.pressed(event, &"app_confirm"))
		assert_false(bag.handle_input(event))
		card.back.grab_focus()
		assert_false(card.handle_action(event))
		assert_signal_not_emitted(card, "chosen")
		departure.edits()[0].grab_focus()
		assert_false(departure.handle_input(event))
		assert_true(departure.edits()[0].has_focus())
		event.button_index = MOUSE_BUTTON_RIGHT
		assert_true(GameInputActions.pressed(event, &"app_cancel"))


func test_map_and_notice_take_their_own_tap() -> void:
	var map := MapPanel.new()
	map.time_scale = 0.0
	add_child_autofree(map)
	move_child(map, 0)
	var cards := NoticeCards.new()
	cards.time_scale = 0.0
	add_child_autofree(cards)
	_line()
	for touch: bool in [false, true]:
		map.open_treasure(0, 0)
		map._accept_at = 0
		await _tap(BLANK, touch)
		assert_false(map.is_open())
		assert_true(_box.active)
		cards.push({"painter": NoticeCardPainter.new()})
		assert_eq(cards.slots.size(), 1)
		await _tap(cards.slots[0].card.get_global_rect().get_center(), touch)
		assert_true(cards.slots.is_empty())
		assert_true(_box.active)
	cards.push({"painter": NoticeCardPainter.new(), "center": true})
	await _tap(cards.slots[0].card.get_global_rect().get_center())
	assert_false(_box.active)


func test_hidden_or_disabled_button_does_not_create_dead_zone() -> void:
	var button := Button.new()
	button.add_to_group(GameTextBox.PASSTHROUGH_GROUP)
	add_child_autofree(button)
	button.position = BLANK - Vector2(40, 40)
	button.size = Vector2(80, 80)
	button.disabled = true
	_line()
	await _tap(BLANK)
	assert_false(_box.active)
	button.hide()
	button.disabled = false
	_line()
	await click(BLANK)
	assert_false(_box.active)


class PointerProbe:
	extends Node
	var events: Array[InputEvent] = []

	func _input(event: InputEvent) -> void:
		if (
			event is InputEventScreenTouch
			or event is InputEventScreenDrag
			or event is InputEventMouseButton
		):
			events.append(event)


func test_drag_cancel_and_release_belong_to_closing_press_only() -> void:
	var probe := PointerProbe.new()
	add_child_autofree(probe)
	move_child(probe, 0)
	_line()
	var viewport := get_viewport()
	viewport.push_input(_mouse(BLANK, true))
	assert_false(_box.active)
	var touch := InputEventScreenTouch.new()
	touch.index = 7
	touch.pressed = true
	touch.position = BLANK + Vector2.ONE
	viewport.push_input(touch)
	await get_tree().process_frame
	var drag := InputEventScreenDrag.new()
	drag.index = 7
	drag.position = BLANK * 2
	viewport.push_input(drag)
	viewport.push_input(_mouse(BLANK, false))
	touch.pressed = false
	touch.canceled = true
	viewport.push_input(touch)
	assert_true(probe.events.is_empty())
	touch.canceled = false
	touch.pressed = true
	viewport.push_input(touch)
	assert_eq(probe.events.size(), 1)


func test_mouse_release_survives_dismiss_and_quit() -> void:
	var probe := PointerProbe.new()
	add_child_autofree(probe)
	move_child(probe, 0)
	for quit: bool in [false, true]:
		_line(false)
		var event := _mouse(BLANK, true)
		event.device = InputEvent.DEVICE_ID_MOUSE
		get_viewport().push_input(event)
		if quit:
			_box.release_for_quit()
		else:
			_box.dismiss()
		await get_tree().process_frame
		event.pressed = false
		event.button_mask = 0
		get_viewport().push_input(event)
		assert_true(probe.events.is_empty())
	await click(BLANK)
	assert_eq(probe.events.size(), 2)


func test_ending_emulated_hold_fast_forwards_and_release_stops() -> void:
	var ending := _ending()
	ending.set_process(false)
	_line(false)
	Input.parse_input_event(_mouse(BLANK, true))
	Input.flush_buffered_events()
	assert_true(Input.is_action_pressed(&"app_confirm", true))
	_box.tick(0.0)
	assert_true(_box.active)
	assert_eq(_box.rendered, LINE)
	ending._process(EndingView.HOLD_FAST_SECONDS)
	assert_false(_box.active)
	Input.parse_input_event(_mouse(BLANK, false))
	Input.flush_buffered_events()
	_line()
	ending._process(EndingView.HOLD_FAST_SECONDS)
	assert_true(_box.active)
