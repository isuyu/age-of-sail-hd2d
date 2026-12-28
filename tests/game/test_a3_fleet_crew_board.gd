# 验收：无（A3 ⑩ 舰队人事·水手编组一屏，定稿帧 18，界面新增；作答仍是船 uid 与人数）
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


func _ships() -> FleetPanelSpec:
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	var crews: Array[Array] = [[42, 60], [45, 52], [18, 30]]
	for index: int in crews.size():
		var uid: int = 2000 + index
		var label: TextRef = TextRef.ui(
			"fleet.crew.ship_count",
			[TextRef.ui("fleet.ship", ["船%d" % uid]), crews[index][0], crews[index][1]]
		)
		options.append(MenuOption.make(uid, label))
		rows.append({"ship_type": 1, "crew": crews[index][0], "capacity": crews[index][1]})
	var spec: FleetPanelSpec = FleetPanelSpec.make_panel(
		&"fleet.crew.ship", options, FleetPanelSpec.CREW, rows
	)
	spec.title = TextRef.ui("fleet.crew.pool", [24])
	spec.pool = 24
	return spec


func _board() -> FleetCrewBoard:
	return A3Screens.of(host).fleet_crew


func test_pick_ship_then_confirm_refreshes_and_done_leaves() -> void:
	var answers: Array[Choice] = []
	var ask: Callable = func(menu: MenuSpec) -> void: answers.append(await host.choose(menu))
	ask.call(_ships())
	await wait_process_frames(2)
	var board: FleetCrewBoard = _board()
	assert_true(board.visible, "水手编组一屏接管选船")
	assert_true(FleetPanelShell.open, "面板在场：港内压暗街景、收起门牌提示（同确认卡）")
	assert_eq(board.cards().size(), 3)
	var note: Label = board.overview.subtitle
	assert_string_contains(note.text, "24", "页眉写待分配人数")
	board._pick(1)
	await wait_process_frames(2)
	assert_eq(answers.size(), 1)
	assert_eq(answers[0].value, 2001, "选船作答是船 uid")
	assert_true(board.visible, "选了船留在画面上等人数")
	assert_true(board.wants_number())
	var number: FleetNumberSpec = A3Screens.of(host).number_spec(
		TextRef.ui("fleet.crew.count"), 0, 52
	)
	assert_not_null(number, "人数题改由本屏就地作答")
	ask.call(number)
	await wait_process_frames(2)
	assert_eq(board.stack.depth(), 2)
	assert_eq(board.overview.mouse_behavior_recursive, Control.MOUSE_BEHAVIOR_DISABLED)
	assert_eq(board.value(), 45, "滑条从这条船现有人数起")
	board._step(1)
	assert_eq(board.value(), 46)
	assert_eq(board.pool_now(), 23, "待分配按滑条预算")
	board._step(10)
	assert_eq(board.value(), 52, "不超过上限")
	await RealInput.press(self, board.shell.done_button())
	assert_eq(answers.size(), 2)
	assert_eq(answers[1].value, 52)
	var fresh := _ships()
	fresh.pool = 17
	fresh.rows[1].crew = 52
	ask.call(fresh)
	await wait_process_frames(4)
	assert_eq(board.stack.depth(), 1)
	assert_true(board.cards()[1].has_focus())
	assert_string_contains(board.overview.subtitle.text, "17")
	assert_string_contains((board.cards()[1].find_child("Count", true, false) as Label).text, "52")
	await RealInput.press(self, board.shell.done_button())
	assert_eq(answers.size(), 3)
	assert_true(answers[2].cancelled)
	assert_false(FleetPanelShell.open)


func test_overview_has_one_primary_and_no_inline_steps() -> void:
	host.choose(_ships())
	await wait_process_frames(3)
	var board := _board()
	assert_null(board.find_child("Steps", true, false))
	assert_eq(board.overview.footer_bar.get_child_count(), 1)
	assert_true(
		board.overview.get_global_rect().encloses(board.shell.done_button().get_global_rect())
	)
	assert_eq(board.overview.scale, Vector2.ONE)
	assert_eq(board.overview.heading.text, "水手编组")
	assert_not_null(board.overview.close_button)
	for row in board.cards():
		assert_gte(row.size.y, UiScale.target())
		assert_not_null(row.find_child("Minimum", true, false))


func test_selected_card_is_gold_without_triangle() -> void:
	var ask: Callable = func(menu: MenuSpec) -> void: await host.choose(menu)
	ask.call(_ships())
	await wait_process_frames(2)
	var board: FleetCrewBoard = _board()
	board._set_focus(1)
	var picked: StyleBox = board.cards()[1].get_theme_stylebox(&"normal")
	var plain: StyleBox = board.cards()[0].get_theme_stylebox(&"normal")
	assert_true(picked is HdSurface and plain is HdSurface)
	assert_eq((picked as HdSurface).marker, UiScale.ui_px(3))
	assert_eq((plain as HdSurface).marker, 0)


func test_maximum_preview_and_close_cancel_only_the_amount() -> void:
	var answers: Array[Choice] = []
	host.answered.connect(func(answer: Choice) -> void: answers.append(answer))
	host.choose(_ships())
	await wait_process_frames(3)
	var board := _board()
	await RealInput.press(self, board.cards()[0])
	host.choose(FleetNumberSpec.make_number(TextRef.ui("fleet.crew.count"), 0, 60, 0))
	await wait_process_frames(4)
	assert_true(board._slider.get_theme_stylebox(&"slider") is StyleBoxTexture)
	await RealInput.press(self, board.stack.top().find_child("Maximum", true, false) as Button)
	assert_eq(board.value(), 60)
	assert_eq(board.pool_now(), 6)
	await RealInput.press(self, board.stack.top().close_button)
	assert_true(answers[1].cancelled)
	host.choose(_ships())
	await wait_process_frames(4)
	assert_eq(board.pool_now(), 24)
	assert_true(board.cards()[0].has_focus())


func test_cards_use_small_lineart() -> void:
	ShipArt.overrides[1] = PlaceholderTexture2D.new()
	ShipArt.small_overrides[1] = PlaceholderTexture2D.new()
	var ask: Callable = func(menu: MenuSpec) -> void: await host.choose(menu)
	ask.call(_ships())
	await wait_process_frames(2)
	var board: FleetCrewBoard = _board()
	board._set_focus(1)
	await wait_process_frames(1)
	var small: TextureRect = board.cards()[0].find_child("Ship", true, false) as TextureRect
	assert_eq(small.texture, ShipArt.small_overrides[1], "船卡用 :lineart_small")
	ShipArt.overrides.clear()
	ShipArt.small_overrides.clear()


# RC-420：按下船卡与松开之间来了界面倍率通知（倍率也变了），这次点击照样作答。
func test_rc420_ship_card_click_survives_scale_announce() -> void:
	var answers: Array[Choice] = []
	var ask: Callable = func(menu: MenuSpec) -> void: answers.append(await host.choose(menu))
	ask.call(_ships())
	await wait_process_frames(2)
	await ScaleClick.press_through_announce(self, _board().cards()[1], 125)
	await wait_process_frames(2)
	assert_eq(answers.size(), 1, "按着时来的倍率通知不吞点击")
	if not answers.is_empty():
		assert_eq(answers[0].value, 2001)
