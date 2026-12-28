# 十六世纪街坊。按门切开宽地块，按实测门线布置门廊和屋面。米制、+Z 朝街。
class_name Hd2dCityFrontage
extends RefCounted


## 一端有门、另一端空出至少三格的大户，分成临门主屋和独立侧屋。
## 不跨门分割，不改门格或通行。相邻小屋有自己的遮挡框。
static func divide(spans: Array[Vector2i], columns: Array[int]) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for span: Vector2i in spans:
		var center: int = -1
		for column: int in columns:
			if column >= span.x and column < span.y:
				if center >= 0:
					center = -1
					break
				center = column + 1
		var cut: int = center * 2 - (span.x if center * 2 < span.x + span.y else span.y)
		if center > 0 and mini(cut - span.x, span.y - cut) >= 3:
			result.append(Vector2i(span.x, cut))
			result.append(Vector2i(cut, span.y))
		else:
			result.append(span)
	return result


## 从门扇中部向南拉 44° 视线，连挂牌一侧一起留空。按真正的门面行计算。
static func limit(h: Hd2dCityHouses.House, g: Hd2dCityGeometry) -> float:
	var cap: float = INF
	for key: Variant in g._door_faces:
		var face: Vector2i = key
		if face.x - 1 >= h.x1 or face.x + 4 <= h.x0 or face.y >= h.z0:
			continue
		cap = minf(cap, 1.0 + (h.z0 - face.y - 1) * g.cell_size * tan(deg_to_rad(44.0)))
	return cap


## 对带门户先固定门轴。GLB 门中心是局部 x=0，门前踏步居中。
static func axis(h: Hd2dCityHouses.House, cell: float) -> float:
	if not h.notches.is_empty():
		return (h.notches[0] + 1) * cell
	for x: int in h.door_keys:
		if h.door_keys[x] != Hd2dCityGeometry.DRAWN_DOOR_DECAL:
			return (x + 1) * cell
	return (h.wx0 + h.wx1) * 0.5


class Placement:
	var origin: Vector3
	var lot: Vector2
	var box: AABB
	var scale_y: float
	var mirror_x: bool
	var colonnade: bool
	var mosque: bool
	var wings: Vector2
	var second: float
	var spacing: float
	var door_half: float
	var wall: Vector2
	var wall_z: float
	var eave: float
	var windows: Array[Rect2] = []
	var relief: Array[Vector4] = []

	# 对候选牌面求看到整块牌所需的最短挑距。绕过构件前缘或降到其投影下方即可。
	func sign_depth(x: float, width: float, top: float) -> float:
		var reach := 0.068
		for part: Vector4 in relief:
			if part.x < x + width * 0.5 and part.y > x - width * 0.5:
				reach = maxf(reach, minf(part.z, top - part.w) + 0.025)
		return minf(reach, origin.z - wall_z - 0.02)

	func map_x(x: float) -> float:
		if mirror_x:
			return -x * scale_y
		if x <= 0.0:
			return x * wings.x
		if x < second:
			return x * spacing / second
		return spacing + (x - second) * wings.y

	func map_point(p: Vector3) -> Vector3:
		return Vector3(map_x(p.x), (p.y - box.position.y) * scale_y, (p.z - box.end.z) * scale_y)

	func measure(data: Dictionary) -> void:
		windows.clear()
		colonnade = Hd2dSceneDesc.flag(data, "colonnade", false)
		door_half = Hd2dSceneDesc.number(data, "door_half", 1.0)
		var face: Array = data["wall"]
		var west: float = face[0]
		var east: float = face[1]
		var z: float = face[2]
		if mirror_x:
			west = face[1]
			east = face[0]
		wall = Vector2(map_x(west), map_x(east)) + Vector2.ONE * origin.x
		wall_z = origin.z + (z - box.end.z) * scale_y
		eave = origin.y + (Hd2dSceneDesc.number(data, "eave_h", 0) - box.position.y) * scale_y
		relief.clear()
		for values: Array in data.get("relief", []):
			var part := PackedFloat32Array(values)
			var x := origin.x + map_x(part[0])
			var end := origin.x + map_x(part[1])
			relief.append(
				Vector4(
					minf(x, end),
					maxf(x, end),
					part[2] * scale_y,
					origin.y + (part[3] - box.position.y) * scale_y
				)
			)
		for row: Array in data["windows"]:
			var x0: float = row[0]
			var y0: float = row[1]
			var x1: float = row[2]
			var y1: float = row[3]
			var a: Vector3 = origin + map_point(Vector3(x0, y0, z))
			var b: Vector3 = origin + map_point(Vector3(x1, y1, z))
			windows.append(Rect2(a.x, a.y, b.x - a.x, b.y - a.y).abs())
		if mirror_x:
			windows.reverse()

	# 只有镜像和双门需要重建顶点。各表面共用整屋包围盒，窗玻璃不能单独贴地。
	func apply(node: MeshInstance3D) -> void:
		if not mirror_x and second == 0.0:
			node.transform = Transform3D(
				Basis.from_scale(Vector3.ONE * scale_y), origin + map_point(Vector3.ZERO)
			)
			return
		# 预热网格的 Packed 数组由各户共用。只复制要改写的通道，避免下次进港再镜像或平移一次。
		var arrays: Array = ModelCpuData.surface_arrays(node.mesh, 0).duplicate()
		if arrays.is_empty():
			return
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		points = points.duplicate()
		for i: int in points.size():
			points[i] = map_point(points[i])
		arrays[Mesh.ARRAY_VERTEX] = points
		if mirror_x:
			_reflect(arrays, points.size())
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		node.mesh = mesh
		node.transform = Transform3D(Basis.IDENTITY, origin)

	func _reflect(arrays: Array, count: int) -> void:
		if arrays[Mesh.ARRAY_NORMAL] != null:
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			normals = normals.duplicate()
			for i: int in normals.size():
				normals[i].x *= -1.0
			arrays[Mesh.ARRAY_NORMAL] = normals
		if arrays[Mesh.ARRAY_TANGENT] != null:
			var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
			tangents = tangents.duplicate()
			for i: int in range(0, tangents.size(), 4):
				tangents[i] *= -1.0
				tangents[i + 3] *= -1.0
			arrays[Mesh.ARRAY_TANGENT] = tangents
		var indices := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			indices = arrays[Mesh.ARRAY_INDEX]
			indices = indices.duplicate()
		if indices.is_empty():
			indices = PackedInt32Array(range(count))
		for i: int in range(0, indices.size(), 3):
			var first: int = indices[i]
			indices[i] = indices[i + 1]
			indices[i + 1] = first
		arrays[Mesh.ARRAY_INDEX] = indices


## 沿门轴统一缩放。屋高 ≤ 视线限高 + 屋后余深 × tan(44°)，直接解出最大比例。
static func fit(
	box: AABB, h: Hd2dCityHouses.House, g: Hd2dCityGeometry, entry: Dictionary, lift: float
) -> Placement:
	var place := Placement.new()
	place.box = box
	place.lot = Vector2(h.wx0, h.wx1)
	var door := axis(h, g.cell_size)
	var second := Hd2dSceneDesc.number(entry, "second_axis", 0.0)
	if second > 0.0 and second < box.end.x and h.notches.size() == 2:
		door = (mini(h.notches[0], h.notches[1]) + 1) * g.cell_size
		place.second = second
		place.spacing = absi(h.notches[1] - h.notches[0]) * g.cell_size
	place.origin = Vector3(door, lift, h.wz1 - 0.02)
	place.mirror_x = place.second == 0.0 and Hd2dSceneDesc.flag(entry, "mirror_x", false)
	var west := box.end.x if place.mirror_x else -box.position.x
	var east := -box.position.x if place.mirror_x else box.end.x - place.second
	var left := (door - h.wx0 - 0.025) / maxf(west, 0.001)
	var right := (h.wx1 - door - place.spacing - 0.025) / maxf(east, 0.001)
	var deep := h.wz1 - h.wz0 - 0.04
	var height := Hd2dSceneDesc.number(entry, "height", box.size.y)
	var unit := minf(
		minf(left, right), minf(deep / maxf(box.size.z, 0.001), height / maxf(box.size.y, 0.001))
	)
	var sight := Hd2dSceneDesc.section(g.houses.spec, "door_sight")
	if Hd2dSceneDesc.flag(sight, "enabled", true):
		var slope := tan(deg_to_rad(44.0))
		unit = minf(
			unit, (limit(h, g) + deep * slope) / maxf(0.001, box.size.y + box.size.z * slope)
		)
	place.scale_y = maxf(unit, 0.0001)
	place.wings = Vector2.ONE * place.scale_y
	if not g.has_meta(&"street_metrics"):
		g.set_meta(&"street_metrics", Hd2dSceneDesc.new().read("city_model_metrics.json"))
	var metrics: Dictionary = g.get_meta(&"street_metrics")
	var id := Hd2dCityHouseModels.pick(h, entry)
	if metrics.has(id):
		var data: Dictionary = metrics[id]
		place.mosque = id.get_slice(":", 4) in ["masjid", "masjid_compact"]
		place.measure(data)
		h.set_meta(&"street_placement", place)
		# 双门分别量两侧墙宽，转角屋按镜像后的短墙收紧描边和触控盒。
		for d: Dictionary in g.map.doors:
			var x: int = d.x
			var y: int = d.y
			var center := (x + 1) * g.cell_size
			if (
				not is_equal_approx(center, door)
				and not is_equal_approx(center, door + place.spacing)
			):
				continue
			if y < h.z0 or y > h.z1:
				continue
			var room := minf(center - place.wall.x, place.wall.y - center)
			var width := minf(2.0 * room, clampf(place.door_half * 2.0 * place.scale_y, 1.4, 2.7))
			g.houses.note_gate(Vector2i(x, y), width, minf(place.eave - 0.15, 2.5 * place.scale_y))
	h.eave = box.size.y * place.scale_y
	h.slope = 0.0
	h.set_meta(&"street_door", place.origin)
	if place.spacing > 0.0:
		h.set_meta(&"second_door", place.origin + Vector3.RIGHT * place.spacing)
	var start := place.map_point(box.position)
	var end := place.map_point(box.end)
	h.set_meta(&"street_box", AABB(place.origin + start.min(end), (end - start).abs()))
	return place


## 中央门楼也走民居的预热、材质和幽灵通路，跨场景裁切时按地图原点平移。
static func gate(owner: Hd2dCityHouses, entries: Array[Dictionary]) -> Array:
	for item: Dictionary in entries:
		if Hd2dSceneDesc.text(item, "fit", "") != "palace":
			continue
		var geo: Hd2dCityGeometry = owner.geometry
		var id: String = Hd2dSceneDesc.text(item, "model", "")
		var scene: PackedScene = Hd2dCityHouseModels._scene(geo.art, id)
		if scene == null:
			return []
		var shift: Vector2 = Vector2(Hd2dCityCastle._origin(geo)) * geo.cell_size
		var x: float = Hd2dSceneDesc.number(item, "center", 0) - shift.x
		var z: float = Hd2dSceneDesc.number(item, "front", 0) - shift.y
		var scale: float = Hd2dSceneDesc.number(item, "meters", 1.0)
		var box: AABB = Hd2dCityHouseModels.model_box(geo.art, id, item)
		var area: Rect2 = Rect2(
			x + box.position.x * scale,
			z - box.size.z * scale,
			box.size.x * scale,
			box.size.z * scale
		)
		var h: Hd2dCityHouses.House = Hd2dCityCastle._part(area, box.size.y * scale)
		h.x0 = floori(area.position.x)
		h.z0 = floori(area.position.y)
		h.set_meta(Hd2dCityHouseModels.PICK_META, id)
		owner.castle_parts.append(h)
		return [h, item, scene]
	return []


## 北面城外的三排远景只在扩展取景范围内可见。禁行边界、寻路和门牌都留在原地图。
static func skyline(owner: Hd2dCityHouses, entries: Array[Dictionary], out: Array) -> void:
	var geo: Hd2dCityGeometry = owner.geometry
	if geo.has_meta(Hd2dCityCastle.CROP_ORIGIN):
		return
	for entry: Dictionary in entries:
		if Hd2dSceneDesc.text(entry, "fit", "") != "skyline":
			continue
		var ids: Array[String] = Hd2dCityHouseModels.model_ids(entry)
		for row: int in 3:
			for i: int in range(-1, ceili(geo.map.width / 7.0) + 1):
				var id: String = ids[posmod(i + row, ids.size())]
				var scene: PackedScene = Hd2dCityHouseModels._scene(geo.art, id)
				if scene == null:
					continue
				var left: float = 7.0 * i + 2.8 * row
				var high: float = 5.0 + posmod(i * 7 + row, 4) * 0.8
				var area: Rect2 = Rect2(left, -10.0 - row * 9, 6.9, 6.3)
				var h: Hd2dCityHouses.House = Hd2dCityCastle._part(area, high)
				h.set_meta(Hd2dCityHouseModels.PICK_META, id)
				out.append([h, {"model": id, "height": high}, scene])


## 整城美术层按地图米制原点导出，庭院、树和市集共用地图的地块坐标。
static func sites(owner: Hd2dCityHouses, entries: Array[Dictionary], out: Array) -> void:
	# 侧视截取后街面已重新清场。整城合批的摊棚和树木不能再覆盖到演员前面。
	if owner.geometry.has_meta(Hd2dCityCastle.CROP_ORIGIN):
		return
	for entry: Dictionary in entries:
		if Hd2dSceneDesc.text(entry, "fit", "") != "site":
			continue
		var id: String = Hd2dSceneDesc.text(entry, "model", "")
		var scene: PackedScene = Hd2dCityHouseModels._scene(owner.geometry.art, id)
		if scene == null:
			continue
		var box: AABB = Hd2dCityHouseModels.model_box(owner.geometry.art, id, entry)
		var rect: Rect2 = Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		var part: Hd2dCityHouses.House = Hd2dCityCastle._part(rect, box.size.y)
		part.set_meta(Hd2dCityHouseModels.PICK_META, id)
		out.append([part, entry, scene])


static func far_ground(width: float, margin: float, texture: Texture2D) -> MeshInstance3D:
	var floor_mesh: BoxMesh = BoxMesh.new()
	floor_mesh.size = Vector3(width, 0.14, margin)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color("8e846f")
	material.albedo_texture = texture
	material.uv1_scale = Vector3(width / 4.0, margin / 4.0, 1.0)
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Castle_court"
	node.set_meta(&"chunk", "castle")
	node.mesh = floor_mesh
	node.material_override = material
	node.position = Vector3(width / 2, -0.08, -margin / 2)
	return node


## 合并绘制的景观按单棵树或单个摊位做遮挡，裁段地图仍取原城坐标。
static func plant(geometry: Hd2dCityGeometry) -> bool:
	var plots: Variant = geometry.houses.spec.get("planted_site")
	if not plots is Array:
		return false
	if geometry.has_meta(Hd2dCityCastle.CROP_ORIGIN):
		return true
	var shift: Vector2 = Vector2(Hd2dCityCastle._origin(geometry))
	for row: Array in plots:
		var start: Vector2 = (
			Vector2(Hd2dCityHouses.real(row[0]), Hd2dCityHouses.real(row[1])) - shift
		)
		var end: Vector2 = Vector2(Hd2dCityHouses.real(row[2]), Hd2dCityHouses.real(row[3])) - shift
		var flat: Vector2 = (start + end) * 0.5
		var box: AABB = AABB(
			Vector3(start.x, 0.0, start.y),
			Vector3(end.x - start.x, Hd2dCityHouses.real(row[4]), end.y - start.y)
		)
		geometry.tree_spots.append(
			[Vector2i(flat), flat, maxf(box.size.x, box.size.z) * 0.5, "site", box]
		)
	return true


static func offset(geometry: Hd2dCityGeometry) -> Vector3:
	var origin: Vector2i = Hd2dCityCastle._origin(geometry)
	return Vector3(origin.x, 0.0, origin.y) * geometry.cell_size


static func finish_castle(
	nodes: Array[MeshInstance3D],
	geometry: Hd2dCityGeometry,
	spec: Dictionary,
	origin: Vector2i,
	size: float,
	walk: Texture2D
) -> void:
	var margin: float = Hd2dSceneDesc.number(spec, "north_margin", 0)
	if margin > 0 and origin == Vector2i.ZERO:
		nodes.append(far_ground(geometry.map.width * size, margin, walk))
	for node: MeshInstance3D in nodes:
		node.position -= Vector3(origin.x, 0.0, origin.y) * size


static func append_fixed(owner: Hd2dCityHouses, entries: Array[Dictionary], out: Array) -> void:
	var palace: Array = gate(owner, entries)
	if not palace.is_empty():
		out.append(palace)
		skyline(owner, entries, out)
	sites(owner, entries, out)


static func sight_blocked(
	house: Hd2dCityHouses.House, entry: Dictionary, houses: Hd2dCityHouses
) -> bool:
	if not entry.has("sight_below") or houses == null:
		return false
	return limit(house, houses.geometry) >= Hd2dSceneDesc.number(entry, "sight_below", 0)


static func rig_bounds(map: CityMapDef, cell_size: float, spec: Dictionary) -> Rect2:
	var margin: float = Hd2dSceneDesc.number(spec, "north_margin", 0.0)
	return Rect2(0, -margin, map.width * cell_size, map.height * cell_size + margin)


static func sign_wall_front(geometry: Hd2dCityGeometry, door: Vector2i) -> float:
	var column: int = door.x + 2
	var face: Vector2i = geometry.door_face(door)
	var row: int = face.y
	var house: Hd2dCityHouses.House = geometry.houses._covered.get(face)
	if house != null and column == house.x1 and door.x > house.x0:
		column = door.x - 1
	if column >= geometry.map.width or row < 0 or not geometry.is_solid(Vector2i(column, row)):
		return (door.y + 2.0) * geometry.cell_size
	var owner: Variant = geometry.houses._covered.get(Vector2i(column, row))
	while row + 1 < geometry.map.height and geometry.is_solid(Vector2i(column, row + 1)):
		var next: Vector2i = Vector2i(column, row + 1)
		if (
			geometry.houses.yards.has(next)
			or (owner != null and geometry.houses._covered.get(next) != owner)
		):
			break
		row += 1
	return (row + 1.0) * geometry.cell_size - geometry.houses.front_recess(Vector2i(column, row))
