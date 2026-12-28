# city_props.json 的 houses.regions.{样式}.map_rules.{地图号}.models 只替换画面，保留占地、门格和碰撞。
# enabled 默认关。entries 按顺序匹配，model 为 hd2d 模型键或变体数组。按 cells、facilities 或 kinds 挑户，
# min_width、max_width 限制沿街宽，every 按户散列挑。fit 为 footprint（铺满）、uniform（等比）或 width
# （须配 wall_m，往北伸出前检查空地）。even_fit 打开时按 Hd2dCityHouseEven 等比摆放。
# 模型 Y 朝上，门朝 +Z（南），yaw 后量包围盒，door_x（默认 0.5）对门格。height、lift 单位为米。
# sign 见 Hd2dCitySigns，props、prop_gap、yard、front_yard 控制摆件和院子。材质按 grade、defog、tint、
# ambient 调整后换淡出着色器，遮挡主角时混合，保留阴影。没有模型的户仍用程序墙体。
class_name Hd2dCityHouseModels
extends RefCounted

## 换成模型的户在 House 上记的元数据键（值为配置项）。
const META: StringName = &"house_model"
## 让出侧院的户在 House 上记的原门中心（世界 x，米）：户收窄后模型门仍对原来的门。
const DOOR_META: StringName = &"house_model_door"
## 多件变体时这一户挑定的模型键（_init 按行从西往东挑，相邻户不连着同一件）。
const PICK_META: StringName = &"house_model_pick"
## 主线程预先解析过的模型：缓存键（见 cache_key）→ PackedScene（可为 null）。后台搭城线程里只读这里
## （同 Hd2dCityMooredShips：线程里首次加载 glb 会卡住搭城）。键不含解析器实例号，重建会话不再逐圈新增。
static var _warm: Dictionary = {}
## 只在主线程记待退还键。新港预热命中的共享件自动续用。
static var _retiring: Dictionary = {}
## model_box 量过的包围盒：[缓存键, yaw] → AABB。
static var _boxes: Dictionary = {}
## 用例经 prime 塞进来的测试模型键；forget_primed 一并清掉，免得测试模型串到别的用例。
static var _primed: Array[String] = []
## 保护 _warm、_boxes、_primed（同 RC-459 Hd2dCityGrazing）：后台搭城线程会在缺项时写入，弃置的旧搭城任务、
## 新任务与主线程预热、同步搭建可能同时读写；载入模型、实例化量包围盒都在锁外做，写回时先放进去的为准。
static var _lock: Mutex = Mutex.new()

var _owner: Hd2dCityHouses
## 换成模型的户：[House, 配置项, PackedScene]。
var _chosen: Array = []


## 按 owner.spec 的 models 段挑出要换的户，在户上记 META。分户（plan）之后、搭网格之前调用。
func _init(owner: Hd2dCityHouses) -> void:
	_owner = owner
	var spec: Dictionary = Hd2dSceneDesc.section(owner.spec, "models")
	var art: ArtResolver = owner.geometry.art
	if not Hd2dSceneDesc.flag(spec, "enabled", false) or art == null:
		return
	var entries: Array[Dictionary] = _entries(spec)
	Hd2dCityFrontage.append_fixed(owner, entries, _chosen)
	var matched: Array = []
	for house: Hd2dCityHouses.House in owner.houses:
		for entry: Dictionary in entries:
			if not _matches(house, entry, owner):
				continue
			# fit=width（宅院按原比例）：往北伸出原占地的部分没有落脚处时这一条不算，接着看下一条（回退铺面）。
			if not _room_behind(owner, house, entry):
				continue
			matched.append([house, entry])
			break
	# 按行（北墙线）从西往东挑变体：西邻户挑定的件记在它东墙那一格上，本户避开它。
	matched.sort_custom(_row_order)
	var east_ends: Dictionary = {}
	for item: Array in matched:
		var house: Hd2dCityHouses.House = item[0]
		var entry: Dictionary = item[1]
		var west: String = east_ends.get(Vector2i(house.x0, house.z0), "")
		var id: String = Hd2dCityHouseEven.choose(owner, house, entry, variant(house, entry, west))
		house.set_meta(PICK_META, id)
		east_ends[Vector2i(house.x1, house.z0)] = id
		var scene: PackedScene = _scene(art, id)
		if scene != null:
			house.set_meta(META, entry)
			_chosen.append([house, entry, scene])
			Hd2dCityHouseEven.yard(owner, house, entry, model_box(art, id, entry))


static func _row_order(a: Array, b: Array) -> bool:
	var first: Hd2dCityHouses.House = a[0]
	var second: Hd2dCityHouses.House = b[0]
	if first.z0 != second.z0:
		return first.z0 < second.z0
	return first.x0 < second.x0


## 打开模型时（models.enabled）沿街宽不足 drop_below 格、或进深不足 drop_shallow 格的没有门的民居：并块深出来的一截、
## 零星小块与码头楼正前方的浅条（主导 2026-11-13：码头楼只露半边），换模型会压扁成一条，改并进院子
## （Hd2dCityYards.thin 调用；关着或两项都没配时为空）。
static func small(houses: Hd2dCityHouses) -> Array[Hd2dCityHouses.House]:
	var found: Array[Hd2dCityHouses.House] = []
	var spec: Dictionary = Hd2dSceneDesc.section(houses.spec, "models")
	var below: int = int(Hd2dSceneDesc.number(spec, "drop_below", 0))
	var shallow: int = int(Hd2dSceneDesc.number(spec, "drop_shallow", 0))
	if not Hd2dSceneDesc.flag(spec, "enabled", false) or (below <= 0 and shallow <= 0):
		return found
	for house: Hd2dCityHouses.House in houses.houses:
		var thin: bool = house.x1 - house.x0 < below or house.z1 - house.z0 < shallow
		# 让过侧院的户（side_yard）是照效果图特意收窄的码头楼，不当窄小块并掉。
		if thin and Hd2dCityYards._idle(house) and not house.has_meta(DOOR_META):
			found.append(house)
	return found


## 配置项写了 front_yard（行数）的户（码头楼，主导 2026-11-13：旁边要有货堆）：原版门廊（门洞两侧往前凸的
## 两行）除门洞外并进院子，户退到门廊后面、模型门对门洞；门廊两侧的格就成了门旁货院（fenced、dress）。
## 分户末尾（Hd2dCityYards.thin）调用；模型关着时不动。
static func porch(houses: Hd2dCityHouses) -> void:
	var spec: Dictionary = Hd2dSceneDesc.section(houses.spec, "models")
	if not Hd2dSceneDesc.flag(spec, "enabled", false):
		return
	var entries: Array[Dictionary] = _entries(spec)
	var fill: bool = Hd2dSceneDesc.flag(spec, "fill_front", false)
	for house: Hd2dCityHouses.House in houses.houses:
		for entry: Dictionary in entries:
			if not _matches(house, entry, houses) or not _room_behind(houses, house, entry):
				continue
			if fill:
				_fill_front(houses, house)
			if Hd2dSceneDesc.flag(spec, "door_front", false):
				Hd2dCityDoorFront.trim(houses, house)
			var rows: int = int(Hd2dSceneDesc.number(entry, "front_yard", 0))
			if rows > 0 and house.z1 - house.z0 > rows + 2:
				for y: int in range(house.z1 - rows, house.z1):
					for x: int in range(house.x0, house.x1):
						var cell: Vector2i = Vector2i(x, y)
						var owner: Variant = houses._covered.get(cell)
						if owner == house:
							houses._covered.erase(cell)
							houses.yards[cell] = true
				house.z1 -= rows
				house.notch_depth = 0
				houses._shape(house)
			var side: int = int(Hd2dSceneDesc.number(entry, "side_yard", 0))
			_side_yard(houses, house, side)
			# yard_tree：侧院里照效果图栽的树，位置按侧院左上角（让出前的户西北角）偏 dx、dz 格。
			var tree: Dictionary = Hd2dSceneDesc.section(entry, "yard_tree")
			var at: Vector2i = Vector2i(
				house.x0 - side + int(Hd2dSceneDesc.number(tree, "dx", 0)),
				house.z0 + int(Hd2dSceneDesc.number(tree, "dz", 0))
			)
			if not tree.is_empty() and houses.yards.has(at):
				houses.yard_trees.append([at, Hd2dSceneDesc.text(tree, "species", "")])
			_flank(houses, house, Hd2dSceneDesc.section(spec, "flank_trees"))
			break


## 模型配置 flank_trees（印度普通港，主导 2026-11-14 照效果图 B：房边、屋角有棕榈与矮灌木）：{树种: 棵数}，
## 每户在左右两侧墙外一格、按格散列挑空地栽（不占门前、不占别户与院子）；同户各棵不挨着。没写时不栽。
static func _flank(houses: Hd2dCityHouses, house: Hd2dCityHouses.House, wanted: Dictionary) -> void:
	if wanted.is_empty():
		return
	var geometry: Hd2dCityGeometry = houses.geometry
	var bounds: Rect2i = Rect2i(0, 0, geometry.map.width, geometry.map.height)
	var spots: Array[Vector2i] = []
	for y: int in range(house.z0, house.z1):
		for x: int in [house.x0 - 1, house.x1]:
			var cell: Vector2i = Vector2i(x, y)
			var kind: String = geometry.category(cell)
			if (
				bounds.has_point(cell)
				and not houses.covers(cell)
				and (kind in Hd2dCityPaving.GROUND or kind == Hd2dCityPaving.GRASS)
			):
				spots.append(cell)
	spots.sort_custom(
		func(a: Vector2i, b: Vector2i) -> bool:
			return Hd2dCityGeometry.cell_hash(a) < Hd2dCityGeometry.cell_hash(b)
	)
	var used: Array[Vector2i] = []
	for species: Variant in wanted.keys():
		var count: int = int(Hd2dSceneDesc.number(wanted, str(species), 0))
		for cell: Vector2i in spots:
			if count <= 0:
				break
			var near: bool = false
			for other: Vector2i in used:
				near = near or (absi(other.x - cell.x) <= 1 and absi(other.y - cell.y) <= 1)
			if near:
				continue
			used.append(cell)
			houses.yard_trees.append([cell, str(species)])
			count -= 1


## fill_front 把门洞两侧无主的墙格并入院子，保留门格，铺街面且不围栏。
static func _fill_front(houses: Hd2dCityHouses, house: Hd2dCityHouses.House) -> void:
	var geometry: Hd2dCityGeometry = houses.geometry
	for x: int in range(house.x0, house.x1):
		var cell: Vector2i = Vector2i(x, house.z1)
		var kind: String = geometry.category(cell)
		if (
			house.z1 < geometry.map.height
			and not houses._covered.has(cell)
			and kind in Hd2dCityPaving.BUILDING
			and kind != "door"
		):
			houses.yards[cell] = true


## side_yard 让户左侧几列并入院子，木栅围侧院，保留原门位（DOOR_META）。
static func _side_yard(houses: Hd2dCityHouses, house: Hd2dCityHouses.House, side: int) -> void:
	if side <= 0 or house.x1 - house.x0 < side + 3:
		return
	house.set_meta(DOOR_META, _door_gap(houses, house))
	for y: int in range(house.z0, house.z1):
		for x: int in range(house.x0, house.x0 + side):
			var cell: Vector2i = Vector2i(x, y)
			if houses._covered.get(cell) == house:
				houses._covered.erase(cell)
				houses.yards[cell] = true
	house.x0 += side
	houses._shape(house)


## 让过侧院的户（DOOR_META）正立面前 Hd2dCityYards.FRONT_ROWS 行内的格：尖桩不立在这里，正面窗、石基与门不被挡。
static func before_narrowed(geometry: Hd2dCityGeometry, cell: Vector2i) -> bool:
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if (
			house.has_meta(DOOR_META)
			and cell.x >= house.x0
			and cell.x < house.x1
			and cell.y >= house.z1
			and cell.y < house.z1 + Hd2dCityYards.FRONT_ROWS
		):
			return true
	return false


## 门中心（世界 x，米）：户正面紧前一行里落在户宽内、不归户也不是院子的格（门廊并院后留下的门道）的中心；
## 没有门道（或整行都空）时取户宽中点。
static func _door_gap(houses: Hd2dCityHouses, house: Hd2dCityHouses.House) -> float:
	var sum: int = 0
	var count: int = 0
	for x: int in range(house.x0, house.x1):
		var cell: Vector2i = Vector2i(x, house.z1)
		if not houses.covers(cell) and not houses.yards.has(cell):
			sum += x
			count += 1
	if count == 0 or count == house.x1 - house.x0:
		return (house.wx0 + house.wx1) * 0.5
	return (float(sum) / count + 0.5) * houses.cell_meters


## 院子格在换模型、配置项 yard 为真的户正立面前 Hd2dCityYards.FRONT_ROWS 行内（x 落在户宽里）：
## 这几格原版就走不进去，照效果图围成门旁的小院（木栅、晾晒架、渔网、货堆），门道是走路格、不围。
static func fenced(geometry: Hd2dCityGeometry, cell: Vector2i) -> bool:
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if not has(house):
			continue
		var entry: Dictionary = house.get_meta(META)
		if (
			Hd2dSceneDesc.flag(entry, "yard", false)
			and cell.x >= house.x0
			and cell.x < house.x1
			and cell.y >= house.z1
			and cell.y < house.z1 + Hd2dCityYards.FRONT_ROWS
		):
			return true
	return false


## 该户换成了外部模型（不搭墙体、屋顶、门窗与烟囱）。
static func has(house: Hd2dCityHouses.House) -> bool:
	return house.has_meta(META)


## 该户照旧搭盒体（filter 用）。
static func lacks(house: Hd2dCityHouses.House) -> bool:
	return not house.has_meta(META)


## 世界坐标 point（x、z）落在某个换成模型的户的占地里：烟囱等屋顶部件不放。
static func covers_point(houses: Hd2dCityHouses, point: Vector3) -> bool:
	for house: Hd2dCityHouses.House in houses.houses:
		if (
			has(house)
			and point.x >= house.wx0
			and point.x <= house.wx1
			and point.z >= house.wz0
			and point.z <= house.wz1
		):
			return true
	return false


## 斜视下户前后 tall 米、两侧各放宽一格，避免树冠等公告板挡住房顶。
static func shades(geometry: Hd2dCityGeometry, spot: Vector2i, tall: float) -> bool:
	if geometry.houses == null:
		return false
	var reach: int = ceili(tall / geometry.cell_size)
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if (
			has(house)
			and spot.x >= house.x0 - 1
			and spot.x <= house.x1
			and spot.y >= house.z0 - reach
			and spot.y < house.z1 + reach
		):
			return true
	return false


## props 在户旁两格内不可行走的院子格先放，避开门道。返回已用格，供通用道具避让。
static func dress(props: Hd2dCityProps, holder: Node3D) -> Array[Vector2i]:
	var placed: Array[Vector2i] = []
	var geometry: Hd2dCityGeometry = props.geometry
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if not has(house):
			continue
		var entry: Dictionary = house.get_meta(META)
		var raw: Variant = entry.get("props", [])
		var keys: Array = raw if raw is Array else []
		var index: int = 0
		# prop_gap：道具间距（格，默认 2）；围了小院的户写 1，院里挨着摆满（主导 2026-11-13：只有一两个木桶太空）。
		var gap: int = maxi(1, int(Hd2dSceneDesc.number(entry, "prop_gap", 2)))
		for cell: Vector2i in _prop_spots(geometry, house):
			if index >= keys.size():
				break
			if Hd2dCityProps._crowded(placed, cell, gap):
				continue
			var key: String = str(keys[index])
			index += 1
			if _put(props, holder, key, cell):
				placed.append(cell)
		_plant(geometry, holder, entry, placed)
		_flank_props(props, holder, house, placed)
	return placed


## 在格心摆一件道具：键是模型 ID（含冒号，美术的 .glb 地面小道具）时实例化模型、底面贴地、按格散列转向；
## 否则有本区低模用低模、再否则立贴图；都没有时不摆，返回假。
## center 给了时（Hd2dCityFlankSpace 算好的摆位）放在那里、朝南不转。
static func _put(
	props: Hd2dCityProps, holder: Node3D, key: String, cell: Vector2i, center: Vector3 = Vector3.INF
) -> bool:
	var geometry: Hd2dCityGeometry = props.geometry
	var fixed: bool = center != Vector3.INF
	var at: Vector3 = center if fixed else Hd2dPicker.square_center(cell, geometry.cell_size)
	var label: String = (
		"Prop_%s_%d_%d" % [key.get_slice(":", key.get_slice_count(":") - 1), cell.x, cell.y]
	)
	if key.contains(":"):
		var scene: PackedScene = _scene(geometry.art, key) if geometry.art != null else null
		var model: Node3D = scene.instantiate() as Node3D if scene != null else null
		if model == null:
			return false
		var parts: Array = []
		_collect(model, Transform3D.IDENTITY, parts)
		var box: AABB = _bounds(parts)
		model.name = label
		if not fixed:
			model.rotation.y = float(posmod(Hd2dCityGeometry.cell_hash(cell), 360)) * PI / 180.0
		model.position = at - Vector3(0.0, box.position.y, 0.0)
		holder.add_child(model)
		return true
	if props.maker().has(key):
		var marker: Node3D = Node3D.new()
		marker.name = label
		marker.position = at
		holder.add_child(marker)
		props.maker().add(key, cell, at)
	elif props.texture(key) != null:
		holder.add_child(geometry.upright(label, props.texture(key), at))
	else:
		return false
	return true


## flank_props 在两侧墙角的可走空地散列摆矮道具，避开门前、树和别户。
static func _flank_props(
	props: Hd2dCityProps, holder: Node3D, house: Hd2dCityHouses.House, placed: Array[Vector2i]
) -> void:
	var geometry: Hd2dCityGeometry = props.geometry
	var raw: Variant = Hd2dSceneDesc.section(geometry.houses.spec, "models").get("flank_props", [])
	var keys: Array = raw if raw is Array else []
	if keys.is_empty():
		return
	var trees: Dictionary = {}
	for item: Array in geometry.houses.yard_trees:
		trees[item[0]] = true
	var bounds: Rect2i = Rect2i(0, 0, geometry.map.width, geometry.map.height)
	var spots: Array[Vector2i] = []
	for y: int in [house.z1 - 1, house.z1]:
		for x: int in [house.x0 - 1, house.x1]:
			var cell: Vector2i = Vector2i(x, y)
			var kind: String = geometry.category(cell)
			if (
				bounds.has_point(cell)
				and not trees.has(cell)
				and not placed.has(cell)
				and not geometry.houses.covers(cell)
				and (kind in Hd2dCityPaving.GROUND or kind == Hd2dCityPaving.GRASS)
			):
				spots.append(cell)
	if spots.is_empty():
		return
	var mix: int = Hd2dCityGeometry.cell_hash(Vector2i(house.x0, house.z0))
	var chosen: Vector2i = spots[posmod(mix, spots.size())]
	var key: String = str(keys[posmod(mix / 7, keys.size())])
	var space: Dictionary = Hd2dCityFlankSpace.spec(geometry, key)
	if not space.is_empty():
		var found: Array = Hd2dCityFlankSpace.place(
			geometry, house, space, chosen.x < house.x0, trees, placed
		)
		if found.is_empty():
			return
		var center: Vector3 = found[0]
		var cells: Array[Vector2i] = found[1]
		if _put(props, holder, key, chosen, center):
			placed.append_array(cells)
		return
	if _put(props, holder, key, chosen):
		placed.append(chosen)


## 配置项 plants（[{key, cell}]）：照效果图在指定格立本区植被精灵（南洋右侧民居右后方的芭蕉丛，主导 2026-11-14）；
## 落在户占地里或本区没有该图时不立。
static func _plant(
	geometry: Hd2dCityGeometry, holder: Node3D, entry: Dictionary, placed: Array[Vector2i]
) -> void:
	var raw: Variant = entry.get("plants", [])
	var plants: Array = raw if raw is Array else []
	for item: Variant in plants:
		if not item is Dictionary:
			continue
		var plant: Dictionary = item
		var key: String = Hd2dSceneDesc.text(plant, "key", "")
		var spot: PackedStringArray = Hd2dSceneDesc.text(plant, "cell", "").split(",")
		var texture: Texture2D = geometry.art_texture("flora", key)
		if spot.size() != 2 or texture == null:
			continue
		var cell: Vector2i = Vector2i(spot[0].to_int(), spot[1].to_int())
		if _in_house(geometry, cell):
			continue
		var at: Vector3 = Hd2dPicker.square_center(cell, geometry.cell_size)
		holder.add_child(geometry.upright("Plant_%s_%d_%d" % [key, cell.x, cell.y], texture, at))
		placed.append(cell)


## 户旁两格内无房屋、无道具的不可行走格，避开门前左右，按距离与靠正面排序。
static func _prop_spots(geometry: Hd2dCityGeometry, house: Hd2dCityHouses.House) -> Array[Vector2i]:
	var door: float = (house.x0 + house.x1) * 0.5
	if not house.notches.is_empty():
		door = house.notches[0] + 1.0
	var found: Array[Vector2i] = []
	for y: int in range(house.z0 - 2, house.z1 + 2):
		for x: int in range(house.x0 - 2, house.x1 + 2):
			var cell: Vector2i = Vector2i(x, y)
			if (
				not geometry.is_solid(cell)
				or geometry.stands_on(cell)
				or not geometry.tile_prop(cell).is_empty()
				or _in_house(geometry, cell)
				or (y >= house.z1 and absf(x + 0.5 - door) < 1.5)
			):
				continue
			found.append(cell)
	var rank: Callable = func(cell: Vector2i) -> int:
		var away: int = maxi(
			maxi(house.x0 - cell.x, cell.x - house.x1 + 1),
			maxi(house.z0 - cell.y, cell.y - house.z1 + 1)
		)
		return away * 100 + absi(house.z1 - 1 - cell.y) * 10 + Hd2dCityGeometry.cell_hash(cell) % 10
	found.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return rank.call(a) < rank.call(b))
	return found


static func _in_house(geometry: Hd2dCityGeometry, cell: Vector2i) -> bool:
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if cell.x >= house.x0 and cell.x < house.x1 and cell.y >= house.z0 and cell.y < house.z1:
			return true
	return false


## 主线程预热时记录本港用件。弃置任务仍可能查表，等它退出才退还旧港缓存。
static func warm(resolver: ArtResolver, rules: Dictionary, map_id: int, region: StringName) -> void:
	if UiScale.mobile_layout and resolver != null:
		_mark_retiring()
		Hd2dCityModelPrep.clear()
	Hd2dCityModelPrep.warm_houses(resolver, rules, map_id, region)
	if UiScale.mobile_layout and resolver != null:
		_retire(resolver, _retiring)


static func _mark_retiring() -> void:
	_lock.lock()
	_retiring = _warm.duplicate()
	_lock.unlock()


## 协调器清的是 UI 解析器，离港须退还真正搭城的舞台解析器。下一港预热会作废旧回调。
static func leave_port(resolver: ArtResolver) -> void:
	if UiScale.mobile_layout and resolver != null:
		_mark_retiring()
		_retire(resolver, _retiring, true)


static func _retire(resolver: ArtResolver, pending: Dictionary, leaving: bool = false) -> void:
	if not is_same(pending, _retiring):
		return
	if Hd2dCityBuildJob.abandoned_count() > 0:
		var tree: SceneTree = Engine.get_main_loop() as SceneTree
		tree.process_frame.connect(_retire.bind(resolver, pending, leaving), CONNECT_ONE_SHOT)
		return
	if leaving:
		Hd2dCityModelPrep.clear()
		resolver.evict_folder("hd2d/city")
		resolver.evict_folder("hd2d/npc")
		resolver.evict_folder("hd2d/characters")
	_lock.lock()
	for key: String in _primed:
		pending.erase(key)
	for key: String in pending:
		_warm.erase(key)
		_drop_boxes(key)
	_lock.unlock()
	var keys: Array = pending.keys()
	pending.clear()
	resolver.release_models(keys)


## 各换模型户的网格：每个模型的每个面一个节点（单面网格、烘进摆放变换），带 chunk 元数据与幽灵子节点。
## lift 为本城房子的抬高（高脚屋）。
func build(lift: float) -> Array[MeshInstance3D]:
	var nodes: Array[MeshInstance3D] = []
	var materials: Dictionary = {}
	var ghosts: Dictionary = {}
	for item: Array in _chosen:
		var house: Hd2dCityHouses.House = item[0]
		var entry: Dictionary = item[1]
		var scene: PackedScene = item[2]
		var root: Node3D = scene.instantiate() as Node3D
		if root == null:
			continue
		var turn: Transform3D = Transform3D(
			Basis(Vector3.UP, deg_to_rad(Hd2dSceneDesc.number(entry, "yaw", 0.0))), Vector3.ZERO
		)
		var parts: Array = []
		_collect(root, turn, parts)
		if parts.is_empty():
			root.free()
			continue
		var box: AABB = _bounds(parts)
		var even: Vector3 = Hd2dCityHouseEven.scale(_owner, house, entry, box, pick(house, entry))
		var place: Transform3D = placement(house, entry, box, lift, _owner.cell_meters, even)
		var cells := Hd2dCityGeometry.CHUNK_CELLS
		var chunk := "%d_%d" % [house.x0 / cells, house.z0 / cells]
		var tint := Hd2dSceneDesc.color(entry, "tint", Color.WHITE)
		var ambient := clampf(Hd2dSceneDesc.number(entry, "ambient", 1.0), 0.0, 1.0)
		var grade := _grade(entry)
		var kind := Hd2dSceneDesc.text(entry, "fit", "")
		var street: Hd2dCityFrontage.Placement
		var fades := _owner.geometry.fade_materials
		if kind == "street":
			street = Hd2dCityFrontage.fit(box, house, _owner.geometry, entry, lift)
		elif kind == "site":
			fades = _owner.geometry.tree_fade_materials
		for part: Array in parts:
			var source: MeshInstance3D = part[0]
			var at: Transform3D = part[1]
			for surface: int in source.mesh.get_surface_count():
				var single: Mesh = Hd2dCityModelPrep.split(source.mesh, surface)
				if single == null and surface > 0:
					continue  # RC-409 兜底：线程里没预拆好，整件网格已在 0 号面挂上。
				var node: MeshInstance3D = MeshInstance3D.new()
				node.name = "HouseModel_%d_%d" % [house.x0, house.z0]
				node.mesh = single if single != null else source.mesh
				node.transform = place * at
				if street != null:
					street.apply(node)
				elif kind == "site":
					node.transform = at
					node.position -= Hd2dCityFrontage.offset(_owner.geometry)
				var face := source.get_active_material(surface)
				var name := face.resource_name.to_lower() if face != null else ""
				var glass := name.contains("mat_window") or name.contains("window_glass")
				var material := _material(
					fades, face, {} if glass else materials, grade, tint, ambient
				)
				node.material_override = material
				node.set_meta(&"chunk", "castle" if house.kind == &"castle" else chunk)
				var ghost: ShaderMaterial = Hd2dCityGhost.attach(node, material, ghosts)
				(node.get_node(Hd2dCityGhost.GHOST_NAME) as GeometryInstance3D).hide()
				if ghost != null:
					fades.append(ghost)
					if glass:
						Hd2dCityModelPrep.light_windows(_owner, house, material, ghost)
				nodes.append(node)
		# 网格与材质已取出，模型实例本身不进场景（parts 引用其中的节点，用完再释放）。
		root.free()
	return nodes


## 每次 set_focus 按片元实际收到的前几个盒子选择透明通道，退场渐隐结束前仍保留。
static func _update_ghost(part: Hd2dCityGhost.Part, boxes: Array[AABB], hit: bool) -> void:
	for index: int in mini(boxes.size(), Hd2dCityOccluders.MAX_BOXES):
		if part.bounds.intersects(boxes[index]):
			hit = true
			break
	if part.ghost.visible != hit:
		part.ghost.visible = hit


## 模型的摆放变换：box 为（转过 yaw 的）模型包围盒。正面（box 的 +Z 面）贴户的南墙线，门中心对准户的门格，
## 左右不越出占地；底面落在 lift 加配置的 lift 上。cell 为每格米数。
static func placement(
	house: Hd2dCityHouses.House,
	entry: Dictionary,
	box: AABB,
	lift: float,
	cell: float,
	even: Vector3 = Vector3.ZERO
) -> Transform3D:
	var width: float = house.wx1 - house.wx0
	var depth: float = house.wz1 - house.wz0
	var size: Vector3 = Vector3(
		maxf(box.size.x, 0.001), maxf(box.size.y, 0.001), maxf(box.size.z, 0.001)
	)
	var sx: float = width / size.x
	var sz: float = depth / size.z
	var sy: float = (sx + sz) * 0.5
	# fit=width（中国 A 宅院）：按原比例，宽度贴满占地，进深、高度同比（往北伸出占地，_room_behind 先查过落脚处）。
	if Hd2dSceneDesc.text(entry, "fit", "footprint") == "width":
		sz = sx
		sy = sx
	elif Hd2dSceneDesc.text(entry, "fit", "footprint") == "uniform":
		sx = minf(sx, sz)
		sz = sx
		sy = sx
	var height: float = Hd2dSceneDesc.number(entry, "height", 0.0)
	if height > 0.0:
		sy = height / size.y
	# 等比摆放（houses.even_fit 开着时由 Hd2dCityHouseEven.scale 算好）：正面宽高同比，进深只在容差内跟占地走。
	if even != Vector3.ZERO:
		sx = even.x
		sy = even.y
		sz = even.z
	# scale：照效果图里房子对人物、对船台的比例整体缩小（占地不变，正面仍贴南墙线、门对门）。
	var scale: float = clampf(Hd2dSceneDesc.number(entry, "scale", 1.0), 0.1, 2.0)
	sx *= scale
	sy *= scale
	sz *= scale
	var door: float = (house.wx0 + house.wx1) * 0.5
	if house.has_meta(DOOR_META):
		var kept: float = house.get_meta(DOOR_META)
		door = kept
	elif not house.notches.is_empty():
		door = (house.notches[0] + 1) * cell
	var door_x: float = clampf(Hd2dSceneDesc.number(entry, "door_x", 0.5), 0.0, 1.0)
	if house.has_meta(Hd2dCityHouseEven.DOOR_X_META):
		var own: float = house.get_meta(Hd2dCityHouseEven.DOOR_X_META)
		door_x = clampf(own, 0.0, 1.0)
	var x: float = door - (box.position.x + door_x * size.x) * sx
	var left: float = x + box.position.x * sx
	x += clampf(left, house.wx0, house.wx1 - size.x * sx) - left
	return Transform3D(
		Basis.from_scale(Vector3(sx, sy, sz)),
		Vector3(
			x,
			lift + Hd2dSceneDesc.number(entry, "lift", 0.0) - box.position.y * sy,
			house.wz1 - box.end.z * sz
		)
	)


## 模型（先绕竖轴转 entry.yaw）的包围盒；取不到模型时为零大小。按 [缓存键, yaw] 缓存。
static func model_box(resolver: ArtResolver, id: String, entry: Dictionary) -> AABB:
	var yaw: float = Hd2dSceneDesc.number(entry, "yaw", 0.0)
	var key: Array = [cache_key(resolver, id), yaw]
	_lock.lock()
	var hit: bool = _boxes.has(key)
	var cached: AABB = _boxes[key] if hit else AABB()
	_lock.unlock()
	if hit:
		return cached
	var box: AABB = AABB()
	var scene: PackedScene = _scene(resolver, id)
	var root: Node3D = scene.instantiate() as Node3D if scene != null else null
	if root != null:
		var parts: Array = []
		_collect(root, Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), Vector3.ZERO), parts)
		if not parts.is_empty():
			box = _bounds(parts)
		root.free()
	_lock.lock()
	if not _boxes.has(key):
		_boxes[key] = box
	box = _boxes[key]
	_lock.unlock()
	return box


static func _entries(spec: Dictionary) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var raw: Variant = spec.get("entries", [])
	if raw is Array:
		var list: Array = raw
		for item: Variant in list:
			if not item is Dictionary:
				continue
			var entry: Dictionary = item
			if not model_ids(entry).is_empty():
				entries.append(entry)
	return entries


## 该户在打开的模型配置里有匹配的配置项（模型挑定之前也能判断，不查模型能否解析）。
static func listed(houses: Hd2dCityHouses, house: Hd2dCityHouses.House) -> bool:
	var spec: Dictionary = Hd2dSceneDesc.section(houses.spec, "models")
	if not Hd2dSceneDesc.flag(spec, "enabled", false):
		return false
	for entry: Dictionary in _entries(spec):
		if _matches(house, entry, houses) and _room_behind(houses, house, entry):
			return true
	return false


## 先按宽度筛，再按 cells、facilities（* 代表任意设施）或 kinds 配合 every 选户。
static func _matches(
	house: Hd2dCityHouses.House, entry: Dictionary, houses: Hd2dCityHouses = null
) -> bool:
	var width: int = house.x1 - house.x0
	if Hd2dCityFrontage.sight_blocked(house, entry, houses):
		return false
	if width < int(Hd2dSceneDesc.number(entry, "min_width", 0)):
		return false
	if width > int(Hd2dSceneDesc.number(entry, "max_width", 1 << 20)):
		return false
	var rect: Rect2i = Rect2i(house.x0, house.z0, house.x1 - house.x0, house.z1 - house.z0)
	var raw: Variant = entry.get("cells", [])
	var cells: Array = raw if raw is Array else []
	if not cells.is_empty():
		for text: Variant in cells:
			var parts: PackedStringArray = str(text).split(",")
			if parts.size() != 2:
				continue
			if rect.has_point(Vector2i(int(parts[0]), int(parts[1]))):
				return true
		return false
	var wanted_raw: Variant = entry.get("facilities", [])
	var wanted: Array = wanted_raw if wanted_raw is Array else []
	if not wanted.is_empty():
		return houses != null and _has_facility(houses.geometry, rect, wanted)
	var listed: Variant = entry.get("kinds", ["house"])
	var kinds: Array = listed if listed is Array else ["house"]
	if not kinds.has(String(house.kind)):
		return false
	return posmod(house.mix, maxi(1, int(Hd2dSceneDesc.number(entry, "every", 1)))) == 0


## 占地 rect 里有一扇有效设施门（门位与右一列、门所在行与上一行任一格在户里），其挂牌键在 wanted 里（"*" 为任何）。
static func _has_facility(geometry: Hd2dCityGeometry, rect: Rect2i, wanted: Array) -> bool:
	var map: CityMapDef = geometry.map
	for door: Dictionary in map.doors:
		var x: int = door["x"]
		var y: int = door["y"]
		var building: int = door["building_id"]
		var cell: Vector2i = Vector2i(x, y)
		if not Hd2dCitySigns.is_valid_door(map, cell, building):
			continue
		var inside: bool = false
		for probe: Vector2i in [
			cell, cell + Vector2i(1, 0), cell + Vector2i(0, -1), cell + Vector2i(1, -1)
		]:
			inside = inside or rect.has_point(probe)
		if not inside:
			continue
		if wanted.has("*") or wanted.has(String(facility_key(building, map.tileset_id))):
			return true
	return false


## 建筑号 → 设施种类键（与挂牌同一套：中国区教会为道观 church_taoist，港务所与补给港为 harbor）。
static func facility_key(building: int, tileset: int) -> StringName:
	if building < 0 or building >= FacilityMenuFlow.BUILDINGS.size():
		return &""
	return FacilityView.icon_key(FacilityMenuFlow.BUILDINGS[building], tileset)


## fit=width 的项按模型原比例放（宽度贴满占地，进深同比，往北伸出原占地）：wall_m 给模型墙体 [宽, 深]（米）。
## 伸出的格要全在地图里、走不进去（城市碰撞挡住）、且不属于别户，否则为假（这一条不用，回退下一条）。
## 不是 fit=width 或没写 wall_m 时为真。
static func _room_behind(
	houses: Hd2dCityHouses, house: Hd2dCityHouses.House, entry: Dictionary
) -> bool:
	if Hd2dSceneDesc.text(entry, "fit", "footprint") != "width":
		return true
	var raw: Variant = entry.get("wall_m", [])
	var wall: Array = raw if raw is Array else []
	if wall.size() < 2:
		return true
	var wall_w: float = wall[0]
	var wall_d: float = wall[1]
	if wall_w <= 0.0:
		return true
	var width: int = house.x1 - house.x0
	var depth: float = wall_d * width / wall_w
	var extra: int = ceili(depth - (house.z1 - house.z0) - 0.001)
	if extra <= 0:
		return true
	return rows_free(houses, house, extra)


## 户北边 extra 行（户宽）全在地图里、走不进去、且不属于别户（模型往北伸出时的落脚检查）。
static func rows_free(houses: Hd2dCityHouses, house: Hd2dCityHouses.House, extra: int) -> bool:
	var map: CityMapDef = houses.geometry.map
	for z: int in range(house.z0 - extra, house.z0):
		for x: int in range(house.x0, house.x1):
			var cell: Vector2i = Vector2i(x, z)
			if x < 0 or z < 0 or x >= map.width or z >= map.height:
				return false
			if not CityMapRules.is_blocked(map, cell):
				return false
			var owner: Variant = houses._covered.get(cell)
			if owner != null and owner != house:
				return false
	return true


## 配置项的模型键：model 为字符串时一个，为数组时多件变体（中国 A 推广）。
static func model_ids(entry: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	var raw: Variant = entry.get("model", "")
	if raw is String:
		var single: String = raw
		if not single.is_empty():
			ids.append(single)
	elif raw is Array:
		var items: Array = raw
		for item: Variant in items:
			if item is String:
				var id: String = item
				if not id.is_empty():
					ids.append(id)
	return ids


## 这一户用哪件：_init 挑定过就用挑定的（PICK_META），否则按户西北角格散列挑。
static func pick(house: Hd2dCityHouses.House, entry: Dictionary) -> String:
	if house.has_meta(PICK_META):
		var kept: String = house.get_meta(PICK_META)
		return kept
	return variant(house, entry, "")


## 按户位置散列，与西邻错开。alternate 开启时，第一件与其余件交替摆放。
static func variant(house: Hd2dCityHouses.House, entry: Dictionary, west: String) -> String:
	var ids: Array[String] = model_ids(entry)
	if ids.is_empty():
		return ""
	var count: int = ids.size()
	var start: int = posmod(hash(Vector2i(house.x0, house.z0)), count)
	if count == 1 or west.is_empty() or not ids.has(west):
		return ids[start]
	if Hd2dSceneDesc.flag(entry, "alternate", false):
		return ids[1 + posmod(start, count - 1)] if west == ids[0] else ids[0]
	if ids[start] != west:
		return ids[start]
	var others: Array[String] = []
	for id: String in ids:
		if id != west:
			others.append(id)
	return others[posmod(start, others.size())]


static func _scene(resolver: ArtResolver, id: String) -> PackedScene:
	if id.is_empty():
		return null
	Hd2dCityModelPrep.note(id)
	var key: String = cache_key(resolver, id)
	_lock.lock()
	if not WorkerSyncGuard.off_main():
		_retiring.erase(key)
	var hit: bool = _warm.has(key)
	var cached: PackedScene = _warm[key] if hit else null
	_lock.unlock()
	if hit or not WorkerSyncGuard.allow("models.resolve"):  # RC-409：线程里不解析 GLB（主线程预热）
		return cached
	var loaded: PackedScene = resolver.resolve_model(StringName(id), &"hd2d")
	_lock.lock()
	if not _warm.has(key):
		_warm[key] = loaded
	loaded = _warm[key]
	_lock.unlock()
	return loaded


## 模型缓存键：登记过的取资源路径（同一件模型各会话共用一份），没登记的取模型 ID 本身。
static func cache_key(resolver: ArtResolver, id: String) -> String:
	var path: String = resolver.asset_path(StringName(id), &"hd2d") if resolver != null else ""
	return path if not path.is_empty() else "id:" + id


## 用例用：把 id 对应的模型换成 scene（连带清掉它量过的包围盒），用完调 forget_primed。
static func prime(resolver: ArtResolver, id: String, scene: PackedScene) -> void:
	var key: String = cache_key(resolver, id)
	_lock.lock()
	_warm[key] = scene
	_drop_boxes(key)
	if not _primed.has(key):
		_primed.append(key)
	_lock.unlock()


## 清掉 prime 塞进来的测试模型与它们的包围盒，下次按真实资源重新解析。
static func forget_primed() -> void:
	_lock.lock()
	for key: String in _primed:
		_warm.erase(key)
		_drop_boxes(key)
	_primed.clear()
	_lock.unlock()


## 调用方须已持 _lock。
static func _drop_boxes(key: String) -> void:
	for box_key: Array in _boxes.keys():
		if box_key[0] == key:
			_boxes.erase(box_key)


## 缓存的模型条数（用例核对不随会话重建增长）。
static func warmed_count() -> int:
	_lock.lock()
	var count: int = _warm.size()
	_lock.unlock()
	return count


## 模型里的网格节点与它们相对模型根（先乘 turn）的变换：[MeshInstance3D, Transform3D]。
static func _collect(node: Node, at: Transform3D, out: Array) -> void:
	var here: Transform3D = at
	var spatial: Node3D = node as Node3D
	if spatial != null:
		here = at * spatial.transform
	var mesh: MeshInstance3D = node as MeshInstance3D
	if mesh != null and mesh.mesh != null:
		out.append([mesh, here])
	for child: Node in node.get_children():
		_collect(child, here, out)


static func _bounds(parts: Array) -> AABB:
	var box: AABB = AABB()
	var first: bool = true
	for part: Array in parts:
		var mesh: MeshInstance3D = part[0]
		var at: Transform3D = part[1]
		var piece: AABB = at * mesh.mesh.get_aabb()
		box = piece if first else box.merge(piece)
		first = false
	return box


## 模型自带材质换成城市淡出着色器：底色贴图按网格 UV 取，底色乘 albedo；没有贴图时用顶点色（若模型带）。
func _material(
	fades: Array[ShaderMaterial],
	source: Material,
	cache: Dictionary,
	grade: Vector4,
	tint: Color,
	ambient: float
) -> ShaderMaterial:
	var key: Array = [source, grade, tint, ambient]
	if cache.has(key):
		return cache[key]
	var base := source as BaseMaterial3D
	var color: Color = base.albedo_color if base != null else Color.WHITE
	var texture: Texture2D = base.albedo_texture if base != null else null
	var vertex: bool = base != null and base.vertex_color_use_as_albedo
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = Hd2dCityGeometry.FADE_SHADER
	material.set_shader_parameter(&"albedo", color * tint)
	material.set_shader_parameter(&"use_texture", false)
	material.set_shader_parameter(&"use_mesh_uv", texture != null)
	material.set_shader_parameter(&"use_vertex_color", texture == null and vertex)
	if texture != null:
		material.set_shader_parameter(&"albedo_texture", Hd2dCityModelPrep.graded(texture, grade))
	# 模型是空壳（没有室内墙面与地面）：主角周围的圆形掏空会露出黑洞，只用整栋透明混合（幽灵），同树。
	material.set_shader_parameter(&"circle_fade", false)
	# 环境光响应（配置项 ambient，0–1，默认 1）：压低场景环境光对模型暗部的抬亮，明暗对比贴近效果图。
	material.set_shader_parameter(&"ambient_scale", ambient)
	fades.append(material)
	cache[key] = material
	return material


## grade 为亮度、对比度、饱和度；defog 反推抵消的白天雾量（上限 0.6）。
static func _grade(entry: Dictionary) -> Vector4:
	var raw: Variant = entry.get("grade", [])
	var list: Array = raw if raw is Array else []
	var fog: float = clampf(Hd2dSceneDesc.number(entry, "defog", 0.0), 0.0, 0.6)
	if list.size() != 3:
		return Vector4(1.0, 1.0, 1.0, fog)
	return Vector4(
		Hd2dCityHouses.real(list[0]),
		Hd2dCityHouses.real(list[1]),
		Hd2dCityHouses.real(list[2]),
		fog
	)


static func _graded(texture: Texture2D, grade: Vector4) -> Texture2D:
	if grade.is_equal_approx(Vector4(1.0, 1.0, 1.0, 0.0)):
		return texture
	return Hd2dCityModelPrep.adjust(texture, grade)
