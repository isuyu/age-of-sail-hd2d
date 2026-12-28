# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# Item 151：补丁后的全图拓扑、桥梁静态网格、港内水面与连续脚点。
extends GutTest

const SAMPLES: Dictionary[int, Vector2i] = {
	52: Vector2i(28, 57),
	13: Vector2i(38, 88),
	29: Vector2i(32, 54),
	35: Vector2i(61, 50),
	86: Vector2i(49, 80),
}


func test_all_city_maps() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not PackFiles.exists(directory.path_join("maps/city/100.json")):
		pending("全港桥梁需要真实城市地图")
		return
	var data := GameData.load_from(directory)
	var reader := Hd2dSceneDesc.new()
	var art := ArtResolver.new()
	var plan: Dictionary = reader.city_plan(art)
	var ports: int = 0
	for port: int in 101:
		var map: CityMapDef = data.city_map(port)
		assert_eq(map.map_id, port)
		var region: StringName = reader.culture_region("original:port:%d" % port)
		var geo := Hd2dCityGeometry.new(map, reader.tileset(map.tileset_id), 1, art, region)
		geo.prop_rules = plan
		var root: Node3D
		if SAMPLES.has(port):
			root = geo.build()
			_sample(geo, root, SAMPLES[port])
		else:
			root = geo.bridges.build(geo)
		var bridge: Hd2dCityBridges = geo.bridges
		_check_landings(geo)
		if not bridge.deck.is_empty():
			ports += 1
			var node: Node = root.get_node("Bridges") if SAMPLES.has(port) else root
			assert_true(
				node.has_node("Deck") and node.has_node("Rails") and node.has_node("Piers"),
				"港 %d" % port
			)
		var a: int = 0
		for cell: Vector2i in bridge.deck:
			assert_true(geo.stands_on(cell), "港 %d 桥格 %s 必须可走" % [port, cell])
			assert_false(bridge._reserved.has(cell))
			a += int(geo.category(cell) in ["quay", "coast"])
		for step: Vector2i in bridge._edges:
			for cell: Vector2i in bridge._edges[step]:
				assert_false(geo.stands_on(cell + step), "港 %d 护栏不可封路 %s" % [port, cell])
		gut.p(
			(
				"BRIDGE %d A=%d B=%d water=%d ramps=%d"
				% [port, a, bridge.deck.size() - a, bridge.water.size(), bridge.ramps.size()]
			)
		)
		root.free()
	assert_eq(ports, 58, "补丁后的城图按港去重")


## 直桥纵端接路，沙滩侧缘不伸跳板。转角码头和单侧临海的长堤保留原接陆面。
func _check_landings(geo: Hd2dCityGeometry) -> void:
	var bridge := geo.bridges
	var ramps := bridge.ramps
	match geo.map.map_id:
		52:
			for x: int in [28, 29]:
				assert_eq(ramps[Vector2i(x, 49)], [Vector2i.UP])
				assert_eq(ramps[Vector2i(x, 64)], [Vector2i.DOWN])
			for y: int in range(50, 53):
				assert_false(ramps.has(Vector2i(30, y)))
			assert_false(ramps.has(Vector2i(27, 63)))
			var walker := Hd2dCityWalker.new()
			for i: int in 13:
				var x: float = 30.0 + i * 0.01
				var side := walker.on_surface(Vector3(x, 0, 50.5), geo)
				var corner := walker.on_surface(Vector3(x, 0, 49.6), geo)
				assert_almost_eq(side.y, bridge.rise * (1.0 - i / 12.0), 0.0001)
				assert_almost_eq(corner.y, side.y * 0.5, 0.0001)
		86:
			for x: int in [49, 50]:
				assert_eq(ramps[Vector2i(x, 74)], [Vector2i.UP])
			for y: int in [75, 76]:
				assert_false(ramps.has(Vector2i(48, y)) or ramps.has(Vector2i(51, y)))
		44, 46:
			assert_eq(ramps.size(), 2)
			for cell: Vector2i in ramps:
				assert_eq(ramps[cell], [Vector2i.DOWN if geo.map.map_id == 44 else Vector2i.LEFT])
		35:
			for x: int in range(48, 64):
				assert_eq(ramps[Vector2i(x, 45)], [Vector2i.UP])
		29:
			for y: int in range(63, 77):
				assert_eq(ramps[Vector2i(60, y)], [Vector2i.LEFT])


func _sample(geo: Hd2dCityGeometry, root: Node3D, at: Vector2i) -> void:
	var bridge := geo.bridges
	var deck: MeshInstance3D = root.get_node("Bridges/Deck")
	var height: float = deck.mesh.get_aabb().end.y
	assert_gt(height, 0.12)
	assert_almost_eq(height, bridge.rise, 0.01)
	for label: String in ["Rails", "Piers", "Approach"]:
		var node: MeshInstance3D = root.get_node("Bridges/" + label)
		assert_gt((node.mesh as ArrayMesh).surface_get_array_len(0), 0)
		var mat: StandardMaterial3D = node.material_override as StandardMaterial3D
		assert_not_null(mat.albedo_texture, label)
		if label == "Piers":
			assert_almost_eq(node.mesh.get_aabb().position.y, -0.55, 0.001)
	var walker := Hd2dCityWalker.new()
	walker.place(at + Vector2i.UP)
	var feet: Vector2 = walker.shown() + Vector2(0.5, 1.0)
	var point := walker.on_surface(Vector3(feet.x, 0, feet.y), geo)
	assert_almost_eq(point.y, height, 0.01)
	var wet: PackedByteArray = Hd2dCityHarbor.water_cells(geo)
	var hard: PackedByteArray = Hd2dCityHarbor._hard_edges(geo, wet, {})
	var width: int = geo.map.width
	assert_true(bridge.water.has(at))
	for cell: Vector2i in bridge.water:
		assert_eq(wet[cell.y * width + cell.x], 1)
		assert_eq(hard[cell.y * width + cell.x], 1)
	for smooth: bool in [false, true]:
		var fine: PackedByteArray = Hd2dCityHarbor.fine_cells(geo, smooth)
		for i: int in 16:
			assert_eq(fine[(at.y * 4 + i / 4) * width * 4 + at.x * 4 + i % 4], 1)
	if geo.map.map_id == 52:
		for y: int in range(50, 64):
			for x: int in [28, 29]:
				assert_true(bridge.deck.has(Vector2i(x, y)))
		for i: int in 11:
			var foot := walker.on_surface(Vector3(29, 0, 49 + i * 0.1), geo)
			assert_almost_eq(foot.y, maxf(0, (i - 2) * 0.02), 0.0001)
		assert_eq(hard[57 * width + 27], 1)
		assert_eq(hard[57 * width + 30], 1)


## 一条宽 3 格的路跨过水渠。可换成宽半岛、单岸、码头广场或既有王宫桥。
func _channel(width: int, one_bank: bool = false, quay: bool = false) -> Hd2dCityGeometry:
	var map := CityMapDef.new()
	map.width = 16
	map.height = 16
	map.collision_meta = [0, 2, 2, 2]
	for y: int in map.height:
		for x: int in map.width:
			var tile: int = 0
			if y >= 4 and y < 12:
				if x >= 4 and x < 4 + width:
					tile = int(quay)
				elif x < 4 or not one_bank:
					tile = 2
			map.tiles.append(tile)
	var table: Dictionary = {
		"tiles":
		[
			{"id": 0, "category": "ground"},
			{"id": 1, "category": "quay"},
			{"id": 2, "category": "water"}
		]
	}
	return Hd2dCityGeometry.new(map, table)


func test_channel_requires_two_banks_and_respects_castle() -> void:
	assert_eq(_channel(3).bridges.water.size(), 24)
	assert_true(_channel(3, true).bridges.deck.is_empty())
	assert_true(_channel(6).bridges.deck.is_empty())
	assert_false(_channel(8, false, true).bridges.deck.has(Vector2i(7, 8)))
	var geo := _channel(3)
	geo.houses.spec = {"castle": {"bridges": [{"span": [4, 12], "rails": [4.1, 6.9]}]}}
	assert_true(geo.bridges.deck.is_empty())
	assert_true(geo.bridges.ramps.is_empty())
