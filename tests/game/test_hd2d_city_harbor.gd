# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-city.md §1.3（港内水面复用 H3 水面贴图与着色器）；审计 HD2D-18、ART-22。
# 港内水面：water、hull、sail 格连成网格，挂海上水面着色器（1 格按 5 米），离岸距离按地图算，
# 海色取港口所在海上区块；没有区块时用默认海色。
extends GutTest


func _lisbon() -> CityMapDef:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/000.json")
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	return CityMapDef.from_dict(row)


## 一列陆地在左：离岸距离按格数逐列加一（直走），换成着色器的格（5 米一格）再除以 6；斜向按 √2 计。
func test_shore_depth_counts_cells_from_land() -> void:
	var water: PackedByteArray = PackedByteArray([0, 1, 1, 1, 0, 1, 1, 1])
	var image: Image = Hd2dCityHarbor.shore_depth(water, 4, 2)
	assert_eq(image.get_size(), Vector2i(4, 2))
	assert_eq(image.get_pixel(0, 0).r8, 0, "陆地")
	for x: int in [1, 2, 3]:
		var expected: float = x / Hd2dCityHarbor.CELL_METERS / 6.0
		assert_almost_eq(image.get_pixel(x, 0).r, expected, 0.0001, "第 %d 列" % x)
	var corner: Image = Hd2dCityHarbor.shore_depth(
		PackedByteArray([0, 1, 1, 1, 1, 1, 1, 1, 1]), 3, 3
	)
	var diagonal: float = sqrt(8.0) / Hd2dCityHarbor.CELL_METERS / 6.0
	assert_almost_eq(corner.get_pixel(2, 2).r, diagonal, 0.0001, "斜向按欧氏距离，不是曼哈顿 4 步")
	var open: Image = Hd2dCityHarbor.shore_depth(PackedByteArray([1, 1]), 2, 1)
	assert_almost_eq(open.get_pixel(0, 0).r, 1.0, 0.001, "没有陆地时当外海")


func test_palette_falls_back_without_chunks() -> void:
	assert_eq(Hd2dCityHarbor.sample_palette("", Vector2i(10, 10)), Hd2dCityHarbor.DEFAULT_PALETTE)
	assert_eq(
		Hd2dCityHarbor.sample_palette("user://no-chunks", Vector2i(10, 10)),
		Hd2dCityHarbor.DEFAULT_PALETTE
	)


func test_lisbon_harbor_water_uses_sea_shader_over_water_cells() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(map, Hd2dSceneDesc.new().tileset(0))
	var water: PackedByteArray = Hd2dCityHarbor.water_cells(geometry)
	var count: int = water.count(1)
	assert_gt(count, 500, "里斯本下半屏是港内海面")
	var harbor: Hd2dCityHarbor = Hd2dCityHarbor.new()
	var node: MeshInstance3D = harbor.build(geometry)
	assert_not_null(node)
	var mesh: ArrayMesh = node.mesh
	var indices: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	# 整格是水的格两个三角形；岸边按细格另出（数量不定，只核对多出来）；
	# 边缘连续水段另补外裙与角块（取景限位的兜底，hd2d.md §6）。
	var fine: PackedByteArray = Hd2dCityHarbor.fine_cells(geometry)
	var stride: int = map.width * Hd2dCityHarbor.FINE
	var full: int = 0
	for y: int in map.height:
		for x: int in map.width:
			var wet: int = 0
			for index: int in 16:
				wet += fine[(y * 4 + index / 4) * stride + x * 4 + index % 4]
			full += 1 if wet == 16 else 0
	assert_gt(indices.size(), full * 6, "整格水面之外还有岸边细格和外裙")
	assert_eq(indices.size() % 3, 0)
	var low_node: MeshInstance3D = Hd2dCityHarbor.new("", Vector2i(-1, -1), 0).build(geometry)
	var low_mesh: ArrayMesh = low_node.mesh
	var low: PackedInt32Array = low_mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	assert_lt(low.size(), indices.size(), "低档横向合并连续整湿格")
	assert_lt(low.size() / 3, 10000, "低档港内水面预算")
	low_node.free()
	var box: AABB = mesh.get_aabb()
	assert_almost_eq(box.end.z, map.height + Hd2dCityGround.APRON_M, 0.001, "南边水面延伸")
	var material: ShaderMaterial = node.material_override
	assert_eq(material.shader, Hd2dCityHarbor.WATER_SHADER)
	var clamped: bool = material.get_shader_parameter(&"clamp_outside")
	assert_true(clamped, "只在渐变带外钳制到远水")
	var meters: float = material.get_shader_parameter(&"cell_meters")
	assert_eq(meters, Hd2dCityHarbor.CELL_METERS)
	var fleck: float = material.get_shader_parameter(&"fleck_scale")
	assert_eq(fleck, Hd2dCityHarbor.CELL_METERS, "碎浪斑点与高光点按实际米数，不放大成方块")
	var depth: Texture2D = material.get_shader_parameter(&"depth_tex")
	var upsample: float = Hd2dCityHarbor.DEPTH_UPSAMPLE
	var pad: int = Hd2dCityHarbor.FADE_CELLS
	var extent := Vector2(map.width, map.height) + Vector2.ONE * pad * 2
	assert_eq(depth.get_size(), extent * upsample, "离岸距离图含四侧过渡带")
	var region: Vector2 = material.get_shader_parameter(&"region_size")
	var offset: Vector3 = material.get_shader_parameter(&"tile_off")
	assert_eq(region, extent / meters)
	assert_eq(offset, Vector3(-pad, 0, -pad) / meters, "港内坐标不偏移")
	assert_gt(node.position.y, 0.0, "略高于地面")
	var rest: float = material.get_shader_parameter(&"swell_rest")
	assert_eq(rest, 1.0, "浪谷不低于静水面，不沉到地面层水格占位色下面（RC-113）")
	harbor.advance(0.5)
	var clock: float = material.get_shader_parameter(&"wave_time")
	assert_almost_eq(clock, 0.5, 0.0001, "浪的时钟随视图推进")
	node.free()


## 海色取港口所在海上区块（里斯本）；区块未随检出（LFS 指针）时不计为通过。
func test_lisbon_palette_comes_from_sea_chunk() -> void:
	var root: String = Hd2dSeaGround.chunk_root("", ArtResolver.new())
	var source: Hd2dSeaChunkSource = Hd2dSeaChunkSource.new(root)
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("须设置 NEWKOUKAI2_DATA")
		return
	var data: GameData = GameData.load_from(directory)
	var port: PortDef = data.port(0)
	var cell: Vector2i = Vector2i(port.world_x, port.world_y)
	if not source.has(Hd2dSeaChunkSource.chunk_of(Vector2(cell))):
		pending("海上区块不在本检出；缺数据不计为通过")
		return
	var palette: Dictionary = Hd2dCityHarbor.sample_palette(root, cell)
	assert_eq(palette.keys().size(), Hd2dCityHarbor.PALETTE_KEYS.size())
	assert_ne(palette, Hd2dCityHarbor.DEFAULT_PALETTE, "取到区块里的海色")
	# 构造时就在调用方线程（主线程）取好海色，build() 在后台搭建线程里不再载入区块文件（#567）。
	assert_eq(Hd2dCityHarbor.new(root, cell).palette, palette, "构造时已取好海色")


## 9.13.3：岸边图块按原版像素的 4×4 掩码出细格水面（池岸不再是整格锯齿）；船台格不算水。
func test_lisbon_shore_follows_tile_masks() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(map, Hd2dSceneDesc.new().tileset(0))
	var fine: PackedByteArray = Hd2dCityHarbor.fine_cells(geometry)
	var stride: int = map.width * Hd2dCityHarbor.FINE
	var shore: Array[int] = []
	var pond: Array[int] = []
	for index: int in 16:
		shore.append(fine[(30 * 4 + index / 4) * stride + 6 * 4 + index % 4])
		pond.append(fine[(30 * 4 + index / 4) * stride + 12 * 4 + index % 4])
	# 图块 52（池岸西北角）："....|....|...#|.###"；图块 53（池水，北沿一条沙）："....|####|####|####"。
	assert_eq(shore, [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 1, 1], "岸边图块的水角")
	assert_eq(pond, [0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1], "水图块北沿露出沙边")
	assert_eq(geometry.art_key(Vector2i(12, 30), "material"), "ground_dirt", "露出的沙边铺沙土")


## 直接读 HarborWater 的索引三角形，掩码以外的水角也能查到。
func test_walkable_land_has_no_water_triangles() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not PackFiles.exists(directory.path_join("maps/city/094.json")):
		pending("海岸网格回归需要真实地图")
		return
	var data: GameData = GameData.load_from(directory)
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var samples: Dictionary = {
		94: [Vector2i(84, 70)],
		18: [Vector2i(20, 52)],
		27: [Vector2i(0, 30), Vector2i(5, 37)],
		46: [Vector2i(1, 59)]
	}
	for id: int in samples:
		var map: CityMapDef = data.city_map(id)
		var region: StringName = reader.culture_region(data.port(id).key)
		var geo: Hd2dCityGeometry = Hd2dCityGeometry.new(
			map, reader.tileset(map.tileset_id), 1.0, ArtResolver.new(), region
		)
		geo.prop_rules = reader.city_props()
		for tier: int in [0, 1, 2]:
			var node: MeshInstance3D = Hd2dCityHarbor.new("", Vector2i.ZERO, tier).build(geo)
			var arrays: Array = node.mesh.surface_get_arrays(0)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for cell: Vector2i in samples[id]:
				assert_true(geo.stands_on(cell))
				var inside: int = 0
				for i: int in range(0, indices.size(), 3):
					var center: Vector3 = (
						(vertices[indices[i]] + vertices[indices[i + 1]] + vertices[indices[i + 2]])
						/ 3.0
					)
					if Vector2i(floori(center.x), floori(center.z)) == cell:
						inside += 1
				assert_eq(inside, 0, "港 %d 档 %d 路面 %s" % [id, tier, cell])
			node.free()


func test_port_13_low_budget_after_build() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not PackFiles.exists(directory.path_join("maps/city/013.json")):
		pending("低档预算需要真实地图")
		return
	var data: GameData = GameData.load_from(directory)
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var map: CityMapDef = data.city_map(13)
	var geo: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(map.tileset_id), 1.0, ArtResolver.new(), &"south_europe"
	)
	geo.detail = 0
	geo.prop_rules = reader.city_props()
	add_child_autofree(geo.build())
	var node: MeshInstance3D = Hd2dCityHarbor.new("", Vector2i.ZERO, 0).build(geo)
	add_child_autofree(node)
	var indices: PackedInt32Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var triangles: int = indices.size() / 3
	gut.p("港 13 实际建城后低档水面 %d 三角形" % triangles)
	assert_between(triangles, 1, 10000)


func test_apron_depth_fades_to_uniform_open_water() -> void:
	var depth := Image.create(8, 4, false, Image.FORMAT_RF)
	depth.fill_rect(Rect2i(0, 0, 4, 4), Color.WHITE)
	var padded := Hd2dCityHarbor._fade_depth(depth)
	var pad: int = Hd2dCityHarbor.FADE_CELLS * Hd2dCityHarbor.DEPTH_UPSAMPLE
	assert_eq(padded.get_format(), Image.FORMAT_RH)
	assert_eq(padded.get_pixel(pad, pad - 1).r, 1.0)
	assert_eq(padded.get_pixel(pad + 7, pad - 1).r, 0.0)
	var contrast: float = 1.0
	for y: int in range(pad - 1, -1, -1):
		var difference := padded.get_pixel(pad, y).r - padded.get_pixel(pad + 7, y).r
		assert_lte(difference, contrast)
		contrast = difference
	assert_eq(contrast, 0.0, "不延续岸边深浅条纹")
	for corner: Vector2i in [Vector2i.ZERO, padded.get_size() - Vector2i.ONE]:
		assert_almost_eq(padded.get_pixelv(corner).r, 0.4, 0.001)


func test_apron_follows_partial_water_and_closes_narrow_inlet() -> void:
	# 北边只有半格湿，左右都是陆地。端点不能按整格补出，窄水口不能一直延到远端。
	var water := PackedByteArray([0, 1, 0, 0, 0, 0])
	var fine := PackedByteArray()
	fine.resize(12 * 8)
	fine[5] = 1
	fine[6] = 1
	for compact: bool in [false, true]:
		var mesh := Hd2dCityHarbor._mesh(water, 3, 2, 1.0, 16.0, fine, compact)
		var box := mesh.get_aabb()
		assert_lt(box.position.z, 0.0)
		assert_gt(box.position.z, -2.0)
		assert_gte(box.position.x, 1.0)
		assert_lte(box.end.x, 2.0)
		var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		assert_has(points, Vector3(1.25, 0, 0))
		assert_has(points, Vector3(1.75, 0, 0))
