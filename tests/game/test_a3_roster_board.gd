# 验收：无（A3 ⑩ 人事一屏，定稿帧 16，界面新增；作答仍是船 uid、人物 id）
extends HdReleaseTest

## 墨线退回路径用的船型号：数据与美术索引里都没有，保证取不到小尺寸线稿。
const NO_SMALL_TYPE: int = 9999

var host: GameUi
var art: ArtResolver
var window_size: Vector2i


func before_each() -> void:
	await super.before_each()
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
	await super.after_each()


func _side() -> MenuSpec:
	var side: MenuSpec = MenuSpec.make(&"city.sidebar.menu27")
	for index: int in 6:
		side.options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	return side


func _ships(ship_type: int = 1) -> RosterPickSpec:
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	for uid: int in [2000, 2001, 2002]:
		options.append(MenuOption.make(uid, TextRef.ui("fleet.ship", ["船%d" % uid])))
		rows.append({"ship_type": ship_type, "sub": TextRef.ui("fleet.captain.vacant")})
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
		rows.append({"tag": TextRef.ui("fleet.post.vacant")} if id == 5 else {})
	var spec: RosterPickSpec = RosterPickSpec.make_roster(
		&"fleet.captain.person", options, RosterPickSpec.PERSON, rows
	)
	spec.side = parent.side
	spec.side_value = 0
	spec.parent = parent
	spec.parent_value = 2001
	spec.ask = TextRef.ui("fleet.captain.ask", ["白鸥号"])
	return spec


func _open(menu: MenuSpec, answer: Array) -> RosterBoard:
	var ui: GameUi = host
	var ask: Callable = func() -> void: answer.append(await ui.choose(menu))
	ask.call()
	await wait_process_frames(3)
	return A3Screens.of(ui).roster


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = pressed
		Input.parse_input_event(key)
		await wait_process_frames(2)


func test_ship_stage_is_one_overview_without_ask() -> void:
	var answer: Array = []
	var board := await _open(_ships(), answer)
	assert_true(board.visible)
	assert_eq(board.stack.depth(), 1)
	assert_not_null(board.stack.top().close_button)
	assert_null(board.find_child("AskBox", true, false))
	assert_null(board.find_child("Side", true, false))
	assert_eq(board.rows().size(), 3)
	assert_not_null(board.rows()[0].find_child("Ship", true, false))


func test_keys_move_and_submit_ship_uid() -> void:
	var answer: Array = []
	var board: RosterBoard = await _open(_ships(), answer)
	await _key(KEY_DOWN)
	assert_eq(board.current(), 1)
	await _key(KEY_ENTER)
	assert_eq(answer.size(), 1)
	var choice: Choice = answer[0]
	assert_eq(choice.value, 2001, "交回船 uid")


func test_person_stage_keeps_ship_column_with_choice() -> void:
	var answer: Array = []
	var board: RosterBoard = await _open(_people(_ships()), answer)
	assert_eq(board.stack.depth(), 2)
	var parent := board.stack.get_node("Overview") as HdOverlayCard
	var chosen := parent.find_child("Row1", true, false) as HdListRow
	assert_true(chosen.selected, "刚选的船金底")
	assert_eq(board.rows().size(), 3, "键盘焦点只在选人一栏")
	assert_string_contains(board.stack.top().heading.text, "白鸥号")
	assert_not_null(board.rows()[1].find_child("Tag", true, false), "现任纸签")
	assert_null(board.rows()[0].find_child("Tag", true, false), "没职务不挂签")
	await RealInput.press(self, board.rows()[2])
	var choice: Choice = answer[0]
	assert_eq(choice.value, 7, "点一行即选定，交回人物 id")


func test_cancel_goes_back() -> void:
	var answer: Array = []
	await _open(_ships(), answer)
	await _key(KEY_ESCAPE)
	var choice: Choice = answer[0]
	assert_true(choice.cancelled)


func test_top_bar_reads_port_and_personnel_then_restores() -> void:
	var hud: GameHud = GameHud.new()
	add_child_autofree(hud)
	hud.set_skin(Theme.new(), HdMenuLayout.art)
	hud.set_status("里斯本", ["1000 金币"])
	hud.set_goal(host.label, TextRef.ui("archive.total", [130]))
	hud.city_menu.busy = func() -> bool: return host.active
	hud.set_phase(GameFlow.Phase.PORT)
	await wait_process_frames(2)
	await RealInput.press(self, hud.city_menu.button)
	assert_true(hud.command_panel.is_visible_in_tree(), "打开人事前根层命令列已展开")
	var answer: Array = []
	await _open(_ships(), answer)
	assert_string_contains(hud.overlay_title, "人事", "顶栏写“港名－人事”")
	assert_false(hud.goal_strip.visible, "目标条收起")
	assert_false(hud.command_panel.visible, "根层命令列收起")
	await _key(KEY_ESCAPE)
	await wait_process_frames(2)
	assert_eq(hud.overlay_title, "", "一屏收起后顶栏恢复港名")
	assert_true(hud.command_panel.visible, "根层命令列恢复")


func test_focused_row_draws_gold_not_outline() -> void:
	var answer: Array = []
	var board: RosterBoard = await _open(_ships(), answer)
	var row: Button = board.rows()[0]
	assert_ne(row.get_theme_stylebox(&"focus"), row.get_theme_stylebox(&"normal"), "焦点环与选中底色独立")


func test_window_1920_to_1280_keeps_columns_on_screen() -> void:
	get_window().size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	var answer: Array = []
	var board: RosterBoard = await _open(_people(_ships()), answer)
	get_window().size = Vector2i(1280, 720)
	await wait_process_frames(2)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	UiScale.announce()
	await wait_process_frames(2)
	var screen: Rect2 = board.get_viewport_rect().grow(1.0)
	assert_eq(board.stack.depth(), 2)
	for card: HdOverlayCard in [board.stack.get_node("Overview"), board.stack.top()]:
		assert_true(screen.encloses(card.get_global_rect()))
		assert_eq(card.scale, Vector2.ONE)


## 用户 11-19：线稿小图先嫌发虚、再嫌墨重。定“轻一档”：副文字褐、轮廓约 1.2 屏幕像素，占满行高。
## 这是“没有小尺寸线稿”的退回路径：用索引里不存在的船型号，不管本树有没有美术的 lineart_small
## （12 月入库、本地美术分支已有），都走大线稿＋墨线着色器（RC14 出包叠美术分支时挂过）。
func test_ship_lineart_thumbnail_inked_and_thickened() -> void:
	var image: Image = Image.create(768, 432, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	ShipArt.overrides[NO_SMALL_TYPE] = texture
	ShipArt.small_overrides.erase(NO_SMALL_TYPE)
	var key: StringName = StringName("original:ship_type:%d:lineart_small" % NO_SMALL_TYPE)
	assert_false(FacilityView.indexed(HdMenuLayout.art, key), "前提：这个船型没有小尺寸线稿")
	var answer: Array = []
	var board: RosterBoard = await _open(_ships(NO_SMALL_TYPE), answer)
	ShipArt.overrides.erase(NO_SMALL_TYPE)
	var ship: TextureRect = board.rows()[0].find_child("Ship", true, false) as TextureRect
	assert_not_null(ship)
	if ship == null:
		return
	assert_true(
		board.rows()[0].get_global_rect().grow(1).encloses(ship.get_global_rect()), "船图不得越过本行"
	)
	var material: ShaderMaterial = ship.material as ShaderMaterial
	assert_not_null(material, "线稿小图用墨线着色")
	if material != null:
		assert_eq(material.shader, RosterBoard.SHIP_INK)
		var thickness: float = material.get_shader_parameter(&"thickness")
		var footprint: float = material.get_shader_parameter(&"footprint")
		assert_almost_eq(thickness, 1.2, 0.01, "轮廓约 1.2 屏幕像素")
		var expected := maxf(768.0 / ship.size.x, 432.0 / ship.size.y)
		assert_almost_eq(footprint, expected, 0.05)
	assert_gte(ship.custom_minimum_size.y, board.rows()[0].size.y * 0.90, "小图占满行高")


## 美术小尺寸专用线稿入库后直接用，不再套缩小着色器；未入库时退回大线稿＋着色器（上一条）。
func test_small_lineart_used_when_indexed() -> void:
	var image: Image = Image.create(206, 116, false, Image.FORMAT_RGBA8)
	ShipArt.small_overrides[1] = ImageTexture.create_from_image(image)
	var answer: Array = []
	var board: RosterBoard = await _open(_ships(), answer)
	ShipArt.small_overrides.erase(1)
	var ship: TextureRect = board.rows()[0].find_child("Ship", true, false) as TextureRect
	assert_not_null(ship)
	if ship != null:
		assert_true(ShipArt.is_small(ship.texture), "取到小尺寸线稿")
		assert_null(ship.material, "小尺寸线稿不套缩小着色器")
		assert_eq(ship.texture_filter, CanvasItem.TEXTURE_FILTER_LINEAR, "原样线性缩放")


# RC-420：按下人物行与松开之间来了界面倍率通知（倍率也变了），这次点击照样作答。
func test_rc420_row_click_survives_scale_announce() -> void:
	var answer: Array = []
	var board: RosterBoard = await _open(_people(_ships()), answer)
	await ScaleClick.press_through_announce(self, board.rows()[2], 125)
	await wait_process_frames(2)
	assert_eq(answer.size(), 1, "按着时来的倍率通知不吞点击")
	if not answer.is_empty():
		var choice: Choice = answer[0]
		assert_eq(choice.value, 7)


func test_choose_again_restores_rebuilt_row_and_scroll() -> void:
	var ships := _ships()
	for i in 9:
		ships.options.append(MenuOption.make(2010 + i, TextRef.ui("fleet.ship", ["船%d" % i])))
		ships.rows.append(ships.rows[0])
	var got: Array[int] = []
	var run := func() -> void:
		var chosen := await host.choose(ships)
		got.append(chosen.value)
		var people := _people(ships)
		people.parent_value = chosen.value
		var sailor := await host.choose(people)
		got.append(sailor.value)
		ships.rows[-1] = {"sub": "新任船长", "ship_type": 1}
		await host.choose(ships)
	run.call()
	await wait_process_frames(4)
	var board := A3Screens.of(host).roster
	var overview := board.stack.top()
	overview.scroll.scroll_vertical = 9999
	await wait_process_frames(3)
	var offset := overview.scroll.scroll_vertical
	assert_gt(offset, 0)
	await RealInput.press(self, board.rows()[-1])
	assert_eq(board.stack.depth(), 2)
	assert_eq(overview.scroll.scroll_vertical, offset)
	await RealInput.press(self, board.rows()[2])
	await wait_process_frames(4)
	assert_eq(got, [2018, 7])
	assert_eq(board.stack.top(), overview)
	assert_eq(overview.scroll.scroll_vertical, offset)
	assert_true(board.rows()[-1].has_focus())
	assert_eq((board.rows()[-1].find_child("Sub", true, false) as Label).text, "新任船长")


func test_real_flow_assigns_captain_and_officer() -> void:
	var data := GameData.load_from(SyntheticData.write_package())
	var state := GameState.from_dict(data.initial_state())
	state.party.person_ids.fill(-1)
	state.party.person_ids[0] = 1
	state.person(1).post = Person.Post.FIRST_MATE
	var cargo := ShipRules.inventory(state, 2000)
	cargo.captain_id = state.player.hero_id
	var box := GameTextBox.new()
	add_child_autofree(box)
	var interaction := GameInteraction.new(host, box)
	var receipts: Array[StringName] = []
	interaction.toast = func(ref: TextRef) -> bool:
		receipts.append(ref.id)
		return true
	var session := GameSession.new(data, interaction, EventBus.new())
	session.adopt(state)
	var ctx := session.ctx
	var coordinator := GameUiCoordinator.new()
	add_child_autofree(coordinator)
	coordinator.set_process(false)
	coordinator.session = session
	host.navigation.coordinator = coordinator
	var side := OrganizationMenuFlow.menu(ctx, &"city.sidebar.menu27")
	var board := A3Screens.of(host).roster
	var flow := PostAssignFlow.new()
	flow.run_captains(ctx, ctx.services.fleet, side)
	await wait_process_frames(3)
	await RealInput.press(self, board.rows()[0])
	assert_eq(board.stack.depth(), 2)
	await RealInput.press(self, board.rows()[1])
	assert_eq(cargo.captain_id, 1)
	assert_eq(board.stack.depth(), 1)
	assert_true(board.rows()[0].has_focus())
	await RealInput.press(self, board.rows()[0])
	await RealInput.press(self, board.rows()[0])
	assert_eq(cargo.captain_id, state.player.hero_id)
	await _key(KEY_ESCAPE)
	flow.run(ctx, ctx.services.fleet, side)
	await wait_process_frames(3)
	await RealInput.press(self, board.rows()[1])
	assert_eq(board.stack.depth(), 2)
	await RealInput.press(self, board.rows()[0])
	assert_eq(state.person(1).post, Person.Post.ACCOUNTANT)
	assert_eq(receipts.size(), 1)
	assert_eq(board.stack.depth(), 1)
	assert_true(board.rows()[1].has_focus())
	await _key(KEY_ESCAPE)
	assert_false(host.active)


func test_return_preselects_ship_uid() -> void:
	var menu: RosterPickSpec = _ships()
	menu.initial_focus = 2002
	var answer: Array = []
	var board: RosterBoard = await _open(menu, answer)
	assert_eq(board.current(), 2)
	await _key(KEY_ENTER)
	var choice: Choice = answer[0]
	assert_eq(choice.value, 2002)
