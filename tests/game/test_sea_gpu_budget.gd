# 验收：ACC-X-DEVICE、ACC-M13-PRESENT
# 航海渲染预算、海陆裁剪与移动端树缓存。
extends HdReleaseTest

const ROOT: String = "res://content/art/hd2d/sea/chunks"


func test_frame_cap_is_only_for_mobile_displays() -> void:
	var saved: int = Engine.max_fps
	var ticks: int = Engine.physics_ticks_per_second
	Engine.max_fps = 117
	MobilePlatformServices._apply_frame_cap(false, false)
	assert_eq(Engine.max_fps, 117)
	MobilePlatformServices._apply_frame_cap(true, true)
	assert_eq(Engine.max_fps, 117)
	MobilePlatformServices._apply_frame_cap(true, false)
	assert_eq(Engine.max_fps, 60)
	assert_eq(Engine.physics_ticks_per_second, ticks)
	Engine.max_fps = saved


func test_quality_budgets_do_not_share_mobile_overrides() -> void:
	var desktop: Hd2dSeaQuality = Hd2dSeaQuality.new(false)
	var mobile: Hd2dSeaQuality = Hd2dSeaQuality.new(true)
	assert_eq(desktop.tree_keep, [0.35, 0.65, 1.0])
	assert_eq(desktop.tree_radius, [44.0, 52.0, 60.0])
	assert_eq(desktop.tree_shadow, [false, false, true])
	assert_eq(desktop.terrain_segments, [4, 8, 8])
	assert_eq(desktop.water_segments, [1, 2, 4])
	assert_eq(desktop.water_detail, [0, 1, 2])
	assert_eq(desktop.trail_points, [8, 16, 16])
	assert_eq(mobile.tree_keep, [0.25, 0.45, 0.65])
	assert_eq(mobile.tree_radius, [28.0, 36.0, 44.0])
	assert_eq(mobile.tree_shadow, [false, false, false])
	assert_eq(mobile.terrain_segments, [2, 4, 4])
	assert_eq(mobile.water_segments, [1, 2, 2])
	assert_eq(mobile.water_detail, [0, 1, 1])
	assert_eq(mobile.trail_points, [6, 8, 10])
	assert_eq(Hd2dSeaQuality.new().mobile, Hd2dStage.is_mobile_renderer())


func test_mobile_tree_meshes_preserve_envelopes_and_linear_biome_tint() -> void:
	var source: Hd2dSeaChunkSource = Hd2dSeaChunkSource.new(ROOT)
	var shared: Hd2dSeaShared = Hd2dSeaShared.new(source)
	shared.quality = Hd2dSeaQuality.new(true)
	var kinds: Dictionary = {}
	var count: int = 0
	for file: String in DirAccess.get_files_at(ROOT.path_join("trees")):
		if not file.ends_with(".res"):
			continue
		var key: String = file.get_basename()
		var original: Mesh = load(source.tree_path(key))
		var tree: ArrayMesh = shared.tree_mesh(key) as ArrayMesh
		assert_same(tree, shared.tree_mesh(key))
		var mat := tree.surface_get_material(0) as ShaderMaterial
		var original_mat := original.surface_get_material(0) as BaseMaterial3D
		assert_not_null(mat, key)
		assert_same(mat.shader, Hd2dSeaShared.MobileTree.SHADER)
		var tint: Color = mat.get_shader_parameter("tint")
		assert_eq(tint, original_mat.albedo_color, key)
		assert_false(original_mat.vertex_color_is_srgb)
		kinds[key.get_slice("_", key.count("_"))] = true
		assert_true(tree.get_aabb().is_equal_approx(original.get_aabb()), key)
		assert_between(tree.surface_get_array_len(0), 12, 36, key)
		assert_between(tree.surface_get_array_index_len(0) / 3, 16, 32, key)
		assert_true(bool(tree.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR))
		count += 1
	assert_gte(count, 23)
	assert_true(kinds.has_all(["broadleaf", "bush", "canopy", "palm", "conifer2", "acacia2"]))


func test_sector_culling_checks_every_sample_and_neighbouring_half_cell() -> void:
	var origin: Vector2i = Vector2i(8, 8)
	for step: int in [4, 8]:
		var grid: Vector2i = Vector2i.ONE * (32 * step + 1)
		var data: PackedByteArray = PackedByteArray()
		data.resize(grid.x * grid.y * 2)
		for water: bool in [false, true]:
			data.fill(255 if water else 0)
			assert_true(Hd2dSeaChunk._hidden_sector(data, grid, step, origin, 128, water))
			for offset: Vector2i in [
				Vector2i(1, 1), Vector2i(16 * step + step / 2, 5), Vector2i(-step / 2, 0)
			]:
				var sample: Vector2i = origin * step + offset
				var i: int = 2 * (sample.y * grid.x + sample.x)
				data[i] = 128
				assert_false(
					Hd2dSeaChunk._hidden_sector(data, grid, step, origin, 128, water), "窄河、岛尖或邻区海岸"
				)
				data[i] = 255 if water else 0
		assert_false(
			Hd2dSeaChunk._hidden_sector(data, grid, step, Vector2i(-8, 0), 128, true), "外扩海面"
		)


func test_ceuta_sector_counts_and_texture_filters() -> void:
	var source: Hd2dSeaChunkSource = Hd2dSeaChunkSource.new(ROOT)
	var shared: Hd2dSeaShared = Hd2dSeaShared.new(source)
	shared.quality = Hd2dSeaQuality.new(true)
	assert_true(shared.load_all())
	var resource: Resource = load(source.path(Vector2i(0, 2)))
	shared.load_trees(resource)
	var chunk: Hd2dSeaChunk = Hd2dSeaChunk.build_at_core(
		shared, resource, "", 0.0, Vector2(140, 381), Hd2dSeaQuality.HIGH
	)
	autofree(chunk)
	# 全分辨率高度图逐点核算，含扇区外半格。海面含外扩部分，不能用地形的起点。
	assert_eq(chunk._terrain.size(), 162)
	assert_eq(chunk._water.size(), 354)
	assert_false(chunk.has_node("water/PolarIce"), "非极地区块无冰原")
	assert_eq(shared.terrain_mesh(2).subdivide_width, 63)
	assert_eq(shared.water_mesh(2).subdivide_width, 31)
	var detail: int = chunk.water_mat.get_shader_parameter("detail")
	assert_eq(detail, 1)
	assert_gt(chunk.tree_instances(), 0)
	assert_gt(chunk._peaks.size(), 0)
	for peak: MultiMeshInstance3D in chunk._peaks:
		assert_eq(peak.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	assert_eq(chunk.set_lamps([Vector3.UP], Vector3.ZERO, Color.WHITE, 2.0, 3.0), 0)
	assert_true(chunk._lamps.is_empty())
	assert_true(shared._shadow_proxies.is_empty())
	for sector: Dictionary in chunk._tree_secs.values():
		var shadows: Array = sector["shadow"]
		assert_true(shadows.is_empty())
		for item: MultiMeshInstance3D in sector["mmi"]:
			assert_true(item.multimesh.use_colors)
			assert_eq(item.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	for key: String in ["hmap", "coast", "biome", "pg_mode", "pg_sand", "pg_rock"]:
		var tex: ImageTexture = chunk.ground_mat.get_shader_parameter(key)
		assert_eq(tex.get_image().has_mipmaps(), key in ["pg_sand", "pg_rock"], key)
	for key: String in ["normal_tex", "river_tex", "depth_tex"]:
		var tex: ImageTexture = chunk.water_mat.get_shader_parameter(key)
		assert_eq(tex.get_image().has_mipmaps(), key == "normal_tex", key)


func test_sea_mobile_pixel_budget_only_reduces_high_resolution_3d() -> void:
	for size: Vector2 in [Vector2(3040, 1904), Vector2(3088, 1440), Vector2(2160, 1584)]:
		var scale: float = Hd2dStage.mobile_scale_cap(size, 1.0, Hd2dSeaQuality.MOBILE_PIXELS)
		assert_almost_eq(size.x * size.y * scale * scale, 1_000_000.0, 1.0)
		assert_lt(scale, Hd2dStage.mobile_scale_cap(size, 1.0))
	assert_eq(
		Hd2dStage.mobile_scale_cap(Vector2(1280, 720), 1.0, Hd2dSeaQuality.MOBILE_PIXELS), 1.0
	)


func test_leaving_city_does_not_reset_next_mobile_stage_at_end_of_frame() -> void:
	var viewport: SubViewport = SubViewport.new()
	add_child_autofree(viewport)
	viewport.size = Vector2i(3040, 1904)
	var city: Hd2dStage = Hd2dStage.new()
	viewport.add_child(city)
	city.queue_free()
	var sea: Hd2dStage = Hd2dStage.new()
	sea.mobile_pixel_limit = Hd2dSeaQuality.MOBILE_PIXELS
	viewport.add_child(sea)
	sea.set_tier(Hd2dStage.TIER_HIGH)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(viewport.size, Vector2i(3040, 1904))
	assert_almost_eq(viewport.scaling_3d_scale, sea.render_scale(), 0.000001)
	if Hd2dStage.is_mobile_renderer():
		assert_lt(viewport.scaling_3d_scale, 0.42)
		assert_eq(viewport.screen_space_aa, Viewport.SCREEN_SPACE_AA_FXAA)
	sea.free()
	assert_eq(viewport.scaling_3d_scale, 1.0)
	assert_eq(viewport.screen_space_aa, Viewport.SCREEN_SPACE_AA_DISABLED)


func test_mobile_preload_keeps_atlantic_margin_and_skips_distant_lisbon_neighbour() -> void:
	var terrain: Hd2dSeaTerrain = Hd2dSeaTerrain.new()
	autofree(terrain)
	terrain.shared = Hd2dSeaShared.new(Hd2dSeaChunkSource.new(ROOT))
	terrain.shared.quality = Hd2dSeaQuality.new(true)
	terrain.focus = Vector2(120, 358)
	assert_eq(terrain._wanted(), [Vector2i(0, 2)])
	terrain.focus = Vector2(149, 384)
	assert_true(Vector2i(0, 3) in terrain._wanted())
	terrain.focus = Vector2(60, 358)
	assert_true(Vector2i(8, 2) in terrain._wanted())
	terrain.focus = Vector2(2100, 358)
	assert_true(Vector2i(0, 2) in terrain._wanted())
	terrain.shared.quality = Hd2dSeaQuality.new(false)
	terrain.focus = Vector2(120, 358)
	assert_true(Vector2i(0, 3) in terrain._wanted())


func test_zoom_extends_tree_upload_to_far_corners() -> void:
	var quality := Hd2dSeaQuality.new(true)
	for tier: int in 3:
		assert_eq(quality.upload_radius(tier, 17.68), 28.0)
		assert_eq(quality.upload_radius(tier, 26.0), 36.0)
		assert_eq(quality.upload_radius(tier, 38.9), 44.0)
		var desktop := Hd2dSeaQuality.new(false)
		assert_eq(desktop.upload_radius(tier, 17.68), Hd2dSeaQuality.TREE_RADIUS[tier])
	var chunk := Hd2dSeaChunk.new()
	autofree(chunk)
	chunk._shared = Hd2dSeaShared.new(Hd2dSeaChunkSource.new(ROOT))
	chunk._shared.quality = quality
	var corner := Vector2i(1, 1)
	chunk._tree_secs[corner] = {"up": false}
	assert_true(chunk.tree_sectors_wanted(Vector2.ZERO).is_empty())
	assert_eq(chunk.tree_sectors_wanted(Vector2.ZERO, 38.9), [corner])


func test_mobile_pool_follows_twilight_and_chunk_lifetime() -> void:
	var layer := Hd2dPortMarkerLayer.new()
	add_child_autofree(layer)
	layer._mobile = true
	layer.configure(Hd2dSceneDesc.new().scene(&"sea"), 1.0, null)
	var chunk := Hd2dSeaChunk.new()
	add_child(chunk)
	chunk.ports = [{"id": 2, "x": 3, "y": 4, "h": 0.1}]
	layer.sync_known({2: true})
	layer.attach_chunk(chunk)
	var pool := chunk.get_node("NightLight_2/LampPool") as MeshInstance3D
	var plane := pool.mesh as PlaneMesh
	assert_eq(plane.size, Vector2(6, 6))
	var mat := plane.material as ShaderMaterial
	assert_same(mat.shader, Hd2dPortMarkerLayer.POOL_SHADER)
	for amount: float in [0.0, 0.005, 0.006, 0.75, 1.0, 0.005, 0.0]:
		layer.set_night_amount(amount)
		assert_eq(pool.visible, amount > 0.005)
		assert_eq(pool.is_visible_in_tree(), amount > 0.005)
		var strength: float = mat.get_shader_parameter("night_amount")
		assert_almost_eq(strength, amount, 0.00001)
	chunk.free()
	assert_false(is_instance_valid(pool))
	assert_true(layer.night_lights().is_empty())


func test_lamp_loop_excluded_from_mobile_shaders() -> void:
	for shader: Shader in [Hd2dSeaShared.GROUND_SHADER, Hd2dSeaShared.WATER_SHADER]:
		var code: String = shader.code
		var start: int = code.rfind("#if CURRENT_RENDERER != RENDERER_MOBILE")
		var call: int = code.find("lamp_light(")
		assert_gt(start, 0)
		assert_gt(call, start)
		assert_lt(call, code.find("#endif", start))
		assert_eq(code.count("lamp_light("), 1)


func test_polar_ice_is_outside_world_and_wraps_with_chunk() -> void:
	var source := Hd2dSeaChunkSource.new(ROOT)
	var shared := Hd2dSeaShared.new(source)
	assert_true(shared.load_all())
	for key: Vector2i in [Vector2i(0, 0), Vector2i(8, 7)]:
		var resource: Resource = load(source.path(key))
		shared.load_trees(resource)
		var north := key.y == 0
		var core_x := float(key.x * Hd2dSeaChunkSource.CHUNK_W)
		var chunk := Hd2dSeaChunk.build_at_core(
			shared, resource, "", core_x, Vector2(core_x, key.y * 135), 2 if north else 0
		)
		autofree(chunk)
		var ice := chunk.get_node_or_null("water/PolarIce") as MeshInstance3D
		assert_not_null(ice)
		if ice == null:
			continue
		var bounds := ice.transform * ice.get_aabb()
		var edge := bounds.end.z if north else bounds.position.z
		assert_almost_eq(edge + chunk.position.z, 0.0 if north else 1080.0, 0.001)
		assert_gte(bounds.size.z, Hd2dSeaChunk.WATER_MARGIN)
		var seam := bounds.position.x if north else bounds.end.x
		assert_almost_eq(seam + chunk.position.x, 0.0 if north else 2160.0, 0.001)
		var mat := ice.material_override as ShaderMaterial
		var period: float = mat.get_shader_parameter("world_width")
		assert_eq(period, float(Hd2dSeaChunkSource.WORLD_W))
		assert_string_contains(mat.shader.code, "ice_plate(")
		for shader: Shader in [Hd2dSeaShared.GROUND_SHADER, Hd2dSeaChunk.BAKE_SHADER, mat.shader]:
			assert_string_contains(shader.code, "hd2d_sea_ice.gdshaderinc")
		assert_false(mat.shader.code.contains("TIME"))
		chunk.place_at_core(core_x - period)
		assert_almost_eq(seam + chunk.position.x, -2160.0 if north else 0.0, 0.001)


func test_half_height_map_preserves_east_and_south_ice_edges() -> void:
	var heights := Image.create_empty(5, 5, false, Image.FORMAT_LA8)
	heights.fill(Color.WHITE)
	var low := Hd2dSeaChunk._img(heights.save_png_to_buffer(), true, true)
	assert_eq(low.get_size(), Vector2i(3, 3))
	for i in 3:
		assert_eq(low.get_pixel(2, i).r, 1.0, "接缝东缘不补零")
		assert_eq(low.get_pixel(i, 2).g, 1.0, "南极末行不补零")
