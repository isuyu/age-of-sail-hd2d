# 验收：无（RC-417：任意点航行到达目标格后又自动重开“选择目的地”，时间停住、方向键只挪选格光标）
# 原版 CH368CC/368D3 到达后试入港，拒绝或没有港口时清自动航行并重开任意点选点。用户 2026-11-27 定“改成到达即结束”
# （DEC-MODERNIZE 交互改进）：到达后下锚停在目标格，回到普通海上输入。点海面与菜单“任意点”两个入口都核：
# 到达后底边选格提示收起、到点战术静止、按方向键船就开。
# 发布配置、真实内容、真实 main 与航海流程（SeaPhaseFlow），点击与按键经真实输入路径。
extends UiWalkTest

const READY_SECONDS: float = 20.0
const ARRIVE_SECONDS: float = 30.0

var _sea_result: FlowResult


func after_each() -> void:
	if is_instance_valid(main):
		await main.prepare_shutdown()
	await super()


## 菜单“任意点”入口（视图层排 destination 命令，与菜单“任意点”同一条 AutoPilotFlow.destination）：先打开选点，再点格；同一条到达逻辑，也到达即结束。
func test_menu_destination_arrival_returns_to_sea_input() -> void:
	# 航海速度用新开局默认 5。
	var goal: Vector2i = await _start(5)
	if goal.x < 0:
		return
	var view: Hd2dSeaView = _view()
	# 已在等首次指令，经视图队列直交；不能依赖无输入步去轮询下一次 sea_input。
	view.controls.queue_command(&"destination", 0)
	assert_true(await _until(func() -> bool: return view._pick != null, 4.0), "菜单入口打开选点")
	assert_eq(main.presentation.hud.sea_pick, &"voyage.destination", "选点时底边有提示")
	await RealInput.click(get_tree(), get_viewport(), view.cell_screen_position(goal))
	await _arrive_and_check(goal)


## 直接点海面（NAV-18）：开到点中的格就结束。
func test_click_sea_arrival_returns_to_sea_input() -> void:
	var goal: Vector2i = await _start()
	if goal.x < 0:
		return
	await RealInput.click(get_tree(), get_viewport(), _view().cell_screen_position(goal))
	await _arrive_and_check(goal)


func _arrive_and_check(goal: Vector2i) -> void:
	var view: Hd2dSeaView = _view()
	assert_true(
		await _until(func() -> bool: return NpcRules.position(_fleet()) == goal, ARRIVE_SECONDS),
		"开到目标格 %s（现在 %s）" % [goal, NpcRules.position(_fleet())]
	)
	assert_true(
		await _until(func() -> bool: return main.interaction.is_waiting_step_input(), 4.0),
		"到达后回到海上逐步输入"
	)
	assert_null(view._pick, "到达后不再重开选点")
	assert_eq(main.presentation.hud.sea_pick, &"", "底边选格提示收起")
	# 到达后下一拍的自动步才判到达、清自动航行（CH368CC），等它一拍。
	assert_true(
		await _until(func() -> bool: return not session.ctx.state.voyage.auto_navigation, 4.0),
		"自动航行已清"
	)
	for frame: int in 10:
		await get_tree().process_frame
	assert_null(view._pick, "清自动航行后也不重开选点")
	assert_eq(main.presentation.hud.sea_pick, &"", "底边选格提示没亮")
	assert_eq(NpcRules.position(_fleet()), goal, "下锚停在目标格")
	var clock: Dictionary = session.ctx.state.calendar.to_dict()
	assert_true(view._pace.tactical, "海面到点自动静止")
	await get_tree().create_timer(1.0).timeout
	assert_eq(session.ctx.state.calendar.to_dict(), clock, "下一拍不再空耗时间")
	assert_eq(NpcRules.position(_fleet()), goal, "静止时船不漂")
	_key_hold(KEY_LEFT, true)
	var moved: bool = await _until(func() -> bool: return NpcRules.position(_fleet()) != goal, 4.0)
	_key_hold(KEY_LEFT, false)
	assert_true(moved, "按方向键船就开")
	assert_false(view._pace.tactical)
	assert_null(view._pick, "方向键不被选点吃掉")
	var drift := view.step_duration() + view.idle_seconds() / view.animation_speed
	assert_true(
		await _until(func() -> bool: return is_equal_approx(view._pace.tick, drift), 2.0),
		"到达后重新起航再松手，恢复漂航周期"
	)


## 船放在一片开阔水面上（航海速度 delay），返回同段东边 4 格的目标；准备不了返回 (−1, −1)。
func _start(delay: int = 0) -> Vector2i:
	var none: Vector2i = Vector2i(-1, -1)
	var map: WorldMapDef = data.world_map() if data != null else null
	if not ready_to_walk() or map == null:
		return none
	var row: int = _open_row(map, 726)
	assert_true(row >= 0, "找到一段开阔水面")
	if row < 0:
		return none
	var cell: Vector2i = Vector2i(722, row)
	var state: GameState = session.ctx.state
	var fleet: FleetService = session.ctx.services.fleet
	var type_id: int = data.table(&"ship_types")[0]["id"]
	var uid: int = fleet.acquire_ship_at(type_id, 0)
	var inventory: ShipInventory = ShipRules.inventory(state, uid)
	inventory.captain_id = state.player.hero_id
	fleet.descriptor(uid).crew = state.ship(uid).crew_capacity
	inventory.water = 60
	inventory.food = 60
	var player: Fleet = state.player_fleet()
	player.world_x = cell.x
	player.world_y = cell.y
	state.world.current_port_id = -1
	var world: WorldService = session.ctx.services.world as WorldService
	world.sea_origin = SeaViewRules.initialize(cell)
	state.settings.sea_delay = delay
	# 先下锚停住：漂航时补间一拍接一拍，等输入只在帧内一闪，菜单命令交不进去（点海面会排队补交，不受影响）。
	state.voyage.anchored = true
	session.from_port = -1
	session.phase = GameFlow.Phase.SEA
	session.sea_input_ready = true
	main.switch_stage(GameFlow.Phase.SEA)
	_run_sea()
	var ready: bool = await _until(
		func() -> bool: return _view() != null and _view().controls.waiting, READY_SECONDS
	)
	assert_true(ready, "进入海上逐步输入")
	if not ready:
		return none
	for frame: int in 10:
		await get_tree().process_frame
	return cell + Vector2i(4, 0)


## 以 x0 为中心左右 8 格都可通行（2×2 船体）的一行，避开港口；找不到为 −1。
func _open_row(map: WorldMapDef, x0: int) -> int:
	for y: int in range(40, map.height - 40):
		var open: bool = true
		for dx: int in range(-8, 9):
			for dy: int in range(-2, 3):
				if not MoveRules.passable(map, Vector2i(x0 + dx, y + dy)):
					open = false
					break
			if not open:
				break
		if open:
			return y
	return -1


func _fleet() -> Fleet:
	return session.ctx.state.player_fleet()


func _view() -> Hd2dSeaView:
	return main.stage.get_node_or_null("View") as Hd2dSeaView


func _run_sea() -> void:
	main.shutdown.flow_running = true
	_sea_result = await SeaPhaseFlow.run(session)
	main.shutdown.flow_running = false


func _until(done: Callable, limit: float) -> bool:
	var elapsed: float = 0.0
	while elapsed < limit:
		var now: bool = done.call()
		if now:
			return true
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	var last: bool = done.call()
	return last


## 真实按键：经 Input 分发，和玩家按键同一路径。
func _key_hold(code: Key, down: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _press_key(key: Key) -> void:
	_key_hold(key, true)
	_key_hold(key, false)


func test_flagship_space_brackets_and_speed_button() -> void:
	var goal: Vector2i = await _start(5)
	if goal.x < 0:
		return
	main.presentation.settings = AppSettings.new(MemorySaveBackend.new())
	var view: Hd2dSeaView = _view()
	var speed: Button = main.presentation.hud.sea_speed
	var gear: Button = main.presentation.preference_button
	assert_true(speed.visible)
	main.sea_quick._set_speed(0, false)
	await get_tree().process_frame
	assert_eq(speed.text, main.ui.label(TextRef.ui("sea.speed.instant")))
	assert_false(speed.get_global_rect().intersects(gear.get_global_rect()))
	assert_false(
		speed.get_global_rect().intersects(main.presentation.hud.top_bar.get_global_rect())
	)
	assert_gte(speed.size.y, 48.0 * UiScale.device_factor)
	await RealInput.click(get_tree(), get_viewport(), view.player_screen_rect().get_center())
	assert_true(view._pace.tactical, "点旗舰静止")
	var state: GameState = session.ctx.state
	var clock: Dictionary = state.calendar.to_dict()
	var target: Dictionary = state.fleets[1].to_dict()
	var cargo: Dictionary = state.inventories[0].to_dict()
	var seed_value: int = state.rng.main.seed_state
	await get_tree().create_timer(0.75).timeout
	assert_eq(state.calendar.to_dict(), clock)
	assert_eq(state.fleets[1].to_dict(), target)
	assert_eq(state.inventories[0].to_dict(), cargo)
	assert_eq(state.rng.main.seed_state, seed_value)
	assert_eq(view.fleets.process_mode, Node.PROCESS_MODE_DISABLED)
	_press_key(KEY_BRACKETLEFT)
	_press_key(KEY_BRACKETLEFT)
	assert_eq(view.animation_speed, 1.0)
	_press_key(KEY_BRACKETRIGHT)
	assert_eq(view.animation_speed, 2.0)
	assert_true(view._pace.tactical, "调速不解除静止")
	_press_key(KEY_SPACE)
	assert_false(view._pace.tactical)
	_press_key(KEY_SPACE)
	assert_true(view._pace.tactical)
	for rate: int in [1, 2, 4, 4]:
		await RealInput.press(self, speed)
		assert_eq(view.animation_speed, float(rate))
		var saved: int = main.presentation.settings.load_settings()["anim_speed"]
		assert_eq(saved, rate)
	assert_true(view._pace.tactical, "4 倍速再点静止")
	await RealInput.click(get_tree(), get_viewport(), view.cell_screen_position(goal))
	assert_false(view._pace.tactical, "点新水面解除静止")
	assert_true(state.voyage.auto_navigation)


func test_port_order_keeps_target_through_speed_and_pause() -> void:
	if (await _start(5)).x < 0:
		return
	main.presentation.settings = AppSettings.new(MemorySaveBackend.new())
	main.sea_quick._set_speed(1)
	var view := _view()
	var state := session.ctx.state
	var mate := state.person(state.player.hero_id)
	state.party.person_ids[0] = mate.id
	mate.post = Person.Post.FIRST_MATE
	mate.skills = ["survey"]
	state.world.charted_nodes.fill(true)
	var port := data.port(0)
	var goal := Vector2i(port.world_x, port.world_y)
	for location: PortLocation in state.port_locations:
		location.known = location.id == port.id
	view.controls.queue_command(&"menu", 0)
	assert_true(await _until(func() -> bool: return main.ui.menu_id == &"sea.46", 3.0))
	await RealInput.press(self, main.ui._buttons[0])
	assert_eq(main.ui.menu_id, &"voyage.auto_port")
	await RealInput.press(self, main.ui._buttons[0])
	assert_true(state.voyage.auto_navigation, "菜单选港成功")
	assert_almost_eq(view._pace.tick, 0.2, 1e-6, "委任首拍")
	var speed := main.presentation.hud.sea_speed
	await RealInput.press(self, speed)
	assert_true(await _until(func() -> bool: return is_equal_approx(view._pace.tick, 0.1), 2.0))
	_press_key(KEY_BRACKETRIGHT)
	assert_true(await _until(func() -> bool: return is_equal_approx(view._pace.tick, 0.05), 2.0))
	await RealInput.press(self, speed)
	assert_true(view._pace.tactical)
	var tick := state.calendar.tick
	await get_tree().create_timer(0.3).timeout
	assert_eq(state.calendar.tick, tick)
	assert_true(state.voyage.auto_navigation)
	assert_eq(Vector2i(_fleet().target_x, _fleet().target_y), goal)
	await RealInput.press(self, speed)
	assert_true(await _until(func() -> bool: return state.calendar.tick != tick, 2.0))
	assert_almost_eq(view._pace.tick, 0.2, 1e-6, "静止后点击恢复 1 倍")
	assert_true(state.voyage.auto_navigation)
	assert_eq(Vector2i(_fleet().target_x, _fleet().target_y), goal)


func test_seam_order_starts_and_continues_at_manual_speed() -> void:
	var goal := await _start(10)
	if goal.x < 0:
		return
	var view := _view()
	goal.x = 718
	view.seam.aim(view, view.cell_screen_position(goal), goal)
	assert_true(view.seam.active())
	assert_eq(view._pace.tick, view.step_duration(), "跨段首拍")
	var tick := session.ctx.state.calendar.tick
	assert_true(await _until(func() -> bool: return session.ctx.state.calendar.tick != tick, 3.0))
	assert_eq(view._pace.tick, view.step_duration(), "跨段续拍")


func test_intercept_button_then_range_freezes_and_offers_actions() -> void:
	var goal: Vector2i = await _start(5)
	if goal.x < 0:
		return
	var view: Hd2dSeaView = _view()
	view.idle_steps = false
	var state: GameState = session.ctx.state
	var world: WorldService = session.ctx.services.world
	var voyage: VoyageService = session.ctx.services.voyage
	world.lookout_radius = 10
	var target: Fleet = state.fleets[1]
	target.status_condition_0 = true
	target.status_condition_4 = false
	target.world_x = goal.x + 2
	target.world_y = goal.y
	target.heading = 6
	target.fraction_x = 30
	target.fraction_y = 30
	state.calendar.tick = 36
	view.refresh()
	for frame: int in 5:
		await get_tree().process_frame
	var way: Hd2dSeaWayfinding = Hd2dSeaWayfinding.of(view)
	var ship: Hd2dSeaShip = view.fleets.ship_of(target.uid)
	assert_not_null(ship)
	if ship == null:
		return
	var point: Vector2 = way._hull(view.stage.camera(), ship).get_center()
	await RealInput.click(get_tree(), get_viewport(), point)
	var ring: HdQuickRing = main.sea_quick.ring
	assert_true(ring.visible)
	if not ring.visible:
		return
	assert_true(view._pace.ring_open)
	assert_eq(ring.buttons[1].name, &"Ring3")
	assert_true(ring.buttons[2].disabled)
	await RealInput.press(self, ring.buttons[1])
	assert_false(view._pace.frozen())
	assert_eq(voyage.intercept_fleet_uid, target.uid)
	assert_true(state.voyage.auto_navigation)
	assert_true(way.overlay.ring.has_area())
	assert_false(way.overlay.route.is_empty())
	# 把对手移到边界，下一拍仍走完整海上流程，包含近船、日历结算与自动开环。
	target.world_x = _fleet().world_x + 2
	target.status_condition_5 = true
	view.idle_steps = true
	view._arm_idle(0.0)
	assert_true(await _until(func() -> bool: return ring.visible, 3.0))
	assert_eq(state.calendar.tick, 37)
	assert_eq(view._pace.tick, view.step_duration(), "追踪首拍与手动同速")
	assert_true(view._pace.tactical)
	assert_true(ring.visible)
	if not ring.visible:
		return
	assert_eq(ring.buttons[1].name, &"Ring1")
	for button: TextureButton in ring.buttons:
		assert_false(button.disabled)
	ring.close()
	assert_true(view._pace.tactical)
	state.calendar.tick = 60
	world.lookout_radius = 10
	target.world_x = goal.x
	voyage.start_intercept(session.ctx, target.uid)
	target.world_x = _fleet().world_x + 1
	voyage.guide_intercept(session.ctx, false)
	assert_true(ring.visible)
	if not ring.visible:
		return
	assert_true(ring.buttons[2].disabled)
	assert_true(is_instance_valid(main.sea_quick._toast))
	ring.close()
	# 两种手动接管都在真实输入路径清追踪，S 仍为下锚等时。
	target.world_x = _fleet().world_x + 6
	world.lookout_radius = 10
	voyage.start_intercept(session.ctx, target.uid)
	_press_key(KEY_RIGHT)
	assert_true(await _until(func() -> bool: return voyage.intercept_fleet_uid < 0, 2.0))
	assert_false(view._pace.tactical)
	assert_false(state.voyage.anchored)
	_press_key(KEY_S)
	assert_true(await _until(func() -> bool: return state.voyage.anchored, 2.0))
	assert_false(view._pace.tactical)
	world.lookout_radius = 10
	voyage.start_intercept(session.ctx, target.uid)
	assert_eq(voyage.intercept_fleet_uid, target.uid)
	var water := Vector2i(goal.x - 6, goal.y)
	await RealInput.click(get_tree(), get_viewport(), view.cell_screen_position(water))
	assert_true(await _until(func() -> bool: return voyage.intercept_fleet_uid < 0, 2.0))
	assert_true(state.voyage.auto_navigation)
	assert_eq(Vector2i(_fleet().target_x, _fleet().target_y), water)


func test_port_terrain_and_label_locale() -> void:
	if not ready_to_walk():
		return
	var map: WorldMapDef = data.world_map()
	var shifted: Array[int] = []
	var directions: Array[Vector2i] = []
	for id: int in data.ids(&"ports"):
		var port: PortDef = data.port(id)
		var cell := Vector2i(port.world_x, port.world_y)
		var side: Vector2i = Hd2dSeaPortLabels.land_side(map, cell)
		if side != Vector2i.UP:
			shifted.append(id)
			directions.append(side)
		if id == 27:
			assert_eq(side, Vector2i.DOWN, "波尔多北口让给三席泊位")
	for id: int in [
		2,
		4,
		5,
		7,
		15,
		21,
		22,
		25,
		26,
		27,
		30,
		32,
		34,
		38,
		39,
		42,
		44,
		49,
		54,
		61,
		74,
		76,
		84,
		87,
		89,
		91,
		97,
		101,
		106,
		107,
		109,
		110,
		112,
		121,
		123
	]:
		assert_has(shifted, id, "审计命中的泊位或窄道必须避让")
	assert_has(directions, Vector2i.LEFT)
	assert_has(directions, Vector2i.RIGHT)
	var labels := Hd2dSeaPortLabels.new()
	add_child_autofree(labels)
	# 字体与字号在投影排版时才更新，按真实视口布局后再核对简繁切换。
	var camera := Camera3D.new()
	add_child_autofree(camera)
	camera.position.z = 10.0
	var previous: StringName = UiSkinHd.locale
	var fonts: Array[Font] = [UiSkinHd.font(), UiSkinHd.font(true)]
	for language: StringName in [&"zh_Hans", &"zh_Hant"]:
		UiSkinHd.set_locale(language)
		fonts.append(UiSkinHd.font())
		fonts.append(UiSkinHd.font(true))
		labels.show_ports([27], {27: "波尔多"}, {27: Vector3.ZERO})
		labels.place(camera)
		var plate: Control = labels.plates[27]
		var label: Label = plate.get_child(0)
		assert_true(label.has_theme_font_override(&"font"))
		assert_eq(label.get_theme_font(&"font"), UiSkinHd.font(true))
		assert_gte(label.get_theme_font_size(&"font_size"), UiScale.font_size(13))
		await get_tree().process_frame
	UiSkinHd.set_locale(previous)
