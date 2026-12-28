# 验收：ACC-X-DEVICE、ACC-X-PORTABLE。验证设施讲述、选择和吸顶编辑使用不同的控件区域。
extends HdReleaseTest

var _saved: Array
var _ui: GameUi
var _stage: FacilityView
var _box: GameTextBox
var _talk: GameInteraction


func before_each() -> void:
	_saved = [
		UiScale.mobile_layout,
		UiScale.touch_probe,
		DisplayLayout._safe_area_source,
		HdMenuLayout.art
	]
	await super.before_each()
	UiScale.mobile_layout = true
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
	HdMenuLayout.art = ArtResolver.new()
	_ui = GameUi.new()
	add_child_autofree(_ui)
	_ui.text_service = TextService.load_from("res://content/text")
	_stage = _ui.facility_view
	_box = GameTextBox.new()
	add_child_autofree(_box)
	_talk = GameInteraction.new(_ui, _box)
	await _screen(Vector2i(1280, 720), 2.25)


func after_each() -> void:
	_ui.release_for_quit()
	UiScale.mobile_layout = _saved[0]
	UiScale.touch_probe = _saved[1]
	var source: Callable = _saved[2]
	DisplayLayout.set_safe_area_source(source)
	HdMenuLayout.art = _saved[3]
	await super.after_each()


func _screen(pixels: Vector2i, dpi: float) -> void:
	UiScale.mobile_layout = dpi > 1
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [Rect2i(Vector2i.ZERO, pixels), pixels, UiScale.mobile_layout]
	)
	await use_size(pixels)
	UiScale.configure(dpi, 100, Vector2(pixels))
	UiScale.announce()
	_stage.open_facility(
		HdMenuLayout.art, &"pub", 0, "里斯本", "酒馆", "1522年12月28日 16:40", 124580, &"", "酒馆老板"
	)
	await wait_process_frames(3)


func test_stage_and_separate_choices_across_viewports() -> void:
	for config: Array in [
		[Vector2i(1280, 720), 2.25],
		[Vector2i(2400, 1080), 3.0],
		[Vector2i(2560, 1600), 2.5],
		[Vector2i(2048, 1536), 2.0],
		[Vector2i(3088, 1440), 3.75],
		[Vector2i(2184, 1968), 2.75],
		[Vector2i(1920, 1080), 1.0]
	]:
		var pixels: Vector2i = config[0]
		var dpi: float = config[1]
		await _screen(pixels, dpi)
		var gear := Button.new()
		gear.size = Vector2(80, 80)
		gear.pressed.connect(_ui.cancel)
		_ui._root.add_child(gear)
		var dock := _stage.dialogue
		dock.show()
		_stage.set_dialog_speaker(true, "酒馆老板", _stage.clerk_id)
		assert_false(_stage.medallion.visible)
		assert_eq(_stage.clerk.modulate, Color.WHITE)
		_stage.set_dialog_speaker(true, "候选航海士", PortraitIds.kao(15))
		var wage := TextRef.ui("confirm.wage_month", [150])
		_talk.set_confirm_card(ConfirmCardSpec.question(wage))
		_talk.confirm(wage)
		await wait_process_frames(4)
		assert_false(_stage.medallion.visible)
		assert_eq(_stage.clerk.modulate, Color(0.65, 0.65, 0.65))
		assert_true(dock.choosing())
		assert_false(dock.visible)
		assert_eq(dock.find_children("*", "Button", true, false).size(), 0)
		var popup := dock.decision
		var paper := popup.paper.get_global_rect()
		assert_true(popup.paper.has_node("Guest"))
		assert_eq(popup.mouse_filter, Control.MOUSE_FILTER_STOP)
		assert_almost_eq(popup.color.a, 0.45, 0.001)
		var safe := DisplayLayout.control_safe_rect(Vector2(pixels))
		assert_true(safe.encloses(paper))
		assert_lt(paper.get_center().distance_to(safe.get_center()), 1.0)
		assert_eq(UiGeometry.violations(popup.buttons[0], &"primary", safe), PackedStringArray())
		assert_eq(UiGeometry.violations(popup.buttons[1], &"secondary", safe), PackedStringArray())
		assert_eq(popup.buttons.size(), 2)
		assert_eq(popup.speech.text, _ui.label(wage))
		for button: Button in popup.buttons:
			assert_true(paper.encloses(button.get_global_rect()))
			assert_gte(button.size.y + 0.1, 44 * dpi)
			assert_false(popup.speech.get_global_rect().intersects(button.get_global_rect()))
		await click(Vector2(15, 15))
		assert_true(_ui.active)
		assert_true(await RealInput.click_control(get_tree(), _ui.confirm_card._no))
		assert_false(_ui.active)
		assert_false(dock.visible)
		assert_null(dock.decision)
		gear.queue_free()
		_stage.set_dialog_speaker(false, "")
		assert_eq(_stage.clerk.modulate, Color.WHITE)


func test_flagship_sale_clears_dialogue_cover_then_restores_sale_list() -> void:
	_stage.open_facility(HdMenuLayout.art, &"shipyard", 0, "里斯本", "造船厂", "", 10000, &"", "工匠")
	var first := MenuOption.make(1, TextRef.ui("common.yes"))
	var second := MenuOption.make(2, TextRef.ui("common.no"))
	var sale := PickListSpec.make_pick(HdPickList.SELL_SHIP, [first, second])
	sale.context["flagship_uid"] = 2
	sale.hold_after_pick = true
	_ui.choose(sale)
	await wait_process_frames(3)
	var view := A3Screens.of(_ui).pick_list
	assert_true(_stage.covers.has(view))
	_ui.submit(Choice.answer(2))
	_stage.dialogue.show()
	_stage.dialogue.story()
	_stage.set_dialog_speaker(true, "工匠", _stage.clerk_id)
	assert_false(view.visible, "旧名单和详情卡不能压在工匠对白上")
	assert_true(_stage.covers.is_empty())
	assert_eq(_stage.dialogue.modulate.a, 1.0)
	assert_true(_stage.nameplate.is_visible_in_tree())
	var replacement := PickListSpec.make_pick(HdPickList.SELL_FLAGSHIP, [first])
	replacement.hold_after_pick = true
	_ui.choose(replacement)
	await wait_process_frames(3)
	_ui.submit(Choice.answer(1))
	assert_true(view.visible)
	assert_same(view.spec(), sale, "确认卡下恢复卖船名单")


func test_facility_sentences_wait_for_distinct_advances() -> void:
	_stage.dialogue.show()
	_stage.dialogue.story()
	var text := FormattedText.new()
	text.text = "北纬37度西经6度。你去过吗？"
	_box.present(text)
	_stage.fit_text(_box)
	_box.tick(100)
	assert_eq(_box.rendered, "北纬37度西经6度。")
	_box.tick(100)
	assert_true(_box.active)
	_box.advance()
	_box.tick(100)
	assert_eq(_box.rendered, "你去过吗？")
	_box.advance()
	assert_false(_box.active)


func test_hub_waits_for_greeting_before_leaving_one_sentence() -> void:
	_stage.dialogue.show()
	await _talk.append_text(TextRef.ui("name.value", ["开场․\n请进？"]))
	_talk.choose(MenuSpec.make(&"facility.pub", [MenuOption.make(0, TextRef.ui("common.yes"))]))
	_box.tick(100)
	assert_eq(_box.rendered, "开场․")
	assert_false(_ui.active)
	_box.advance()
	await wait_process_frames(3)
	_box.tick(100)
	assert_eq(_box.rendered, "请进？")
	assert_true(_ui.active)
	_ui.cancel()
	assert_false(_box.active)


func test_departure_keeps_both_supply_routes_with_three_decisions() -> void:
	var answers: Array[Choice] = []
	_ui.answered.connect(func(answer: Choice) -> void: answers.append(answer))
	for blocked: bool in [false, true]:
		var ask := TextRef.ui("harbor.quick.depart", [10])
		var spec := ConfirmCardSpec.checklist(TextRef.ui("harbor.check.title"), [], ask, blocked)
		spec.link = TextRef.ui("harbor.check.ration")
		spec.action = TextRef.ui("harbor.quick.open")
		_talk.set_confirm_card(spec)
		if blocked:
			_talk.show_text(ask)
		else:
			_talk.confirm(ask)
		await wait_process_frames(3)
		var view := _ui.confirm_card
		var popup := _stage.dialogue.decision
		assert_eq(popup.buttons.size(), 3)
		for action: Button in popup.buttons:
			assert_eq(
				UiGeometry.violations(action, &"compact", popup.paper.get_global_rect()),
				PackedStringArray()
			)
		assert_eq(view._yes.disabled, blocked)
		assert_false(view._link.get_global_rect().intersects(popup.speech.get_global_rect()))
		var target := view._action if blocked else view._link
		assert_true(await RealInput.click_control(get_tree(), target))
		var answer: Choice = answers.back()
		assert_eq(answer.value, ConfirmCardSpec.ACTION if blocked else ConfirmCardSpec.LINK)


func test_only_one_top_input_with_restore_and_cancel() -> void:
	var answers: Array[Choice] = []
	_ui.answered.connect(func(answer: Choice) -> void: answers.append(answer))
	_ui.input_name(TextRef.ui("modern.rename"), 8, TextRef.ui("name.value", ["希望号"]))
	await wait_process_frames(4)
	var overlay: MobileTextInput
	for child: Node in _ui.get_children():
		if child is MobileTextInput:
			overlay = child
	assert_not_null(overlay)
	assert_false(_ui._panel.visible)
	assert_false(_ui._list.has_node("NameButtons"))
	var safe := DisplayLayout.control_safe_rect(Vector2(1280, 720))
	assert_lte(overlay._panel.size.y, safe.size.y * 0.35)
	for key: Button in [overlay.restore_button, overlay.confirm_button, overlay.cancel_button]:
		assert_eq(UiGeometry.violations(key, &"compact", safe), PackedStringArray())
	assert_lt(overlay._panel.get_global_rect().end.y, 360.0)
	overlay.edit.text = "新船"
	assert_true(await RealInput.click_control(get_tree(), overlay.restore_button))
	assert_eq(overlay.edit.text, "希望号")
	overlay.cancel()
	assert_true(answers[0].cancelled)


func test_disallow_cancel_is_scoped_to_a_single_number() -> void:
	_stage.gamble.observe(TextRef.ui("pub.dice.bet_prompt"))
	var port := UiPort.new(_talk, RngSet.new())
	port.input_number(
		TextRef.ui("pub.bet"), 10, 500, 0, -1, null, null, null, Callable(), [], false
	)
	await wait_process_frames(3)
	assert_null(_ui._facility_back)
	var safe := DisplayLayout.control_safe_rect(Vector2(1280, 720))
	var row := _ui._list.get_node("NumberRow")
	for index: int in [0, 2]:
		var step := row.get_child(index) as Button
		assert_eq(UiGeometry.violations(step, &"square", safe), PackedStringArray())
	assert_eq(UiGeometry.violations(_ui._buttons[0], &"single", safe), PackedStringArray())
	_ui.cancel()
	assert_true(_ui.active)
	_ui.submit(Choice.answer(15))
	port.input_number(TextRef.ui("pub.bet"), 10, 500)
	await wait_process_frames(3)
	assert_not_null(_ui._facility_back)
	_ui.cancel()
	assert_false(_ui.active)
