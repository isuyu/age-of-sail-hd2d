# 需求：海上方案 B 第二批　验收：ACC-M05-NAV
extends GutTest


func _context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events := EventBus.new()
	var tiles := PackedByteArray()
	tiles.resize(10000)
	data._world_map = WorldMapDef.new(100, 100, tiles)
	state.world.current_port_id = -1
	state.player_fleet().world_x = 40
	state.player_fleet().world_y = 40
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events)
	)


func _remote(ctx: FlowContext) -> Fleet:
	var world: WorldService = ctx.services.world
	world.lookout_radius = 9
	world.sea_origin = Vector2i(30, 30)
	ctx.data._npc_graph = NpcGraph.new()
	var target := Fleet.new()
	target.uid = 32145
	target.slot = 25
	target.admiral_id = ctx.state.persons[0].id
	for person: Person in ctx.state.persons:
		if person.id != ctx.state.player.hero_id:
			target.admiral_id = person.id
			break
	target.world_x = 46
	target.world_y = 40
	target.heading = 2
	target.status_condition_0 = true
	ctx.state.fleets.append(target)
	return target


func test_intercept_updates_lead_and_only_stops_in_range_without_rng() -> void:
	var ctx: FlowContext = _context()
	var target: Fleet = _remote(ctx)
	var voyage: VoyageService = ctx.services.voyage
	var hero: Fleet = ctx.state.player_fleet()
	var seed_value: int = ctx.rng.main.seed_state
	var command: int = SeaQuickFlow.encode(target.uid, SeaQuickFlow.Kind.INTERCEPT)
	await SeaQuickFlow.run(ctx, command)
	assert_eq(voyage.intercept_fleet_uid, target.uid)
	assert_eq(Vector2i(hero.target_x, hero.target_y), Vector2i(47, 40))
	target.heading = 0
	target.world_x = 45
	assert_true(voyage.guide_intercept(ctx, true))
	assert_eq(Vector2i(hero.target_x, hero.target_y), Vector2i(45, 39))
	ctx.data._world_map._tiles[39 * 100 + 45] = 0x40
	assert_true(voyage.guide_intercept(ctx, true))
	assert_eq(Vector2i(hero.target_x, hero.target_y), Vector2i(45, 40), "提前格压岸，改追船位")
	target.world_x = 43
	target.world_y = 42
	assert_true(voyage.guide_intercept(ctx, false))
	target.world_x = 42
	assert_false(voyage.guide_intercept(ctx, true))
	assert_eq(voyage.intercept_fleet_uid, target.uid, "收拍前不出环")
	assert_false(voyage.guide_intercept(ctx, false))
	assert_eq(voyage.intercept_fleet_uid, -1)
	assert_true(ctx.state.voyage.anchored)
	assert_false(ctx.state.voyage.auto_navigation)
	var event: GameEvent = ctx.events.history().back()
	assert_eq(event.type, &"voyage.intercepted")
	var uid: int = event.data["uid"]
	assert_eq(uid, target.uid)
	assert_eq(
		SeaQuickFlow.blocked(ctx.state, target.uid, SeaQuickFlow.Kind.INTERCEPT), SeaQuickFlow.FAR
	)
	ctx.state.calendar.tick = 60
	assert_eq(
		SeaQuickFlow.blocked(ctx.state, target.uid, SeaQuickFlow.Kind.ATTACK), SeaQuickFlow.NIGHT
	)
	assert_eq(ctx.rng.main.seed_state, seed_value)


func test_intercept_cancel_docked_inactive_and_outside_lookout() -> void:
	var ctx: FlowContext = _context()
	var target: Fleet = _remote(ctx)
	var voyage: VoyageService = ctx.services.voyage
	for cause_name: String in ["cancelled", "docked", "lost", "inactive"]:
		voyage.start_intercept(ctx, target.uid)
		assert_true(ctx.state.voyage.auto_navigation)
		match cause_name:
			"cancelled":
				voyage.cancel_intercept()
			"docked":
				target.status_condition_4 = true
			"lost":
				target.world_x = 50
			"inactive":
				target.status_condition_0 = false
		assert_false(voyage.guide_intercept(ctx, true))
		assert_eq(voyage.intercept_fleet_uid, -1)
		assert_false(ctx.state.voyage.auto_navigation)
		var event: GameEvent = ctx.events.history().back()
		assert_eq(event.type, &"voyage.intercept_cancelled")
		var cause: String = event.data["reason"]
		assert_eq(cause, "lost" if cause_name == "inactive" else cause_name)
		target.status_condition_4 = false
		target.world_x = 46
