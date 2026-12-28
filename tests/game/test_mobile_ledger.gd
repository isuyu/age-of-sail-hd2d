# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 移动端行情和积载首屏只预览，选中才提交。遇敌首项保留交战语义。
extends HdReleaseTest


class Desk:
	extends GameInteraction

	func trade_desk() -> bool:
		return true


var _saved: Array
var _ui: GameUi
var _view: HdLedgerView
var _answers: Array[Choice] = []


func before_each() -> void:
	await super.before_each()
	_saved = [UiScale.mobile_layout, UiScale.touch_probe, HdMenuLayout.art, HdKeyHints.last_device]
	UiScale.mobile_layout = true
	UiScale.touch_probe = func() -> bool: return true
	HdMenuLayout.art = ArtResolver.new()
	HdKeyHints.last_device = &"touch"
	UiScale.configure(1.0, 100, Vector2(screen))
	_ui = GameUi.new()
	add_child_autofree(_ui)
	_ui.text_service = TextService.load_from("res://content/text")
	_ui.text_service.add_pack_texts(
		{
			"zh_Hans":
			{
				"synthetic:goods": "丁香",
				String(MarketRateFlow.MESSAGE_151): "本港报价",
				String(InformationText.message(848).id): "可以到邻港出售。",
				String(InformationText.message(0x381).id): "若昂",
				String(InformationText.menu(InfoMenuFlow.OFFSETS[5]).id): "积载一览表"
			}
		}
	)
	_answers.clear()
	_ui.answered.connect(func(choice: Choice) -> void: _answers.append(choice))
	_view = A3Screens.of(_ui).ledger


func after_each() -> void:
	if _ui.active:
		_ui.release_for_quit()
	DisplayLayout.reset_safe_area_source()
	UiScale.mobile_layout = _saved[0]
	UiScale.touch_probe = _saved[1]
	HdMenuLayout.art = _saved[2]
	HdKeyHints.last_device = _saved[3]
	await super.after_each()


func _context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var owner: GameState = GameState.from_dict(data.initial_state())
	var events := EventBus.new()
	var box := GameTextBox.new()
	add_child_autofree(box)
	return FlowContext.new(
		owner, data, Desk.new(_ui, box), events, Services.for_state(owner, data, events)
	)


func _key(action: StringName) -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)
		await wait_process_frames(2)


func test_market_previews_real_first_page_without_answer() -> void:
	var ctx: FlowContext = _context()
	var before: Dictionary = ctx.state.to_dict()
	MarketRateFlow.run(ctx, 0)
	await wait_process_frames(5)
	assert_eq(_ui.menu_id, LedgerSpec.MARKET)
	assert_eq(_view.current(), 0)
	assert_not_null(_view.find_child("Table", true, false))
	assert_eq(_view._note.text, "本港报价")
	assert_true(_answers.is_empty())
	assert_eq(ctx.state.to_dict(), before)
	await RealInput.press(self, _view.back_button())
	assert_true(_answers[0].cancelled)


func test_goods_preview_keeps_formal_advice_step() -> void:
	var ctx: FlowContext = _context()
	ctx.state.player.hero_id = 0
	ctx.state.person(0).skills.assign(["accounting"])
	ctx.state.inventories[0].cargo_goods_ids[0] = 0
	ctx.state.inventories[0].cargo_amounts[0] = 17
	var before: Dictionary = ctx.state.to_dict()
	InfoMenuFlow._goods(ctx)
	await wait_process_frames(5)
	assert_eq(_ui.menu_id, LedgerSpec.GOODS)
	var description: Label = _view.find_child("Description", true, false) as Label
	assert_not_null(description)
	if description != null:
		assert_eq(description.text, "可以到邻港出售。")
	assert_true(_answers.is_empty())
	assert_eq(ctx.state.to_dict(), before)
	await RealInput.press(self, _view.rows()[0])
	assert_eq(_ui.menu_id, &"fleet.information.advice")
	assert_eq(_answers.size(), 1)
	await _key(&"app_confirm")
	assert_false(_ui.active)


func _list(id: StringName) -> LedgerSpec:
	var sheet := LedgerSpec.new(id, [])
	for i: int in 10:
		var label := TextRef.ui("ledger.goods")
		sheet.options.append(MenuOption.make(i, label, i not in [0, 2]))
		sheet.goods_names[i] = label
		sheet.quantities[i] = 100 + i
	sheet.initial_focus = 0
	return sheet


func test_disabled_rows_and_no_speaker_keep_quantity_browsable() -> void:
	var sheet: LedgerSpec = _list(LedgerSpec.GOODS)
	_ui.choose(sheet)
	await wait_process_frames(5)
	assert_eq(_view.current(), 1)
	var description: Label = _view.find_child("Description", true, false) as Label
	assert_true(description.text.contains("101"))
	await click_control(_view.rows()[2])
	assert_eq(_view.current(), 1)
	await _key(&"app_down")
	assert_eq(_view.current(), 3)
	await _key(&"app_up")
	assert_eq(_view.current(), 1)
	await RealInput.press(self, _view.rows()[3])
	description = _view.find_child("Description", true, false) as Label
	assert_true(description.text.contains("103"))
	assert_true(_answers.is_empty())
	await RealInput.press(self, _view.back_button())
	assert_true(_answers[0].cancelled)


func test_market_skips_disabled_focus_and_all_disabled_is_inert() -> void:
	var sheet: LedgerSpec = _list(LedgerSpec.MARKET)
	sheet.preview = func(id: int) -> LedgerSpec:
		var page := LedgerSpec.new(LedgerSpec.MARKET, [])
		page.initial_focus = id
		page.statement = TextRef.ui("ledger.price", [id])
		page.quotes.append(LedgerSpec.Line.new(TextRef.ui("ledger.goods"), &"goods", id, id, id))
		return page
	_ui.choose(sheet)
	await wait_process_frames(5)
	assert_eq(_view.current(), 1)
	assert_eq(_view._note.text, _ui.label(TextRef.ui("ledger.price", [1])))
	await _key(&"app_down")
	assert_eq(_view.current(), 3)
	assert_eq(_view._note.text, _ui.label(TextRef.ui("ledger.price", [3])))
	assert_true(_answers.is_empty())
	await _key(&"app_confirm")
	assert_eq(_answers[0].value, 3)
	for option: MenuOption in sheet.options:
		option.enabled = false
	_ui.choose(sheet)
	await wait_process_frames(5)
	assert_eq(_view.current(), -1)
	assert_null(_view.find_child("Table", true, false))
	await _key(&"app_confirm")
	assert_eq(_answers.size(), 1)
	await RealInput.press(self, _view.back_button())
	assert_true(_answers[1].cancelled)


func test_short_screen_scroll_keeps_footer_clear() -> void:
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [Rect2i(0, 0, 1280, 648), screen, true]
	)
	for id: StringName in [LedgerSpec.GOODS, LedgerSpec.MARKET]:
		_ui.choose(_list(id))
		for percent: int in [80, 100, 125, 150]:
			UiScale.configure(2.25, percent, Vector2(screen))
			UiScale.announce()
			await wait_process_frames(5)
			var scroll: ScrollContainer = (
				_view.find_child("Choices", true, false) as ScrollContainer
			)
			var paper: Control = _view.find_child("LedgerPaper", true, false) as Control
			var title: Control = _view.find_child("HdTitle", true, false) as Control
			var group: Rect2 = paper.get_global_rect().merge(title.get_global_rect())
			var safe: Rect2 = DisplayLayout.control_safe_rect(Vector2(screen))
			var margin: Vector2 = safe.size * 0.055
			assert_true(Rect2(safe.position + margin, safe.size - margin * 2).encloses(group))
			var back: Rect2 = _view.back_button().get_global_rect()
			assert_gte(back.size.y, 108.0)
			assert_gte(paper.get_global_rect().end.y - back.end.y, 22.0)
			assert_false(scroll.has_node(^"Rivets"))
			assert_true(scroll.get_v_scroll_bar().is_visible_in_tree())
			assert_eq(
				UiGeometry.violations(_view.back_button(), &"square", safe), PackedStringArray()
			)
			assert_lt(back.end.y, scroll.global_position.y)
			assert_gte(scroll.size.y, 3 * 108.0)
			assert_gte(_view.rows()[1].size.y, 108.0)
			assert_gte(scroll.size.y, 216.0)
			await RealInput.wheel(
				get_tree(), get_viewport(), scroll.get_global_rect().get_center(), false
			)
			assert_gt(scroll.scroll_vertical, 0)
			assert_true(_ui.active)
		await RealInput.press(self, _view.back_button())


func test_encounter_removes_mobile_tag_and_keeps_battle_answer() -> void:
	var view: SeaEncounterView = _ui.sea_encounter
	view.open_card({"name": "若昂", "flag": "portugal", "ships": []}, &"column", _ui.label)
	var menu := MenuSpec.make(SeaEncounterView.ENCOUNTER)
	menu.title = TextRef.ui("ledger.goods")
	for i: int in 3:
		menu.options.append(MenuOption.make(i, TextRef.ui("common.yes")))
	_ui.choose(menu)
	await wait_process_frames(5)
	assert_false(view.buttons[0].has_node(^"DefaultTag"))
	await RealInput.press(self, view.buttons[0])
	assert_eq(_answers[0].value, 0)
	assert_false(_answers[0].cancelled)
	view.close_card()
