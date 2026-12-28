# 需求：REQ-M05-NAV   验收：ACC-M05-NAV
# 发现前的港口在设航、登陆、到达和主动靠港时都不应泄露。
extends GutTest

var _ctx: FlowContext
var _map: WorldMapDef


func before_each() -> void:
	var directory := OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("需要港口坐标和恩斯特开局数据")
		return
	var data := GameData.load_from(directory)
	var session := GameSession.new(data, ScriptedInteraction.new([], fail_test), EventBus.new())
	assert_true(session.reset_title())
	_ctx = session.ctx
	_ctx.state.player.hero_id = 3
	_ctx.state.meta.hero = 3
	assert_eq(NewGameFlow.commit(session).kind, FlowResult.Kind.OK)
	assert_eq(_ctx.state.world.current_port_id, 33)
	_ctx.state.world.current_port_id = -1
	_map = data.world_map()


func _answers(rows: Array[Dictionary]) -> ScriptedInteraction:
	var script := ScriptedInteraction.new(rows, fail_test)
	_ctx.ui = UiPort.new(script, _ctx.rng)
	return script


## 保留真实港口四格，将周边换为开阔水面，避免地形恰巧挡住泊位而掩盖可见性错误。
func _port(id: int, known: bool) -> Vector2i:
	var port := _ctx.data.port(id)
	var origin := Vector2i(port.world_x, port.world_y)
	var tiles := PackedByteArray()
	tiles.resize(_map.width * _map.height)
	for i: int in 4:
		var cell := origin + Vector2i(i & 1, i >> 1)
		var tile := _map.tile(cell)
		assert_eq(tile, (0x74 if id < 100 else 0x78) + i)
		tiles[cell.y * _map.width + cell.x] = tile
	_ctx.data._world_map = WorldMapDef.new(_map.width, _map.height, tiles)
	var location := NationDomain.location(_ctx.state, id)
	# 复现恩斯特开场 SNR4 对长安、堺、长崎写入的瞭望锁。
	location.lookout_excluded = id in [97, 98, 99]
	location.known = known
	return origin


func _move(cell: Vector2i) -> void:
	var fleet := _ctx.state.player_fleet()
	fleet.world_x = cell.x
	fleet.world_y = cell.y
	var world: WorldService = _ctx.services.world
	world.sea_origin = SeaViewRules.initialize(cell)


func _destination(cell: Vector2i, notice: String) -> void:
	var rows: Array[Dictionary] = [
		{"expect": "pick_on_map:voyage.destination", "text": MapPickSpec.encode_world_cell(cell)}
	]
	if not notice.is_empty():
		rows.append({"expect": "show_text:ui:voyage." + notice})
	var input := _answers(rows)
	await AutoPilotFlow.destination(_ctx, _ctx.services.voyage)
	assert_eq(input.remaining(), 0)
	assert_eq(_ctx.state.voyage.auto_navigation, notice.is_empty())


func test_hidden_ports_do_not_accept_berths_or_reveal_themselves_on_arrival() -> void:
	if _ctx == null:
		return
	var voyage: VoyageService = _ctx.services.voyage
	for id: int in [94, 97, 98, 99, 100]:
		var port := _port(id, false)
		var cells: Array[Vector2i] = [
			port, port + Vector2i.RIGHT, port + Vector2i.DOWN, port + Vector2i.ONE
		]
		assert_true(SeaLandingFlow._landable(_ctx, cells).is_empty())
		for distance: int in [6, 48]:
			_move(port + Vector2i(distance, 0))
			for cell: Vector2i in cells:
				await _destination(cell, "point_unreachable" if distance == 6 else "point_too_far")
		var ship := port + 2 * Vector2i.RIGHT
		_move(ship)
		var input := _answers(
			[
				{"expect": "pick_on_map:voyage.landing", "choose": 6},
				{"expect": "show_text:ui:world.message"},
				{"expect": "pick_on_map:voyage.landing", "cancelled": true},
				{"expect": "show_text:ui:voyage.no_port_nearby"}
			]
		)
		await SeaLandingFlow.run(_ctx, voyage)
		assert_eq(input.texts[0].args, [441])
		assert_false(voyage._beside_port())
		_ctx.events.clear_history()
		AutoPilotRules.select_target(_ctx.state.player_fleet(), _ctx.state.voyage, ship, true)
		await voyage.run_auto_step(_ctx)
		assert_eq(input.remaining(), 1, "到达未知港旁静默")
		assert_false(_ctx.state.voyage.auto_navigation)
		assert_true(_ctx.state.voyage.anchored)
		assert_true(
			_ctx.events.history().any(func(e: GameEvent) -> bool: return e.type == &"voyage.hold")
		)
		assert_eq(await voyage.port_call(_ctx, true), -1)
		assert_eq(input.remaining(), 0)
		assert_true(input.confirm_questions.is_empty())
		assert_false(NationDomain.location(_ctx.state, id).known)


func test_known_ports_allow_every_tile_and_all_four_approaches() -> void:
	if _ctx == null:
		return
	var voyage: VoyageService = _ctx.services.voyage
	for id: int in [94, 100]:
		var port := _port(id, true)
		var cells: Array[Vector2i] = [
			port, port + Vector2i.RIGHT, port + Vector2i.DOWN, port + Vector2i.ONE
		]
		assert_eq(SeaLandingFlow._landable(_ctx, cells), cells)
		for cell: Vector2i in cells:
			_move(port + 6 * Vector2i.RIGHT)
			await _destination(cell, "")
			var fleet := _ctx.state.player_fleet()
			assert_has(ArrivalRules.PORT_NEIGHBORS, Vector2i(fleet.target_x, fleet.target_y) - port)
			_ctx.state.voyage.auto_navigation = false
		for i: int in 8:
			var side: Vector2i = [Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT][i >> 1]
			_move(port + 2 * side)
			assert_true(voyage._beside_port())
			var input := _answers(
				[
					{"expect": "pick_on_map:voyage.landing", "choose": i},
					{"expect": "confirm:ui:voyage.enter_port", "choose": 0}
				]
			)
			await SeaLandingFlow.run(_ctx, voyage)
			assert_eq(input.remaining(), 0)
			assert_eq(input.confirm_questions[0].args, [id])
