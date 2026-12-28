# 共用地图面板（docs/research/map-item-window.md §6.2）：把世界地形的一块方形窗口画成羊皮纸地图，
# 叠上标记。宝图按键或点击即关，海港图还能点设施寻路。宝图（背包“使用”藏宝图，core 事件 world.map_fragment）
# 是第一个用户；情报第 9 项海港地图（open_city，现代化改动）画整张城市图；海图（MENU26 第 7 项）将来也用它。
# 宝图画法照原版 22F76：2×2 世界区块（48×48 格），所有发现物地点画朱红 X，港口一律抹成陆地，没有文字；
# 淡入、等键、淡出。只画面：不读写游戏状态、不做规则判断、不碰随机（地形与发现物只读）。
class_name MapPanel
extends CanvasLayer

signal closed
signal destination_picked(cell: Vector2i, label: String)

const LAYER: int = 30
## 原版 24 格一个世界区块；宝图取 2×2。
const BLOCK_CELLS: int = 24
const FRAGMENT_BLOCKS: int = 2
## 地形码（WorldMapDef.tile）：小于 34h 可通行即海；74h..7Bh 港口（元图块 10h、12h）；
## 7Ch..7Fh 发现物（元图块 11h，左上、右上、左下、右下）。
const SEA_LIMIT: int = 0x34
const PORT_FIRST: int = 0x74
const PORT_LAST: int = 0x7B
const SITE_ANCHOR: int = 0x7C
const SITE_LAST: int = 0x7F
const FADE_SECONDS: float = 0.3
## 打开后这段时间内的按键不算关闭（选“使用”的那一下还在按着或连按）。
const ACCEPT_DELAY_MS: int = 250
## 地图边长占可视区高度的比例。
const MAP_HEIGHT_RATIO: float = 0.8
## A2 城市 07：海港地图让出的顶栏高度（1920 像素，顶栏 16＋72＋留白 16）。
const TOP_CLEAR: float = 104.0
const DIM_ALPHA: float = 0.6
const MOBILE_DIM_ALPHA: float = 0.72
## 关闭钮细框的边长占纸边留白宽度的比例（1920 档留白 48、框 36；1280 档 32、24）。
const CLOSE_BOX: float = 0.75
## 纸框内线离纸框外沿的距离占留白宽度的比例（1920 档约 5 像素）；细框在地图右缘到内线之间居中。
const CLOSE_BORDER: float = 0.104
## 关闭钮 × 的字号占留白宽度的比例（1920 档约 35 号，字形约 22 像素见方）。
const CLOSE_MARK: float = 0.72
## 朱红 X 加深色描边（地形色在 map_paper.gdshader）。
const HD_MARK: Color = Color("c4300c")
const HD_MARK_EDGE: Color = Color("3a1a08")
## A2 城市 07：地图标记切图显示边长（1280 设计单位，经 UiScale.px）。
const MARKER: float = 28.0

## 海港地图：城市图块边长（像素）、设施名字号（pt）与小牌配色；站位哨兵。
const CITY_TILE: int = 16
const LABEL_SIZE: float = 15.0
const LABEL_BACK: Color = Color(0.12, 0.08, 0.04, 0.82)
const LABEL_EDGE: Color = Color("c9a45c")
const LABEL_TEXT: Color = Color("f4e7c6")
## 目标牌使用铜牌底和深色字。门位与被挪开的名牌之间用细线相连。
const GOAL_BACK: Color = Color("e2b558")
const GOAL_EDGE: Color = Color("4a2c10")
const GOAL_TEXT: Color = Color("2c1a08")
## 指针区域 0 不操作，1 关闭钮，2 纸外，从 3 起按 labels 的顺序编号。
const FIRST_LABEL: int = 3
const NO_CELL: Vector2i = Vector2i(-1, -1)

const PAPER_SHADER: Shader = preload("res://game/ui/map/map_paper.gdshader")

var data: GameData
var art: ArtResolver
## 演出时长倍率；0 表示立即完成（测试）。
var time_scale: float = 1.0
## 当前窗口：左上世界格与格数（列方向按世界宽回绕）。
var origin: Vector2i = Vector2i.ZERO
var cells: Vector2i = Vector2i.ZERO
## 标记：窗口内的格（2×2 元图块的左上格，相对窗口）。
var markers: Array[Vector2i] = []
## 海港地图：设施名标签（{"cell", "text", "goal"}，goal 为真画成目标牌）与玩家站位（精灵左上格，NO_CELL 表示不画）。
var labels: Array[Dictionary] = []
var player: Vector2i = NO_CELL
## A2 城市 07：海港地图卷轴标题（宿主打开城市图时设，空串不显示）。
var title: String = ""
## A2 城市 07：海港地图底边说明（宿主设，空串不显示）。
var footer: String = ""
var _city: bool = false
var _root: Control
var _dim: ColorRect
var _frame: Panel
var _title: Label
var _footer: Label
## 海港地图右上角关闭钮。触屏由面板统一处理短点，桌面保留原按键与鼠标操作。
## 钮本身是透明的点击热区（铺满纸边留白那一条）；可见的细框（_close_box，只在悬停、按下时出现）
## 和 × 字（_close_mark）是它的子节点，不吃鼠标（RC-407）。
var _close_button: Button
var _badge: TextureRect
var _pointer: int = -1
var _start: Vector2
var _zone: int = 0
var _close_box: Panel
var _close_mark: Label
## 关闭钮各状态的细框贴图（ParchmentSkin 的 quiet 钮）。
var _close_styles: Dictionary = {}
var _map: TextureRect
var _marks: Control
var _label_boxes: Array[Rect2] = []
var _pins: Array[Vector2] = []
var _flags: Array[Rect2] = []
var _hover: int = 0
var _open: bool = false
var _accept_at: int = 0
var _tween: Tween


static func footer_key() -> String:
	return "harbor_map.footer.touch" if UiScale.mobile_layout else "harbor_map.footer.desktop"


func _init() -> void:
	layer = LAYER
	visible = false


func _ready() -> void:
	_root = Control.new()
	_root.add_to_group(GameTextBox.PASSTHROUGH_GROUP)
	_root.name = "MapPanel"
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	_dim = ColorRect.new()
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_dim)
	_frame = Panel.new()
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_frame)
	_title = Label.new()
	_title.name = "Title"
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.hide()
	_footer = Label.new()
	_footer.name = "Footer"
	_footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer.hide()
	_close_button = Button.new()
	_close_button.name = "Close"
	_close_button.flat = true
	_close_button.focus_mode = Control.FOCUS_NONE
	_close_button.hide()
	_close_button.pressed.connect(_desktop_close)
	_badge = TextureRect.new()
	_badge.name = "Badge"
	_badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_close_button.add_child(_badge)
	_close_button.draw.connect(_close_state)
	_close_box = Panel.new()
	_close_box.name = "Box"
	_close_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_close_button.add_child(_close_box)
	_close_mark = Label.new()
	_close_mark.name = "Mark"
	_close_mark.text = "×"
	_close_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_close_mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_close_mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_close_button.add_child(_close_mark)
	_map = TextureRect.new()
	_map.name = "Map"
	_map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map.stretch_mode = TextureRect.STRETCH_SCALE
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_map)
	_marks = Control.new()
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	_root.add_child(_marks)
	# 标题与说明行一建好就挂进树（隐藏着）：只在用到时才挂的话，从没打开过海港地图就退出会留下孤儿节点泄漏。
	_root.add_child(_title)
	_root.add_child(_footer)
	_root.add_child(_close_button)
	UiScale.listen(_layout)


func is_open() -> bool:
	return _open


## 宝图（原版 22F76）：区块原点 (column,row) 起 2×2 区块，标出窗口内全部发现物，港口抹成陆地。
func open_treasure(column: int, row: int) -> void:
	var span: int = BLOCK_CELLS * FRAGMENT_BLOCKS
	var start: Vector2i = Vector2i(column * BLOCK_CELLS, row * BLOCK_CELLS)
	var world: WorldMapDef = data.world_map() if data != null else null
	open_window(start, Vector2i(span, span), site_markers(world, start, Vector2i(span, span)))


## 通用入口：窗口左上世界格、格数与标记（相对窗口的格）。港口按原版宝图一律画成陆地。
func open_window(start: Vector2i, size: Vector2i, marks: Array[Vector2i]) -> void:
	origin = start
	cells = size
	markers = marks.duplicate()
	labels.clear()
	player = NO_CELL
	_city = false
	var world: WorldMapDef = data.world_map() if data != null else null
	# 每格一像素的海陆小图交给着色器画圆滑海岸与纸纹。
	var image: Image = mask(world, origin, cells)
	_map.texture = ImageTexture.create_from_image(image)
	_map.material = _paper_material()
	_map.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_show()


## 海港地图（情报第 9 项，现代化改动）：整张城市图块拼图，门位标现行设施名，玩家站位标红点。
## tiles 是该城图块集图（每块 CITY_TILE 像素、按行排列）；labels 每项 {"cell": 门位, "text": 设施名}。
func open_city(map: CityMapDef, tiles: Image, at: Vector2i, names: Array[Dictionary]) -> void:
	origin = Vector2i.ZERO
	cells = Vector2i(map.width, map.height)
	markers.clear()
	labels = names.duplicate()
	player = at
	_city = true
	_map.texture = ImageTexture.create_from_image(city_image(map, tiles))
	_map.material = null
	_map.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_show()


func _show() -> void:
	_pointer = -1
	_zone = 0
	_hover = 0
	_apply_skin()
	_open = true
	_accept_at = Time.get_ticks_msec() + ACCEPT_DELAY_MS
	visible = true
	_layout()
	_fade_to(1.0)


func close() -> void:
	if not _open:
		return
	_open = false
	var tween: Tween = _fade_to(0.0)
	if tween != null:
		await tween.finished
	if not _open:
		visible = false
	closed.emit()


## 海港图单独处理指针，宝图保留任意点击关闭。两种地图均可按键或手柄关闭。
## 例外（RC-407）：指到右上角关闭钮上的鼠标移动与点击放给按钮自己，它才有悬停、按下态，
## 点它走按钮的 pressed；防误触期内的点击照旧吞掉。
func _input(event: InputEvent) -> void:
	if not _open:
		return
	var guarded: bool = Time.get_ticks_msec() < _accept_at
	if _city and _city_pointer(event, guarded):
		get_viewport().set_input_as_handled()
		return
	if _on_close_button(event) and not (guarded and event is InputEventMouseButton):
		return
	get_viewport().set_input_as_handled()
	if guarded or not _closes(event):
		return
	close()


func _desktop_close() -> void:
	if not UiScale.mobile_layout and Time.get_ticks_msec() >= _accept_at:
		close()


## 徽章优先，纸内只认设施；相邻热区重合时优先牌面，再按与门钉或牌面的距离选最近的。
func _hit_zone(point: Vector2) -> int:
	if _close_button.visible:
		var box: Rect2 = _close_button.get_global_rect()
		var reach: float = maxf(0, ceilf(48 * UiScale.device_factor) - box.size.x)
		if (
			box
			. grow_side(SIDE_RIGHT, reach)
			. grow_individual(0, reach * 0.5, 0, reach * 0.5)
			. has_point(point)
		):
			return 1
	if _map.get_global_rect().has_point(point):
		return _facility_zone(point)
	if (
		_frame.get_global_rect().has_point(point)
		or (_title.visible and _title.get_global_rect().has_point(point))
	):
		return 0
	return 2


func _facility_zone(point: Vector2) -> int:
	var hit: int = 0
	var best: float = INF
	var hot := Vector2.ONE * ceilf(40 * UiScale.device_factor)
	for index: int in _label_boxes.size():
		var box: Rect2 = _label_boxes[index]
		if box.has_point(point) or _flags[index].has_point(point):
			return FIRST_LABEL + index
		var reach: Vector2 = box.size.max(hot)
		var distance: float = INF
		if Rect2(box.get_center() - reach * 0.5, reach).has_point(point):
			distance = point.distance_squared_to(point.clamp(box.position, box.end))
		if Rect2(_pins[index] - hot * 0.5, hot).has_point(point):
			distance = minf(distance, point.distance_squared_to(_pins[index]))
		if distance < best:
			best = distance
			hit = FIRST_LABEL + index
	return hit


func _pick_destination(label: Dictionary) -> void:
	# 关图后 wait_continue 才会把输入交回街景或情报菜单。
	await close()
	if not _open:
		destination_picked.emit(label["cell"], label["text"])


func _city_pointer(event: InputEvent, guarded: bool) -> bool:
	var point: Vector2
	var index: int = -2
	var moving: bool = false
	var canceled: bool = false
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		point = touch.position
		index = touch.index
		canceled = touch.canceled
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		point = drag.position
		index = drag.index
		moving = true
	elif event is InputEventMouse:
		# 真触摸与模拟鼠标不能各提交一次。模拟事件即使先到也只吞掉。
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return true
		point = (event as InputEventMouse).position
		moving = event is InputEventMouseMotion
		# 桌面 × 仍由原生按钮接管；纸外按下和右键仍立即关闭。
		if not UiScale.mobile_layout and _pointer == -1 and _on_close_button(event):
			if _hover >= FIRST_LABEL:
				_hover = 0
				_marks.queue_redraw()
			return false
		if (
			event is InputEventMouseButton
			and (event as InputEventMouseButton).button_index != MOUSE_BUTTON_LEFT
		):
			return UiScale.mobile_layout
		if (
			not UiScale.mobile_layout
			and event.is_pressed()
			and not moving
			and _hit_zone(point) == 2
		):
			return false
		canceled = event.is_canceled()
	else:
		return false
	var previous: int = _zone
	if moving and index == -2:
		var hover: int = _hit_zone(point)
		if hover != _hover:
			_hover = hover
			_marks.queue_redraw()
	if guarded or canceled:
		_pointer = -1
		_zone = 0
	elif not moving and event.is_pressed():
		if _pointer == -1:
			_pointer = index
			_start = point
			_zone = _hit_zone(point)
		else:
			_zone = 0
	elif index == _pointer:
		if _start.distance_to(point) >= 16 * UiScale.device_factor:
			_zone = 0
		if not moving:
			_pointer = -1
			var accepted: int = _zone if _zone == _hit_zone(point) else 0
			_zone = 0
			if accepted >= FIRST_LABEL:
				_pick_destination(labels[accepted - FIRST_LABEL])
			elif accepted != 0:
				close()
	if previous != _zone:
		_marks.queue_redraw()
	_badge.modulate = Color(1.2, 1.15, 1.05) if _zone == 1 else Color.WHITE
	return true


## 细框跟着钮的状态换：常态不画，悬停、按下各用 quiet 钮的贴图。
func _close_state() -> void:
	if _badge.visible:
		_badge.modulate = (
			Color.WHITE
			if _close_button.get_draw_mode() == BaseButton.DRAW_NORMAL and _zone != 1
			else Color(1.2, 1.15, 1.05)
		)
	var style: StyleBox = _close_styles.get(_close_button.get_draw_mode())
	if style == null:
		style = StyleBoxEmpty.new()
	_close_box.add_theme_stylebox_override(&"panel", style)


func _on_close_button(event: InputEvent) -> bool:
	var mouse: InputEventMouse = event as InputEventMouse
	if mouse == null or not _close_button.is_visible_in_tree():
		return false
	return _close_button.get_global_rect().has_point(mouse.position)


static func _closes(event: InputEvent) -> bool:
	if event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		return key.pressed and not key.echo
	if event is InputEventMouseButton:
		var button: InputEventMouseButton = event as InputEventMouseButton
		return button.pressed
	if event is InputEventJoypadButton:
		var pad: InputEventJoypadButton = event as InputEventJoypadButton
		return pad.pressed
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event as InputEventScreenTouch
		return touch.pressed
	return false


## 城市图块拼成整张图：每格取图块集第 index 块（16 列一行）；越界的图块号留空。
static func city_image(map: CityMapDef, tiles: Image) -> Image:
	var image: Image = Image.create_empty(
		map.width * CITY_TILE, map.height * CITY_TILE, false, Image.FORMAT_RGBA8
	)
	if tiles == null or map.tiles.size() != map.width * map.height:
		return image
	var source: Image = tiles.duplicate() as Image
	if source.is_compressed():
		source.decompress()
	source.convert(Image.FORMAT_RGBA8)
	var columns: int = source.get_width() / CITY_TILE
	var rows: int = source.get_height() / CITY_TILE
	if columns <= 0:
		return image
	for y: int in map.height:
		for x: int in map.width:
			var index: int = map.tiles[y * map.width + x]
			if index < 0 or index >= columns * rows:
				continue
			var block: Rect2i = Rect2i(
				(index % columns) * CITY_TILE, (index / columns) * CITY_TILE, CITY_TILE, CITY_TILE
			)
			image.blit_rect(source, block, Vector2i(x, y) * CITY_TILE)
	return image


## 窗口内全部发现物（元图块 11h 的左上格 7Ch），不看是否已发现；与原版 3187 一样不区分目标。
static func site_markers(world: WorldMapDef, start: Vector2i, size: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if world == null:
		return result
	for y: int in size.y:
		for x: int in size.x:
			if cell_tile(world, start + Vector2i(x, y)) == SITE_ANCHOR:
				result.append(Vector2i(x, y))
	return result


## 列方向按世界宽回绕（原版 mod 90 区块）；行越界按陆地哨兵返回。
static func cell_tile(world: WorldMapDef, cell: Vector2i) -> int:
	if world == null or world.width <= 0:
		return 255
	return world.tile(Vector2i(posmod(cell.x, world.width), cell.y))


## 这一格画成海吗：港口、发现物与越界都按陆地。
static func is_sea(tile: int) -> bool:
	return tile < SEA_LIMIT


## HD 着色器的输入：每格一像素，R = 海（与四邻略作平滑，单格水道仍保留），G = 到对岸的距离 / 4。
static func mask(world: WorldMapDef, start: Vector2i, size: Vector2i) -> Image:
	var sea: PackedByteArray = PackedByteArray()
	sea.resize(size.x * size.y)
	for y: int in size.y:
		for x: int in size.x:
			sea[y * size.x + x] = 1 if is_sea(cell_tile(world, start + Vector2i(x, y))) else 0
	var reach: PackedInt32Array = _coast_distance(sea, size)
	var image: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGB8)
	for y: int in size.y:
		for x: int in size.x:
			var wet: float = sea[y * size.x + x] * 0.6
			for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var other: Vector2i = Vector2i(x, y) + side
				var outside: bool = (
					other.x < 0 or other.y < 0 or other.x >= size.x or other.y >= size.y
				)
				var cell: Vector2i = start + other
				var neighbor: int = (
					(1 if is_sea(cell_tile(world, cell)) else 0)
					if outside
					else sea[other.y * size.x + other.x]
				)
				wet += neighbor * 0.1
			var near: float = reach[y * size.x + x] / 4.0
			image.set_pixel(x, y, Color(wet, near, 0.0))
	return image


## 每格到对岸（海到陆、陆到海）的距离，最多数到 4；用于近岸晕线与内陆加深。
static func _coast_distance(sea: PackedByteArray, size: Vector2i) -> PackedInt32Array:
	var limit: int = 4
	var reach: PackedInt32Array = PackedInt32Array()
	reach.resize(size.x * size.y)
	reach.fill(limit)
	for y: int in size.y:
		for x: int in size.x:
			var here: int = sea[y * size.x + x]
			for dy: int in range(-limit, limit + 1):
				for dx: int in range(-limit, limit + 1):
					var nx: int = x + dx
					var ny: int = y + dy
					if nx < 0 or ny < 0 or nx >= size.x or ny >= size.y:
						continue
					if sea[ny * size.x + nx] != here:
						var steps: int = maxi(absi(dx), absi(dy))
						reach[y * size.x + x] = mini(reach[y * size.x + x], steps)
	return reach


func _draw_marks() -> void:
	if _city:
		_draw_city_marks()
		return
	if markers.is_empty() or cells.x <= 0:
		return
	var scale: float = _map.size.x / float(cells.x)
	var stroke: float = maxf(2.0, scale * 0.42)
	for anchor: Vector2i in markers:
		# 原版 X 覆盖 2×2 格（16×16 像素），笔画 2–3 像素。
		var box: Rect2 = Rect2(_map.position + Vector2(anchor) * scale, Vector2(2, 2) * scale)
		box = box.grow(-scale * 0.15)
		_cross(box, HD_MARK_EDGE, stroke + 2.0)
		_cross(box, HD_MARK, stroke)


## 按实际字宽排一次，绘制和指针命中共用结果。门钉、玩家金环和目标红旗也要留位。
func _layout_labels() -> void:
	_label_boxes.clear()
	_pins.clear()
	_flags.clear()
	if not _city or cells.x <= 0 or labels.is_empty():
		return
	var scale: float = _map.size.x / float(cells.x)
	var font: Font = UiSkinHd.font(false)
	var size: int = maxi(12, roundi(UiScale.px(LABEL_SIZE)))
	var gap: float = maxf(4, UiScale.px(4))
	var bounds: Rect2 = _map.get_rect().grow(-gap)
	var blocked: Array[Rect2] = []
	for label: Dictionary in labels:
		var cell: Vector2i = label["cell"]
		var pin := _map.position + (Vector2(cell) + Vector2.RIGHT) * scale
		_pins.append(pin)
		blocked.append(Rect2(pin, Vector2.ZERO).grow(UiScale.px(6)))
	if player != NO_CELL:
		var feet := _map.position + (Vector2(player) + Vector2(1, 1.5)) * scale
		blocked.append(Rect2(feet, Vector2.ZERO).grow(UiScale.px(MARKER * 0.42)))
	var seal: Texture2D = _marker("goal")
	for index: int in labels.size():
		var label: Dictionary = labels[index]
		var text: String = label["text"]
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var flag: float = UiScale.px(MARKER) if seal != null and label.get("goal", false) else 0.0
		var span := Vector2(
			ceilf(width) + UiScale.px(12), ceilf(font.get_height(size)) + UiScale.px(4) + flag
		)
		var origin := _pins[index] - Vector2(span.x * 0.5, span.y + UiScale.px(7))
		var box := _place_label(Rect2(origin.round(), span), bounds, blocked)
		blocked.append(box.grow(gap))
		var top := Vector2(box.get_center().x - flag * 0.5, box.position.y)
		_flags.append(Rect2(top, Vector2.ONE * flag))
		_label_boxes.append(box.grow_side(SIDE_TOP, -flag))


## 最近空位必在原坐标或已有矩形的边缘。按行试探，优先保留牌子原来的位置。
static func _place_label(wanted: Rect2, bounds: Rect2, blocked: Array[Rect2]) -> Rect2:
	var limit := bounds.end - wanted.size
	var best := Rect2(wanted.position.clamp(bounds.position, limit), wanted.size)
	var rows: Array[float] = [best.position.y]
	for other: Rect2 in blocked:
		rows.append(other.position.y - wanted.size.y)
		rows.append(other.end.y)
	var least: float = INF
	for y: float in rows:
		if y < bounds.position.y or y > limit.y or absf(y - wanted.position.y) >= least:
			continue
		var columns: Array[float] = [clampf(wanted.position.x, bounds.position.x, limit.x)]
		for other: Rect2 in blocked:
			if y < other.end.y and y + wanted.size.y > other.position.y:
				columns.append(other.position.x - wanted.size.x)
				columns.append(other.end.x)
		for x: float in columns:
			if x < bounds.position.x or x > limit.x:
				continue
			var candidate := Rect2(Vector2(x, y), wanted.size)
			var distance := candidate.position.distance_to(wanted.position)
			if distance >= least or blocked.any(candidate.intersects):
				continue
			best = candidate
			least = distance
			if least == 0:
				return best
	return best


func _draw_city_marks() -> void:
	if cells.x <= 0:
		return
	var scale: float = _map.size.x / float(cells.x)
	# 引线先画，跨过其他设施时始终在牌面下方。
	for index: int in _label_boxes.size():
		var pin: Vector2 = _pins[index]
		var box: Rect2 = _label_boxes[index]
		var base := pin.clamp(box.position, box.end)
		var line: float = UiScale.px(1)
		_marks.draw_line(pin, base, GOAL_EDGE, line * 3, true)
		_marks.draw_line(pin, base, GOAL_BACK, line, true)
		_marks.draw_circle(pin, UiScale.px(4), GOAL_EDGE)
		_marks.draw_circle(pin, UiScale.px(3), GOAL_BACK)
	for index: int in _label_boxes.size():
		_draw_label(index)
	if player.x < 0 or player.y < 0:
		return
	var feet: Vector2 = _map.position + (Vector2(player) + Vector2(1.0, 1.5)) * scale
	var ring: Texture2D = _marker("self")
	if ring != null:
		# A2 城市 07：主角位置画金环（harbor_map.marker.self）。
		var side: float = UiScale.px(MARKER) * 0.75
		_marks.draw_texture_rect(
			ring, Rect2(feet - Vector2.ONE * side * 0.5, Vector2.ONE * side), false
		)
		return
	var radius: float = maxf(UiScale.px(7), scale * 0.9)
	_marks.draw_circle(feet, radius + maxf(2.0, UiScale.px(2)), HD_MARK_EDGE)
	_marks.draw_circle(feet, radius, HD_MARK)


## A2 城市 07 地图标记切图（harbor_map.marker.goal / self）；缺图时为空，退回程序画。
func _marker(kind: String) -> Texture2D:
	if art == null:
		return null
	return HdWidgets._texture(art, "harbor_map.marker." + kind)


func _draw_label(index: int) -> void:
	var box: Rect2 = _label_boxes[index]
	var text: String = labels[index]["text"]
	var font: Font = UiSkinHd.font(false)
	var size: int = maxi(12, roundi(UiScale.px(LABEL_SIZE)))
	var goal: bool = labels[index].get("goal", false)
	var pressed := _zone == FIRST_LABEL + index
	var lit := pressed or _hover == FIRST_LABEL + index
	var plate := StyleBoxFlat.new()
	plate.bg_color = GOAL_BACK if goal or pressed else LABEL_BACK
	plate.border_color = GOAL_EDGE if goal else LABEL_EDGE
	if lit:
		plate.border_color = LABEL_TEXT
	plate.set_border_width_all(ceili(UiScale.px(2 if lit else 1)))
	plate.set_corner_radius_all(ceili(UiScale.px(5)))
	_marks.draw_style_box(plate, box)
	if _flags[index].has_area():
		_marks.draw_texture_rect(_marker("goal"), _flags[index], false)
	var baseline := box.get_center().y + (font.get_ascent(size) - font.get_descent(size)) * 0.5
	_marks.draw_string(
		font,
		Vector2(box.position.x, baseline),
		text,
		HORIZONTAL_ALIGNMENT_CENTER,
		box.size.x,
		size,
		GOAL_TEXT if goal or pressed else LABEL_TEXT
	)


func _cross(box: Rect2, color: Color, width: float) -> void:
	_marks.draw_line(box.position, box.end, color, width, true)
	_marks.draw_line(
		Vector2(box.end.x, box.position.y), Vector2(box.position.x, box.end.y), color, width, true
	)


func _apply_skin() -> void:
	var hd: bool = art != null
	_frame.visible = hd
	if hd:
		_frame.add_theme_stylebox_override(&"panel", UiSkinHd.panel(art))
	_title.visible = false
	_footer.visible = false
	_close_button.visible = false
	if hd and _city and _paper():
		# RC-407：常态只见深褐的 ×（描边加粗），细框只在悬停、按下时出现；钮本身不画东西。
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
			_close_button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		_close_styles = {
			BaseButton.DRAW_HOVER: ParchmentSkin.box(art, "quiet.hover"),
			BaseButton.DRAW_PRESSED: ParchmentSkin.box(art, "quiet.pressed"),
			BaseButton.DRAW_HOVER_PRESSED: ParchmentSkin.box(art, "quiet.pressed"),
		}
		ParchmentSkin.text(_close_mark, ParchmentSkin.INK, 16, true)
		_close_mark.add_theme_color_override(&"font_outline_color", ParchmentSkin.INK)
		_close_mark.add_theme_constant_override(&"outline_size", roundi(UiScale.px(2)))
		_badge.texture = HdWidgets._texture(art, "harbor_map.close_badge")
		_badge.visible = _badge.texture != null
		_close_box.visible = not _badge.visible
		_close_mark.visible = not _badge.visible
		_close_button.visible = true
		_close_state()
		# A2 城市 07：海港地图换羊皮纸大面板，顶上卷轴写“海港地图”。
		var paper: StyleBoxTexture = HdPaper.panel(art, UiScale.factor / 1.5, Vector2.ZERO)
		var texture: Texture2D = HdWidgets._texture(art, "harbor_map.parchment_bg")
		if texture != null:
			paper = StyleBoxTexture.new()
			paper.texture = texture
		_frame.add_theme_stylebox_override(&"panel", paper)
		if not title.is_empty() and HdWidgets.has_cut(art, "panel.title_scroll"):
			var k: float = UiScale.factor / 1.5
			_title.add_theme_stylebox_override(&"normal", HdPaper.scroll(art, k))
			ParchmentSkin.text(
				_title, ParchmentSkin.INK, TextFit.font_size(HdSubPanel.TITLE_SIZE, k), true
			)
			_title.text = title
			_title.visible = true
		if not footer.is_empty():
			var size: int = TextFit.font_size(20, UiScale.factor / 1.5)
			ParchmentSkin.text(_footer, ParchmentSkin.MUTED, size)
			_footer.text = footer
			_footer.visible = true


func _paper() -> bool:
	return art != null and HdWidgets.has_cut(art, "parchment.panel")


func _layout() -> void:
	if _root == null:
		return
	var view: Rect2 = _root.get_viewport_rect()
	# 不用锚点：尺寸随视口在这里手动给（锚点控件改尺寸会触发引擎告警）。
	_root.size = view.size
	_dim.color = Color(0, 0, 0, MOBILE_DIM_ALPHA if UiScale.mobile_layout else DIM_ALPHA)
	_dim.size = view.size
	var side: float = floorf(view.size.y * MAP_HEIGHT_RATIO)
	var paper_top: float = -1.0
	if _city and _title.visible:
		# A2 城市 07：卷轴与纸框不能压住顶栏（日期、持金）。整块（半个卷轴＋纸边＋地图＋底边说明）
		# 放进顶栏以下的区域，放不下就缩地图，再在这块区域里垂直居中。
		var k: float = UiScale.factor / 1.5
		var head: float = HdSubPanel.TITLE_HEIGHT * k * 0.5 + UiScale.px(32)
		var tail: float = UiScale.px(32)
		if _footer.visible:
			tail += _footer.get_combined_minimum_size().y + UiScale.px(8)
		var top: float = TOP_CLEAR * k
		var room: float = view.size.y - top - UiScale.px(24)
		side = minf(side, floorf(room - head - tail))
		paper_top = top + floorf((room - head - side - tail) * 0.5) + head
	var center: Vector2 = view.get_center()
	if UiScale.is_compact() or (UiScale.is_tablet() and _city):
		var safe: Rect2 = DisplayLayout.control_safe_rect(view.size)
		var pad: float = UiScale.px(32 if _city and _title.visible else 18)
		var lift: float = HdSubPanel.TITLE_HEIGHT * UiScale.factor / 3 if _title.visible else 0.0
		var foot: float = (
			_footer.get_combined_minimum_size().y + UiScale.px(8) if _footer.visible else 0.0
		)
		var top: float = maxf(
			safe.size.y * 0.08, TOP_CLEAR * UiScale.factor / 1.5 if _city else 0.0
		)
		if UiScale.is_tablet():
			top += 12.0 * UiScale.factor / 1.5
		var room: float = safe.size.y * 0.92 - top
		var width: float = safe.size.x * 0.88 - 2 * maxf(ceilf(48 * UiScale.device_factor), pad)
		side = floorf(minf(room - lift - foot - 2 * pad, width * cells.y / maxf(1, cells.x)))
		center = safe.get_center()
		paper_top = safe.position.y + top + floorf((room - side + lift - foot) / 2)
	var size: Vector2 = Vector2(side * cells.x / maxf(1.0, cells.y), side)
	_map.size = size
	_map.position = (center - size * 0.5).floor()
	if paper_top >= 0.0:
		_map.position.y = paper_top
	_marks.position = Vector2.ZERO
	_marks.size = view.size
	var margin: float = UiScale.px(18)
	if _city and _title.visible:
		# 羊皮纸边比深底框宽，四周多让一些，卷轴压在顶边上。
		margin = UiScale.px(32)
	# 徽章贴在右上纸边，两侧留白等宽。平板保留原可见尺寸，_hit_zone 补足 48 点。
	var rim: float = margin
	if UiScale.mobile_layout and _close_button.visible:
		rim = maxf(margin, ceilf(48 * UiScale.device_factor))
	_frame.position = _map.position - Vector2(rim, margin)
	_frame.size = size + Vector2(rim, margin) * 2.0
	if _footer.visible:
		# 底边多留一行写说明。
		var line: float = _footer.get_combined_minimum_size().y + UiScale.px(8)
		_frame.size.y += line
		_footer.size = Vector2(_frame.size.x, line)
		_footer.position = Vector2(_frame.position.x, _map.position.y + size.y + margin * 0.5)
	if _title.visible:
		var k: float = UiScale.factor / 1.5
		_title.reset_size()
		_title.size.y = HdSubPanel.TITLE_HEIGHT * k
		_title.position = Vector2(
			_frame.position.x + (_frame.size.x - _title.size.x) * 0.5,
			_frame.position.y - _title.size.y * 0.5
		)
	if _close_button.visible:
		# RC-407：纸边与地图之间的右侧留白里。热区横向铺满留白、见方，不盖地图；细框正方、在“地图右缘～
		# 纸框内线”之间居中、顶边与地图顶边齐平；× 在框心，大小按留白宽定，不随框缩。
		var shut: float = roundf(margin * CLOSE_BOX)
		var room: float = margin - roundf(margin * CLOSE_BORDER)
		var inset: Vector2 = Vector2(floorf((room - shut) * 0.5), floorf((margin - shut) * 0.5))
		_close_button.size = Vector2.ONE * UiScale.menu_height(margin)
		_close_button.position = Vector2(_map.position.x + size.x, ceilf(_map.position.y) - inset.y)
		if UiScale.mobile_layout:
			var hot: float = maxf(UiScale.target(), ceilf(48 * UiScale.device_factor))
			if UiScale.is_compact():
				_close_button.size = Vector2.ONE * hot
			_close_button.position.y = ceilf(_frame.position.y + (hot - _close_button.size.y) * 0.5)
			shut = roundf(_close_button.size.y * 0.80)
			inset = ((_close_button.size - Vector2.ONE * shut) * 0.5).floor()
		_badge.position = inset
		_badge.size = Vector2.ONE * shut
		_close_box.position = inset
		_close_box.size = Vector2(shut, shut)
		_close_mark.add_theme_font_size_override(&"font_size", roundi(margin * CLOSE_MARK))
		_close_mark.reset_size()
		_close_mark.position = (inset + (_close_box.size - _close_mark.size) * 0.5).round()
	var paper: ShaderMaterial = _map.material as ShaderMaterial
	if paper != null:
		paper.set_shader_parameter(&"screen_size", size)
	_layout_labels()
	_marks.queue_redraw()


func _paper_material() -> ShaderMaterial:
	var paper: ShaderMaterial = ShaderMaterial.new()
	paper.shader = PAPER_SHADER
	return paper


func _fade_to(alpha: float) -> Tween:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
	if time_scale <= 0.0 or not is_inside_tree():
		_root.modulate.a = alpha
		return null
	if alpha > 0.0:
		_root.modulate.a = 0.0
	_tween = create_tween()
	_tween.tween_property(_root, "modulate:a", alpha, FADE_SECONDS * time_scale)
	return _tween
