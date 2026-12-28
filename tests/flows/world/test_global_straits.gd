# 验收：无（海上方案 B 第二批，全图高危水道按真实地形、洋流逐拍比较首选航向受阻次数）
extends GutTest

const ROUTES: Array = [
	["休达", Vector2i(139, 382), Vector2i(147, 382), 6],
	["波尔多", Vector2i(160, 312), Vector2i(170, 312), 6],
	["伦敦", Vector2i(194, 264), Vector2i(180, 264), 8],
	["塞维利亚", Vector2i(134, 376), Vector2i(142, 374), 8],
	["堺", Vector2i(988, 392), Vector2i(994, 390), 8],
	["朱诺", Vector2i(1497, 228), Vector2i(1508, 228), 8],
]


func test_global_channels_in_both_directions() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("需要真实内容")
		return
	var data: GameData = GameData.load_from(directory)
	var previous: int = 0
	var now: int = 0
	for route: Array in ROUTES:
		for reverse: int in 2:
			var start: Vector2i = route[1 + reverse]
			var goal: Vector2i = route[2 - reverse]
			var speed: int = route[3]
			var old: Vector2i = _sail(data, start, goal, speed, false)
			var first: Vector2i = _sail(data, start, goal, speed, true)
			var fixed: Vector2i = _sail(data, start, goal, speed, true, true)
			var label: String = "%s %s→%s" % [route[0], start, goal]
			gut.p("%s 拍数/反弹 %s → %s → %s" % [label, old, first, fixed])
			assert_gt(fixed.x, 0, label + " 到达")
			assert_eq(fixed.y, 0, label + " 不触发避岸重试")
			assert_lte(fixed.x, first.x, label + " 不增加航程拍数")
			previous += old.y
			now += fixed.y
	assert_gt(previous, 0)
	assert_lt(now * 2, previous, "首选航向被迫避岸次数减少过半")


func _sail(
	data: GameData,
	start: Vector2i,
	goal: Vector2i,
	speed: int,
	glide: bool,
	follow_coast: bool = false
) -> Vector2i:
	var map: WorldMapDef = data.world_map()
	var fleet := Fleet.new()
	fleet.route_nodes = [0, 0, 0, 0]
	fleet.world_x = start.x
	fleet.world_y = start.y
	fleet.fraction_x = 30
	fleet.fraction_y = 30
	var control := VoyageControl.new()
	AutoPilotRules.select_target(fleet, control, goal, true)
	var bounce: int = 0
	for tick: int in 600:
		var cell: Vector2i = NpcRules.position(fleet)
		if not MoveRules.passable(map, cell):
			return Vector2i(-1, bounce)
		if cell == goal:
			return Vector2i(tick, bounce)
		var heading: int = AutoPilotRules.next_heading(
			fleet, control, data.npc_graph(), map, follow_coast
		)
		if heading == 8:
			return Vector2i(-2, bounce)
		var weather: int = data.weather_region(cell, 0).y
		var current: Vector2i = MoveRules.VECTORS[(weather >> 3) & 7] * (weather & 7)
		var bow: Vector2i = MoveRules.VECTORS[heading]
		# 只统计首选受阻，避岸重试交回真实 step（所选水道均不跨分区，失败不提交分数）。
		if not MoveRules.attempt(
			fleet, map, bow * speed + current, bow if glide else Vector2i.ZERO
		):
			bounce += 1
			if not MoveRules.step(fleet, map, heading, speed, current, Vector2i.ZERO, glide):
				AutoPilotRules.retry(fleet, control, map)
	return Vector2i(-3, bounce)


func test_glide_clamps_only_the_blocked_axis_and_requires_forward_water() -> void:
	for heading: int in 8:
		var bow: Vector2i = MoveRules.VECTORS[heading]
		var start := Vector2i(5, 5)
		var tiles := PackedByteArray()
		tiles.resize(144)
		tiles.fill(0x40)
		for cell: Vector2i in [start, start + bow]:
			for offset: Vector2i in [Vector2i.ZERO, Vector2i.DOWN, Vector2i.RIGHT, Vector2i.ONE]:
				tiles[(cell.y + offset.y) * 12 + cell.x + offset.x] = 0
		var map := WorldMapDef.new(12, 12, tiles)
		var fleet := Fleet.new()
		fleet.world_x = 5
		fleet.world_y = 5
		var side: int = 1 if bow.y == 0 else 0
		var fraction := Vector2i(30, 30)
		fraction[side] = 0 if bow[side] < 0 else 59
		var drift := Vector2i.ZERO
		drift[side] = -2 if bow[side] < 0 else 2
		MoveRules.commit_fraction(fleet, fraction)
		if heading % 2 == 0:
			assert_false(MoveRules.attempt(fleet, map, bow * 8 + drift), "旧移动合同仍拒绝横流撞墙")
		assert_true(MoveRules.step(fleet, map, heading, 8, drift, Vector2i.ZERO, true))
		assert_eq(NpcRules.position(fleet), start)
		var actual := Vector2i(fleet.fraction_x, fleet.fraction_y)
		assert_eq(actual[side], fraction[side])
		assert_eq(actual[1 - side], 30 + bow[1 - side] * 8)
		if bow[side] != 0:
			fraction[side] = 0 if bow[side] > 0 else 59
			MoveRules.commit_fraction(fleet, fraction)
		assert_false(MoveRules.attempt(fleet, map, -bow * 8 + drift, -bow), "前方不通不得借滑行改向")


func test_los_matches_heading_at_north_south_corners() -> void:
	var area := Rect2i(0, 0, 72, 72)
	var labels := PackedInt32Array()
	labels.resize(72 * 72)
	labels.fill(NpcLocalRoute.UNVISITED)
	var start := Vector2i(34, 34)
	for dx: int in [-1, 1]:
		for dy: int in [-1, 1]:
			var goal := start + Vector2i(dx, dy * 4)
			var fleet := Fleet.new()
			fleet.world_x = start.x
			fleet.world_y = start.y
			fleet.reset_step = true
			var step: Vector2i = MoveRules.VECTORS[NpcRules.heading(fleet, goal)]
			assert_eq(step, Vector2i(dx, dy))
			var tiles := PackedByteArray()
			tiles.resize(72 * 72)
			var map := WorldMapDef.new(72, 72, tiles)
			assert_true(AutoPilotRules._clear_line(map, start, goal, area, labels))
			var rock := start + step + Vector2i(maxi(dx, 0), maxi(-dy, 0))
			map._tiles[rock.y * 72 + rock.x] = 0x40
			assert_true(MoveRules.passable(map, start))
			assert_true(MoveRules.passable(map, goal))
			assert_false(AutoPilotRules._clear_line(map, start, goal, area, labels), "首拍斜进的船尾会撞岸")


func test_glide_maintains_main_axis_carry() -> void:
	var tiles := PackedByteArray()
	tiles.resize(12 * 12)
	tiles.fill(0x40)
	for y: int in [5, 6]:
		for x: int in [5, 6, 7]:
			tiles[y * 12 + x] = 0
	var map := WorldMapDef.new(12, 12, tiles)
	var fleet := Fleet.new()
	fleet.world_x = 5
	fleet.world_y = 5
	MoveRules.commit_fraction(fleet, Vector2i(58, 1))
	assert_true(MoveRules.attempt(fleet, map, Vector2i(8, -4), Vector2i.RIGHT))
	assert_eq(NpcRules.position(fleet), Vector2i(6, 5))
	assert_eq(Vector2i(fleet.fraction_x, fleet.fraction_y), Vector2i(6, 0))


func test_coastal_heading_requires_a_clear_route_and_an_active_waypoint() -> void:
	var fleet := Fleet.new()
	fleet.world_x = 4
	fleet.world_y = 4
	fleet.waypoint_x = 8
	fleet.waypoint_y = 3
	var tiles := PackedByteArray()
	tiles.resize(144)
	tiles[5 * 12 + 6] = 0x40
	var map := WorldMapDef.new(12, 12, tiles)
	assert_eq(MoveRules.coastal_heading(fleet, map, 2), 2, "手动航行不认旧航点")
	fleet.waypoint_active = true
	assert_eq(MoveRules.coastal_heading(fleet, map, 2), 1, "东北可接通原航点")
	map._tiles[3 * 12 + 8] = 0x40
	assert_eq(MoveRules.coastal_heading(fleet, map, 2), 2, "斜口虽通但尽头封死，不改舵")
	fleet.waypoint_y = 4
	assert_eq(MoveRules.coastal_heading(fleet, map, 2), 2, "不沿偏离航点的方向侧滑")
	MoveRules.commit_fraction(fleet, Vector2i(59, 30))
	assert_false(MoveRules.attempt(fleet, map, Vector2i(6, -2), Vector2i.RIGHT), "主轴被挡，合速度方向可通也不夹轴")
	assert_eq(Vector2i(fleet.fraction_x, fleet.fraction_y), Vector2i(59, 30))
