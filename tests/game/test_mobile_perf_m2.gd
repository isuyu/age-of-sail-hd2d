# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT、ACC-X-DEVICE
# 航海环形地表、海战分区隔离、城内地坪与遮挡幽灵。
extends HdReleaseTest

const Clipmap = preload("res://game/views/hd2d/sea/runtime/hd2d_sea_clipmap.gd")
const ROOT: String = "res://content/art/hd2d/sea/chunks"


func test_ring_wrap_and_strips() -> void:
	var size := Vector2i.ONE * Clipmap.SIZE
	var origin := Rect2i(Vector2i(-8, -6), size)
	assert_eq(Clipmap.ring_pixel(origin.position), Vector2i(2040, 2042))
	assert_eq(Clipmap.ring_pixel(origin.end), Clipmap.ring_pixel(origin.position))
	assert_true(Clipmap.exposed(origin, origin).is_empty())
	for step: Vector2i in [
		Vector2i(40, 0), Vector2i(-40, 40), Vector2i(40, -40), Vector2i(2100, 0)
	]:
		var moved := Rect2i(origin.position + step, size)
		var strips := Clipmap.exposed(origin, moved)
		var drawn: Array[Rect2i] = []
		var total: int = 0
		for strip: Rect2i in strips:
			assert_false(strip.intersects(origin))
			assert_true(moved.encloses(strip))
			for part: Rect2i in Clipmap.patches(strip, Vector2i(0, 10)):
				assert_true(Rect2i(Vector2i.ZERO, size).encloses(part))
				for other: Rect2i in drawn:
					assert_false(part.intersects(other))
				drawn.append(part)
				total += part.get_area()
		assert_eq(total, moved.get_area() - moved.intersection(origin).get_area())
		if step == Vector2i(40, 0):
			assert_eq(total, 40 * Clipmap.SIZE)


func test_zoom_includes_far_corners_and_texel_margin() -> void:
	for scale: float in [0.7, 1.0, 2.2]:
		var half_width: float = 34.0 * scale * 0.52
		var rate: int = Clipmap.pixels_per_cell(half_width)
		var half: float = Clipmap.SIZE * 0.5 / rate
		# 16:9 实景最远角约 (17.87, 12.27) × 缩放，再给一整格中心对齐余量。
		assert_gt(half, 17.87 * scale + 1.0 + 1.0 / rate)
		assert_gte(rate, floori(39.0 / scale))
	assert_gte(Clipmap.SIZE * 0.5 / Clipmap.pixels_per_cell(42.0), 48.0)


func _fake_chunk(x: int, width: int) -> Hd2dSeaChunk:
	var chunk := Hd2dSeaChunk.new()
	autofree(chunk)
	chunk._shared = Hd2dSeaShared.new(Hd2dSeaChunkSource.new(ROOT))
	chunk.ground_mat = ShaderMaterial.new()
	chunk.ground_mat.shader = Hd2dSeaShared.GROUND_SHADER
	chunk.rect = Rect2(x, 0, width, 215)
	chunk.position.x = x
	return chunk


func _area(map: Clipmap) -> int:
	var total: int = 0
	for i: int in map._used:
		total += Vector2i(map._patches[i].size).x * Vector2i(map._patches[i].size).y
	return total


func test_chunk_arrival_and_atlantic_jump_reuse_same_texels() -> void:
	var map := Clipmap.new()
	autofree(map)
	var east := _fake_chunk(2160, 280)
	var west := _fake_chunk(1880, 280)
	map.update_window(Vector2(2159, 100), 17.68, [west])
	var partial: int = _area(map)
	map._drawn()
	map.update_window(Vector2(2159, 100), 17.68, [west, east])
	assert_eq(_area(map) + partial, Clipmap.SIZE * Clipmap.SIZE)
	var lhs: Texture2D = east.mobile_mat.get_shader_parameter(&"clipmap")
	var rhs: Texture2D = west.mobile_mat.get_shader_parameter(&"clipmap")
	assert_same(lhs, rhs)
	var old := Clipmap.ring_pixel(Vector2i(2160, 100) * map.density + map.ring_offset)
	west.rect.position.x -= 2160
	east.rect.position.x -= 2160
	map._drawn()
	map.update_window(Vector2(0, 100), 17.68, [east, west])
	assert_eq(_area(map), map.density * Clipmap.SIZE)
	assert_eq(Clipmap.ring_pixel(Vector2i(0, 100) * map.density + map.ring_offset), old)
	map._drawn()
	map.update_window(Vector2(0.9, 100), 17.68, [east, west])
	assert_eq(map.render_target_update_mode, SubViewport.UPDATE_DISABLED)
	map.update_window(Vector2(0, 100), 38.896, [east, west])
	assert_eq(_area(map), Clipmap.SIZE * Clipmap.SIZE)


func test_ordinary_chunk_overlap_preserves_cache_and_suspension_frees_target() -> void:
	var terrain := Hd2dSeaTerrain.new()
	terrain.set_process(false)
	add_child(terrain)
	var map := Clipmap.new()
	terrain.add_child(map)
	terrain._clipmap = map
	map.update_window(Vector2(239, 100), 17.68, [_fake_chunk(0, 280)])
	map._drawn()
	map.update_window(Vector2(240, 100), 17.68, [_fake_chunk(200, 320)])
	assert_eq(_area(map), map.density * Clipmap.SIZE)
	map._drawn()
	terrain.suspend()
	assert_null(terrain._clipmap)
	terrain.free()
	await get_tree().process_frame
	assert_false(is_instance_valid(map))


func test_battle_ground_keeps_zones_and_rock_slope() -> void:
	var battle := BattleTerrain.new()
	autofree(battle)
	battle.region = Rect2(0, 0, 2, 2)
	battle.land_desc = {"zone": true, "slope_rock": 0.8}
	var img := Image.create(4, 4, false, Image.FORMAT_RG8)
	var shared := Hd2dSeaShared.new(Hd2dSeaChunkSource.new(ROOT))
	battle._build_ground({"hmap": img, "inland": img, "coast": img}, shared, {})
	var mat := battle.ground_material
	assert_same(mat.shader, Hd2dSeaShared.GROUND_SHADER)
	var zoned: bool = mat.get_shader_parameter(&"zone_on")
	var slope: float = mat.get_shader_parameter(&"slope_rock")
	assert_true(zoned)
	assert_almost_eq(slope, 0.8, 0.001)


func test_city_bakes_only_on_mobile_and_releases_sources() -> void:
	var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	img.fill(Color("a87645"))
	var layers := Image.create(4, 4, false, Image.FORMAT_RGB8)
	var ground := Hd2dCityGround.build(img, layers, [], Vector2(4, 4), 2.0)
	var source: WeakRef = weakref(ground.material_override)
	add_child(ground)
	for i in 3:
		await get_tree().process_frame
	var mat := ground.material_override as ShaderMaterial
	var target := ground.get_node_or_null("CityGroundBake") as SubViewport
	var previous: Object = source.get_ref()
	if Hd2dStage.is_mobile_renderer():
		assert_same(mat.shader, Hd2dCityGround.MOBILE_SHADER)
		assert_not_null(target)
		assert_null(previous)
		if target != null:
			var baked: Texture2D = mat.get_shader_parameter(&"baked")
			assert_same(baked, target.get_texture())
			assert_eq(target.get_child_count(), 0)
			assert_eq(target.render_target_update_mode, SubViewport.UPDATE_DISABLED)
	else:
		assert_same(mat.shader, Hd2dCityGround.SHADER)
		assert_same(mat, previous)
		assert_null(target)
	ground.free()
	assert_false(is_instance_valid(target))


func test_city_can_leave_on_the_same_frame_as_entry() -> void:
	var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	var ground := Hd2dCityGround.build(img, img, [], Vector2(4, 4), 2.0)
	var source: WeakRef = weakref(ground.material_override)
	add_child(ground)
	ground.free()
	await get_tree().process_frame
	var previous: Object = source.get_ref()
	assert_null(previous)


func test_ghosts_follow_active_boxes_and_fade_out() -> void:
	var root := Node3D.new()
	var signs := Node3D.new()
	add_child_autofree(root)
	add_child_autofree(signs)
	var geometry := Hd2dCityGeometry.new(CityMapDef.new(), {}, 1.0)
	var material := ShaderMaterial.new()
	material.shader = Hd2dCityGeometry.FADE_SHADER
	material.set_shader_parameter(&"circle_fade", false)
	geometry.fade_materials.append(material)
	for x: int in [0, 10]:
		var house := MeshInstance3D.new()
		house.mesh = BoxMesh.new()
		house.material_override = material
		house.position.x = x
		root.add_child(house)
	Hd2dCityGhost.attach_city(root, signs, geometry, [])
	var first := root.get_child(0).get_node("Ghost") as GeometryInstance3D
	var second := root.get_child(1).get_node("Ghost") as GeometryInstance3D
	assert_false(first.visible or second.visible)
	var box := AABB(Vector3(9, -1, -1), Vector3.ONE * 2)
	for weight: float in [0.1, 1.0, 0.01]:
		geometry.set_focus(Vector2.ZERO, 0.0, 0.0, [box], [], PackedFloat32Array([weight]))
		assert_false(first.visible)
		assert_true(second.visible)
	geometry.set_focus(Vector2.ZERO, 0.0, 0.0)
	assert_false(first.visible or second.visible)


func test_circle_uses_camera_depth_and_screen_position() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(640, 360)
	view.own_world_3d = true
	add_child_autofree(view)
	var camera := Camera3D.new()
	view.add_child(camera)
	camera.make_current()
	var planes := Hd2dCityGhost._planes(camera, Vector2(0.5, 0.5), 0.05, 10.0)
	var near := AABB(Vector3(-0.5, -0.5, -6), Vector3.ONE)
	assert_true(Hd2dCityGhost._circled(near, planes))
	assert_false(Hd2dCityGhost._circled(AABB(Vector3(3, 0, -6), Vector3.ONE), planes))
	assert_false(Hd2dCityGhost._circled(AABB(Vector3(0, 0, -12), Vector3.ONE), planes))
	assert_false(Hd2dCityGhost._circled(near, []))
