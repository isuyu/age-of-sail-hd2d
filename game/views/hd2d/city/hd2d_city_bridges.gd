## 港内桥梁与栈道。只保存格与边，不持有 geometry，水面、护沿和脚点共用这一份规划。
class_name Hd2dCityBridges
extends RefCounted

const STEPS: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const RAMP: float = 0.8
const SIDE_STEP: float = 0.12
var deck: Dictionary[Vector2i, Vector2i] = {}
var water: Dictionary[Vector2i, bool] = {}
var ramps: Dictionary[Vector2i, Array] = {}
var rise: float = 0.18
var _edges: Dictionary = {}
var _side_steps: Dictionary[Vector2i, Vector2i] = {}
var _wood: bool
var _east: bool
var _bounds: Rect2i
var _reserved: Dictionary = {}


func _init(geo: Hd2dCityGeometry) -> void:
	if not geo.has_table():
		return
	_bounds = Rect2i(0, 0, geo.map.width, geo.map.height)
	_wood = geo.map.tileset_id == 3
	_east = geo.map.tileset_id >= 4
	rise = 0.16 if _wood else 0.18
	_reserve(geo)
	var axes := _plan(geo)
	for cell: Vector2i in deck:
		var axis: Vector2i = axes.get(cell, Vector2i.ZERO)
		for step: Vector2i in STEPS:
			var near: Vector2i = cell + step
			if not _bounds.has_point(near) or deck.has(near) or _reserved.has(near):
				continue
			if geo.stands_on(near):
				# 直桥侧面只留板厚，陆侧不架栏。坡口外角也要能斜向迈上去。
				if axis != Vector2i.ZERO and axis != step.abs():
					_side_steps[near] = step
					for end: Vector2i in [axis, -axis]:
						if not deck.has(cell + end):
							_side_steps[near + end] = step
					continue
				if not ramps.has(near):
					ramps[near] = []
				ramps[near].append(step)
			elif _bank(geo, near, step):
				_edges.get_or_add(step, {})[cell] = true


func _reserve(geo: Hd2dCityGeometry) -> void:
	var castle: Dictionary = Hd2dCityCastle.rules(geo.houses.spec)
	var origin: Vector2i = Hd2dCityCastle._origin(geo)
	for bridge: Dictionary in Hd2dCityCastle._list(castle, "bridges"):
		var span: Array = Hd2dCityCastle._list(bridge, "span")
		var rails: Array = Hd2dCityCastle._list(bridge, "rails")
		if span.size() != 2 or rails.is_empty():
			continue
		for y: int in range(
			floori(Hd2dCityCastle._real(span[0])), ceili(Hd2dCityCastle._real(span[1]))
		):
			for x: int in range(
				floori(Hd2dCityCastle._real(rails.min())), ceili(Hd2dCityCastle._real(rails.max()))
			):
				_reserved[Vector2i(x, y) - origin] = true


func _wet(geo: Hd2dCityGeometry, cell: Vector2i) -> bool:
	if not _bounds.has_point(cell):
		return false
	var kind: String = geo.category(cell)
	if kind == "shore":
		return not geo.stands_on(cell) and geo.art_key(cell, "water_mask").contains("#")
	return kind in Hd2dCityHarbor.WATER_CATEGORIES and geo.tile_prop(cell) != "slipway"


## 有些石堤外缘另铺一格不可站立的砌石。只在它背后确实有水时认作岸边。
func _bank(geo: Hd2dCityGeometry, cell: Vector2i, outward: Vector2i) -> bool:
	if _wet(geo, cell):
		return true
	return (
		_bounds.has_point(cell)
		and geo.category(cell) in ["coast", "quay"]
		and not geo.stands_on(cell)
		and _wet(geo, cell + outward)
	)


## 船台格不能灌水，但与外海夹着的可走段是靠船栈道，保留靠船一面的开口。
func _slip(geo: Hd2dCityGeometry, cell: Vector2i) -> bool:
	return _bounds.has_point(cell) and geo.tile_prop(cell) == "slipway"


func _plan(geo: Hd2dCityGeometry) -> Dictionary[Vector2i, Vector2i]:
	var axes: Dictionary[Vector2i, Vector2i] = {}
	var quay: Dictionary = {}
	var road: Dictionary = {}
	for i: int in geo.map.tiles.size():
		var cell := Vector2i(i % geo.map.width, i / geo.map.width)
		if _reserved.has(cell):
			continue
		match geo.category(cell):
			"coast", "quay":
				if geo.stands_on(cell):
					quay[cell] = true
			"ground", "paving", "grass":
				road[cell] = true
	for cells: Array in _components(quay):
		var start: Vector2i = cells[0]
		var area := Rect2i(start, Vector2i.ONE)
		for cell: Vector2i in cells:
			area = area.merge(Rect2i(cell, Vector2i.ONE))
		# 短孤立段多为半脚沿。宽场仅接管外侧，含转角的长堤按局部截面定向。
		if maxi(area.size.x, area.size.y) < 6:
			continue
		var axis := Vector2i.DOWN if area.size.y > area.size.x else Vector2i.RIGHT
		var narrow: int = mini(area.size.x, area.size.y)
		var crosses: bool = false
		var shore: bool = false
		var quay_line: Dictionary = {}
		for cell: Vector2i in cells:
			quay_line[cell] = true
		for cell: Vector2i in cells:
			for step: Vector2i in STEPS:
				if not _bank(geo, cell + step, step):
					continue
				shore = true
				var width: int = 1
				while quay_line.has(cell - step * width):
					width += 1
				var across := Vector2i(absi(step.y), absi(step.x))
				var other: Vector2i = cell - step * width
				# 砌石或桩基背面紧邻下水船台的码头，水延伸到桩下，船台本身不进水。
				var berth: bool = (
					_bounds.has_point(other)
					and not geo.stands_on(other)
					and _slip(geo, other - step)
				)
				var span: bool = width <= 4 and (_bank(geo, other, -step) or berth)
				if span and across == axis:
					crosses = true
				if berth and span and not _reserved.has(other):
					_edges.get_or_add(-step, {})[other + step] = true
				var count: int = width if width <= 4 else 1
				for n: int in count:
					var at: Vector2i = cell - step * n
					if span or not deck.has(at):
						deck[at] = across
					if span:
						water[at] = true
		# 岸线斜切的桥头也用同一层木板覆盖至陆端。
		# 转角的包围盒很宽，但两臂之间没有大块铺地。
		if shore and (narrow <= 4 or cells.size() * 2 < area.get_area()):
			for cell: Vector2i in cells:
				if not deck.has(cell):
					deck[cell] = axis
				# 只有跨水窄矩形沿长轴接岸，保留单岸长堤和转角码头的侧坡。
				if crosses and narrow >= 2 and narrow <= 4 and cells.size() == area.get_area():
					axes[cell] = axis
	var roads: Dictionary = {}
	for across: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
		_canals(geo, road, across, roads)
	# 船台间的孤立夹缝也可能满足图块阈值，但没有连接街道的出口。
	for cells: Array in _components(roads):
		var access: bool = false
		for cell: Vector2i in cells:
			for step: Vector2i in STEPS:
				var near: Vector2i = cell + step
				if not deck.has(near) and _bounds.has_point(near) and geo.stands_on(near):
					access = true
		if not access:
			for cell: Vector2i in cells:
				deck.erase(cell)
				water.erase(cell)
	return axes


## 取出所有四连通段，消耗传入的候选集。
static func _components(pool: Dictionary) -> Array[Array]:
	var result: Array[Array] = []
	for start: Vector2i in pool.keys():
		if not pool.erase(start):
			continue
		var cells: Array[Vector2i] = [start]
		var index: int = 0
		while index < cells.size():
			for step: Vector2i in STEPS:
				var next: Vector2i = cells[index] + step
				if pool.erase(next):
					cells.append(next)
			index += 1
		result.append(cells)
	return result


## 逐行找双侧水线间的完整可走截面。必须连续同宽且两头都能接路。
## 单端有明确码头封边的突堤也保留，避免把斜岸尖端、普通半岛当桥。
func _canals(geo: Hd2dCityGeometry, road: Dictionary, across: Vector2i, roads: Dictionary) -> void:
	var along := Vector2i(across.y, across.x)
	var rows: Dictionary[Vector2i, int] = {}
	for cell: Vector2i in road:
		if (
			road.has(cell - across)
			or not (_bank(geo, cell - across, -across) or _slip(geo, cell - across))
		):
			continue
		var width: int = 0
		while (
			width < 5 and road.has(cell + across * width) and geo.stands_on(cell + across * width)
		):
			width += 1
		var far: Vector2i = cell + across * width
		if width >= 2 and width <= 4 and (_bank(geo, far, across) or _slip(geo, far)):
			rows[cell] = width
	for first: Vector2i in rows:
		var width: int = rows[first]
		if rows.get(first - along) == width:
			continue
		var end: Vector2i = first + along
		while rows.get(end) == width:
			end += along
		var a: int = _landing(geo, first - along, across, width)
		var b: int = _landing(geo, end, across, width)
		var sealed: bool = (a == 2 and b == 1) or (b == 2 and a == 1)
		var tip: Vector2i = first - along if a == 2 else end
		if sealed and geo.category(tip) == "water" and geo.category(first) != "paving":
			continue
		var short_span: bool = end == first + along
		var left: Vector2i = first - across
		var right: Vector2i = first + across * width
		var berth: bool = _slip(geo, left) or _slip(geo, right)
		if short_span:
			# 单格窄运河必须正对两片明水；砌石突堤须有规则铺石封头。
			var canal: bool = (
				a == 1
				and b == 1
				and geo.category(left) == "water"
				and geo.category(right) == "water"
			)
			var pier: bool = width == 4 and geo.category(first) == "paving" and sealed
			# 船台斜岸可逐排收窄一格；相邻截面须共享至少两格。
			var tapered: bool = false
			if berth and (a == 1 or b == 1):
				for direction: int in [-1, 1]:
					for offset: int in range(-2, width - 1):
						var near: Vector2i = first + along * direction + across * offset
						var other: int = rows.get(near, 0)
						if other > 0 and mini(width, offset + other) - maxi(0, offset) >= 2:
							tapered = true
			if not canal and not pier and not tapered:
				continue
		elif not (a == 1 and b == 1) and not berth and not sealed:
			continue
		var row: Vector2i = first
		while row != end:
			left = row - across
			right = row + across * width
			if _wet(geo, left) or _wet(geo, right):
				for n: int in width:
					var cell: Vector2i = row + across * n
					deck[cell] = along
					roads[cell] = true
					if not (_slip(geo, left) or _slip(geo, right)):
						water[cell] = true
			row += along


## 1 为可走陆端，2 为整排砌石封头或铺石码头尽头，0 为断岸。
func _landing(geo: Hd2dCityGeometry, start: Vector2i, across: Vector2i, width: int) -> int:
	var paired: bool = false
	var cap: bool = true
	for i: int in width:
		var cell: Vector2i = start + across * i
		if not _bounds.has_point(cell) or _reserved.has(cell):
			return 0
		if geo.stands_on(cell):
			if paired:
				return 1
			paired = true
		else:
			paired = false
		cap = (
			cap
			and (
				geo.category(cell) in ["quay", "coast"]
				or (width == 4 and geo.category(cell) == "water")
			)
		)
	return 2 if cap else 0


## 距离以格为单位。每个接陆边与对应跳板共用同一线性坡度，内角取较高的板面。
func height_at(point: Vector2) -> float:
	var cell := Vector2i(point.floor())
	var high := _surface_height(point, cell)
	if _side_steps.has(cell):
		var step := _side_steps[cell]
		var gap: float = 0.5 + (point - Vector2(cell) - Vector2.ONE * 0.5).dot(Vector2(step))
		# 沿侧缘短距离抬脚。斜进外角时取相邻纵坡的实际高度。
		var edge := _surface_height(point - Vector2(step), cell - step)
		high = maxf(high, edge * (1.0 - gap / SIDE_STEP))
	return high


func _surface_height(point: Vector2, cell: Vector2i) -> float:
	if deck.has(cell):
		return rise
	var high: float = 0.0
	for step: Vector2i in ramps.get(cell, []):
		var distance: float = 0.5 + (point - Vector2(cell) - Vector2.ONE * 0.5).dot(Vector2(step))
		high = maxf(high, rise * (1.0 - distance / RAMP))
	return high


## 局部 x 横跨桥宽，z 沿行进方向。按米铺纹理，同材质的零件合成一张静态网格。
class Batch:
	var surface := SurfaceTool.new()

	func _init() -> void:
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)

	func box(
		base: Vector3, size: Vector3, color: Color, along: Vector2i, slope: float = 0.0
	) -> void:
		var forward := Vector3(along.x, 0, along.y)
		var frame := Basis(Vector3.UP.cross(forward), Vector3.UP, forward)
		var center: Vector3 = base + Vector3.UP * size.y * 0.5
		for axis: int in 3:
			var u: int = (axis + 1) % 3
			var v: int = (axis + 2) % 3
			for side: float in [-1.0, 1.0]:
				var normal := Vector3.ZERO
				normal[axis] = side
				normal.z -= normal.y * slope
				surface.set_normal(frame * normal.normalized())
				surface.set_color(color)
				for corner: int in [0, 2, 1, 1, 2, 3]:
					var p := Vector3.ZERO
					p[axis] = side * size[axis] * 0.5
					p[u] = ((corner & 1) - 0.5) * size[u]
					p[v] = ((corner >> 1) - 0.5) * size[v] * side
					var uv := Vector2(p.x if axis != 0 else p.z, p.z if axis == 1 else -p.y)
					surface.set_uv((uv + Vector2(base.x, base.z)) * 0.5)
					p.y += slope * p.z
					surface.add_vertex(center + frame * p)

	func finish(root: Node3D, label: String, texture: Texture2D) -> void:
		var material := StandardMaterial3D.new()
		material.albedo_texture = texture
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.roughness = 0.86
		var node := MeshInstance3D.new()
		node.name = label
		node.mesh = surface.commit()
		node.material_override = material
		root.add_child(node)


func build(geo: Hd2dCityGeometry) -> Node3D:
	var root := Node3D.new()
	root.name = "Bridges"
	if deck.is_empty():
		return root
	root.scale = Vector3.ONE * geo.cell_size
	var boards := Batch.new()
	var rails := Batch.new()
	var piers := Batch.new()
	var approaches := Batch.new()
	var timber: Texture2D = geo.art_texture("mat", "timber") if _wood or _east else null
	var stone: Texture2D = geo.art_texture("mat", "quay") if not _wood else null
	for cell: Vector2i in deck:
		var along: Vector2i = deck[cell]
		var across := Vector2i(along.y, -along.x)
		if deck.get(cell - across) == along:
			continue
		var width: int = 1
		while deck.get(cell + across * width) == along:
			width += 1
		var center: Vector3 = Hd2dPicker.square_center(cell, 1.0) + _dir(across) * (width - 1) * 0.5
		_floor(boards, center, along, width, Hd2dCityGeometry.cell_hash(cell))
	for cell: Vector2i in ramps:
		for step: Vector2i in ramps[cell]:
			var center: Vector3 = (
				Hd2dPicker.square_center(cell, 1.0) - _dir(step) * (1.0 - RAMP) * 0.5
			)
			approaches.box(
				center + Vector3.DOWN * rise * 0.5,
				Vector3(1, rise, RAMP),
				Color("b88759") if _wood else Color("e8d8bf"),
				step,
				-rise / RAMP
			)
			# 接缝横木或压边垫石与坡面齐坡，收住板端。
			approaches.box(
				(
					center
					- _dir(step) * (RAMP * 0.5 - 0.055)
					+ Vector3.UP * (rise * (1.0 - 0.055 / RAMP) - 0.025)
				),
				Vector3(0.996, 0.033, 0.11),
				Color("876040") if _wood else Color("c5b9a6"),
				step,
				-rise / RAMP
			)
	for step: Vector2i in _edges:
		var tangent := Vector2i(step.y, -step.x)
		var line: Dictionary = _edges[step]
		for cell: Vector2i in line:
			if line.has(cell - tangent):
				continue
			var length: int = 1
			while line.has(cell + tangent * length):
				length += 1
			var mid: Vector3 = (
				Hd2dPicker.square_center(cell, 1.0) + _dir(tangent) * (length - 1) * 0.5
			)
			_side(rails, piers, mid + _dir(step) * 0.44, step, length)
	var floor_tex: Texture2D = timber if _wood else stone
	if not _wood and not _east and geo.region in [&"south_europe", &"north_europe", &"islamic"]:
		floor_tex = geo.art_texture("mat", "ground_ashlar")
	boards.finish(root, "Deck", floor_tex)
	if not ramps.is_empty():
		approaches.finish(root, "Approach", floor_tex)
	if not _edges.is_empty():
		rails.finish(root, "Rails", timber if _wood or _east else stone)
		piers.finish(root, "Piers", timber if _wood else stone)
	return root


static func _dir(step: Vector2i) -> Vector3:
	return Vector3(step.x, 0, step.y)


func _floor(batch: Batch, center: Vector3, along: Vector2i, width: int, seed_value: int) -> void:
	batch.box(center + Vector3.DOWN * 0.06, Vector3(width, rise + 0.02, 1), Color("594330"), along)
	var count: int = 4 if _wood else 2
	for i: int in count:
		var offset: float = (i + 0.5) / count - 0.5
		var top: Vector3 = center + _dir(along) * offset + Vector3.UP * (rise - 0.04)
		var tint := Color("b98c65") if _wood else Color("eee6d4")
		tint = tint.darkened(float((seed_value + i * 7) % 11) * 0.012)
		batch.box(top, Vector3(width, 0.04, 1.0 / count - 0.012), tint, along)
		if _wood:
			for side: float in [-1.0, 1.0]:
				var nail: Vector3 = (
					top + Vector3(along.y, 0, -along.x) * (width * 0.5 - 0.17) * side
				)
				batch.box(
					nail + Vector3.UP * 0.04, Vector3(0.03, 0.006, 0.03), Color("513c30"), along
				)


func _side(rails: Batch, piers: Batch, mid: Vector3, step: Vector2i, length: int) -> void:
	var tangent := Vector3(step.y, 0, -step.x)
	var rim: Vector3 = mid + Vector3.UP * rise
	var dark := Color("694328") if _wood else Color("aca79a")
	var wood := Color("875631") if _wood else Color("be4723")
	var post_count: int = maxi(1, roundi(length / 2.2))
	piers.box(mid + Vector3.DOWN * 0.10, Vector3(length, rise + 0.09, 0.17), dark, step)
	if not _wood and not _east:
		rails.box(rim, Vector3(length, 0.5, 0.19), Color("ddd4c4"), step)
		for n: int in length:
			var cap: Vector3 = rim + tangent * (n + 0.5 - length * 0.5)
			rails.box(cap + Vector3.UP * 0.5, Vector3(0.988, 0.10, 0.25), Color.WHITE, step)
	for i: int in post_count + 1:
		var p: Vector3 = rim + tangent * (length - 0.16) * (float(i) / post_count - 0.5)
		piers.box(p - Vector3.UP * (rise + 0.55), Vector3(0.22, rise + 0.55, 0.28), dark, step)
		if not _wood and (i == 0 or i == post_count):
			piers.box(p, Vector3(0.265, 0.8, 0.265), Color("e8dfcc"), step)
			piers.box(p + Vector3.UP * 0.8, Vector3(0.32, 0.085, 0.32), Color.WHITE, step)
			piers.box(p + Vector3.UP * 0.885, Vector3(0.24, 0.035, 0.24), Color.WHITE, step)
			continue
		if not _wood and not _east:
			continue
		rails.box(p, Vector3(0.145, 0.66, 0.145), wood, step)
		rails.box(p + Vector3.UP * 0.66, Vector3(0.18, 0.06, 0.18), Color("d3a36d"), step)
	if not _wood and not _east:
		return
	for y: float in [0.22, 0.53]:
		rails.box(rim + Vector3.UP * y, Vector3(length - 0.12, 0.085, 0.09), wood, step)
