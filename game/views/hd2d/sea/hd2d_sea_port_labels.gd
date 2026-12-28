# NAV-17、world-map.md §4.6、DEC-HD2D-DETAILS 第 6 条：海上港名牌。
# 港口进入规则视窗（sea_origin 起 24×24，东西向首尾相接）或被点选时，在港口徽标上方显示港名牌，离开时淡出；
# 浓雾时只显示被点选的港口（实现约定）；暴风雨照平时规则（2026-11-21 对定稿 22 更正）；同屏最多 limit 个，按离旗舰远近取。
# 未知港（PortLocation.known 为假）不生成名牌；补给港改过名的显示 custom_name。
# DEC-SEA-PORT-LABEL-NEAR（用户 12-06）：名牌只在旗舰接近时显示——离港口格不超过 show_cells 格才淡入，
# 超过 hide_cells 格才淡出（回差，不在边界上闪）；当前航行目标港也不例外。选点光标指着的港仍显示（正在选目的地）。
# 名牌是屏幕空间的 2D 控件（字清楚、用界面主题），每帧把锚点（港口格中心上方 lift 格）投到屏幕上。只画，不改规则状态。
class_name Hd2dSeaPortLabels
extends Control

static var _data: WeakRef
static var _entries: Array[Dictionary] = []
static var _at: Dictionary[Vector2i, Array] = {}
var limit: int = 4
var lift: float = 1.4
var fade_seconds: float = 0.25
var font_size: int = 16
var dock_id: int = -1
## 目标格离港口格不超过这么多格时，算作点选了这个港（任意点航行选到港口格时原版会偏移目标）。
var pick_reach: int = 2
## 旗舰离港口格（直线距离，格）不超过 show_cells 时名牌淡入，已显示的超过 hide_cells 才淡出；为负时不按距离限制。
var show_cells: float = 8.0
var hide_cells: float = 9.5
## 被点选的港是选点光标指着的（正在选目的地）：不受接近距离限制；是航行目的地时照样要接近才显示。
var cursor_pick: bool = false
## 鼠标悬停中的远处港口编号（拉远缩放时悬停徽标临时浮现该港名牌）；-1 为无。
var hovered_port_id: int = -1
## 名牌文字：TextRef → 字符串（界面层 GameUi.label）；未给时显示文本 ID。
var labeler: Callable
var resolver: ArtResolver
## 港口编号 → 名牌（PanelContainer，子节点 Label）。
var plates: Dictionary = {}
## 港牌背水方向，按地图缓存，视图刷新时只重投影屏幕位置。
var sides: Dictionary[int, Vector2i] = {}
var _last_width: float = -1.0
var _px: int = 0
var _terrain: WorldMapDef
var _lanes: Dictionary[int, Array] = {}
var _picked := -1
## 港口编号 → 锚点（世界坐标，已按旗舰就近换算东西向环绕）。
var _anchors: Dictionary = {}
var _shown: Dictionary = {}
## 港口编号 → 名牌所指的世界格（已按旗舰就近折回经度）。
var _cells: Dictionary = {}
var _order: Array[int] = []
var _hover_key: Array = []
var _selection: Array = []
var _known: Dictionary[int, bool] = {}


## 三框独立。Control 实际矩形是鼠标命中的牌面，hit 只供轻点，draw_box 包含引线。
class Plate:
	extends PanelContainer
	var wood := true
	var lit := false
	var hit := Rect2()
	var badge := Rect2()
	var draw_box := Rect2()
	var lead := Vector2.ZERO
	var shift := Vector2.ZERO
	var actual_side := Vector2i.ZERO
	var metrics: Array = []
	var advance := 0.0
	var line_height := 0.0
	var style := StyleBoxFlat.new()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
		style.bg_color = Color("442d1d")
		style.set_border_width_all(1)
		style.anti_aliasing = false
		var label := Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_color_override(&"font_color", Color("f6e8c8"))
		label.add_theme_color_override(&"font_outline_color", Color("24160a"))
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)

	func measure(px: int, available: Vector2, plain := false) -> void:
		var label: Label = get_child(0)
		var key: Array = [px, label.text, UiSkinHd.locale, available.x]
		var changed := metrics != key
		if changed:
			metrics = key
			var font := UiSkinHd.font(true)
			label.add_theme_font_override(&"font", font)
			label.add_theme_font_size_override(&"font_size", px)
			label.autowrap_mode = TextServer.AUTOWRAP_OFF
			advance = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			line_height = font.get_height(px)
			style.set_corner_radius_all(roundi(2.0 * UiScale.viewport_factor))
		var pad := ceili(0.06 * px)
		var width := Hd2dSeaPortLabels.step_width(advance, px)
		var height := line_height + 2 * pad
		var limit := 1.0 if wood else 0.94
		var framed := (
			not plain
			and width > 0
			and width <= available.x
			and width <= 3.4 * badge.size.x * limit
			and width * height <= 4.5 * badge.get_area() * limit
			and height <= 0.055 * available.y * limit
		)
		if changed or framed != wood:
			wood = framed
			label.add_theme_constant_override(&"outline_size", 0 if wood else pad)
			var span := float(width) if wood else advance + 2 * pad
			if span > available.x:
				label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
				span = minf(available.x, ceilf((advance + px) / 2.0) + 2 * pad)
				height += line_height + label.get_theme_constant(&"line_spacing")
			custom_minimum_size = Vector2(span, height)
			reset_size()
			queue_redraw()

	func _draw() -> void:
		if lead != Vector2.ZERO:
			draw_line(lead, lead.clamp(Vector2.ZERO, size), Color("b88d50"), 1.0)
		if wood:
			style.border_color = Color("e6be73") if lit else Color("b88d50")
			draw_style_box(style, Rect2(Vector2.ZERO, size))
			for x: int in range(4, int(size.x) - 3, 5):
				var shade := Color("ffffff08") if x % 3 == 0 else Color("180a0518")
				draw_line(Vector2(x, 2), Vector2(x, size.y - 2), shade, 1.0)
		elif lit:
			var center := Vector2(size.x * 0.5, size.y - 1)
			var reach := Vector2.RIGHT * minf(size.x, badge.size.x) * 0.5
			draw_line(center - reach, center + reach, Color("e6be73"), 1.0)


## 表只随数据包更替。只存编号和格坐标，不持有旧局或港口的可变状态。
static func catalog(data: GameData) -> Array[Dictionary]:
	if _data != null and _data.get_ref() == data:
		return _entries
	_data = weakref(data)
	_entries = []
	_at.clear()
	for row: Dictionary in data.table(&"ports"):
		var port := PortDef.new(row)
		if port.world_x >= 0 and port.world_y >= 0:
			var cell := Vector2i(port.world_x, port.world_y)
			_entries.append({"id": port.id, "cell": cell})
			if not _at.has(cell):
				_at[cell] = []
			_at[cell].append(port.id)
	return _entries


static func ports_at(data: GameData, cell: Vector2i) -> Array:
	catalog(data)
	return _at.get(cell, [])


static func known_ids(locations: Array[PortLocation]) -> Dictionary[int, bool]:
	var ids: Dictionary[int, bool] = {}
	for location: PortLocation in locations:
		if location.known:
			ids[location.id] = true
	return ids


static func location_of(locations: Array[PortLocation], id: int) -> PortLocation:
	if id >= 0 and id < locations.size() and locations[id].id == id:
		return locations[id]
	for location: PortLocation in locations:
		if location.id == id:
			return location
	return null


## 名牌不接点击：点港口徽标仍落到海面拾取。
func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func configure(section: Dictionary, art: ArtResolver) -> void:
	LoadingPulse.beat()
	limit = maxi(0, int(Hd2dSceneDesc.number(section, "limit", limit)))
	lift = Hd2dSceneDesc.number(section, "lift_cells", lift)
	fade_seconds = maxf(0.0, Hd2dSceneDesc.number(section, "fade_seconds", fade_seconds))
	# 旧描述的 18 是厚框字号上限，地图标注单独限制为 16。
	font_size = mini(16, int(Hd2dSceneDesc.number(section, "font_size", 16)))
	pick_reach = int(Hd2dSceneDesc.number(section, "pick_reach", pick_reach))
	show_cells = Hd2dSceneDesc.number(section, "show_cells", show_cells)
	hide_cells = maxf(show_cells, Hd2dSceneDesc.number(section, "hide_cells", hide_cells))
	resolver = art


## 选出要显示名牌的港口编号（按离旗舰由近到远）。ports 每项 {id, cell: Vector2i}；
## origin 为规则视窗左上格，width 为世界地图宽（东西向环绕，0 表示不环绕）；picked 为被点选的港口编号（没有为 -1）。
## near_in ≥ 0 时视窗内的港还要离旗舰不超过 near_in 格；shown 里已显示的港放宽到 near_out 格（回差）。
static func choose(
	ports: Array[Dictionary],
	origin: Vector2i,
	window: int,
	flagship: Vector2i,
	width: int,
	picked: int,
	picked_only: bool,
	count: int,
	near_in: float = -1.0,
	near_out: float = -1.0,
	shown: Dictionary = {},
	pick_exempt: bool = true,
	hovered: int = -1
) -> Array[int]:
	var ranked: Array = []
	for entry: Dictionary in ports:
		var id: int = entry["id"]
		var cell: Vector2i = entry["cell"]
		var dx: int = _nearest(cell.x - flagship.x, width)
		var dy: int = cell.y - flagship.y
		var reach: float = maxf(near_in, near_out) if shown.get(id, false) else near_in
		var near: bool = near_in < 0.0 or dx * dx + dy * dy <= reach * reach
		var inside: bool = (
			not picked_only
			and _wrap_delta(cell.x - origin.x, width) >= 0
			and _wrap_delta(cell.x - origin.x, width) < window
			and cell.y >= origin.y
			and cell.y < origin.y + window
			and near
		)
		var by_hover: bool = not picked_only and hovered >= 0 and id == hovered
		if not inside and not by_hover and not (id == picked and (pick_exempt or near)):
			continue
		# 被点选或悬停的港排在最前，不会被数量上限挤掉。
		ranked.append([0 if id == picked or by_hover else 1, dx * dx + dy * dy, id])
	ranked.sort()
	var result: Array[int] = []
	for row: Array in ranked:
		if result.size() >= count:
			break
		var id: int = row[2]
		result.append(id)
	return result


## 东西向环绕下把 delta 换到 [0, width)；width 为 0 时不变。
static func _wrap_delta(delta: int, width: int) -> int:
	return posmod(delta, width) if width > 0 else delta


## 东西向环绕下离得最近的差值（-width/2..width/2）；width 为 0 时不变。
static func _nearest(delta: int, width: int) -> int:
	if width <= 0:
		return delta
	var wrapped: int = posmod(delta, width)
	return wrapped - width if wrapped * 2 > width else wrapped


## 按港口表与港口状态更新名牌：window 为规则视窗（东西向环绕），flagship 为旗舰格；
## has_focus 时取 focus 周围 pick_reach 格内最近的港作为被点选的港；锚点按旗舰就近换算环绕，挂在港口格中心上方。
func update(
	data: GameData,
	locations: Array[PortLocation],
	window: Rect2i,
	flagship: Vector2i,
	focus: Vector2i,
	has_focus: bool,
	picked_only: bool,
	cell_size: float
) -> void:
	var map: WorldMapDef = data.world_map()
	var width: int = map.width if map != null else 0
	var ids := known_ids(locations)
	var previous := _known
	var initialized := not _selection.is_empty()
	if ids != _known:
		_known = ids
		_selection = []
		_hover_key = []
		if not ids.has(hovered_port_id):
			hovered_port_id = -1
		# 回读旧档时连同正在淡出的旧牌一起撤掉，不能留一帧文字或热区。
		for id: int in plates:
			if not ids.has(id):
				var stale: PanelContainer = plates[id]
				_fade(stale, 0.0, true)
				(stale.get_child(0) as Label).text = ""
				_shown[id] = false
				(stale as Plate).hit = Rect2()
				(stale as Plate).lit = false
	var key: Array = [
		data.get_instance_id(),
		window,
		flagship,
		focus,
		has_focus,
		picked_only,
		cell_size,
		cursor_pick,
		hovered_port_id,
		pick_reach,
		show_cells,
		hide_cells,
		limit,
		lift,
		font_size,
		UiScale.factor,
		UiScale.device_factor,
		UiSkinHd.locale
	]
	if _terrain == map and _selection == key:
		# 同格也可能改名或换语言。只检查正在显示的几块牌。
		for id: int in _order:
			var plate: PanelContainer = plates[id]
			var label: Label = plate.get_child(0)
			var text := text_of(location_of(locations, id))
			if label.text != text:
				label.text = text
		return
	_selection = key
	var entries: Array[Dictionary] = []
	for entry: Dictionary in catalog(data):
		if ids.has(entry["id"]):
			entries.append(entry)
	var picked: int = nearest_port(entries, focus, width) if has_focus else -1
	_picked = picked if cursor_pick else -1
	var chosen: Array[int] = choose(
		entries,
		window.position,
		window.size.x,
		flagship,
		width,
		picked,
		picked_only,
		limit,
		show_cells,
		hide_cells,
		_shown,
		cursor_pick,
		hovered_port_id
	)
	var texts: Dictionary = {}
	var anchors: Dictionary = {}
	_cells.clear()
	if _terrain != map:
		_terrain = map
		sides.clear()
		_lanes.clear()
	for entry: Dictionary in entries:
		var id: int = entry["id"]
		if not id in chosen:
			continue
		var cell: Vector2i = entry["cell"]
		if not sides.has(id):
			sides[id] = land_side(map, cell)
			_lanes[id] = _nearby_lanes(map, cell)
		var side: Vector2i = sides[id]
		cell.x = flagship.x + _nearest(cell.x - flagship.x, width)
		var location: PortLocation = location_of(locations, id)
		texts[id] = text_of(location)
		_cells[id] = cell
		var anchor := Vector3(cell.x + 0.5, lift, cell.y + 0.5)
		if side != Vector2i.UP:
			anchor = Vector3(cell.x + 0.5 + side.x, 0.0, cell.y + 0.5 + side.y)
		anchors[id] = anchor * cell_size
	show_ports(chosen, texts, anchors)
	# 新发现当步就允许靠港（dock_anchor 要求名牌不透明度至少一半）。
	if initialized and previous != ids:
		for id: int in chosen:
			if not previous.has(id):
				var plate: PanelContainer = plates[id]
				_fade(plate, 1.0, true)


## 2×2 船位横、竖或两斜轴被岸夹住。只将可通船位计为咽喉，不能把陆地也计入。
static func _throat(map: WorldMapDef, cell: Vector2i) -> bool:
	for axis: int in 4:
		var offset: Vector2i = MoveRules.VECTORS[axis]
		if (
			not MoveRules.passable(map, cell + offset)
			and not MoveRules.passable(map, cell - offset)
		):
			return true
	return false


## 从港口或村落向外一至三格、左右各一格。先避让可航船位，同分偏向实陆，
## 再按南、东、西稳定破同分。北侧没有咽喉且未覆盖过半泊位时保留原位。
static func land_side(map: WorldMapDef, cell: Vector2i) -> Vector2i:
	if map == null:
		return Vector2i.UP
	var berths: int = 0
	var north: int = 0
	for offset: Vector2i in NpcLocalRoute.PORT_OFFSETS:
		if MoveRules.passable(map, cell + offset):
			berths += 1
			if offset.y == -2:
				north += 1
	var avoid: bool = north * 2 > berths
	for y: int in range(-3, 0):
		# 船位记的是左上角；西北角外一格的船，其右舷也会落入名牌覆盖区。
		for x: int in range(-2, 2):
			var spot: Vector2i = cell + Vector2i(x, y)
			if MoveRules.passable(map, spot) and _throat(map, spot):
				avoid = true
	if not avoid:
		return Vector2i.UP
	var best: Vector2i = Vector2i.DOWN
	var lowest: int = 100
	for side: Vector2i in [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.LEFT]:
		var score: int = 0
		for depth: int in range(1, 4):
			for across: int in range(-1, 2):
				var spot: Vector2i = cell + side * depth + Vector2i(side.y, side.x) * across
				# 九格窗口内，一个可航船位比所有非陆格权重之和更高。
				if MoveRules.passable(map, spot):
					score += 10
				if map.tile(spot) < 0x34:
					score += 1
		if score < lowest:
			lowest = score
			best = side
	return best


## focus 周围 pick_reach 格内最近的港口编号；没有时为 -1。
func nearest_port(entries: Array[Dictionary], focus: Vector2i, width: int) -> int:
	var best: int = -1
	var best_distance: int = pick_reach * pick_reach * 2 + 1
	for entry: Dictionary in entries:
		var cell: Vector2i = entry["cell"]
		var dx: int = _nearest(cell.x - focus.x, width)
		var dy: int = cell.y - focus.y
		if maxi(absi(dx), absi(dy)) > pick_reach:
			continue
		if dx * dx + dy * dy < best_distance:
			best = entry["id"]
			best_distance = dx * dx + dy * dy
	return best


## 名牌文字：未知港不显示，补给港改过名的用 custom_name，其余用港名文本。
func text_of(location: PortLocation) -> String:
	if location == null or not location.known:
		return ""
	if not location.custom_name.is_empty():
		return location.custom_name
	var ref: TextRef = TextRef.of(StringName(location.name_text_id))
	return labeler.call(ref) if labeler.is_valid() else location.name_text_id


## 按选中的港口更新名牌：新出现的淡入，离开的淡出后隐藏；anchors 为港口编号 → 世界坐标锚点。
func show_ports(chosen: Array[int], texts: Dictionary, anchors: Dictionary) -> void:
	_anchors = anchors
	_order = chosen.duplicate()
	var keep: Dictionary = {}
	for id: int in chosen:
		keep[id] = true
		var plate: PanelContainer = plates.get(id, null)
		if plate == null:
			plate = _plate(id)
		var label: Label = plate.get_child(0)
		label.text = texts.get(id, "")
		if not _shown.get(id, false):
			_shown[id] = true
			plate.visible = true
			_fade(plate, 1.0)
	for id: int in plates:
		if not keep.has(id) and _shown.get(id, false):
			_shown[id] = false
			var leaving: PanelContainer = plates[id]
			_fade(leaving, 0.0)


## 全屏共用中心投影字号，局部透视只决定该港是否保留木底。
static func step_width(advance: float, px: int) -> int:
	for step: float in [3.5, 5.5, 8.5]:
		var width := ceili(step * px)
		if advance + px * 0.5 <= width:
			return width
	return 0


func _map_font(center_width: float, height: float) -> int:
	var floor_px := maxi(16, ceili(12.0 * UiScale.device_factor))
	var design := font_size * UiScale.viewport_factor * (1.0 + 0.30 * (UiScale.user_factor - 1.0))
	var target := minf(design, minf(height * 0.023, center_width * 0.36))
	# 补间时相邻整数间各多走半像素才换档。设置变化、镜头停稳时取准确值。
	if absf(target - _px) >= 1.0 or center_width == _last_width:
		_px = roundi(target)
	_last_width = center_width
	_px = maxi(_px, floor_px)
	return _px


## 以实际区块副本的位置为准，跨经线时选最近副本。木牌外缘有倒角，厚度沿视线投影。
func _badge(
	camera: Camera3D, view: Hd2dSeaView, id: int, anchor: Vector3, lamps: Array[Node3D]
) -> Rect2:
	var base := anchor
	var half := 0.6625
	if view != null and view.ports != null:
		half = view.ports.plaque_half() * view.cell_size
		var cell: Vector2i = _cells[id]
		base = Vector3(cell.x + 0.5, 0.21, cell.y + 0.5) * view.cell_size
		for lamp: Node3D in lamps:
			if (
				not is_instance_valid(lamp)
				or lamp.get_meta(&"port_id") != id
				or not lamp.has_meta(&"plaque")
			):
				continue
			var model: Node3D = lamp.get_meta(&"plaque")
			if (
				is_instance_valid(model)
				and model.is_visible_in_tree()
				and absf(model.global_position.x - base.x) < view.cell_size
			):
				base = model.global_position
				break
	return _project_badge(camera, base, half)


## 扩展触区不得截获别的红锚，即使它的港名当前没有显示。
static func over_badge(view: Hd2dSeaView, point: Vector2) -> bool:
	if view.ports == null:
		return false
	var camera := view.stage.camera()
	var half := view.ports.plaque_half() * view.cell_size
	for lamp: Node3D in view.ports.night_lights():
		if (
			not lamp.has_meta(&"plaque")
			or not view.ports.known_ports.has(lamp.get_meta(&"port_id"))
		):
			continue
		var model: Node3D = lamp.get_meta(&"plaque")
		if (
			not is_instance_valid(model)
			or not model.is_visible_in_tree()
			or camera.is_position_behind(model.global_position)
		):
			continue
		if _project_badge(camera, model.global_position, half).has_point(point):
			return true
	return false


static func _project_badge(camera: Camera3D, base: Vector3, half: float) -> Rect2:
	var box := Rect2(camera.unproject_position(base), Vector2.ZERO)
	for x: float in [-half, half]:
		for z: float in [-half, half]:
			box = box.expand(camera.unproject_position(base + Vector3(x, 0.094 * half, z)))
	# 上下端的极值位于倒角弧面上，沿纵轴取外切点。
	for sign_z: float in [-1.0, 1.0]:
		box = box.expand(
			camera.unproject_position(
				base + Vector3(0, (0.094 - 0.055 * sign_z) * half, 0.982 * sign_z * half)
			)
		)
	return box


static func touch_rect(rect: Rect2, side: Vector2i) -> Rect2:
	if not UiScale.mobile_layout and not UiScale.touch_probe.call():
		return rect
	var target := maxf(UiScale.target(), ceilf(44.0 * UiScale.device_factor))
	var extent := rect.size.max(Vector2.ONE * target)
	var extra := extent - rect.size
	return Rect2(rect.position - (extra * (Vector2.ONE - Vector2(side)) * 0.5).floor(), extent)


## 船位按 2×2 占地判定。仅在港口首次进入视野时查询周边海峡，之后只投影。
static func _nearby_lanes(map: WorldMapDef, origin: Vector2i) -> Array[Vector2i]:
	var offsets: Array[Vector2i] = []
	if map != null:
		for y: int in range(-4, 5):
			for x: int in range(-4, 5):
				var cell := origin + Vector2i(x, y)
				if MoveRules.passable(map, cell) and _throat(map, cell):
					offsets.append(cell - origin)
	return offsets


func _reserve_map(view: Hd2dSeaView, camera: Camera3D, placed: Array[Rect2]) -> void:
	if view.player != null and view.player.visible:
		placed.append(
			Hd2dSeaFleetPick.hit_rect(
				camera, view.player, view.player.length_cells * view.cell_size
			)
		)
	var way := Hd2dSeaWayfinding.of(view)
	if way != null and view.fleets != null and view.session != null:
		for uid: int in way._drawn_uids():
			placed.append(way._hull(camera, view.fleets.ship_of(uid)))
	if view.villages != null:
		for site: Dictionary in view.villages.screen_entries(camera):
			var box: Rect2 = site["rect"]
			placed.append(box.grow(4.0))
	for id: int in _order:
		for offset: Vector2i in _lanes.get(id, []):
			var cell: Vector2i = _cells[id]
			var start := Vector2(cell + offset)
			var low := camera.unproject_position(Vector3(start.x, 0, start.y) * view.cell_size)
			var high := camera.unproject_position(
				Vector3(start.x + 1, 0, start.y + 1) * view.cell_size
			)
			placed.append(Rect2(low, high - low).abs())


func place(camera: Camera3D) -> void:
	if camera == null or _order.is_empty():
		return
	var view := get_parent().get_parent() as Hd2dSeaView if get_parent() != null else null
	var viewport := get_viewport_rect().size
	var safe := DisplayLayout.control_safe_rect(viewport)
	var available := DisplayLayout.safe_rect(viewport).size
	var margin := 8.0 * UiScale.viewport_factor
	var gap := 4.0 * UiScale.viewport_factor
	var placed := GameHud.reserved_rects()
	var ordered := _order.duplicate()
	for priority: int in [hovered_port_id, _picked, dock_id]:
		if ordered.has(priority):
			ordered.erase(priority)
			ordered.push_front(priority)
	if UiScale.mobile_layout:
		var width := PreferenceGear.slot_width()
		placed.append(Rect2(safe.end.x - width, safe.position.y, width, PreferenceGear.bottom()))
	var center_width := viewport.x * 1.325 / 34.0
	var lamps: Array[Node3D] = []
	if view != null and view.ports != null:
		_reserve_map(view, camera, placed)
		lamps = view.ports.night_lights()
		center_width = viewport.x * 2.0 * view.ports.plaque_half() / view._view_cells
	var px := _map_font(center_width, available.y)
	for id: int in ordered:
		var plate: Plate = plates[id]
		var anchor: Vector3 = _anchors[id]
		plate.visible = not camera.is_position_behind(anchor)
		if not plate.visible:
			continue
		plate.badge = _badge(camera, view, id, anchor, lamps)
		plate.measure(px, Vector2(safe.size.x - 2 * margin, available.y))
		var side: Vector2i = sides.get(id, Vector2i.UP)
		var dir := Vector2(side)
		var g := clampf(roundf(0.12 * plate.badge.size.x), 3.0, 10.0)
		var edge := plate.badge.get_center() + dir * plate.badge.size * 0.5
		var base := edge + dir * g - plate.size * (Vector2.ONE - dir) * 0.5
		if view == null or view.ports == null or not view.ports._streaming:
			base = camera.unproject_position(anchor) - plate.size * (Vector2.ONE - dir) * 0.5
		if not _arrange(plate, side, base.round(), safe, placed, margin, gap, id == dock_id):
			# 原组合无可用位置，卸框后转到对侧，保留完整触区和靠港外框。
			plate.measure(px, Vector2(safe.size.x - 2 * margin, available.y), true)
			side = -side
			dir = Vector2(side)
			edge = plate.badge.get_center() + dir * plate.badge.size * 0.5
			var other := edge + dir * g - plate.size * (Vector2.ONE - dir) * 0.5
			_arrange(plate, side, other.round(), safe, placed, margin, gap, id == dock_id, true)
		plate.actual_side = side
		var lead := Vector2.ZERO
		plate.draw_box = plate.get_rect()
		if plate.position.distance_to(base) > plate.badge.size.x:
			lead = edge - plate.position
			plate.draw_box = plate.draw_box.expand(edge).grow(1.0)
		if plate.lead != lead:
			plate.lead = lead
			plate.queue_redraw()


func _arrange(
	plate: Plate,
	side: Vector2i,
	base: Vector2,
	safe: Rect2,
	placed: Array[Rect2],
	margin: float,
	gap: float,
	docking: bool,
	last_try := false
) -> bool:
	var visual := Rect2(base, plate.size)
	var hit := touch_rect(visual, side)
	var group := hit
	if docking:
		var at := Hd2dSeaWayfinding.quick_anchor(hit, get_viewport_rect().size, side)
		var corner: Vector2 = at["corner"]
		group = group.merge(Rect2(corner, Hd2dSeaWayfinding.quick_size()))
	var local := group.position - safe.position
	var bounds: Array[Rect2] = []
	for block: Rect2 in placed:
		bounds.append(Rect2(block.position - safe.position, block.size))
	var pos := _clamp_pos(local, group.size, safe.size, margin)
	if _hits_any(Rect2(pos, group.size), bounds, gap):
		var last := _clamp_pos(local + plate.shift, group.size, safe.size, margin)
		if not _hits_any(Rect2(last, group.size), bounds, gap):
			pos = last
		else:
			pos = _avoid_overlap(pos, group.size, bounds, safe.size, margin, gap)
	if not last_try and _hits_any(Rect2(pos, group.size), bounds, gap):
		return false
	var delta := (pos - local).round()
	plate.shift = delta
	plate.position = base + delta
	hit.position += delta
	plate.hit = hit
	placed.append(hit)
	if docking:
		var actual := Hd2dSeaWayfinding.quick_anchor(hit, get_viewport_rect().size, side)
		var actual_corner: Vector2 = actual["corner"]
		placed.append(Rect2(actual_corner, Hd2dSeaWayfinding.quick_size()))
	return true


static func _clamp_pos(pos: Vector2, sz: Vector2, viewport: Vector2, margin: float) -> Vector2:
	var max_x: float = maxf(margin, viewport.x - sz.x - margin)
	var max_y: float = maxf(margin, viewport.y - sz.y - margin)
	return Vector2(clampf(pos.x, margin, max_x), clampf(pos.y, margin, max_y))


static func _avoid_overlap(
	base: Vector2, sz: Vector2, placed: Array[Rect2], viewport: Vector2, margin: float, gap: float
) -> Vector2:
	var best: Vector2 = base
	var best_dist: float = INF
	for other: Rect2 in placed:
		var candidates: Array[Vector2] = [
			Vector2(base.x, other.end.y + gap),
			Vector2(base.x, other.position.y - sz.y - gap),
			Vector2(other.end.x + gap, base.y),
			Vector2(other.position.x - sz.x - gap, base.y),
		]
		for cand: Vector2 in candidates:
			var clamped: Vector2 = _clamp_pos(cand, sz, viewport, margin)
			if not _hits_any(Rect2(clamped, sz), placed, gap):
				var dist: float = clamped.distance_squared_to(base)
				if dist < best_dist:
					best_dist = dist
					best = clamped
	return best


static func _hits_any(rect: Rect2, placed: Array[Rect2], gap: float) -> bool:
	var padded: Rect2 = rect.grow(gap * 0.5)
	for other: Rect2 in placed:
		if padded.intersects(other):
			return true
	return false


## 按视觉绘制反序，只认名牌本体，不把边缘外的水面算成港口。
func hit_cell(point: Vector2, touch: bool = false) -> Vector2i:
	var id := hit_id(point, touch)
	return _cells[id] if id >= 0 else Vector2i(-1, -1)


func hit_id(point: Vector2, touch: bool) -> int:
	if not is_visible_in_tree():
		return -1
	var best := -1
	var nearest := INF
	for index: int in range(get_child_count() - 1, -1, -1):
		var plate := get_child(index) as Plate
		if plate == null or not plate.visible or not plate.has_meta(&"port_id"):
			continue
		var id: int = plate.get_meta(&"port_id", -1)
		if not _shown.get(id, false) or not _cells.has(id):
			continue
		if plate.get_rect().has_point(point):
			return id
		if touch and plate.hit.has_point(point):
			var distance := point.distance_squared_to(
				point.clamp(plate.position, plate.position + plate.size)
			)
			if distance < nearest:
				best = id
				nearest = distance
	return best


## 鼠标移动、镜头位移或缩放变化时检测是否悬停在远处港口徽标或名牌上；悬停目标变化时返回 true。
func sync_hover(view: Hd2dSeaView) -> bool:
	var viewport: Viewport = view.get_viewport() if view != null else null
	if (
		not HoverPointer.has_mouse
		or viewport == null
		or view.stage == null
		or view.controls == null
		or view.controls.paused
	):
		_hover_key = []
		if hovered_port_id != -1:
			hovered_port_id = -1
			return true
		return false
	var mouse: Vector2 = HoverPointer.position(viewport)
	var hovered_ui: Control = viewport.gui_get_hovered_control()
	var ui_blocked: bool = (
		hovered_ui != null and hovered_ui.mouse_filter != Control.MOUSE_FILTER_IGNORE
	)
	var key: Array = [mouse, view.stage.camera().global_position, view._view_cells, ui_blocked]
	if key == _hover_key:
		return false
	_hover_key = key
	var found: int = Hd2dSeaClick.hovered_port_id(view, mouse)
	if found == hovered_port_id:
		return false
	hovered_port_id = found
	return true


func shown_ids() -> Array[int]:
	var result: Array[int] = []
	for id: int in _shown:
		if _shown[id]:
			result.append(id)
	result.sort()
	return result


func _plate(id: int) -> PanelContainer:
	var plate := Plate.new()
	plate.name = "Port_%d" % id
	plate.set_meta(&"port_id", id)
	plate.modulate.a = 0.0
	add_child(plate)
	plates[id] = plate
	return plate


func _fade(plate: PanelContainer, alpha: float, instant: bool = false) -> void:
	if plate.has_meta(&"fade"):
		var running: Tween = plate.get_meta(&"fade")
		if running != null and running.is_valid():
			running.kill()
	if instant or fade_seconds <= 0.0 or not is_inside_tree():
		plate.modulate.a = alpha
		plate.visible = alpha > 0.0
		return
	var tween: Tween = create_tween()
	tween.tween_property(plate, ^"modulate:a", alpha, fade_seconds)
	if alpha <= 0.0:
		tween.tween_callback(plate.hide)
	plate.set_meta(&"fade", tween)
