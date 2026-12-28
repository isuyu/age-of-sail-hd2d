# 验收：无（Item 151，立面、昼夜窗光和挂牌的表现层几何约束）
# 运行时全栋等比缩放（wings.x == wings.y == scale_y，禁止对同一模型的左右两翼做不等比拉扯变形）。
# 外形设计本身允许并鼓励按地域建筑美学做原生非对称（如钟楼、宣礼塔、圆塔、转角侧门等）。
extends GutTest

const SAMPLES := {8: 3, 26: 3, 28: 4, 29: 1, 61: 1, 85: 6}


func test_streets_and_signs() -> void:
	var directory := OS.get_environment("NEWKOUKAI2_DATA")
	if not PackFiles.dir_exists(directory.path_join("maps/city")):
		pending("全港实景需要城市地图")
		return
	var art := ArtResolver.new("user://missing")
	var reader := Hd2dSceneDesc.new()
	var houses := 0
	var doors := 0
	var signs := 0
	for port: int in 130:
		var g := CityPortBuild.geometry(directory, port, art)
		var maker := Hd2dCitySigns.new(reader.city_signs(), art)
		Hd2dCitySigns.bind_to(maker, g)
		var scene := g.build()
		var boards := maker.build(g.map)
		assert_null(scene.find_child("Landing", true, false))
		for h: Hd2dCityHouses.House in g.houses.houses:
			var tag := "%d 港 %d,%d" % [port, h.x0, h.z0]
			var place: Hd2dCityFrontage.Placement = h.get_meta(&"street_placement")
			var shed := h.x1 - h.x0 == 3 and h.z1 - h.z0 == 2 and h.door_keys.is_empty()
			assert_gte(place.scale_y, 0.60 if shed else 0.72, tag)
			assert_eq(place.wings, Vector2.ONE * place.scale_y, tag)
			var box: AABB = h.get_meta(&"street_box")
			# 同时量实际交给渲染器的网格，防止门位元数据正确而模型错位。
			var model := (
				scene.find_child("HouseModel_%d_%d" % [h.x0, h.z0], true, false) as MeshInstance3D
			)
			var actual := model.transform * model.get_aabb()
			assert_almost_eq(actual.position.x, box.position.x, 0.005, tag)
			assert_almost_eq(actual.end.x, box.end.x, 0.005, tag)
			assert_almost_eq(actual.end.z, box.end.z, 0.005, tag)
			assert_true(box.position.x >= h.wx0 and box.end.x <= h.wx1, tag)
			assert_true(box.position.z >= h.wz0 and box.end.z <= h.wz1, tag)
			if place.second == 0:
				assert_almost_eq(box.size.x, place.box.size.x * place.scale_y, 0.001, tag)
				assert_almost_eq(box.size.z, place.box.size.z * place.scale_y, 0.001, tag)
			houses += 1
		for d: Dictionary in g.map.doors:
			var x: int = d.x
			var y: int = d.y
			var cell := Vector2i(x, y)
			var kind: int = d.building_id
			if not maker.is_valid_door(g.map, cell, kind):
				continue
			doors += 1
			if kind == 5:
				continue
			var place := Hd2dCitySigns._street_at(cell, g)
			var tag := "%d 港 %s" % [port, cell]
			assert_not_null(place, tag)
			var center := cell.x + 1.0
			assert_true(center == place.origin.x or center == place.origin.x + place.spacing, tag)
			assert_almost_eq(place.origin.z, g.sign_wall_front(cell), 0.05, tag)
			var frame: Vector2 = g.houses.gate_frames.get(cell, Vector2.ZERO)
			assert_gt(frame.x, 0.0, tag)
			assert_gt(frame.y, 0.0, tag)
			assert_gte(center - frame.x / 2, place.wall.x - 0.001, tag)
			assert_lte(center + frame.x / 2, place.wall.y + 0.001, tag)
			assert_lte(frame.y, place.eave - 0.149, tag)
			# 入口底层不能被整扇窗封住，双门分别验证。
			for hole: Rect2 in place.windows:
				assert_false(hole.has_point(Vector2(center, 1.3 * place.scale_y)), tag)
			var key := maker.key_for(kind, g.map.tileset_id)
			if key.is_empty():
				continue
			var node := boards.get_node("Sign_%d_%s" % [kind, key]) as Node3D
			_check_board(node, place, center, tag)
			signs += 1
			if SAMPLES.get(port, -1) == kind:
				_check_sample(g, node, place, port)
		scene.free()
		boards.free()
		await get_tree().process_frame
	assert_eq([houses, doors, signs], [1043, 889, 860])


func _check_board(
	node: Node3D, place: Hd2dCityFrontage.Placement, center: float, tag: String
) -> void:
	var board := node.get_node("Board") as Node3D
	var edge := board.get_node("Edge") as MeshInstance3D
	var box := node.transform * board.transform * edge.transform * edge.get_aabb()
	var plate := Rect2(box.position.x, box.position.y, box.size.x, box.size.y)
	assert_gte(plate.size.x, 0.59999, tag)
	assert_gte(plate.position.y, 0.95, tag)
	var distance := absf(plate.get_center().x - center)
	assert_lte(distance, 3.0, tag)
	if place.mirror_x or minf(center - place.lot.x, place.lot.y - center) <= 1.0:
		assert_lte(distance, 2.2, tag)
	assert_lte(box.end.z, place.origin.z + 0.02, tag)
	assert_true(plate.position.x >= place.lot.x and plate.end.x <= place.lot.y, tag)
	assert_true(plate.position.x >= center + 1 or plate.end.x <= center - 1, tag)
	# 同时检查正面与原生俯视镜头投到墙上的范围。
	var drop := maxf(0, box.end.z - place.wall_z) * tan(deg_to_rad(44.0))
	var projected := plate.expand(plate.position - Vector2.DOWN * drop)
	for hole: Rect2 in place.windows:
		assert_false(projected.intersects(hole), tag)
	var arm := node.get_node_or_null("Arm") as MeshInstance3D
	if node.has_node("Post"):
		assert_gte(plate.position.y, 1.10, tag)
	elif arm == null:
		assert_true(node.has_node("Plaque") or node.has_node("PorchBeam"), tag)
		assert_gte(plate.position.x, place.wall.x, tag)
		assert_lte(plate.end.x, place.wall.y, tag)
		assert_lte(plate.end.y, place.eave - 0.08, tag)
	else:
		var extent := node.transform * arm.transform * arm.get_aabb()
		assert_lte(extent.end.y, place.eave - 0.15, tag)
		assert_lte(extent.end.z, place.origin.z + 0.02, tag)
		assert_true(plate.position.x >= place.wall.x and plate.end.x <= place.wall.y, tag)
		assert_true(roundi(plate.size.x * 100) in [120, 96, 84, 72, 66], tag)


func _check_sample(
	g: Hd2dCityGeometry, node: Node3D, place: Hd2dCityFrontage.Placement, port: int
) -> void:
	if port in [8, 26]:
		assert_almost_eq(place.scale_y, 1.975 / 2.4, 0.001)
	if port in [28, 29]:
		assert_true(node.has_node("Arm"))
	if port in [8, 26]:
		assert_true(node.has_node("Plaque"))
	if port == 61:
		assert_true(node.has_node("Arm"))
	if port == 85:
		assert_eq(place.scale_y, 1.0)
		assert_eq(place.windows.size(), 2)
		assert_true(node.has_node("PorchBeam"))
		assert_lt(absf(node.position.x - place.origin.x), 1.8)
	var count := 0
	for material: ShaderMaterial in g.houses.glow_materials:
		if not material.has_meta(&"window_glass"):
			continue
		count += 1
		var roughness: float = material.get_shader_parameter(&"u_roughness")
		assert_almost_eq(roughness, 0.24, 0.001)
		var previous := 0.0
		for key: StringName in [&"evening", &"night", &"day"]:
			g.houses.set_glow(key)
			var light: Color = material.get_shader_parameter(&"emission_color")
			if key == &"day":
				assert_eq(light.r, 0.0)
			else:
				assert_gt(light.r, previous)
				assert_gt(light.g, light.b)
				previous = light.r
	assert_gte(count, 2)


func test_mirror_flips_normals_and_winding_without_changing_source() -> void:
	var p := Hd2dCityFrontage.Placement.new()
	p.mirror_x = true
	p.scale_y = 1.0
	p.box = AABB(Vector3(-0.95, 0, -2), Vector3(6, 4, 4))
	p.measure({"wall": [-0.75, 4.85, 1.9], "windows": [[1, 1, 2, 2], [3, 1, 4, 2]]})
	assert_eq(p.windows, [Rect2(-4, 1, 1, 1), Rect2(-2, 1, 1, 1)])
	var original := BoxMesh.new()
	var node := MeshInstance3D.new()
	# 连续两户复用同一份 GLB 预热数组，第二次镜像后的门、窗和法线须和第一次一致。
	original.set_meta(
		ModelCpuData.SURFACES, [[Mesh.PRIMITIVE_TRIANGLES, original.surface_get_arrays(0)]]
	)
	node.mesh = original
	p.apply(node)
	var first := node.mesh.surface_get_arrays(0)
	node.mesh = original
	p.apply(node)
	assert_eq(node.mesh.surface_get_arrays(0), first)
	var src := original.surface_get_arrays(0)
	var raw_points: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var raw_normals: PackedVector3Array = src[Mesh.ARRAY_NORMAL]
	var raw_indices: PackedInt32Array = src[Mesh.ARRAY_INDEX]
	var dst := node.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = dst[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = dst[Mesh.ARRAY_NORMAL]
	for i: int in points.size():
		assert_almost_eq(points[i].x, -raw_points[i].x, 0.001)
		assert_almost_eq(normals[i].x, -raw_normals[i].x, 0.001)
	var indices: PackedInt32Array = dst[Mesh.ARRAY_INDEX]
	for i: int in range(0, indices.size(), 3):
		assert_eq(indices[i], raw_indices[i + 1])
		assert_eq(indices[i + 1], raw_indices[i])
	node.free()
