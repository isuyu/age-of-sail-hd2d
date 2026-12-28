# 验收：无（A3 ⑩ 舰队人事·积载分配一屏，定稿帧 19，界面新增；作答仍是 CargoBoardSpec 的 tab、set_amount、load_all）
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


## 两条船（uid 10、11）；当前船第 ship 条。暂存：胡椒 12、葡萄酒 6；船 10 上有葡萄酒 15、淡水 30。
func _spec(ship: int = 0, pooled: bool = true) -> CargoBoardSpec:
	var spec: CargoBoardSpec = CargoBoardSpec.new()
	spec.id = &"shipyard.cargo.ship"
	var pepper: Dictionary = {
		"kind": &"goods", "goods_id": 1, "amount": 0, "limit": 12, "pending": 12 if pooled else 0
	}
	var wine: Dictionary = {
		"kind": &"goods", "goods_id": 2, "amount": 15, "limit": 21, "pending": 6 if pooled else 0
	}
	var water: Dictionary = {
		"kind": &"water", "goods_id": -1, "amount": 30, "limit": 30, "pending": 0
	}
	var pool: Array = (
		[
			{"kind": &"goods", "goods_id": 1, "amount": 12},
			{"kind": &"goods", "goods_id": 2, "amount": 6}
		]
		if pooled
		else []
	)
	spec.board = {
		"pool": pool,
		"ships":
		[
			{"uid": 10, "rows": [pepper, wine, water], "used": 108, "capacity": 140},
			{"uid": 11, "rows": [pepper, wine], "used": 40, "capacity": 80},
		],
	}
	spec.ship = ship
	for uid: int in [10, 11]:
		spec.options.append(MenuOption.make(uid, TextRef.ui("fleet.ship", ["船%d" % uid])))
		spec.rows.append({"ship_type": 1})
		spec.ship_names.append(TextRef.ui("fleet.ship", ["船%d" % uid]))
	for item: String in ["胡椒", "葡萄酒", "淡水"]:
		spec.item_names.append(TextRef.ui("fleet.ship", [item]))
	return spec


func _board() -> FleetCargoBoard:
	return A3Screens.of(host).fleet_cargo


func _ask(spec: CargoBoardSpec, answers: Array[Choice]) -> void:
	var ask: Callable = func() -> void: answers.append(await host.choose(spec))
	ask.call()
	await wait_process_frames(2)


func test_board_takes_cargo_spec_not_pick_list() -> void:
	var answers: Array[Choice] = []
	await _ask(_spec(), answers)
	var board: FleetCargoBoard = _board()
	assert_true(board.visible, "积载一屏接管")
	assert_false(A3Screens.of(host).pick_list.visible, "名单屏不接")
	assert_false(host._panel.visible, "不弹通用菜单")
	assert_eq(board.cards().size(), 2, "每条船一张船卡")
	assert_eq(board.rows().size(), 3)
	assert_null(board.step_box())
	assert_true(
		board.overview.get_global_rect().encloses(board.shell.done_button().get_global_rect())
	)
	assert_eq(board.overview.scale, Vector2.ONE)
	assert_not_null(board.overview.close_button)
	for row in board.rows():
		assert_true(row.find_children("*", "Button", true, false).is_empty())
		assert_true(row.find_children("*", "LineEdit", true, false).is_empty())
		assert_gte(row.size.y, UiScale.target())


func _open(index: int) -> void:
	var board := _board()
	await RealInput.press(self, board.rows()[index])
	await wait_process_frames(3)
	assert_eq(board.stack.depth(), 2)
	assert_not_null(board.step_box())
	assert_eq(board.overview.mouse_behavior_recursive, Control.MOUSE_BEHAVIOR_DISABLED)


func test_load_and_unload_answer_set_amount() -> void:
	var answers: Array[Choice] = []
	await _ask(_spec(), answers)
	var board := _board()
	await _open(0)
	await RealInput.press(self, board.stack.top().find_child("Maximum", true, false) as Button)
	assert_eq(board.value(), 12)
	assert_string_contains(
		(board.stack.top().find_child("Used", true, false) as Label).text, "120 / 140"
	)
	assert_true(answers.is_empty())
	await RealInput.press(self, board.shell.done_button())
	assert_eq(CargoBoardSpec.command(answers[0]), CargoBoardSpec.Command.SET)
	assert_eq(CargoBoardSpec.numbers(answers[0]), [0, 12] as Array[int])
	await _ask(_spec(), answers)
	assert_eq(board.stack.depth(), 1)
	await _open(1)
	assert_eq(board.value(), 15)
	await RealInput.press(self, board.stack.top().find_child("Empty", true, false) as Button)
	assert_eq(board.value(), 0)
	await RealInput.press(self, board.shell.done_button())
	assert_eq(CargoBoardSpec.numbers(answers[1]), [1, 0] as Array[int])
	await _ask(_spec(), answers)
	assert_true(board.rows()[1].has_focus())


func test_cancel_discards_preview_and_submit_uses_entered_total() -> void:
	var answers: Array[Choice] = []
	await _ask(_spec(), answers)
	var board := _board()
	await _open(1)
	board._step(-10)
	assert_eq(board.value(), 5)
	await RealInput.press(self, board.stack.top().close_button)
	assert_true(answers.is_empty())
	assert_eq(board.stack.depth(), 1)
	assert_true(board.rows()[1].has_focus())
	await _open(1)
	assert_eq(board.value(), 15)
	board.step_box().text = "9"
	board.step_box().text_changed.emit("9")
	assert_eq(board.value(), 9)
	await RealInput.press(self, board.shell.done_button())
	assert_eq(CargoBoardSpec.numbers(answers[0]), [1, 9] as Array[int])


func test_ship_card_answers_tab_and_load_all() -> void:
	var answers: Array[Choice] = []
	await _ask(_spec(), answers)
	var board: FleetCargoBoard = _board()
	assert_true(await RealInput.click_control(get_tree(), board.cards()[1]))
	await wait_process_frames(1)
	var tab: Choice = answers[0]
	assert_eq(CargoBoardSpec.command(tab), CargoBoardSpec.Command.TAB)
	assert_eq(CargoBoardSpec.numbers(tab), [1] as Array[int])
	await _ask(_spec(1), answers)
	assert_eq(board.rows().size(), 2, "换船后表换成这条船的行")
	assert_true(await RealInput.click_control(get_tree(), board.load_all_button()))
	await wait_process_frames(1)
	var all: Choice = answers[1]
	assert_eq(CargoBoardSpec.command(all), CargoBoardSpec.Command.LOAD_ALL)


func test_empty_pool_and_full_hold() -> void:
	var answers: Array[Choice] = []
	var menu := _spec(0, false)
	var data: Dictionary = menu.board.ships[0].rows[0]
	data.limit = -1
	await _ask(menu, answers)
	var board := _board()
	assert_true(board.load_all_button().disabled)
	await _open(0)
	assert_true(board.shell.done_button().disabled)
	board._confirm()
	assert_true(answers.is_empty())
	await RealInput.press(self, board.stack.top().close_button)
	await RealInput.press(self, board.shell.done_button())
	assert_true(answers[0].cancelled)
	assert_true(board.visible)
	host.choose(ConfirmCardSpec.question(TextRef.ui("shipyard.confirm", [0xdb])))
	await wait_process_frames(3)
	assert_true(host.confirm_card.visible)
	await RealInput.press(self, host.confirm_card._no)
	await _ask(menu, answers)
	assert_eq(board.stack.depth(), 1)


func test_rc420_load_click_survives_scale_announce() -> void:
	var answers: Array[Choice] = []
	await _ask(_spec(), answers)
	await _open(0)
	_board()._step(10)
	await ScaleClick.press_through_announce(self, _board().shell.done_button(), 125)
	await wait_process_frames(2)
	assert_eq(answers.size(), 1)
	assert_eq(CargoBoardSpec.numbers(answers[0]), [0, 10] as Array[int])


func _long_spec(ship: int = 0) -> CargoBoardSpec:
	var spec: CargoBoardSpec = _spec(ship)
	var ships: Array = spec.board["ships"]
	for ship_index: int in 2:
		var entry: Dictionary = ships[ship_index]
		var rows: Array = entry["rows"]
		if rows.size() < 3:
			rows.append({"kind": &"water", "goods_id": -1, "amount": 30, "limit": 30, "pending": 0})
		for extra: int in 6:
			rows.append(
				{"kind": &"goods", "goods_id": 10 + extra, "amount": 2, "limit": 10, "pending": 4}
			)
	for extra: int in 6:
		spec.item_names.append(TextRef.ui("fleet.ship", ["货%d" % extra]))
	for uid: int in [12, 13, 14]:
		ships.append({"uid": uid, "rows": [], "used": 0, "capacity": 50})
		spec.options.append(MenuOption.make(uid, TextRef.ui("fleet.ship", ["船%d" % uid])))
		spec.rows.append({"ship_type": 1})
		spec.ship_names.append(TextRef.ui("fleet.ship", ["船%d" % uid]))
	return spec


func test_wheel_and_hover_do_not_pick_or_commit() -> void:
	var answers: Array[Choice] = []
	await _ask(_long_spec(), answers)
	var board := _board()
	var point := board.rows()[1].get_global_rect().get_center()
	await RealInput.move(get_tree(), get_viewport(), point)
	await RealInput.wheel(get_tree(), get_viewport(), point, false)
	assert_true(answers.is_empty())
	assert_eq(board.focus_row(), 0)
	assert_gt(board.overview.scroll.scroll_vertical, 0)
	await _open(3)
	var offset := board.overview.scroll.scroll_vertical
	await RealInput.wheel(get_tree(), get_viewport(), Vector2(5, 5), false)
	assert_eq(board.overview.scroll.scroll_vertical, offset)
	await RealInput.click(get_tree(), get_viewport(), Vector2(5, 5), MOUSE_BUTTON_RIGHT)
	assert_eq(board.stack.depth(), 1)
	assert_true(answers.is_empty())
	assert_eq(board.overview.scroll.scroll_vertical, offset)


func test_keyboard_and_dpad_scroll_focused_row_into_view() -> void:
	var answers: Array[Choice] = []
	await _ask(_long_spec(), answers)
	await wait_process_frames(3)
	var board: FleetCargoBoard = _board()
	var scroll: ScrollContainer = board.find_child("RowScroll", true, false) as ScrollContainer
	for step_i: int in 8:
		var ev: InputEventAction = InputEventAction.new()
		ev.action = &"app_down"
		ev.pressed = true
		assert_true(board.handle_input(ev))
	await wait_process_frames(2)
	assert_eq(board.focus_row(), 8)
	assert_gt(scroll.scroll_vertical, 0, "键盘下移把屏外焦点行滚入视野")
	var view_rect: Rect2 = scroll.get_global_rect()
	var box_rect: Rect2 = board.rows()[board.focus_row()].get_global_rect()
	assert_true(
		(
			box_rect.position.y >= view_rect.position.y - 1.0
			and box_rect.end.y <= view_rect.end.y + 1.0
		),
		"下移后货物行落在滚动可视区内"
	)
	# 用手柄十字键回到首行，滚动区跟着滚回顶部。
	for step_i: int in 8:
		var pad: InputEventJoypadButton = InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_DPAD_UP
		pad.pressed = true
		assert_true(board.handle_input(pad))
	await wait_process_frames(2)
	assert_eq(board.focus_row(), 0)
	assert_eq(scroll.scroll_vertical, 0, "手柄上移回首行时滚回顶部")
	box_rect = board.rows()[board.focus_row()].get_global_rect()
	assert_true(
		(
			box_rect.position.y >= view_rect.position.y - 1.0
			and box_rect.end.y <= view_rect.end.y + 1.0
		),
		"回顶后首行货物行可见"
	)
	host.cancel()
	await wait_process_frames(1)


func _assert_row_in_scroll(board: FleetCargoBoard, tag: String) -> void:
	var scroll: ScrollContainer = board.find_child("RowScroll", true, false) as ScrollContainer
	var view_rect: Rect2 = scroll.get_global_rect()
	var box_rect: Rect2 = board.rows()[board.focus_row()].get_global_rect()
	assert_true(
		(
			box_rect.position.y >= view_rect.position.y - 1.0
			and box_rect.end.y <= view_rect.end.y + 1.0
		),
		tag
	)


## Astra 二审 P1：切船必须回到顶部且首行货物行可见，同船刷新则保留滚动偏移。
func test_switch_ship_resets_scroll_to_top_while_same_ship_keeps_scroll() -> void:
	get_window().size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	var answers: Array[Choice] = []
	await _ask(_long_spec(0), answers)
	await wait_process_frames(3)
	var board: FleetCargoBoard = _board()
	var scroll: ScrollContainer = board.find_child("RowScroll", true, false) as ScrollContainer
	scroll.scroll_vertical = ceili(scroll.get_v_scroll_bar().max_value)
	await wait_process_frames(2)
	var scrolled: int = scroll.scroll_vertical
	assert_gt(scrolled, 0, "船 0 向下翻页产生滚动偏移")
	# 同船提交一次装货动作并刷新，保留原有滚动偏移。
	assert_true(await RealInput.click_control(get_tree(), board.load_all_button()))
	await wait_process_frames(1)
	assert_eq(answers.size(), 1)
	assert_eq(CargoBoardSpec.command(answers[0]), CargoBoardSpec.Command.LOAD_ALL)
	await _ask(_long_spec(0), answers)
	await wait_process_frames(3)
	scroll = board.find_child("RowScroll", true, false) as ScrollContainer
	assert_eq(scroll.scroll_vertical, scrolled, "同船刷新保留原有滚动偏移")
	# 真实点击第 2 张船卡切到船 1，偏移必须归零且首行货物行可见。
	assert_true(await RealInput.click_control(get_tree(), board.cards()[1]))
	await wait_process_frames(1)
	assert_eq(answers.size(), 2)
	assert_eq(CargoBoardSpec.command(answers[1]), CargoBoardSpec.Command.TAB)
	assert_eq(CargoBoardSpec.numbers(answers[1]), [1] as Array[int])
	await _ask(_long_spec(1), answers)
	await wait_process_frames(3)
	scroll = board.find_child("RowScroll", true, false) as ScrollContainer
	assert_eq(board.focus_row(), 0, "切船后逻辑焦点回首行")
	assert_eq(scroll.scroll_vertical, 0, "点击船卡切船后滚动偏移归零")
	_assert_row_in_scroll(board, "点击切船后新船首行货物行可见")
	# 船 1 翻页到底后用 PageUp 切回船 0，同样归零且可见。
	scroll.scroll_vertical = ceili(scroll.get_v_scroll_bar().max_value)
	await wait_process_frames(2)
	assert_gt(scroll.scroll_vertical, 0, "船 1 向下翻页成功")
	var page_up: InputEventAction = InputEventAction.new()
	page_up.action = &"app_page_up"
	page_up.pressed = true
	assert_true(board.handle_input(page_up))
	await wait_process_frames(1)
	assert_eq(answers.size(), 3)
	assert_eq(CargoBoardSpec.command(answers[2]), CargoBoardSpec.Command.TAB)
	assert_eq(CargoBoardSpec.numbers(answers[2]), [0] as Array[int])
	await _ask(_long_spec(0), answers)
	await wait_process_frames(3)
	scroll = board.find_child("RowScroll", true, false) as ScrollContainer
	assert_eq(board.focus_row(), 0, "PageUp 切船后逻辑焦点回首行")
	assert_eq(scroll.scroll_vertical, 0, "PageUp 切船后滚动偏移归零")
	_assert_row_in_scroll(board, "PageUp 切船后新船首行货物行可见")
	# 船 0 翻页到底后用 PageDown 切到船 1，同样归零且可见。
	scroll.scroll_vertical = ceili(scroll.get_v_scroll_bar().max_value)
	await wait_process_frames(2)
	assert_gt(scroll.scroll_vertical, 0, "船 0 再次向下翻页成功")
	var page_down: InputEventAction = InputEventAction.new()
	page_down.action = &"app_page_down"
	page_down.pressed = true
	assert_true(board.handle_input(page_down))
	await wait_process_frames(1)
	assert_eq(answers.size(), 4)
	assert_eq(CargoBoardSpec.command(answers[3]), CargoBoardSpec.Command.TAB)
	assert_eq(CargoBoardSpec.numbers(answers[3]), [1] as Array[int])
	await _ask(_long_spec(1), answers)
	await wait_process_frames(3)
	scroll = board.find_child("RowScroll", true, false) as ScrollContainer
	assert_eq(board.focus_row(), 0, "PageDown 切船后逻辑焦点回首行")
	assert_eq(scroll.scroll_vertical, 0, "PageDown 切船后滚动偏移归零")
	_assert_row_in_scroll(board, "PageDown 切船后新船首行货物行可见")
	host.cancel()
	await wait_process_frames(1)


## Astra 二审 P2：同船切换 100%→150%→100% 时，底行／中段可见焦点不离屏；用户主动滚离焦点时不强行拉回；
## 冻结确认态重排仍保留偏移且滚条不可点击。
func test_rescale_keeps_visible_focus_row_in_view_and_respects_user_scroll() -> void:
	get_window().size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	var answers: Array[Choice] = []
	await _ask(_long_spec(0), answers)
	await wait_process_frames(3)
	var board: FleetCargoBoard = _board()
	# 1. 键盘移到底行（第 8 行），切 150% 再回 100%，底行货物行持续可见且贴底。
	for step_i: int in 8:
		var down: InputEventAction = InputEventAction.new()
		down.action = &"app_down"
		down.pressed = true
		assert_true(board.handle_input(down))
	await wait_process_frames(2)
	assert_eq(board.focus_row(), 8)
	_assert_row_in_scroll(board, "100% 底行货物行初始可见")
	for percent: int in [150, 100]:
		UiScale.configure(1.0, percent, Vector2(1920, 1080))
		UiScale.announce()
		await wait_process_frames(5)
		var scroll: ScrollContainer = board.find_child("RowScroll", true, false) as ScrollContainer
		assert_eq(board.focus_row(), 8, "%d%% 底行焦点保持" % percent)
		assert_almost_eq(
			scroll.get_v_scroll_bar().value,
			scroll.get_v_scroll_bar().max_value - scroll.get_v_scroll_bar().page,
			1.0,
			"%d%% 底行保持贴底" % percent
		)
		_assert_row_in_scroll(board, "%d%% 变倍率后底行货物行仍可见" % percent)
	# 2. 移到中段（第 5 行），切 150% 再回 100%，中段焦点持续可见。
	for step_i: int in 3:
		var up: InputEventAction = InputEventAction.new()
		up.action = &"app_up"
		up.pressed = true
		assert_true(board.handle_input(up))
	await wait_process_frames(2)
	assert_eq(board.focus_row(), 5)
	for percent: int in [150, 100]:
		UiScale.configure(1.0, percent, Vector2(1920, 1080))
		UiScale.announce()
		await wait_process_frames(5)
		assert_eq(board.focus_row(), 5, "%d%% 中段焦点保持" % percent)
		_assert_row_in_scroll(board, "%d%% 变倍率后中段货物行仍可见" % percent)
	# 3. 焦点在首行，用户点向下滚条滚离焦点后变倍率，不得强行拉回首行。
	for step_i: int in 5:
		var up_top: InputEventAction = InputEventAction.new()
		up_top.action = &"app_up"
		up_top.pressed = true
		assert_true(board.handle_input(up_top))
	await wait_process_frames(2)
	assert_eq(board.focus_row(), 0)
	var scroll_now: ScrollContainer = board.find_child("RowScroll", true, false) as ScrollContainer
	scroll_now.scroll_vertical = ceili(scroll_now.get_v_scroll_bar().max_value)
	await wait_process_frames(2)
	assert_gt(scroll_now.scroll_vertical, 0, "用户主动滚离首行")
	UiScale.configure(1.0, 150, Vector2(1920, 1080))
	UiScale.announce()
	await wait_process_frames(5)
	scroll_now = board.find_child("RowScroll", true, false) as ScrollContainer
	assert_eq(board.focus_row(), 0, "变倍率不改变首行焦点")
	assert_gt(scroll_now.scroll_vertical, 0, "用户滚离首行后变倍率不得强行拉回顶部")
	assert_almost_eq(
		scroll_now.get_v_scroll_bar().value,
		scroll_now.get_v_scroll_bar().max_value - scroll_now.get_v_scroll_bar().page,
		1.0,
		"用户滚到底后 150% 仍保持贴底"
	)
	# 4. 冻结确认期间变回 100%，保持偏移且滚条冻结不可点。
	assert_true(await RealInput.click_control(get_tree(), board.shell.done_button()))
	await wait_process_frames(1)
	var replies: Array[Choice] = []
	var ask_discard: Callable = func() -> void:
		var card: ConfirmCardSpec = ConfirmCardSpec.question(TextRef.ui("shipyard.confirm", [0xd3]))
		replies.append(await host.choose(card))
	ask_discard.call()
	await wait_process_frames(3)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	UiScale.announce()
	await wait_process_frames(5)
	scroll_now = board.find_child("RowScroll", true, false) as ScrollContainer
	assert_gt(scroll_now.scroll_vertical, 0, "冻结态变倍率保留滚动偏移")
	assert_eq(
		scroll_now.get_mouse_filter_with_override(), Control.MOUSE_FILTER_IGNORE, "冻结态变倍率后上滚条仍不可点"
	)
	assert_eq(
		scroll_now.get_v_scroll_bar().get_mouse_filter_with_override(),
		Control.MOUSE_FILTER_IGNORE,
		"冻结态变倍率后下滚条仍不可点"
	)
	host.cancel()
	await wait_process_frames(1)


func test_discard_lists_quantities_and_reject_restores_the_focused_row() -> void:
	var answers: Array[Choice] = []
	await _ask(_long_spec(), answers)
	var board := _board()
	board._set_focus(8)
	await wait_process_frames(3)
	var offset := board.overview.scroll.scroll_vertical
	assert_gt(offset, 0)
	for result: int in [0, -1, 1]:
		await RealInput.press(self, board.shell.done_button())
		assert_true(answers[-1].cancelled)
		var replies: Array[Choice] = []
		var ask := func() -> void:
			replies.append(
				await host.choose(ConfirmCardSpec.question(TextRef.ui("shipyard.confirm", [0xd3])))
			)
		ask.call()
		await wait_process_frames(4)
		assert_eq(board.stack.depth(), 2)
		assert_false(host.confirm_card.visible)
		assert_eq(board.stack.top().name, &"Discard")
		assert_true((board.stack.top().footer_bar.get_node("No") as Button).has_focus())
		var loss := board.stack.top().find_child("Loss0", true, false) as Label
		assert_string_contains(loss.text, "胡椒")
		assert_string_contains(loss.text, "12")
		assert_eq(board.overview.get_mouse_filter_with_override(), Control.MOUSE_FILTER_IGNORE)
		await RealInput.click(get_tree(), get_viewport(), Vector2(10, 10))
		assert_true(replies.is_empty())
		if result < 0:
			await RealInput.press(self, board.stack.top().close_button)
			assert_true(replies[0].cancelled)
		else:
			await RealInput.press(
				self,
				board.stack.top().footer_bar.get_node("No" if result == 0 else "Yes") as Button
			)
			assert_eq(replies[0].value, result)
		assert_eq(replies.size(), 1)
		assert_false(board.visible)
		if result != 1:
			await _ask(_long_spec(), answers)
			await wait_process_frames(3)
			assert_eq(board.focus_row(), 8)
			assert_eq(board.overview.scroll.scroll_vertical, offset)
	assert_false(FleetPanelShell.open)
	await _ask(_long_spec(), answers)
	assert_eq(board.focus_row(), 0)
	assert_eq(board.overview.scroll.scroll_vertical, 0)


func test_move_follows_goods_key_when_order_changes() -> void:
	var answers: Array[Choice] = []
	await _ask(_spec(), answers)
	await _open(1)
	var board := _board()
	board._step(-1)
	await RealInput.press(self, board.shell.done_button())
	var fresh := _spec()
	var rows: Array = fresh.board.ships[0].rows
	rows.push_front(rows.pop_at(1))
	fresh.item_names.push_front(fresh.item_names.pop_at(1))
	await _ask(fresh, answers)
	await wait_process_frames(3)
	assert_true(board.rows()[0].has_focus())
	assert_eq(board.focus_row(), 0)
	assert_eq(CargoBoardSpec.numbers(answers[0]), [1, 14] as Array[int])
