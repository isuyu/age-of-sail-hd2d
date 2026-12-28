# 验收：无（RC-458，问句并入页眉，150% 下与名单、纸外键位带互不遮挡）
extends HdReleaseTest

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const PERCENTS: Array[int] = [100, 125, 150]

var host: GameUi
var art: ArtResolver
var window_size: Vector2i


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	window_size = get_window().size
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()


func after_each() -> void:
	if is_instance_valid(host) and host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	get_window().size = window_size
	UiScale.configure(1.0, 100, Vector2(window_size))
	await get_tree().process_frame
	await super.after_each()


func _side() -> MenuSpec:
	var side: MenuSpec = MenuSpec.make(&"city.sidebar.menu27")
	for index: int in 6:
		side.options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	return side


func _ships() -> RosterPickSpec:
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	for uid: int in [2000, 2001, 2002]:
		options.append(MenuOption.make(uid, TextRef.ui("fleet.ship", ["船%d" % uid])))
		rows.append({"ship_type": 1, "sub": TextRef.ui("fleet.captain.vacant")})
	var spec: RosterPickSpec = RosterPickSpec.make_roster(
		&"fleet.captain.ship", options, RosterPickSpec.SHIP, rows
	)
	spec.side = _side()
	spec.side_value = 0
	spec.ask = TextRef.ui("fleet.captain.ask_ship")
	return spec


func _people(parent: RosterPickSpec) -> RosterPickSpec:
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	for id: int in [0, 5, 7]:
		options.append(MenuOption.make(id, TextRef.ui("fleet.hero")))
		rows.append({})
	var spec: RosterPickSpec = RosterPickSpec.make_roster(
		&"fleet.captain.person", options, RosterPickSpec.PERSON, rows
	)
	spec.side = parent.side
	spec.side_value = 0
	spec.parent = parent
	spec.parent_value = 2001
	spec.ask = TextRef.ui("fleet.captain.ask", ["白鸥号"])
	return spec


func test_header_and_external_hints_clear_rows_at_all_scales() -> void:
	for window: Vector2i in SIZES:
		get_window().size = window
		await get_tree().process_frame
		var viewport: Vector2 = get_viewport().get_visible_rect().size
		var safe: Rect2 = DisplayLayout.safe_rect(viewport).grow(0.5)
		for percent: int in PERCENTS:
			UiScale.configure(1.0, percent, viewport)
			for stage: int in 2:
				host = GameUi.new()
				add_child_autofree(host)
				host.text_service = TextService.load_from("res://content/text")
				var ships: RosterPickSpec = _ships()
				var menu: RosterPickSpec = ships if stage == 0 else _people(ships)
				var ui: GameUi = host
				var task: Callable = func() -> void: await ui.choose(menu)
				task.call()
				await wait_process_frames(4)
				var board: RosterBoard = A3Screens.of(ui).roster
				var tag: String = "%dx%d %d%% %s" % [window.x, window.y, percent, menu.id]
				var card := board.stack.top()
				assert_true(safe.encloses(card.get_global_rect()), tag)
				assert_null(board.find_child("AskBox", true, false))
				assert_false(
					card.heading.get_global_rect().intersects(card.scroll.get_global_rect()), tag
				)
				assert_false(TextFit.overflows(card.heading), tag)
				for device: StringName in [&"mouse", &"keyboard", &"controller"]:
					board._hints.set_device(device)
					await wait_process_frames(3)
					var strip := board._hints.get_global_rect()
					assert_true(safe.encloses(strip), tag)
					assert_gt(strip.position.y, card.get_global_rect().end.y, tag)
				host.release_for_quit()
				await wait_process_frames(2)


## B7：人事一屏自带提示条时，外层（HUD、设施）提示条整条收起，不两条并列；收起名单后外层复原。
func test_outer_hints_hide_while_board_owns_hints() -> void:
	get_window().size = Vector2i(1920, 1080)
	await get_tree().process_frame
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	UiScale.configure(1.0, 150, viewport)
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	var outer: HdKeyHints = HdKeyHints.new()
	add_child_autofree(outer)
	outer.show_hints({&"mouse": [["", "", "返回"]]})
	outer.fit(DisplayLayout.safe_rect(viewport), 1.0)
	var guard: HintGuard = HintGuard.new(outer, UiScreen.on_screen)
	add_child_autofree(guard)
	guard.settle(outer.position, 1.0)
	assert_false(outer.blocked, "名单未开：外层提示条照常")
	var ui: GameUi = host
	var menu: RosterPickSpec = _ships()
	var task: Callable = func() -> void: await ui.choose(menu)
	task.call()
	await wait_process_frames(4)
	var board: RosterBoard = A3Screens.of(ui).roster
	assert_true(board.owns_hints(), "名单自带提示条")
	guard.apply()
	assert_true(outer.blocked, "名单开着：外层提示条收起")
	assert_false(outer.visible, "外层提示条不显示")
	# 实机作答或返回走 submit：不留的整屏视图收起（release_for_quit 只管退出，不收视图）。
	host.submit(Choice.cancel())
	await wait_process_frames(2)
	guard.apply()
	assert_false(outer.blocked, "名单收起：外层提示条复原")
