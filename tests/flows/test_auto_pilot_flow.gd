# 需求：REQ-M05-NAV   验收：ACC-M05-NAV
extends GutTest

const ROUTE_NOT_FOUND: String = "show_text:ui:voyage.route_uncharted"


func context(answers: Array[Dictionary] = []) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = -1
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)
	var tiles: PackedByteArray = []
	tiles.resize(10000)
	data._world_map = WorldMapDef.new(100, 100, tiles)
	state.player_fleet().world_x = 40
	state.player_fleet().world_y = 40
	state.party.person_ids[0] = state.player.hero_id
	var mate: Person = state.person(state.party.person_ids[0])
	mate.post = Person.Post.FIRST_MATE
	mate.skills = ["survey"]
	return ctx


## ACC-M05-NAV-C17
func test_auto_port_cancel_and_id_order_then_wholeword_commit_roundtrip() -> void:
	var ctx: FlowContext = _route_context(
		[
			{"expect": "voyage.auto_port", "cancelled": true},
			{"expect": "voyage.auto_port", "choose": 0}
		]
	)
	ctx.data.rows_for_test(&"ports")[0]["world_x"] = 48
	ctx.data.rows_for_test(&"ports")[0]["world_y"] = 40
	ctx.state.voyage.auto_navigation = false
	NationDomain.location(ctx.state, 0).known = true
	var fleet: Fleet = ctx.state.player_fleet()
	fleet.route_view_preserved = true
	fleet.route_reserved_a = true
	var before: Dictionary = ctx.state.to_dict()
	var seed_before: int = ctx.rng.main.seed_state
	await AutoPilotFlow.auto_port(ctx, ctx.services.voyage)
	assert_eq(ctx.state.to_dict(), before)
	await AutoPilotFlow.auto_port(ctx, ctx.services.voyage)
	assert_eq(fleet.target_x, ctx.data.port(0).world_x)
	assert_eq(fleet.target_y, ctx.data.port(0).world_y)
	assert_false(fleet.route_view_preserved)
	assert_false(fleet.route_reserved_a)
	assert_true(ctx.state.voyage.auto_navigation)
	assert_eq(ctx.rng.main.seed_state, seed_before)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M05-NAV-C12、ACC-M05-SEAMS-C11
func test_destination_cancel_keeps_target_auto_but_retains_entry_anchor() -> void:
	var ctx: FlowContext = context(
		[{"expect": "pick_on_map:voyage.destination", "cancelled": true}]
	)
	ctx.state.voyage.auto_navigation = true
	var before: Dictionary = ctx.state.player_fleet().to_dict()
	await AutoPilotFlow.destination(ctx, ctx.services.voyage)
	assert_eq(ctx.state.player_fleet().to_dict(), before)
	assert_true(ctx.state.voyage.auto_navigation)
	assert_true(ctx.state.voyage.anchored)


## ACC-M05-NAV-C18
func test_destination_stride24_and_objective_preserved_first_mate_first_match() -> void:
	var ctx: FlowContext = context([{"expect": "pick_on_map:voyage.destination", "choose": 49}])
	ctx.state.player_fleet().objective = 7
	await AutoPilotFlow.destination(ctx, ctx.services.voyage)
	var origin: Vector2i = SeaViewRules.initialize(Vector2i(40, 40))
	assert_eq(
		Vector2i(ctx.state.player_fleet().target_x, ctx.state.player_fleet().target_y),
		origin + Vector2i(1, 2)
	)
	assert_eq(ctx.state.player_fleet().objective, 7)
	assert_true(ctx.state.player_fleet().exact_target)
	assert_false(ctx.state.voyage.anchored)
	var mate: Person = ctx.state.person(ctx.state.party.person_ids[0])
	mate.skills = ["cartography"]
	assert_false(AutoPilotFlow.qualified(ctx.state))
	mate.skills = ["survey"]
	assert_true(AutoPilotFlow.qualified(ctx.state))


class ReplacingInput:
	extends ScriptedInteraction
	var ctx: FlowContext
	var picks: int = 0

	func choose(_menu: MenuSpec) -> Choice:
		ctx.services = Services.for_state(ctx.state, ctx.data, ctx.events)
		return Choice.answer(0)

	func pick_on_map(_spec: MapPickSpec) -> Choice:
		picks += 1
		ctx.services = Services.for_state(ctx.state, ctx.data, ctx.events)
		return Choice.answer(49)

	func confirm(_ref: TextRef) -> Choice:
		ctx.services = Services.for_state(ctx.state, ctx.data, ctx.events)
		return Choice.answer(0)


## ACC-M05-NAV-C21、ACC-M05-SEAMS-C14
func test_same_state_service_replacement_during_target_ui_stops_old_write() -> void:
	for port_menu: bool in [true, false]:
		var ctx: FlowContext = context()
		NationDomain.location(ctx.state, 0).known = true
		var input: ReplacingInput = ReplacingInput.new([], fail_test)
		input.ctx = ctx
		ctx.ui = UiPort.new(input, ctx.rng)
		var before: Dictionary = ctx.state.player_fleet().to_dict()
		var result: FlowResult
		if port_menu:
			result = await AutoPilotFlow.auto_port(ctx, ctx.services.voyage)
		else:
			result = await AutoPilotFlow.destination(ctx, ctx.services.voyage)
		assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
		assert_eq(ctx.state.player_fleet().to_dict(), before)
		assert_false(ctx.state.voyage.auto_navigation)
		input.ctx = null


## ACC-M05-NAV-C21
func test_auto_arrival_service_replacement_does_not_clear_auto_or_reopen_picker() -> void:
	var ctx: FlowContext = context()
	var tiles: PackedByteArray = []
	tiles.resize(10000)
	tiles[40 * 100 + 42] = 0x74
	ctx.data._world_map = WorldMapDef.new(100, 100, tiles)
	ctx.data.rows_for_test(&"ports")[0]["world_x"] = 42
	ctx.data.rows_for_test(&"ports")[0]["world_y"] = 40
	NationDomain.location(ctx.state, 0).known = true
	var fleet: Fleet = ctx.state.player_fleet()
	fleet.target_x = fleet.world_x
	fleet.target_y = fleet.world_y
	ctx.state.voyage.auto_navigation = true
	var input: ReplacingInput = ReplacingInput.new([], fail_test)
	input.ctx = ctx
	ctx.ui = UiPort.new(input, ctx.rng)
	var result: FlowResult = await ctx.services.voyage.run_auto_step(ctx)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_true(ctx.state.voyage.auto_navigation)
	assert_eq(input.picks, 0)
	input.ctx = null


# 合成三节点海面，只替换推进速度；prepare/fill/resolve/local/heading/_move均走正式实现。
class FixedSpeedVoyage:
	extends VoyageService
	var speed: int = 30
	var last_effective_heading: int = -1

	func get_actual_speed() -> int:
		return speed

	func _move(effective_heading: int) -> bool:
		last_effective_heading = effective_heading
		return super._move(effective_heading)


func _route_context(answers: Array[Dictionary] = []) -> FlowContext:
	var ctx: FlowContext = context(answers)
	var graph: NpcGraph = NpcGraph.new()
	graph.nearest_last = 2
	graph.nodes = [
		{"x": 40, "y": 40, "neighbors": [1, 65535, 65535, 65535], "costs": [1, 0, 0, 0]},
		{"x": 44, "y": 40, "neighbors": [0, 2, 65535, 65535], "costs": [1, 1, 0, 0]},
		{"x": 48, "y": 40, "neighbors": [1, 65535, 65535, 65535], "costs": [1, 0, 0, 0]}
	]
	ctx.data._npc_graph = graph
	ctx.state.world.charted_nodes.fill(true)
	ctx.state.voyage.current_speed = 0
	ctx.services.voyage = FixedSpeedVoyage.new(ctx.state, ctx.data, ctx.events)
	AutoPilotRules.select_target(
		ctx.state.player_fleet(), ctx.state.voyage, Vector2i(48, 40), false
	)
	return ctx


## ACC-M05-NAV-C16、ACC-M05-SEAMS-C11
func test_multi_step_route_from_departure_through_cached_nodes_to_target() -> void:
	var ctx: FlowContext = _route_context()
	var fleet: Fleet = ctx.state.player_fleet()
	var seed: int = ctx.rng.main.seed_state
	var positions: Array[Vector2i] = []
	for tick: int in 16:
		var result: FlowResult = await ctx.services.voyage.run_auto_step(ctx)
		assert_eq(result.kind, FlowResult.Kind.OK)
		positions.append(NpcRules.position(fleet))
		assert_eq(fleet.world_y, 40)
		assert_eq(fleet.heading, 2)
		assert_eq(fleet.world_x, 40 + (tick + 1) / 2)
	assert_eq(NpcRules.position(fleet), Vector2i(48, 40))
	assert_true(positions.has(Vector2i(44, 40)))
	assert_true(fleet.route_reaches_destination)
	assert_eq(ctx.rng.main.seed_state, seed)


## ACC-M05-NAV-C14
func test_auto_port_rejects_disconnected_chart_before_committing_target() -> void:
	var ctx: FlowContext = _route_context(
		[{"expect": "voyage.auto_port", "choose": 0}, {"expect": ROUTE_NOT_FOUND}]
	)
	ctx.data.rows_for_test(&"ports")[0]["world_x"] = 48
	ctx.data.rows_for_test(&"ports")[0]["world_y"] = 40
	NationDomain.location(ctx.state, 0).known = true
	ctx.state.world.charted_nodes[1] = false
	ctx.state.voyage.auto_navigation = false
	ctx.state.voyage.anchored = true
	ctx.state.player_fleet().target_x = 38
	var before: Dictionary = ctx.state.to_dict()
	await AutoPilotFlow.auto_port(ctx, ctx.services.voyage)
	assert_eq(ctx.state.to_dict(), before)
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(ui.remaining(), 0)
	for event: GameEvent in ctx.events.history():
		assert_ne(event.type, &"voyage.resume")


## ACC-M05-NAV-C14
func test_failed_fill_discards_old_nodes_and_stops_immediately() -> void:
	for old_node: int in [0, 1]:
		await _check_failed_fill(old_node)


func _check_failed_fill(old_node: int) -> void:
	var ctx: FlowContext = _route_context([{"expect": ROUTE_NOT_FOUND}])
	ctx.state.world.charted_nodes[1] = false
	var fleet: Fleet = ctx.state.player_fleet()
	fleet.route_nodes.fill(old_node)  # 0 为当前位置，1 为本地可达的旧点 (44,40)，以前会继续追八步。
	fleet.waypoint_x = 44
	fleet.waypoint_y = 40
	fleet.heading = 6
	var seed: int = ctx.rng.main.seed_state
	var service: FixedSpeedVoyage = ctx.services.voyage
	await service.run_auto_step(ctx)
	assert_eq(service.last_effective_heading, 8)
	assert_false(ctx.state.voyage.auto_navigation)
	assert_true(ctx.state.voyage.anchored)
	assert_false(fleet.waypoint_active)
	assert_eq([fleet.waypoint_x, fleet.waypoint_y], [0, 0])
	assert_eq(fleet.route_nodes, [-1, -1, -1, -1] as Array[int])
	assert_false(fleet.route_filled.has(true))
	assert_eq(fleet.heading, 6, "停船不覆盖已存航向")
	assert_eq(NpcRules.position(fleet), Vector2i(40, 40))
	service.move()
	assert_eq(NpcRules.position(fleet), Vector2i(40, 40), "下锚后不漂走")
	assert_eq(ctx.rng.main.seed_state, seed)
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(ui.remaining(), 0)
	assert_eq(ui.texts.size(), 1)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M05-NAV-C15
func test_retry_success_and_failure_never_use_part_edge_or_clip() -> void:
	var ctx: FlowContext = _route_context()
	var fleet: Fleet = ctx.state.player_fleet()
	fleet.waypoint_active = true
	fleet.waypoint_x = 44
	fleet.waypoint_y = 40
	fleet.reset_step = false
	var detour_tiles: PackedByteArray = []
	detour_tiles.resize(10000)
	detour_tiles[40 * 100 + 42] = 0x34
	ctx.data._world_map = WorldMapDef.new(100, 100, detour_tiles)
	AutoPilotRules.retry(fleet, ctx.state.voyage, ctx.data.world_map())
	assert_true(ctx.state.voyage.auto_navigation)
	assert_false(fleet.reset_step, "成功只写航点，不重置0200")
	assert_ne(Vector2i(fleet.waypoint_x, fleet.waypoint_y), Vector2i(44, 40))
	assert_true(
		MoveRules.passable(ctx.data.world_map(), Vector2i(fleet.waypoint_x, fleet.waypoint_y))
	)
	# retry失败：中文29468..29473不检查返回、不清自动位，保留原目标及0200。
	fleet.world_x = 720
	fleet.waypoint_x = 718
	fleet.waypoint_y = 40
	fleet.reset_step = false
	var tiles: PackedByteArray = []
	tiles.resize(2160 * 1080)
	tiles.fill(0x34)
	var map: WorldMapDef = WorldMapDef.new(2160, 1080, tiles)
	AutoPilotRules.retry(fleet, ctx.state.voyage, map)
	assert_true(ctx.state.voyage.auto_navigation)
	assert_false(fleet.reset_step, "不能借part_edge成功而重置0200")
	assert_eq(Vector2i(fleet.waypoint_x, fleet.waypoint_y), Vector2i(718, 40))


## ACC-M05-NAV-C19
## RC-417（用户 2026-11-27 定“改成到达即结束”）：原版拒绝入港后重开任意点选点；现在不再重开，下锚停在目标格。
func test_arrival_near_port_declined_then_ends_without_reopening_destination() -> void:
	var ctx: FlowContext = context([{"expect": "confirm:ui:voyage.enter_port", "choose": 0}])
	var tiles: PackedByteArray = []
	tiles.resize(10000)
	tiles[40 * 100 + 42] = 0x74
	ctx.data._world_map = WorldMapDef.new(100, 100, tiles)
	ctx.data.rows_for_test(&"ports")[0]["world_x"] = 42
	ctx.data.rows_for_test(&"ports")[0]["world_y"] = 40
	NationDomain.location(ctx.state, 0).known = true
	var fleet: Fleet = ctx.state.player_fleet()
	fleet.target_x = 40
	fleet.target_y = 40
	ctx.state.voyage.auto_navigation = true
	var result: FlowResult = await ctx.services.voyage.run_auto_step(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.world.current_port_id, -1)
	assert_false(ctx.state.voyage.auto_navigation)
	assert_true(ctx.state.voyage.anchored)
	assert_eq(Vector2i(fleet.target_x, fleet.target_y), Vector2i(40, 40))


## ACC-M05-NAV-C20
func test_auto_has_priority_over_anchor_from_cancelled_picker() -> void:
	var ctx: FlowContext = _route_context()
	ctx.state.voyage.anchored = true
	await ctx.services.voyage.run_auto_step(ctx)
	await ctx.services.voyage.run_auto_step(ctx)
	assert_eq(NpcRules.position(ctx.state.player_fleet()), Vector2i(41, 40))
	assert_true(ctx.state.voyage.anchored, "中文368B4先查C0，不能借优先级清锚位")


## NAV-27：副官不会测量时，副官优先的说话者说 855/856（人物 +2F bit08 选句），不选港、不抽随机。
func test_auto_port_without_survey_mate_speaks_refusal_by_alternate_bit() -> void:
	for alternate: bool in [true, false]:
		var expected: String = (
			AutoPilotFlow.REFUSAL_ALTERNATE if alternate else AutoPilotFlow.REFUSAL
		)
		var ctx: FlowContext = context([{"expect": "show_text:" + expected}])
		var mate: Person = ctx.state.person(ctx.state.party.person_ids[0])
		mate.skills = []
		mate.alternate_speech = alternate
		var fleet_before: Dictionary = ctx.state.player_fleet().to_dict()
		var seed_before: int = ctx.rng.main.seed_state
		await AutoPilotFlow.auto_port(ctx, ctx.services.voyage)
		var ui: ScriptedInteraction = ctx.ui._interaction
		assert_eq(ui.texts.size(), 1)
		assert_eq(String(ui.texts[0].id), expected)
		var first: Array = ui.portraits[0]
		var last: Array = ui.portraits[-1]
		var speaker: int = first[1]
		var closed: int = last[0]
		assert_eq(speaker, mate.id)
		assert_eq(closed, DialogPortrait.Kind.NONE)
		assert_eq(ctx.state.player_fleet().to_dict(), fleet_before)
		assert_eq(ctx.rng.main.seed_state, seed_before)


func _clear_sites(dir: String, out: Dictionary) -> void:
	for sub: String in DirAccess.get_directories_at(dir):
		_clear_sites(dir.path_join(sub), out)
	for file: String in DirAccess.get_files_at(dir):
		if not file.ends_with(".gd"):
			continue
		var path: String = dir.path_join(file)
		var lines: PackedStringArray = PackFiles.read_text(path).split("\n")
		for line: String in lines:
			var code: String = line.strip_edges()
			if code.begins_with("#"):
				continue
			if "auto_navigation = false" in code or "AutoPilotRules.stop(" in code:
				var count: int = out.get(path, 0)
				out[path] = count + 1


## ACC-M05-NAV-C34
func test_only_approved_sites_clear_auto_navigation() -> void:
	# 中文DS1005 bit80：261F0手动/停船、368E4到达、3691E寻路失败、39F3A/3A044登陆待机；
	# 遇敌、暴风、缺粮不清。新增清除点必须先有原版证据或已批准的产品差异：
	# voyage_service 第 2 处是 RC-398 贴岸滑行停船（DEC-AUTOPILOT-FAIL-STOP 延伸，主导 2026-11-26 批准）。
	# 第 3 处是已批准的海上方案 B 拦截结束，取消与追上目标共用。
	var sites: Dictionary = {}
	_clear_sites("res://core", sites)
	assert_eq(
		sites,
		{
			"res://core/rules/navigation/control_rules.gd": 2,
			"res://core/rules/navigation/auto_pilot_rules.gd": 1,
			"res://core/flows/navigation/voyage_service.gd": 3,
			"res://core/flows/world/landing_flow.gd": 1,
		}
	)


## UX-006：远距点中 72×72 窗外已知港口时，大副会测量则自动衔接全球委任航路；
## 否则按缺测量、超出视野或局部不可达给出区分提示。
func test_ux006_distant_known_port_uses_global_route_or_reports_specific_reason() -> void:
	var port_cell: Vector2i = Vector2i(84, 40)
	var far_sea: Vector2i = Vector2i(88, 40)
	var near_land: Vector2i = Vector2i(48, 40)
	var setup_world: Callable = func(ctx: FlowContext) -> void:
		var tiles: PackedByteArray = []
		tiles.resize(120 * 100)
		# 在 72×72 窗口右缘 x=70..71（2 格步长边界）设一道挡住直线截断的半岛，另在 (46..51,38..43) 放一片内陆岛。
		for y: int in range(34, 47):
			tiles[y * 120 + 70] = 0x34
			tiles[y * 120 + 71] = 0x34
		for y: int in range(38, 44):
			for x: int in range(46, 52):
				tiles[y * 120 + x] = 0x34
		tiles[port_cell.y * 120 + port_cell.x] = 0x74
		tiles[port_cell.y * 120 + port_cell.x + 1] = 0x75
		tiles[(port_cell.y + 1) * 120 + port_cell.x] = 0x76
		tiles[(port_cell.y + 1) * 120 + port_cell.x + 1] = 0x77
		ctx.data._world_map = WorldMapDef.new(120, 100, tiles)
		ctx.data.rows_for_test(&"ports")[0]["world_x"] = port_cell.x
		ctx.data.rows_for_test(&"ports")[0]["world_y"] = port_cell.y
		NationDomain.location(ctx.state, 0).known = true
		var graph: NpcGraph = NpcGraph.new()
		graph.nearest_last = 3
		graph.nodes = [
			{"x": 40, "y": 40, "neighbors": [1, 65535, 65535, 65535], "costs": [1, 0, 0, 0]},
			{"x": 60, "y": 20, "neighbors": [0, 2, 65535, 65535], "costs": [1, 1, 0, 0]},
			{"x": 84, "y": 20, "neighbors": [1, 3, 65535, 65535], "costs": [1, 1, 0, 0]},
			{"x": 84, "y": 38, "neighbors": [2, 65535, 65535, 65535], "costs": [1, 0, 0, 0]},
		]
		ctx.data._npc_graph = graph
		ctx.state.world.charted_nodes.fill(true)
	# 1. 有会测量的大副：点远距已知港口直接衔接全球委任航路（exact_target = false）。
	var ctx_ok: FlowContext = context(
		[
			{
				"expect": "pick_on_map:voyage.destination",
				"text": MapPickSpec.encode_world_cell(port_cell),
			}
		]
	)
	setup_world.call(ctx_ok)
	await AutoPilotFlow.destination(ctx_ok, ctx_ok.services.voyage)
	assert_true(ctx_ok.state.voyage.auto_navigation, "有测量大副点窗外已知港应启航")
	assert_false(ctx_ok.state.player_fleet().exact_target, "衔接全球委任航路")
	assert_eq(
		Vector2i(ctx_ok.state.player_fleet().target_x, ctx_ok.state.player_fleet().target_y),
		port_cell
	)
	# 2. 未探索航路 + 旧 route_nodes 槽含节点 0：有测量大副也不得沿旧槽误启航，必须报 point_too_far。
	var ctx_uncharted: FlowContext = context(
		[
			{
				"expect": "pick_on_map:voyage.destination",
				"text": MapPickSpec.encode_world_cell(port_cell),
			},
			{"expect": "show_text:ui:voyage.point_too_far"},
		]
	)
	setup_world.call(ctx_uncharted)
	ctx_uncharted.state.world.charted_nodes[1] = false
	ctx_uncharted.state.player_fleet().route_nodes.fill(0)
	await AutoPilotFlow.destination(ctx_uncharted, ctx_uncharted.services.voyage)
	assert_false(ctx_uncharted.state.voyage.auto_navigation, "未探索断路不得沿旧槽误启航")
	assert_true(ctx_uncharted.state.voyage.anchored)
	# 3. 缺测量技能：点同一窗外已知港口明确提示需要会测量的大副。
	var ctx_no_survey: FlowContext = context(
		[
			{
				"expect": "pick_on_map:voyage.destination",
				"text": MapPickSpec.encode_world_cell(port_cell),
			},
			{"expect": "show_text:ui:voyage.point_too_far_no_survey"},
		]
	)
	setup_world.call(ctx_no_survey)
	ctx_no_survey.state.person(ctx_no_survey.state.party.person_ids[0]).skills = []
	await AutoPilotFlow.destination(ctx_no_survey, ctx_no_survey.services.voyage)
	assert_false(ctx_no_survey.state.voyage.auto_navigation)
	assert_true(ctx_no_survey.state.voyage.anchored)
	# 3. 窗外非港口远点与窗内近距陆地分别给出对应提示。
	var ctx_far: FlowContext = context(
		[
			{
				"expect": "pick_on_map:voyage.destination",
				"text": MapPickSpec.encode_world_cell(far_sea),
			},
			{"expect": "show_text:ui:voyage.point_too_far"},
			{
				"expect": "pick_on_map:voyage.destination",
				"text": MapPickSpec.encode_world_cell(near_land),
			},
			{"expect": "show_text:ui:voyage.point_unreachable"},
		]
	)
	setup_world.call(ctx_far)
	await AutoPilotFlow.destination(ctx_far, ctx_far.services.voyage)
	await AutoPilotFlow.destination(ctx_far, ctx_far.services.voyage)
	var ui: ScriptedInteraction = ctx_far.ui._interaction
	assert_eq(ui.remaining(), 0)


func _register_ceuta(ctx: FlowContext) -> void:
	ctx.data.rows_for_test(&"ports")[1]["world_x"] = 144
	ctx.data.rows_for_test(&"ports")[1]["world_y"] = 384
	NationDomain.location(ctx.state, 1).known = true


func test_ceuta_boundary_finds_two_cell_strait() -> void:
	for goal: Vector2i in [Vector2i(144, 384), Vector2i(146, 384)]:
		var ctx: FlowContext = context(
			[
				{
					"expect": "pick_on_map:voyage.destination",
					"text": MapPickSpec.encode_world_cell(goal)
				}
			]
		)
		var fleet: Fleet = ctx.state.player_fleet()
		fleet.world_x = 119
		fleet.world_y = 384
		ctx.state.person(ctx.state.player.hero_id).skills.clear()
		var tiles := PackedByteArray()
		tiles.resize(200 * 450)
		for y: int in 450:
			if y not in [382, 383]:
				tiles[y * 200 + 142] = 0x40
				tiles[y * 200 + 143] = 0x40
		for i: int in 4:
			tiles[(384 + (i >> 1)) * 200 + 144 + (i & 1)] = 0x74 + i
		ctx.data._world_map = WorldMapDef.new(200, 450, tiles)
		ctx.data._npc_graph = NpcGraph.new()
		_register_ceuta(ctx)
		var pos := Vector2i(119, 384)
		assert_eq(NpcLocalRoute.clip(pos, goal, NpcRules.window(pos)), Vector2i(142, 384))
		await AutoPilotFlow.destination(ctx, ctx.services.voyage)
		assert_true(ctx.state.voyage.auto_navigation)
		assert_true(
			AutoPilotRules.prepare(
				fleet, ctx.state.voyage, ctx.data._npc_graph, ctx.data._world_map
			)
		)
		assert_true(fleet.waypoint_active)


func test_outside_port_skips_disconnected_first_berth() -> void:
	var port := Vector2i(144, 384)
	var ctx: FlowContext = context(
		[{"expect": "pick_on_map:voyage.destination", "text": MapPickSpec.encode_world_cell(port)}]
	)
	var fleet: Fleet = ctx.state.player_fleet()
	fleet.world_x = 119
	fleet.world_y = 384
	var tiles := PackedByteArray()
	tiles.resize(200 * 450)
	tiles[384 * 200 + 144] = 0x74
	for x: int in range(143, 147):
		tiles[381 * 200 + x] = 0x40
	for y: int in range(382, 385):
		tiles[y * 200 + 146] = 0x40
	# 北泊位的截点 (142,383) 是水，左、上、下被陆地封住。南泊位下方另有出口。
	for y: int in range(382, 386):
		tiles[y * 200 + 141] = 0x40
	for x: int in [142, 143]:
		tiles[382 * 200 + x] = 0x40
		tiles[385 * 200 + x] = 0x40
	ctx.data._world_map = WorldMapDef.new(200, 450, tiles)
	ctx.data._npc_graph = NpcGraph.new()
	_register_ceuta(ctx)
	assert_true(MoveRules.passable(ctx.data._world_map, Vector2i(144, 382)))
	assert_true(AutoPilotFlow.reachable(ctx, fleet, Vector2i(144, 382)), "孤立截点可沿边绕过")
	assert_false(AutoPilotFlow._berth_connected(ctx, fleet, Vector2i(144, 382)), "北泊位仍被隔断")
	await AutoPilotFlow.destination(ctx, ctx.services.voyage)
	assert_true(ctx.state.voyage.auto_navigation)
	assert_eq(Vector2i(fleet.target_x, fleet.target_y), Vector2i(144, 386))


func test_sealed_pool_near_next_window_does_not_launch() -> void:
	var port := Vector2i(144, 384)
	var ctx: FlowContext = context(
		[
			{
				"expect": "pick_on_map:voyage.destination",
				"text": MapPickSpec.encode_world_cell(port)
			},
			{"expect": "show_text:ui:voyage.point_too_far"}
		]
	)
	var fleet: Fleet = ctx.state.player_fleet()
	fleet.world_x = 119
	fleet.world_y = 384
	ctx.state.person(ctx.state.player.hero_id).skills.clear()
	var tiles := PackedByteArray()
	tiles.resize(200 * 450)
	for y: int in range(381, 396):
		for x: int in range(143, 155):
			if x not in [144, 145] or y not in [382, 383]:
				tiles[y * 200 + x] = 0x40
	tiles[384 * 200 + 144] = 0x74
	ctx.data._world_map = WorldMapDef.new(200, 450, tiles)
	ctx.data._npc_graph = NpcGraph.new()
	await AutoPilotFlow.destination(ctx, ctx.services.voyage)
	assert_false(ctx.state.voyage.auto_navigation)
	assert_true(ctx.state.voyage.anchored)
	assert_eq(NpcRules.position(fleet), Vector2i(119, 384))


## ACC-M05-NAV-C16
## 世界地图 (128,371) 起的海陆轮廓，保留塞维利亚河口、直布罗陀岬和摩洛哥西岸。
func test_ceuta_crossing_both_directions_with_opposing_currents() -> void:
	var coast: Array[String] = [
		"##..##################.##.############",
		"###################.##.###############",
		"################..#.##################",
		"##########........####################",
		"##......##.......##################..#",
		"............##############............",
		"............############..............",
		"..........#############...............",
		"............#########.................",
		".............######...................",
		"..............###.....................",
		"......................................",
		"......................................",
		"..............####....................",
		"..............####....................",
		".............######...................",
		".............########.........##......",
		"............###########......###....##",
		"...........###########################",
	]
	var tiles := PackedByteArray()
	tiles.resize(200 * 450)
	tiles.fill(0x40)
	for y: int in coast.size():
		for x: int in coast[y].length():
			if coast[y][x] == ".":
				tiles[(371 + y) * 200 + 128 + x] = 0
	var map := WorldMapDef.new(200, 450, tiles)
	for start: Vector2i in [Vector2i(142, 374), Vector2i(136, 378), Vector2i(160, 382)]:
		var east: bool = start.x < 144
		var goal := Vector2i(160, 382) if east else Vector2i(140, 385)
		for speed: int in [15, 25]:
			var ctx: FlowContext = context(
				[
					{
						"expect": "pick_on_map:voyage.destination",
						"text": MapPickSpec.encode_world_cell(goal)
					}
				]
			)
			ctx.data._world_map = map
			ctx.data._npc_graph = NpcGraph.new()
			var voyage := FixedSpeedVoyage.new(ctx.state, ctx.data, ctx.events)
			ctx.services.voyage = voyage
			voyage.speed = speed
			var fleet: Fleet = ctx.state.player_fleet()
			fleet.world_x = start.x
			fleet.world_y = start.y
			MoveRules.commit_fraction(fleet, Vector2i(30, 30))
			var seed_before: int = ctx.rng.main.seed_state
			await AutoPilotFlow.destination(ctx, voyage)
			var crossed: bool = false
			for tick: int in 200:
				if not ctx.state.voyage.auto_navigation:
					break
				ctx.state.voyage.current_direction = 5 if fleet.world_x < 144 else 0
				ctx.state.voyage.current_speed = 2
				await voyage.run_auto_step(ctx)
				if fleet.world_x == 143 and fleet.world_y == 382:
					crossed = true
			var detail := "%s → %s 速度 %d" % [start, goal, speed]
			assert_true(crossed, detail)
			assert_false(ctx.state.voyage.auto_navigation, detail)
			assert_true(ctx.state.voyage.anchored, detail)
			assert_eq(NpcRules.position(fleet), goal if east else Vector2i(140, 384), detail)
			assert_eq(ctx.rng.main.seed_state, seed_before)


func test_shore_adjustment_moves_unreachable_water_inside_the_window() -> void:
	var ctx: FlowContext = context(
		[
			{
				"expect": "pick_on_map:voyage.destination",
				"text": MapPickSpec.encode_world_cell(Vector2i(40, 72))
			},
			{"expect": "show_text:ui:voyage.point_unreachable"}
		]
	)
	var tiles := PackedByteArray()
	tiles.resize(10000)
	tiles.fill(0x40)
	for y: int in [40, 41, 71, 72]:
		for x: int in [40, 41]:
			tiles[y * 100 + x] = 0
	ctx.data._world_map = WorldMapDef.new(100, 100, tiles)
	ctx.data._npc_graph = NpcGraph.new()
	await AutoPilotFlow.destination(ctx, ctx.services.voyage)
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(ui.remaining(), 0)
	assert_false(ctx.state.voyage.auto_navigation)
