# 验收：无（Wave S2-A 手机名单逐层输入、工匠对白及造船选材）
extends HdReleaseTest

var _old: Array
var _ui: GameUi
var _pick: HdPickList
var _answers: Array[Choice] = []


func before_each() -> void:
	_old = [UiScale.mobile_layout, UiScale.touch_probe, HdMenuLayout.art, UiScale.form_override]
	await super.before_each()
	UiScale.mobile_layout = true
	UiScale.touch_probe = func() -> bool: return true
	UiScale.form_override = -1
	HdMenuLayout.art = ArtResolver.new()
	await use_size(Vector2i(2400, 1080))
	UiScale.configure(3, 100, Vector2(screen))
	_ui = GameUi.new()
	add_child_autofree(_ui)
	_ui.text_service = TextService.load_from("res://content/text")
	_answers.clear()
	_ui.answered.connect(func(answer: Choice) -> void: _answers.append(answer))
	_pick = A3Screens.of(_ui).pick_list


func after_each() -> void:
	if _ui.active:
		_ui.release_for_quit()
	UiScale.mobile_layout = _old[0]
	UiScale.touch_probe = _old[1]
	HdMenuLayout.art = _old[2]
	UiScale.form_override = _old[3]
	await super.after_each()


func _open(menu: MenuSpec) -> void:
	_ui.choose(menu)
	await wait_process_frames(5)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await wait_process_frames(2)


func _people() -> PickListSpec:
	var menu := PickListSpec.make_pick(&"pub.person", [], &"person")
	for i: int in 12:
		var person := Person.new()
		person.portrait_selector = i
		menu.options.append(MenuOption.make(100 + i, TextRef.ui("name.value", ["航海者%d" % i])))
		menu.rows.append({"person": person})
	for i: int in 3:
		menu.actions.append(MenuOption.make(i, TextRef.ui("pub.person_action", [i])))
	return menu


func test_two_clicks_and_exact_return() -> void:
	await _open(_people())
	_pick._focus_row(10)
	await wait_process_frames(4)
	var target := _pick.rows()[9]
	var before := _pick._scroll.scroll_vertical
	assert_gt(before, 0)
	assert_eq((target.find_child("Framed", true, false) as Control).size, Vector2(132, 132))
	assert_true(await click_control(target))
	assert_eq(_pick.stack.depth(), 2)
	assert_almost_eq(_pick.stack.veil.color.a, 0.45, 0.001)
	assert_eq(_pick._panel.mouse_behavior_recursive, Control.MOUSE_BEHAVIOR_DISABLED)
	assert_eq(_pick._panel.focus_behavior_recursive, Control.FOCUS_BEHAVIOR_DISABLED)
	assert_true(_answers.is_empty())
	var safe := DisplayLayout.control_safe_rect(Vector2(screen))
	for button: Button in _pick.action_buttons():
		assert_eq(UiGeometry.violations(button, &"popup", safe), PackedStringArray())
	await RealInput.wheel(get_tree(), get_viewport(), Vector2(100, 350), false)
	await click(Vector2(100, 350))
	assert_eq(_pick.stack.depth(), 2)
	await click(Vector2(100, 350), MOUSE_BUTTON_RIGHT)
	await wait_process_frames(3)
	assert_eq(_pick.stack.depth(), 1)
	assert_eq(_pick._scroll.scroll_vertical, before)
	assert_true(target.has_focus())
	assert_true(await click_control(target))
	assert_true(await click_control(_pick.action_buttons()[2]))
	assert_eq(_answers.size(), 1)
	assert_eq(_answers[0].value, 109)
	assert_eq(PickListSpec.action_of(_answers[0]), 2)


func test_keyboard_gamepad_and_android_back() -> void:
	var menu := _people()
	menu.cancellable = false
	menu.options[1].enabled = false
	await _open(menu)
	assert_null(_pick._back)
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	assert_eq(_pick.stack.depth(), 2)
	assert_true(_pick.action_buttons()[0].disabled)
	await _key(KEY_ENTER)
	assert_true(_answers.is_empty())
	await _key(KEY_ESCAPE)
	assert_eq(_pick.stack.depth(), 1)
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = JOY_BUTTON_B
		event.pressed = down
		Input.parse_input_event(event)
		await wait_process_frames(2)
	assert_eq(_pick.stack.depth(), 1)
	await _key(KEY_ENTER)
	var co := GameUiCoordinator.new()
	add_child_autofree(co)
	co.set_process(false)
	co.ui = _ui
	co.preferences_panel = PreferencesPanel.new()
	co.help_panel = ModernHelp.new()
	co.quit_prompt = QuitPrompt.new()
	for panel: Control in [co.preferences_panel, co.help_panel, co.quit_prompt]:
		panel.hide()
		co.add_child(panel)
	co.handle_back()
	await wait_process_frames(3)
	assert_eq(_pick.stack.depth(), 1)
	await _key(KEY_ESCAPE)
	assert_true(_ui.active)
	await _key(KEY_ENTER)
	await _key(KEY_RIGHT)
	await _key(KEY_ENTER)
	assert_eq(_answers.size(), 1)
	assert_eq(PickListSpec.action_of(_answers[0]), 1)
	assert_eq(_answers[0].value, 102)


func test_flagship_prompt_and_checklist_have_one_owner() -> void:
	var stage := _ui.facility_view
	stage.open_facility(HdMenuLayout.art, &"shipyard", 0, "里斯本", "造船厂", "", 10000, &"", "工匠")
	var a := MenuOption.make(1, TextRef.ui("common.yes"))
	var b := MenuOption.make(2, TextRef.ui("common.no"))
	var sale := PickListSpec.make_pick(HdPickList.SELL_SHIP, [a, b], &"ship")
	sale.hold_after_pick = true
	sale.context["flagship_uid"] = 2
	sale.rows = [{"ship_type": 1}, {"ship_type": 2}]
	await _open(sale)
	assert_true(await click_control(_pick.rows()[1]))
	assert_true(await click_control(_pick.action_buttons()[0]))
	assert_eq(PickListSpec.action_of(_answers[0]), -1)
	assert_false(_pick.visible)
	assert_true(stage.covers.is_empty())
	assert_eq(stage.dialogue.modulate.a, 1.0)
	var replacement := PickListSpec.make_pick(HdPickList.SELL_FLAGSHIP, [a], &"ship")
	replacement.hold_after_pick = true
	await _open(replacement)
	await _key(KEY_ENTER)
	await _key(KEY_ENTER)
	assert_same(_pick.spec(), sale)
	assert_eq(_pick.current(), 1)
	await _open(
		ConfirmCardSpec.purchase(
			TextRef.ui("common.yes"), TextRef.ui("shipyard.detail_price"), 500, 800
		)
	)
	assert_true(_pick.visible)
	assert_true(_pick.stack.veil.is_visible_in_tree())
	assert_gt(_pick.stack.veil.get_index(), _pick._panel.get_index())
	assert_gt(_ui.confirm_card.get_index(), _pick.get_index())
	assert_true(_ui.confirm_card._yes.has_focus())
	await _key(KEY_ESCAPE)
	assert_false(_pick.visible)
	assert_true(stage.covers.is_empty())


func test_figurehead_price_once_and_installed_status() -> void:
	var options: Array[MenuOption] = []
	for i: int in [1, 2]:
		options.append(MenuOption.make(i, TextRef.ui("shipyard.figurehead", [i])))
	var menu := ShipyardRemodelFlow._figurehead_list(options, 2)
	await _open(menu)
	for i: int in 2:
		assert_true(await click_control(_pick.rows()[i]))
		var expected := _ui.label(
			(
				TextRef.ui("trade.coins", [500])
				if i == 0
				else TextRef.ui("shipyard.figurehead.installed")
			)
		)
		var count := 0
		for line: Label in _pick.card().body.find_children("*", "Label", true, false):
			if line.text == expected:
				count += 1
		assert_eq(count, 1, expected)
		assert_eq(_pick.action_buttons()[0].disabled, i == 1)
		assert_true(await click_control(_pick.stack.top().close_button))


func test_material_grid_selection_and_price() -> void:
	for count: int in [4, 5, 6]:
		var menu := MaterialPickSpec.make_materials([], TextRef.ui("shipyard.material.heading"))
		menu.ship_name = TextRef.ui("name.value", ["铁甲船"])
		for i: int in count:
			menu.options.append(MenuOption.make(i, TextRef.ui("name.value", ["山毛榉"])))
			menu.prices.append(112000 + i * 14000)
			menu.durabilities.append(72 + i * 4)
		await _open(menu)
		var view := A3Screens.of(_ui).material_picker
		assert_null(view.find_child("ShipCard", true, false))
		var paper := view.find_child("MaterialsPaper", true, false) as HdOverlayCard
		assert_same(paper.close_button, view.back_button())
		assert_eq(view.cards().size(), count)
		var face: Rect2 = UiGeometry.rects(view.pick_button()).face
		assert_between(face.size.x / face.size.y, 2.8, 3.6)
		for tile: Button in view.cards():
			assert_true(paper.get_global_rect().encloses(tile.get_global_rect()))
			for line: Label in tile.find_children("*", "Label", true, false):
				assert_true(tile.get_global_rect().encloses(line.get_global_rect()))
				assert_false(TextFit.overflows(line), line.text)
		assert_true(await click_control(view.cards()[3]))
		assert_eq(view.current(), 3)
		assert_string_contains(view.compare_text(), "42,000")
		assert_string_contains(view.compare_text(), "▲ 12")
		assert_true(await click_control(view.pick_button()))
		assert_eq(_answers[-1].value, 3)


func test_short_material_reflows_at_large_text_and_reveals_the_delta() -> void:
	await use_size(Vector2i(1280, 720))
	UiScale.configure(2.25, 150, Vector2(screen))
	var stage := _ui.facility_view
	stage.open_facility(HdMenuLayout.art, &"shipyard", 0, "里斯本", "造船厂", "", 10000, &"", "工匠")
	await wait_process_frames(3)
	var menu := MaterialPickSpec.make_materials([], TextRef.ui("shipyard.material.heading"))
	menu.ship_name = TextRef.ui("name.value", ["铁甲船"])
	var materials: Array[String] = ["柚木", "杉木", "山毛榉", "橡木", "铜皮", "铁皮"]
	for i: int in materials.size():
		menu.options.append(MenuOption.make(i, TextRef.ui("name.value", [materials[i]])))
		menu.prices.append(112000 + i * 14000)
		menu.durabilities.append(72 + i * 9)
	menu.initial_focus = 3
	await _open(menu)
	var view := A3Screens.of(_ui).material_picker
	var paper := view._paper
	var reader := paper.scroll
	var bust := stage.clerk.get_global_rect()
	var head := Rect2(
		bust.position + bust.size * Vector2(0.14, 0.03), bust.size * Vector2(0.68, 0.48)
	)
	assert_true(head.has_area())
	assert_false(head.intersects(paper.get_global_rect()))
	assert_gte(paper.position.y, stage.hd_bar.get_global_rect().end.y + 18)
	assert_lte(paper.get_global_rect().end.y, 630.0)
	assert_eq((paper.content_root.get_node("Materials") as GridContainer).columns, 1)
	assert_true(
		reader.get_global_rect().grow(1).encloses(view.cards()[3].get_global_rect()),
		str(reader.get_global_rect(), view.cards()[3].get_global_rect(), view.compare_text())
	)
	assert_true(reader.is_ancestor_of(view._compare))
	reader.scroll_vertical = ceili(reader.get_v_scroll_bar().max_value)
	await wait_process_frames(3)
	assert_true(
		reader.get_global_rect().grow(1).encloses(view._compare.get_global_rect()),
		str(reader.get_global_rect(), view._compare.get_global_rect(), view.compare_text())
	)
	assert_string_contains(view.compare_text(), "42,000")
	assert_false(TextFit.button_overflows(view.pick_button()))
	assert_gte(view.pick_button().size.y, 108.0)
