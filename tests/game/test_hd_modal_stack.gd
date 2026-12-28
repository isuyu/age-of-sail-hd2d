# 验收：无（共用叠层母件，验证输入隔离、返回栈和布局恢复）
extends HdReleaseTest

var _art: ArtResolver
var _host: GameUi
var _stack: HdModalStack


func before_each() -> void:
	await super.before_each()
	_art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	_host = GameUi.new()
	add_child_autofree(_host)
	_host.text_service = TextService.load_from("res://content/text")
	var menu := RosterPickSpec.make_roster(
		&"fleet.post", [MenuOption.make(3, TextRef.ui("fleet.hero"))], RosterPickSpec.POST, [{}]
	)
	_host.choose(menu)
	_stack = A3Screens.of(_host).roster.stack
	await wait_process_frames(3)


func after_each() -> void:
	if _host.active:
		_host.release_for_quit()
	HdMenuLayout.art = _art
	await super.after_each()


func _card(count: int, cancellable := true) -> HdOverlayCard:
	var card := HdOverlayCard.new(
		HdMenuLayout.art, "候选人", "返回", HdOverlayCard.Role.OVERLAY, cancellable
	)
	for i in count:
		var button := Button.new()
		button.text = str(i)
		button.custom_minimum_size.y = 48
		button.set_meta(&"focus_key", StringName("ship%d" % i))
		card.content_root.add_child(button)
	return card


func _check_top(n: int) -> void:
	assert_eq(_stack.depth(), n)
	assert_eq(_stack.find_children("Veil", "ColorRect", false, false).size(), 1)
	assert_eq(_stack.veil.get_index() + 1, _stack.top().get_index())
	assert_eq(_stack.top().get_index(), n)
	assert_almost_eq(_stack.veil.color.a, 0.45, 0.001)
	assert_eq(_stack.veil.get_global_rect(), get_viewport().get_visible_rect())
	assert_eq(_stack.veil.mouse_filter, Control.MOUSE_FILTER_STOP)
	assert_false(_stack.veil.mouse_force_pass_scroll_events)
	for node: Node in _stack.get_children():
		var card := node as HdOverlayCard
		if card == null:
			continue
		var live := card == _stack.top()
		assert_eq(
			card.mouse_behavior_recursive,
			Control.MOUSE_BEHAVIOR_INHERITED if live else Control.MOUSE_BEHAVIOR_DISABLED
		)
		assert_eq(
			card.focus_behavior_recursive,
			Control.FOCUS_BEHAVIOR_INHERITED if live else Control.FOCUS_BEHAVIOR_DISABLED
		)
		var row := card.content_root.get_child(0) as Control
		assert_eq(
			row.get_focus_mode_with_override(), Control.FOCUS_ALL if live else Control.FOCUS_NONE
		)
		assert_eq(
			row.get_mouse_filter_with_override(),
			Control.MOUSE_FILTER_STOP if live else Control.MOUSE_FILTER_IGNORE
		)


func _escape() -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.pressed = pressed
		get_viewport().push_input(key)
		await wait_process_frames(2)


func test_three_layers_block_pointer_and_pop_once_per_event() -> void:
	_check_top(1)
	var middle := _card(18)
	_stack.push(middle)
	_check_top(2)
	await wait_process_frames(3)
	assert_eq(middle.scroll.scroll_vertical, 0, "初始滚动位")
	var last := _card(1)
	_stack.push(last)
	await wait_process_frames(4)
	_check_top(3)
	var point := middle.get_global_rect().position + Vector2(42, 83)
	assert_false(last.get_global_rect().has_point(point))
	assert_eq(await RealInput.hovered(get_tree(), get_viewport(), point), _stack.veil)
	await RealInput.click(get_tree(), get_viewport(), point)
	await RealInput.wheel(get_tree(), get_viewport(), point, false)
	assert_eq(middle.scroll.scroll_vertical, 0)
	_check_top(3)
	await _escape()
	_check_top(2)
	await RealInput.click(get_tree(), get_viewport(), point, MOUSE_BUTTON_RIGHT)
	_check_top(1)
	await RealInput.press(self, _stack.top().close_button)
	assert_false(_host.active)


func test_restore_live_and_rebuilt_focus_with_scroll() -> void:
	var parent := _card(20)
	_stack.push(parent)
	await wait_process_frames(4)
	var row := parent.content_root.get_child(12) as Button
	row.grab_focus()
	await wait_process_frames(3)
	var offset := parent.scroll.scroll_vertical
	assert_gt(offset, 0)
	for rebuild: bool in [false, true]:
		_stack.push(_card(2))
		assert_false(row.has_focus())
		if rebuild:
			row.free()
			row = Button.new()
			row.set_meta(&"focus_key", &"ship12")
			row.custom_minimum_size.y = 48
			parent.content_root.add_child(row)
			parent.content_root.move_child(row, 12)
		parent.scroll.scroll_vertical = 0
		await RealInput.press(self, _stack.top().close_button)
		await wait_process_frames(4)
		assert_true(row.has_focus())
		assert_eq(parent.scroll.scroll_vertical, offset)


func test_reject_gate_and_opt_in_backdrop() -> void:
	var sounds: Array[StringName] = []
	_host.ui_sound.connect(func(kind: StringName) -> void: sounds.append(kind))
	_stack.push(_card(2, false))
	assert_null(_stack.top().close_button)
	await _escape()
	assert_eq(sounds, [&"reject"])
	_check_top(2)
	var reader := _card(2)
	reader.close_on_backdrop = true
	_stack.push(reader)
	await RealInput.click(get_tree(), get_viewport(), Vector2(5, 5))
	_check_top(2)


func test_android_back_closes_keypad_and_edit_before_card() -> void:
	var coordinator := GameUiCoordinator.new()
	add_child_autofree(coordinator)
	coordinator.set_process(false)
	coordinator.ui = _host
	coordinator.preferences_panel = PreferencesPanel.new()
	coordinator.help_panel = ModernHelp.new()
	coordinator.quit_prompt = QuitPrompt.new()
	for panel: Control in [
		coordinator.preferences_panel, coordinator.help_panel, coordinator.quit_prompt
	]:
		panel.hide()
		coordinator.add_child(panel)
	var card := _card(1)
	var edit := LineEdit.new()
	var box := SpinBox.new()
	card.content_root.add_child(edit)
	card.content_root.add_child(box)
	_stack.push(card)
	await wait_process_frames(3)
	HdEditableNumber.TouchNumberPad._open(box.get_instance_id())
	await wait_process_frames(3)
	assert_not_null(get_tree().get_first_node_in_group(&"touch_number_pad"))
	coordinator.handle_back()
	await wait_process_frames(3)
	assert_null(get_tree().get_first_node_in_group(&"touch_number_pad"))
	_check_top(2)
	NameText.focus(edit)
	assert_true(edit.is_editing())
	coordinator.handle_back()
	await wait_process_frames(2)
	assert_false(edit.is_editing())
	_check_top(2)
	coordinator.handle_back()
	await wait_process_frames(2)
	_check_top(1)


func test_gamepad_back_and_resize_preserve_order_and_fixed_actions() -> void:
	var stack := HdModalStack.new()
	_host._root.add_child(stack)
	var base := _card(16)
	var card := _card(16)
	card.subtitle.text = "名单"
	var action := Button.new()
	action.text = "确定"
	card.add_action(action, &"brass")
	var extra := Button.new()
	card.add_action(extra, &"brass")
	assert_null(extra.get_parent())
	extra.free()
	stack.push(base)
	stack.push(card)
	await wait_process_frames(3)
	var original := base.size
	await use_size(Vector2i(1920, 1080))
	UiScale.announce()
	await wait_process_frames(4)
	assert_ne(original, base.size)
	for page: HdOverlayCard in [base, card]:
		assert_eq(page.scale, Vector2.ONE)
		assert_lte(page.get_global_rect().get_center().distance_to(Vector2(960, 540)), 1.0)
	var title := card.heading.get_global_rect()
	var footer := action.get_global_rect()
	card.scroll.scroll_vertical = 900
	await wait_process_frames(3)
	assert_gt(card.scroll.scroll_vertical, 0)
	assert_eq(card.heading.get_global_rect(), title)
	assert_eq(action.get_global_rect(), footer)
	assert_false(footer.intersects(card.scroll.get_global_rect()))
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_B
	event.pressed = true
	assert_true(stack.handle_input(event))
	assert_eq(stack.top(), base)


func test_footer_summary_is_not_an_action_and_buttons_share_plate_height() -> void:
	var card := _card(1)
	var note := Label.new()
	note.text = "摘要"
	card.footer_bar.add_child(note)
	var primary := Button.new()
	primary.text = "完成"
	card.add_action(primary, &"brass")
	assert_gte(primary.custom_minimum_size.y, UiScale.target())
	assert_eq(
		primary.custom_minimum_size.x,
		float(
			ParchmentSkin.action_width(
				primary, int(primary.custom_minimum_size.y), Vector2(2.8, 3.8)
			)
		)
	)
	var other := Button.new()
	other.text = "全部装上"
	card.add_action(other, &"ivory")
	_stack.push(card)
	await wait_process_frames(3)
	assert_eq(primary.size.y, other.size.y)
	assert_eq(note.custom_minimum_size, Vector2.ZERO)
	for button: Button in [primary, other]:
		assert_gte(button.size.y, UiScale.target())
		assert_between(button.size.x / button.size.y, 2.6, 3.6)


func test_first_button_does_not_snap_a_mixed_form() -> void:
	var card := _card(1)
	var field := HSlider.new()
	field.custom_minimum_size.y = 1100
	card.content_root.add_child(field)
	_stack.push(card)
	var area := Rect2(0, 0, 900, 560)
	card.fit(area)
	assert_eq(card.size.y, float(UiScale.decision_height(1100, 560)))


func test_restore_missing_key_and_keep_veil_adjacent_with_extra_child() -> void:
	var parent := _card(4)
	_stack.push(parent)
	await wait_process_frames(3)
	for prefer_initial: bool in [true, false]:
		var removed := parent.content_root.get_child(-1) as Button
		removed.grab_focus()
		parent.initial_focus = parent.content_root.get_child(1) if prefer_initial else removed
		_stack.push(_card(1))
		removed.free()
		_stack.add_child(Control.new())
		_stack.pop()
		await wait_process_frames(3)
		assert_eq(parent.get_index(), _stack.get_child_count() - 1)
		assert_eq(_stack.veil.get_index(), parent.get_index() - 1)
		assert_true(
			(parent.content_root.get_child(1 if prefer_initial else 0) as Button).has_focus()
		)
	_stack.clear()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	_stack._backdrop(click)
	assert_eq(_stack.depth(), 0)


func test_slim_paper_uses_natural_size_above_reserved_strip() -> void:
	var card := _card(3)
	card.slim = true
	_stack.bottom_reserved = 66
	var button := Button.new()
	button.text = "确定"
	card.add_action(button, &"brass")
	_stack.push(card)
	await wait_process_frames(4)
	var safe := DisplayLayout.control_safe_rect(get_viewport().get_visible_rect().size)
	var paper := card.get_global_rect()
	assert_lt(paper.size.x, safe.size.x * 0.56)
	assert_lte(paper.end.y, safe.end.y - 66 - 12 * UiScale.ui_unit())
	assert_almost_eq(card.scroll.size.y, card.content_root.get_combined_minimum_size().y, 1.0)
	assert_false(card.scroll.get_v_scroll_bar().visible)
	assert_almost_eq(_stack.veil.color.a, 0.45, 0.001)


func test_central_palace_figure_keeps_stage_and_right_clerk_needs_room() -> void:
	var view := _host.facility_view
	view.open_facility(
		HdMenuLayout.art, &"palace", 0, "里斯本", "王宫", "1522", 1000, &"original:port:0"
	)
	await wait_process_frames(3)
	assert_true(view.clerk.is_visible_in_tree())
	var room := HdModalStack.stage(
		DisplayLayout.control_safe_rect(_stack.get_viewport_rect().size), view
	)
	assert_eq(HdModalStack.beside_clerk(room, view, room.size), room)
	view.facility = &"pub"
	view.clerk.position.x = room.get_center().x - view.clerk.size.x / 2 - 1
	assert_eq(HdModalStack.beside_clerk(room, view, room.size), room)
	view.clerk.position.x += room.size.x * 0.22
	assert_lt(HdModalStack.beside_clerk(room, view, room.size).size.x, room.size.x)
	var narrow := Rect2(room.position, Vector2(UiScale.ui_px(310), room.size.y))
	view.clerk.position.x = narrow.get_center().x
	assert_eq(HdModalStack.beside_clerk(narrow, view, narrow.size), narrow)
