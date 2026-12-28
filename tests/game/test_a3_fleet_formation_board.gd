# 验收：无（A3 ⑩ 舰队人事·队形变更一屏，定稿帧 17，界面新增；作答仍是槽号，“完成”答 FormationFlow.DONE）
extends GutTest

var host: GameUi
var art: ArtResolver
var window_size: Vector2i


func before_each() -> void:
	GameInputActions.register()
	window_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	get_window().size = window_size
	await get_tree().process_frame


## 四条船，已排 placed 条：待选的是其余各条（槽号 placed..3）。
func _panel(placed: int) -> FleetPanelSpec:
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	for slot: int in range(placed, 4):
		var name: TextRef = TextRef.ui("fleet.ship", ["船%d" % slot])
		options.append(MenuOption.make(slot, name))
		rows.append({"ship_type": 1, "name": name})
	var spec: FleetPanelSpec = FleetPanelSpec.make_panel(
		&"city.sidebar.formation.ship", options, FleetPanelSpec.FORMATION, rows
	)
	for slot: int in placed:
		spec.lineup.append({"ship_type": 1, "name": TextRef.ui("fleet.ship", ["船%d" % slot])})
	spec.places = 4
	spec.title = FormationFlow.message(218, [placed + 1])
	return spec


func _board() -> FleetFormationBoard:
	return A3Screens.of(host).fleet_formation


func _ask(spec: FleetPanelSpec, answers: Array[Choice]) -> void:
	var ask: Callable = func() -> void: answers.append(await host.choose(spec))
	ask.call()
	await wait_process_frames(2)


func test_panel_shows_waiting_ships_and_lineup_slots() -> void:
	var answers: Array[Choice] = []
	await _ask(_panel(1), answers)
	var board: FleetFormationBoard = _board()
	assert_true(board.visible, "队形变更一屏接管选船")
	assert_true(FleetPanelShell.open, "面板在场：港内压暗街景")
	assert_eq(board.cards().size(), 3, "待选三条")
	assert_eq(board.slots().size(), 4, "四个舰位")
	var first: Label = board.slots()[0].find_child("Name", true, false) as Label
	assert_string_contains(first.text, "船0", "已排的舰位写船名")
	var current: FleetFormationBoard.SlotFrame = board.slots()[1] as FleetFormationBoard.SlotFrame
	assert_eq(current.dash, FleetFormationBoard.DASH_GOLD, "当前舰位金虚线")
	var empty: FleetFormationBoard.SlotFrame = board.slots()[3] as FleetFormationBoard.SlotFrame
	assert_eq(empty.dash, FleetFormationBoard.DASH_BROWN, "空舰位棕虚线")
	assert_false(board.undo_button().disabled, "已排一条：可撤销")


func test_click_card_answers_slot_and_done_answers_done() -> void:
	var answers: Array[Choice] = []
	await _ask(_panel(0), answers)
	var board: FleetFormationBoard = _board()
	assert_eq(board.undo_button().text, host.label(TextRef.ui("common.back")))
	assert_true(await RealInput.click_control(get_tree(), board.cards()[2]))
	await wait_process_frames(1)
	assert_eq(answers.size(), 1)
	var picked: Choice = answers[0]
	assert_false(picked.cancelled)
	assert_eq(picked.value, 2, "点船卡回答它的槽号")
	assert_true(board.visible, "选了船先留着，等下一问")
	await _ask(_panel(1), answers)
	assert_true(await RealInput.click_control(get_tree(), board.done_button()))
	await wait_process_frames(1)
	assert_eq(answers.size(), 1)
	assert_true(board.asking())
	assert_true(await RealInput.click_control(get_tree(), board.stack.top().initial_focus))
	await wait_process_frames(1)
	var done: Choice = answers[1]
	assert_eq(done.value, FormationFlow.DONE, "“完成”回答 DONE")


func test_undo_cancels_and_stays_when_lineup_not_empty() -> void:
	var answers: Array[Choice] = []
	await _ask(_panel(2), answers)
	var board: FleetFormationBoard = _board()
	assert_true(await RealInput.click_control(get_tree(), board.undo_button()))
	await wait_process_frames(1)
	assert_eq(answers.size(), 1)
	var undo: Choice = answers[0]
	assert_true(undo.cancelled, "撤销上一条＝取消")
	assert_true(board.visible, "撤销后同一面板接着问")


func test_cancel_with_empty_lineup_hides_panel() -> void:
	var answers: Array[Choice] = []
	await _ask(_panel(0), answers)
	var board: FleetFormationBoard = _board()
	host.cancel()
	await wait_process_frames(1)
	assert_false(board.visible, "一艘没排就取消：收起（RC-291 直接回上一级）")


## 规则层直接发来 219 也要由同一张居中卡承接。
func _card_ask(replies: Array[Choice]) -> void:
	var question: TextRef = FormationFlow.message(219)
	var card: ConfirmCardSpec = ConfirmCardSpec.question(question)
	var confirm: Callable = func() -> void: replies.append(await host.choose(card))
	confirm.call()
	await wait_process_frames(3)


func test_confirm_card_over_dimmed_panel_yes_and_no() -> void:
	var answers: Array[Choice] = []
	await _ask(_panel(4), answers)
	var board: FleetFormationBoard = _board()
	assert_true(board.keeps_for(&"confirm"))
	assert_false(board.keeps_for(&"menu"))
	var replies: Array[Choice] = []
	await _card_ask(replies)
	var card := board.stack.top()
	assert_true(board.asking())
	assert_false(host.confirm_card.visible)
	assert_false(host._panel.visible)
	assert_almost_eq(board.stack.veil.color.a, 0.45, 0.001)
	assert_eq(board._panel.mouse_behavior_recursive, Control.MOUSE_BEHAVIOR_DISABLED)
	assert_eq(board._panel.focus_behavior_recursive, Control.FOCUS_BEHAVIOR_DISABLED)
	assert_eq(get_viewport().gui_get_focus_owner(), card.initial_focus)
	assert_almost_eq(
		card.get_global_rect().get_center(), board.stack._area().get_center(), Vector2.ONE
	)
	assert_true(await RealInput.click_control(get_tree(), card.initial_focus))
	await wait_process_frames(1)
	assert_eq(replies.size(), 1)
	assert_eq(replies[0].value, ConfirmCardSpec.YES)
	await _ask(_panel(4), answers)
	await _card_ask(replies)
	assert_true(
		await RealInput.click_control(
			get_tree(), board.stack.top().footer_bar.get_child(0) as Button
		)
	)
	await wait_process_frames(1)
	assert_eq(replies[1].value, ConfirmCardSpec.NO)


func test_confirm_shows_final_lineup() -> void:
	var answers: Array[Choice] = []
	await _ask(_panel(1), answers)
	var replies: Array[Choice] = []
	await _card_ask(replies)
	var card := _board().stack.top()
	assert_eq(card.heading.text, host.label(TextRef.ui("fleet.formation.confirm")))
	var grid := card.content_root.get_child(0)
	assert_eq(grid.get_child_count(), 4)
	for place: int in 4:
		var cell := grid.get_child(place)
		var label := cell.find_child("Name", true, false) as Label
		var slot := cell.find_child("Place", true, false) as Label
		assert_eq(label.text, host.label(TextRef.ui("fleet.ship", ["船%d" % place])))
		assert_eq(slot.text, host.label(TextRef.ui("fleet.formation.slot", [place + 1])))
	host.cancel()
	await wait_process_frames(1)


## 两列各有独立滚条和净沟槽。
func test_long_columns_have_scrollbars() -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_window().size = window
		UiScale.configure(1.0, 100, Vector2(window))
		await _long_columns(str(window))


func _long_columns(tag: String) -> void:
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	for slot: int in 8:
		var name: TextRef = TextRef.ui("fleet.ship", ["船%d" % slot])
		options.append(MenuOption.make(slot, name))
		rows.append({"ship_type": 1, "name": name})
	var spec: FleetPanelSpec = FleetPanelSpec.make_panel(
		&"city.sidebar.formation.ship", options, FleetPanelSpec.FORMATION, rows
	)
	spec.places = 8
	spec.title = FormationFlow.message(218, [1])
	var answers: Array[Choice] = []
	await _ask(spec, answers)
	await wait_process_frames(3)
	var board: FleetFormationBoard = _board()
	for name: String in ["WaitingScroll", "LineupScroll"]:
		var scroll: ScrollContainer = board.find_child(name, true, false) as ScrollContainer
		assert_not_null(scroll, name)
		var bar := scroll.get_v_scroll_bar()
		assert_true(bar.visible, tag)
		assert_eq(bar.value, 0.0)
		var lines: Array[Control] = board.slots().duplicate()
		for card: Button in board.cards():
			lines.append(card)
		var area: Rect2 = scroll.get_global_rect()
		for line: Control in lines:
			var box: Rect2 = line.get_global_rect()
			var shown: Rect2 = box.intersection(area)
			if shown.size.y <= 0.0:
				continue
			# 可视区里的每张船卡、每个舰位框都完整（不被行区截掉上下沿）。
			assert_true(
				box.position.y >= area.position.y - 0.5 and box.end.y <= area.end.y + 0.5,
				"%s %s 完整在行区内：%s ⊄ %s" % [tag, line.name, box, area]
			)
			assert_false(bar.get_global_rect().intersects(shown), tag)
		await RealInput.wheel(get_tree(), get_viewport(), area.get_center(), false)
		await wait_process_frames(2)
		assert_gt(bar.value, 0.0, tag)
		bar.value = bar.max_value
		await wait_process_frames(2)
		assert_almost_eq(bar.value, bar.max_value - bar.page, 1.0)
	assert_eq(answers.size(), 0, "滚动不选择船只")
	host.cancel()
	await wait_process_frames(2)


# RC-420：按下船卡与松开之间来了界面倍率通知（倍率也变了），这次点击照样作答。
func test_rc420_card_click_survives_scale_announce() -> void:
	var answers: Array[Choice] = []
	await _ask(_panel(0), answers)
	await ScaleClick.press_through_announce(self, _board().cards()[2], 125)
	await wait_process_frames(1)
	assert_eq(answers.size(), 1, "按着时来的倍率通知不吞点击")
	if not answers.is_empty():
		assert_eq(answers[0].value, 2)
