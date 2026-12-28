# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 12.28 反馈 #4：直航和 45° 转向只跟随规则船位，不能被岸边泊位搜索推走。
extends HdReleaseTest

const SEA := preload("res://game/scenes/hd2d/sea.tscn")
# 港口、可航起点和航向。港 2 的 (353,344) 在规则地图上不可航，取同一水道向南的一步。
const CHANNELS := [
	[26, Vector2i(143, 382), 2],
	[27, Vector2i(171, 312), 6],
	[99, Vector2i(953, 401), 4],
	[98, Vector2i(994, 391), 0],
	[2, Vector2i(354, 344), 4],
	[21, Vector2i(377, 384), 0],
	[73, Vector2i(518, 452), 0],
	[84, Vector2i(933, 650), 2],
]


func _at(view: Hd2dSeaView, cell: Vector2i, heading: int) -> Vector3:
	var fleet := view.session.ctx.state.player_fleet()
	fleet.world_x = cell.x
	fleet.world_y = cell.y
	fleet.heading = heading
	fleet.fraction_x = 45
	fleet.fraction_y = 18
	view._position = cell
	view.ports.player_heading = heading
	var point := view._flagship_point()
	var expected := (
		view.ship_point(cell) + Hd2dSeaFleetLayer.fraction_offset(45, 18, view.cell_size)
	)
	assert_true(point.is_equal_approx(expected), "%s 航向 %d 保留格内分数，实测 %s" % [cell, heading, point])
	var occupied: Vector2i = view.ports._player["spot"]
	assert_eq(occupied, cell)
	assert_false(view.ports._berths.has(Hd2dPortMarkerLayer.PLAYER_BERTH))
	return point


func test_real_straits_keep_position_and_fraction() -> void:
	var directory := OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("需要真实内容（NEWKOUKAI2_DATA）")
		return
	var data := GameData.load_from(directory)
	var session := GameSession.new(data, ScriptedInteraction.new([], fail_test), EventBus.new())
	assert_true(session.reset_title())
	var scene := SEA.instantiate()
	add_child_autofree(scene)
	var view := scene.get_node("View") as Hd2dSeaView
	view.configure(session, null)
	view._ports_data = data
	view.ports.build(data)
	view.ports.sync_known({26: true, 27: true})
	assert_false(view.ports.known_ports.has(84))
	var land := Vector2i(353, 344)
	assert_false(MoveRules.passable(data.world_map(), land))
	view.player.length_cells = 3.5
	view._position = land
	var fallback := view._flagship_point()
	assert_ne(fallback, view.ship_point(land))
	assert_true(view.ports._berths.has(Hd2dPortMarkerLayer.PLAYER_BERTH))
	for channel: Array in CHANNELS:
		var cell: Vector2i = channel[1]
		var heading: int = channel[2]
		var next: Vector2i = cell + MoveRules.VECTORS[heading]
		assert_true(MoveRules.passable(data.world_map(), cell))
		assert_true(MoveRules.passable(data.world_map(), next))
		for length: float in [3.0, 3.5]:
			view.player.length_cells = length
			var start := _at(view, cell, heading)
			var turned := _at(view, cell, (heading + 1) % 8)
			var goal := _at(view, next, heading)
			for point: Vector3 in [turned, goal]:
				var distance := start.distance_to(point) / view.cell_size
				assert_lt(distance, 1.5, "港 %d 船长 %.1f" % [channel[0], length])
				assert_lt(distance, Hd2dSeaFleetLayer.STEP_SNAP_CELLS)
	# 先停靠的 NPC 也要在重新选位时让开后来驶入的旗舰。
	var port := Vector2i(144, 384)
	var npc := view.ports.berth(port, data.world_map(), 3.0, 42, 2)
	_at(view, npc, 2)
	var moved := view.ports.berth(port, data.world_map(), 3.0, 42, 2)
	assert_gte(Vector2(moved - npc).length(), 3.25)
	var occupied: Vector2i = view.ports._player["spot"]
	assert_eq(occupied, npc)
	# 过休达的四拍均参与轨线平均；超过海面连续阈值会清空轨线和尾迹。
	var prior := Vector3.INF
	for x: int in range(142, 146):
		var point := _at(view, Vector2i(x, 382), 2)
		var shown := view._pace.goal_for(point, Hd2dSeaSurface.CONTINUOUS_CELLS)
		if prior.is_finite():
			assert_lt(shown.distance_to(prior), 1.5)
		prior = shown
	assert_eq(view._pace._trail.size(), 4)
	var start := _at(view, Vector2i(143, 382), 2)
	view.player.position = start
	var goal := _at(view, Vector2i(144, 382), 2)
	view.play_step(Vector2i(143, 382), view._position, 2)
	assert_eq(view.player.position, start)
	assert_eq(view._tween_goal, goal)
	view._tween.custom_step(5.0)
	await wait_process_frames(1)
	assert_eq(view.player.position, goal)
	view.leave()
