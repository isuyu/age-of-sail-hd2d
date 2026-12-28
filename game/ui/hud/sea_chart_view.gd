# 世界海图与细图，取景与测绘见 docs/research/sea-chart-window.md。
class_name SeaChartView
extends UiScreen

const Touch = preload("res://game/ui/hud/sea_chart_touch.gd")
const Drawer = preload("res://game/ui/hud/sea_chart_drawer.gd")
const SHADER: Shader = preload("res://game/ui/hud/sea_chart.gdshader")
const DESIGN: Vector2 = Vector2(1920, 1080)
const PANEL: Rect2 = Rect2(40, 24, 1840, 964)
const TITLE_HEIGHT: float = 64.0  # 卷轴标题：高 64，压在面板上沿（顶 2），宽随字。
const TITLE_TOP: float = 2.0
const TITLE_ICON: float = 38.0
const MAP: Rect2 = Rect2(160, 104, 1600, 800)
const DETAIL: Rect2 = Rect2(560, 104, 800, 800)
const BUTTON: Rect2 = Rect2(1640, 920, 180, 52)
const ZOOM_BUTTON: Rect2 = Rect2(1680, 124, 60, 60)  # 缩放按钮（放大、缩小、全览），竖排在地图区右上角
const ZOOM_GAP: float = 10.0
const DIM: float = 0.4  # 背后画面压暗比例（与航海日志一致，留六成亮度）。
const FRAME_OUT: float = 10.0  # 地图区内框：外扩 FRAME_OUT 画两道细墨线（间隔 FRAME_GAP）。
const FRAME_GAP: float = 5.0
const PAD_ZOOM: float = 10.0  # 缩放钮组的纸签底：比钮组四周各大 PAD_ZOOM。
const DETAIL_COMPASS: Rect2 = Rect2(210, 410, 240, 240)  # 细图两侧的花饰：罗盘玫瑰与鲸。
const DETAIL_WHALE: Rect2 = Rect2(1440, 465, 250, 130)
const DECOR_INK: Color = Color(0.78, 0.78, 0.78, 1.0)  # 纹样、花饰的墨色：切图本色再压深一档（主导 11-19 核图：比定稿略淡）。
const LABEL_PAD: Vector2 = Vector2(12, 4)  # 港名纸牌左右、上下内边距（设计像素）。
const FRAME: Color = Color("e0b44a")
const FRAME_SHADOW: Color = Color("2b1d10")
const FLEET: Color = Color("b8321e")
const PORT: Color = Color("46382a")
const PORT_RING: Color = Color("f4e6c8")
const LABEL_PLATE: Color = Color(0.96, 0.9, 0.78, 0.92)  # 港名纸牌切图缺失时的底色
const DRAG_THRESHOLD: float = 8.0  # 鼠标按下后移动超过这么多设计像素算拖动（平移），否则松开算单击（选格）
const PULSE_SECONDS: float = 1.6  # 船位光环一圈的秒数

var cursor: Vector2i = Vector2i.ZERO  # 光标左上格（测绘列、行）。
var camera: SeaChartCamera = SeaChartCamera.new()  # 全图的取景（细图不用）。
var fit_zoom: float = 1.0  # 自动取景时的倍率；放大到它以上才写港名（用户 2026-11-02 选 B：打开那一档只画港点与船位）
var decor: ChartDecor = ChartDecor.new()  # 纹样摆放（未测绘区）。
## 分镜问题图-5“已发现的村落、名胜标不标到图上”：用户未定，主导 11-19 定先按不标做、留开关。
var marks_villages: bool = false  # 为真时才画（现在流程不下发村落位置，打开前要先在 SeaChartFlow 补数据）；默认假，图上只有原版那四样。
var _spec: SeaChartSpec
var _scale: float = 1.0
var _pressed: bool = false
var _panning: bool = false
var _press_at: Vector2 = Vector2.ZERO
var _touch := Touch.new()
var _drawer := Drawer.new()
var _fingers: Dictionary[int, Vector2] = {}
var _art: ArtResolver
var _under: Control  # 面板底层（压暗模糊、纸面、内框、细图花饰），每次排版重建。
var _above: Control  # 面板上层（标题、提示条），每次排版重建。
var _title: Label
var _zoom_tag: Panel
var _hints: HdKeyHints
var _decor_rects: Dictionary[String, Rect2] = {}
var _decor_dirty: bool = true
var _decor_textures: Dictionary[String, Texture2D] = {}
var _label_style: StyleBox
var _shown_cells: PackedByteArray = PackedByteArray()  # 测绘位图按显示列排（行 × 90）：1 为已测绘。
var _surface: ColorRect
var _overlay: Control
var _back: Button
var _zoom_buttons: Array[Button] = []
var _material: ShaderMaterial
var _map: WorldMapDef
var _terrain: ImageTexture
var _charted: ImageTexture


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_surface = ColorRect.new()
	_surface.material = _material
	_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_surface)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.clip_contents = true
	_overlay.draw.connect(_draw_overlay)
	_overlay.gui_input.connect(_map_input)
	add_child(_overlay)
	_zoom_tag = Panel.new()
	_zoom_tag.name = "ZoomTag"
	_zoom_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_zoom_tag)
	for kind: int in 3:
		var button: Button = Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.text = ["+", "−", ""][kind]
		button.pressed.connect(_press_button.bind(kind))
		if kind == 2:
			button.draw.connect(Touch.draw_fit_glyph.bind(button))
		add_child(button)
		_zoom_buttons.append(button)
	_back = Button.new()
	_back.name = "Back"
	_back.pressed.connect(_press_button.bind(-1))
	add_child(_back)
	add_child(_drawer)
	UiScale.listen(_layout)
	set_process(false)
	hide()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_EXIT_TREE:
			_reset_gesture()
		NOTIFICATION_VISIBILITY_CHANGED:
			if not is_visible_in_tree():
				_reset_gesture()


## 来电、锁屏可能吞掉松手事件，丢弃旧触点并允许未测绘区纹样重新补位。
func _reset_gesture() -> void:
	_touch.clear()
	_drawer.reset_pointer()
	_end_map_drag()


func _end_map_drag() -> void:
	_fingers.clear()
	_pressed = false
	_panning = false
	_decor_dirty = true


func present(menu: MenuSpec) -> bool:
	if not menu is SeaChartSpec:
		return false
	var fresh: bool = not visible
	_spec = menu as SeaChartSpec
	cursor = _spec.cell
	_drawer.reset()
	_reset_gesture()
	# 刚打开时自动取景；从细图回到全图时保留之前的缩放与位置。
	if fresh:
		if not _spec.detail:
			fit()
		decor.clear()
	_apply_art()
	_upload()
	_drawer.survey.refresh()
	_back.text = _text(TextRef.ui("common.back"))
	show()
	set_process(true)
	_layout()
	_back.grab_focus()
	return true


func is_detail() -> bool:
	return _spec != null and _spec.detail


## 按已探索的测绘格、已知港口与旗舰所在格自动取景（全图）。
func fit() -> void:
	var cells: Array[Vector2i] = []
	if _spec != null:
		for row: int in SeaChartRules.ROWS:
			for column: int in SeaChartRules.COLUMNS:
				var index: int = row * SeaChartRules.STRIDE + column
				if index < _spec.charted.size() and _spec.charted[index]:
					cells.append(Vector2i(display_column(column), row))
		var spots: Array[Vector2i] = _spec.ports.duplicate()
		spots.append(_spec.fleet_position)
		for spot: Vector2i in spots:
			var cell: Vector2i = SeaChartRules.start_cell(spot)
			cells.append(Vector2i(display_column(cell.x), cell.y))
	camera.fit(cells)
	fit_zoom = camera.zoom
	_refresh_camera()


## 全图方向键移光标、确认选格，细图任意键返回；取消交 GameUi。
func handle_input(event: InputEvent) -> bool:
	if _drawer.mask.visible:
		return _drawer.handle_input(event)
	if _spec == null or (UiScale.mobile_layout and Touch.echo(event)):
		return false
	if _spec.detail:
		var any: bool = _any_press(event)
		if any:
			_submit()
		return any
	var moves: Dictionary[StringName, Vector2i] = {
		&"app_left": Vector2i.LEFT,
		&"app_right": Vector2i.RIGHT,
		&"app_up": Vector2i.UP,
		&"app_down": Vector2i.DOWN,
	}
	for action: StringName in moves:
		if GameInputActions.pressed(event, action, true):
			move_cursor(moves[action])
			return true
	if event is InputEventMouseButton:
		return false
	var confirm := GameInputActions.pressed(event, &"app_confirm")
	if confirm:
		_submit()
	return confirm or _view_keys(event) or _drawer.survey.shortcut(event)


## PgDn（RB）放大、PgUp（LB）缩小（以光标为中心），Tab（Start）自动取景，M 关闭。
func _view_keys(event: InputEvent) -> bool:
	var factor: float = 0.0
	if GameInputActions.pressed(event, &"app_page_down", true):
		factor = SeaChartCamera.STEP
	elif GameInputActions.pressed(event, &"app_page_up", true):
		factor = 1.0 / SeaChartCamera.STEP
	elif GameInputActions.pressed(event, &"app_menu"):
		fit()
		return true
	elif GameInputActions.pressed(event, &"app_harbor_map"):
		_go_back()
		return true
	if factor > 0.0:
		zoom_by(factor, true)
	return factor > 0.0


## 1B0AF..1B17F：左右 1 列并回绕（89↔0）；上下只在 0..43 行，越过一端跳到另一端。光标移出画面时地图跟过去。
func move_cursor(delta: Vector2i) -> void:
	cursor.x = posmod(cursor.x + delta.x, SeaChartRules.COLUMNS)
	var row: int = cursor.y + delta.y
	if row < 0:
		row = SeaChartRules.LAST_ROW
	elif row > SeaChartRules.LAST_ROW:
		row = 0
	cursor.y = row
	camera.ensure_visible(_cursor_rect())
	_refresh_camera()


## 缩放 factor 倍：on_cursor 为真时以光标为中心（键盘、手柄），否则以画面中心（按钮）。
func zoom_by(factor: float, on_cursor: bool = false) -> void:
	var size: Vector2 = _overlay.size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var anchor: Vector2 = size * 0.5
	if on_cursor:
		anchor = camera.to_screen(_cursor_rect().get_center(), size)
	camera.zoom_at(factor, anchor, size)
	if on_cursor:
		camera.ensure_visible(_cursor_rect())
	_refresh_camera()


## 画面位置（相对地图区）对应的光标左上格；2×2 以指针为中心（1AEB1）。行超出 0..43 或在图外返回 (-1, -1)。
func cell_at(local: Vector2) -> Vector2i:
	var size: Vector2 = _overlay.size
	if size.x <= 0.0 or size.y <= 0.0:
		return Vector2i(-1, -1)
	if local.x < 0.0 or local.x > size.x or local.y < 0.0 or local.y > size.y:
		return Vector2i(-1, -1)
	var display: Vector2 = camera.to_display(local, size)
	var shown: int = roundi(display.x * SeaChartRules.COLUMNS) - 1
	var row: int = roundi(display.y * SeaChartRules.ROWS) - 1
	if row < 0 or row > SeaChartRules.LAST_ROW:
		return Vector2i(-1, -1)
	return Vector2i(posmod(shown - SeaChartRules.DISPLAY_SHIFT, SeaChartRules.COLUMNS), row)


static func display_column(column: int) -> int:
	return posmod(column + SeaChartRules.DISPLAY_SHIFT, SeaChartRules.COLUMNS)


func _input(event: InputEvent) -> void:
	if UiScale.mobile_layout and is_visible_in_tree():
		_touch.observe(event)
		if _drawer.consume_pointer(event):
			get_viewport().set_input_as_handled()


func _map_input(event: InputEvent) -> void:
	if _spec == null:
		return
	var button := event as InputEventMouseButton
	if _drawer.mask.visible or (UiScale.mobile_layout and Touch.echo(event)):
		_overlay.accept_event()
		return
	if UiScale.mobile_layout and (event is InputEventScreenTouch or event is InputEventScreenDrag):
		_touch.map_event(self, event)
	elif _spec.detail:
		if button != null and button.pressed:
			_submit()
			_overlay.accept_event()
		return
	elif button != null:
		_mouse_button(button)
	elif event is InputEventMouseMotion and _pressed:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		_drag_map(motion.position, motion.relative)
	elif event is InputEventMagnifyGesture:
		var magnify: InputEventMagnifyGesture = event as InputEventMagnifyGesture
		camera.zoom_at(magnify.factor, magnify.position, _overlay.size)
		_refresh_camera()
	elif event is InputEventPanGesture:
		camera.pan(-(event as InputEventPanGesture).delta * 8.0 * _scale, _overlay.size)
		_refresh_camera()
	else:
		return
	_overlay.accept_event()


func _drag_map(point: Vector2, delta: Vector2) -> void:
	_panning = _panning or point.distance_to(_press_at) > DRAG_THRESHOLD * _scale
	if _panning:
		camera.pan(delta, _overlay.size)
		_refresh_camera()


func _select_cell(point: Vector2) -> void:
	var cell: Vector2i = cell_at(point)
	if cell.x >= 0:
		cursor = cell
		_overlay.queue_redraw()
		_submit()


func _mouse_button(button: InputEventMouseButton) -> void:
	match button.button_index:
		MOUSE_BUTTON_RIGHT:
			if button.pressed:
				_go_back()
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if button.pressed:
				var step: float = SeaChartCamera.STEP
				if button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
					step = 1.0 / step
				camera.zoom_at(step, button.position, _overlay.size)
				_refresh_camera()
		MOUSE_BUTTON_MIDDLE:
			_pressed = button.pressed
			_panning = button.pressed
		MOUSE_BUTTON_LEFT:
			if button.pressed:
				_pressed = true
				_panning = false
				_press_at = button.position
			elif _pressed:
				if not _panning:
					_select_cell(button.position)
				_reset_gesture()


func _press_button(kind: int) -> void:
	if _drawer.mask.visible or (UiScale.mobile_layout and _touch.blocked):
		return
	if kind < 0:
		_go_back()
	elif kind == 2:
		fit()
	else:
		zoom_by(SeaChartCamera.STEP if kind == 0 else 1.0 / SeaChartCamera.STEP)


func _any_press(event: InputEvent) -> bool:
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton:
		return event.is_pressed() and not event.is_echo()
	return false


func _submit() -> void:
	if not visible or host == null or _spec == null:
		return
	host.submit(Choice.answer(0 if _spec.detail else SeaChartRules.cell_value(cursor)))


func _go_back() -> void:
	if not visible or host == null or _spec == null:
		return
	if _spec.detail:
		_submit()
	else:
		host.cancel()


func _process(_delta: float) -> void:
	if not visible:
		set_process(false)
		return
	_overlay.queue_redraw()  # 船位光环随时间脉动


func _apply_art() -> void:
	_art = HdMenuLayout.art
	_decor_textures.clear()
	_label_style = null
	if _art == null:
		return
	for row: Array in ChartDecor.ORDER:
		var name: String = row[0]
		var texture: Texture2D = HdWidgets._texture(_art, "chart.decor." + name)
		if texture != null:
			_decor_textures[name] = texture
	if HdWidgets.has_cut(_art, "tag.paper"):
		_label_style = UiSkin.box(_art, &"hd2d.tag.paper")


## 地形码整张上传成单通道贴图（每格一字节）；同一份地图只建一次。测绘位图每次刷新（90×45）。
func _upload() -> void:
	if _spec.map != null and _spec.map != _map:
		_map = _spec.map
		var image: Image = Image.create_from_data(
			_map.width, _map.height, false, Image.FORMAT_R8, _map.bytes()
		)
		_terrain = ImageTexture.create_from_image(image)
		_material.set_shader_parameter(&"terrain", _terrain)
		_material.set_shader_parameter(&"cells", Vector2(_map.width, _map.height))
	var bits: PackedByteArray = PackedByteArray()
	bits.resize(SeaChartRules.COLUMNS * SeaChartRules.ROWS)
	_shown_cells.resize(bits.size())
	for row: int in SeaChartRules.ROWS:
		for column: int in SeaChartRules.COLUMNS:
			var index: int = row * SeaChartRules.STRIDE + column
			var charted: bool = index < _spec.charted.size() and _spec.charted[index]
			bits[row * SeaChartRules.COLUMNS + column] = 255 if charted else 0
			_shown_cells[row * SeaChartRules.COLUMNS + display_column(column)] = int(charted)
	_charted = ImageTexture.create_from_image(
		Image.create_from_data(
			SeaChartRules.COLUMNS, SeaChartRules.ROWS, false, Image.FORMAT_R8, bits
		)
	)
	_material.set_shader_parameter(&"charted", _charted)
	_material.set_shader_parameter(&"detail", _spec.detail)
	var quadrants: Vector4 = Vector4.ONE
	for index: int in mini(4, _spec.quadrants.size()):
		quadrants[index] = 1.0 if _spec.quadrants[index] else 0.0
	_material.set_shader_parameter(&"quadrants", quadrants)
	_refresh_camera()


func _refresh_camera() -> void:
	_decor_dirty = true
	if _material != null:
		_material.set_shader_parameter(&"region", region())
	if _overlay != null:
		_overlay.queue_redraw()


func region() -> Vector4:
	if _spec != null and _spec.detail:
		var columns: float = SeaChartRules.COLUMNS
		var rows: float = SeaChartRules.ROWS
		return Vector4(_spec.cell.x / columns, _spec.cell.y / rows, 2.0 / columns, 2.0 / rows)
	return camera.region()


## 世界坐标（船位 2×2 的中心）在地图区里的位置；细图外返回 (-1, -1)。全图可能落在地图区外（由裁剪挡掉）。
func world_point(position: Vector2) -> Vector2:
	var size: Vector2 = _overlay.size
	var world: Vector2 = Vector2(SeaChartRules.COLUMNS, SeaChartRules.ROWS) * SeaChartRules.CELL
	if _spec == null or not _spec.detail:
		var shift: float = float(SeaChartRules.DISPLAY_SHIFT) / SeaChartRules.COLUMNS
		var display: Vector2 = Vector2(
			fposmod(position.x / world.x + shift, 1.0), position.y / world.y
		)
		return camera.to_screen(display, size)
	var area: Vector4 = region()
	var local: Vector2 = Vector2(
		fposmod(position.x / world.x - area.x, 1.0), position.y / world.y - area.y
	)
	if local.x > area.z or local.y < 0.0 or local.y > area.w:
		return Vector2(-1, -1)
	return Vector2(local.x / area.z * size.x, local.y / area.w * size.y)


func _cursor_rect() -> Rect2:
	var cell: Vector2 = Vector2(1.0 / SeaChartRules.COLUMNS, 1.0 / SeaChartRules.ROWS)
	return Rect2(Vector2(display_column(cursor.x), cursor.y) * cell, cell * 2.0)


func _draw_overlay() -> void:
	if _spec == null:
		return
	var size: Vector2 = _overlay.size
	var unit: float = maxf(1.0, _scale * 1.5)
	var points: Array[Vector2] = []
	for spot: Vector2i in _spec.ports:
		points.append(SeaChartLabels.port_point(self, spot))
	var fleet: Vector2 = world_point(Vector2(_spec.fleet_position) + Vector2.ONE)
	var radius: float = (6.0 if _spec.detail else 4.5) * unit
	var labels: Array[Rect2] = []
	var texts: Array[String] = []
	if shows_labels():
		labels = _label_rects(points, fleet, size, unit, texts)
	if not _spec.detail:
		_draw_decor(labels, fleet, size)
		_drawer.survey.draw_coverage(unit)
	for point: Vector2 in points:
		if _inside(point, size, 0.0):  # 圆心在范围外的不画（主导 11-19：不露半个点）
			_overlay.draw_circle(point, radius + unit * 1.5, PORT_RING)
			_overlay.draw_circle(point, radius, PORT)
	_draw_labels(labels, texts)
	if _inside(fleet, size, 0.0):
		_draw_fleet(fleet, unit)
	if not _spec.detail:
		if not _drawer.survey.grid_on:
			_draw_cursor(size, unit)
		_drawer.draw_highlight(points, unit)


## 写不写港名：细图写；全图放大到自动取景那一档以上才写（自动取景已是最大倍率时也写）。
func shows_labels() -> bool:
	if _spec != null and _spec.detail:
		return true
	return camera.zoom > fit_zoom * 1.01 or fit_zoom >= SeaChartCamera.MAX_ZOOM


func _inside(point: Vector2, size: Vector2, margin: float) -> bool:
	return Rect2(Vector2.ZERO, size).grow(margin).has_point(point)


## 船位（定稿帧 图-02、06，全图与细图同一个）：淡红底圆、两道红圈，中间红菱加白边，菱形外再有一道
## 随时间扩散变淡的光环（一眼找到船在哪）。开启网格时在全览下收紧外圈，避免盖住测绘框。
func _draw_fleet(fleet: Vector2, _unit: float) -> void:
	var k := _drawer.survey.ring_scale(_scale)
	var glow: Color = FLEET
	glow.a = 0.14
	_overlay.draw_circle(fleet, 30.0 * k, glow)
	var ring: Color = FLEET
	ring.a = 0.45
	_overlay.draw_arc(fleet, 30.0 * k, 0.0, TAU, 48, ring, maxf(1.0, 2.0 * k), true)
	ring.a = 0.7
	_overlay.draw_arc(fleet, 22.0 * k, 0.0, TAU, 40, ring, maxf(1.0, 2.5 * k), true)
	var phase: float = fposmod(Time.get_ticks_msec() / 1000.0, PULSE_SECONDS) / PULSE_SECONDS
	var halo: Color = FLEET
	halo.a = 0.5 * (1.0 - phase)
	_overlay.draw_arc(fleet, (30.0 + phase * 18.0) * k, 0.0, TAU, 48, halo, 2.0 * k, true)
	var half: float = 14.0 * _scale
	var dx: Vector2 = Vector2(half * 0.72, 0)
	var dy: Vector2 = Vector2(0, half)
	var marker: PackedVector2Array = [fleet - dy, fleet + dx, fleet + dy, fleet - dx]
	_overlay.draw_colored_polygon(marker, FLEET)
	marker.append(marker[0])
	_overlay.draw_polyline(marker, PORT_RING, maxf(1.0, 2.0 * k), true)


## 港名：按离船由近到远逐个摆，依次试右、左、上、下四个位置，与已摆的港名、船位、地图边缘相撞就换，
## 四处都不行就不写（缩小看全图时港口密，只写近处的；放大后自然都写得下）。返回各港纸牌矩形，texts 填港名。
func _label_rects(
	points: Array[Vector2], fleet: Vector2, size: Vector2, unit: float, texts: Array[String]
) -> Array[Rect2]:
	var boxes: Array[Vector2] = []
	for index: int in mini(points.size(), _spec.ports.size()):
		var text: String = _port_name(index)
		texts.append(text)
		var box: Vector2 = Vector2.ZERO
		if not text.is_empty() and _inside(points[index], size, 0.0):
			box = SeaChartLabels.box(text, _scale)
		boxes.append(box)
	var frames: Array[Rect2] = []
	if not _spec.detail:
		var area := _cursor_rect()
		var at := camera.to_screen(area.position, size)
		var span := area.size * size * camera.zoom
		for dx: float in [0.0, -size.x * camera.zoom, size.x * camera.zoom]:
			frames.append(Rect2(at + Vector2(dx, 0), span).grow(4 * unit))
	return place_labels(
		points, boxes, fleet, Rect2(Vector2.ZERO, size), 8 * unit, 22 * unit, 6 * unit, frames
	)


## 港名纸牌：tag.paper 切图（缺图时淡纸色底）上写深墨字。
func _draw_labels(placed: Array[Rect2], texts: Array[String]) -> void:
	var font: Font = UiSkinHd.font(true)
	var font_size: int = SeaChartLabels.pixels(_scale)
	var pad: Vector2 = LABEL_PAD * _scale
	for index: int in mini(placed.size(), texts.size()):
		var rect: Rect2 = placed[index]
		if rect.size == Vector2.ZERO:
			continue
		if _label_style != null:
			_label_style.draw(_overlay.get_canvas_item(), rect)
		else:
			_overlay.draw_rect(rect, LABEL_PLATE)
		var baseline: Vector2 = rect.position + Vector2(pad.x, font.get_ascent(font_size))
		baseline.y += (rect.size.y - font.get_height(font_size)) * 0.5
		_overlay.draw_string(
			font,
			baseline,
			texts[index],
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			font_size,
			ParchmentSkin.INK
		)


## 未测绘区纹样：避开港名牌、船位、光标与缩放钮组；拖动中只保留仍合法的，不补摆。
## 船位光环每帧重画，摆放只在取景、测绘、排版变了时重算（_decor_dirty）。
func _draw_decor(labels: Array[Rect2], fleet: Vector2, size: Vector2) -> void:
	if _decor_dirty:
		_decor_dirty = false
		_place_decor(labels, fleet, size)
	var ink: Color = DECOR_INK
	for name: String in _decor_rects:
		_overlay.draw_texture_rect(_decor_textures[name], _decor_rects[name], false, ink)


func _place_decor(labels: Array[Rect2], fleet: Vector2, size: Vector2) -> void:
	_decor_rects.clear()
	if _decor_textures.is_empty() or _shown_cells.is_empty():
		return
	var sizes: Dictionary = {}
	for row: Array in ChartDecor.ORDER:
		var name: String = row[0]
		if not _decor_textures.has(name):
			continue
		var texture: Texture2D = _decor_textures[name]
		var design: float = row[1]
		var wide: float = design * _scale
		sizes[name] = Vector2(wide, wide * texture.get_height() / texture.get_width())
	var taken: Array[Rect2] = []
	for rect: Rect2 in labels:
		if rect.size != Vector2.ZERO:
			taken.append(rect.grow(6.0 * _scale))
	taken.append(Rect2(fleet - Vector2.ONE * 40.0 * _scale, Vector2.ONE * 80.0 * _scale))
	var cursor_area: Rect2 = _cursor_rect()
	var cursor_at: Vector2 = camera.to_screen(cursor_area.position, size)
	taken.append(Rect2(cursor_at, cursor_area.size * size * camera.zoom).grow(8.0 * _scale))
	var zoom_global: Rect2 = _zoom_tag.get_global_rect()
	zoom_global.position -= _overlay.global_position
	taken.append(zoom_global.grow(ChartDecor.INSET * _scale))
	var step: float = ChartDecor.STEP * _scale
	var settle: bool = not _pressed
	# 补摆要试很多候选位置，先把屏幕格网算好；拖动中只核对留下的几件，直接按点取样。
	var charted: Callable = func(local: Vector2) -> bool: return _charted_at(local, size)
	var free: Callable = func(rect: Rect2) -> bool: return ChartDecor.rect_free(rect, step, charted)
	if settle:
		var grid: Dictionary = ChartDecor.free_grid(size, step, charted)
		free = func(rect: Rect2) -> bool: return ChartDecor.grid_free(grid, rect)
	var area: Rect2 = Rect2(Vector2.ZERO, size).grow(-ChartDecor.INSET * _scale)
	var to_screen: Callable = camera.to_screen.bind(size)
	var to_display: Callable = camera.to_display.bind(size)
	_decor_rects = decor.place(sizes, area, free, taken, to_screen, to_display, step, settle)


func _charted_at(local: Vector2, size: Vector2) -> bool:
	var display: Vector2 = camera.to_display(local, size)
	var row: int = floori(display.y * SeaChartRules.ROWS)
	if row < 0 or row >= SeaChartRules.ROWS:
		return false
	var column: int = posmod(floori(display.x * SeaChartRules.COLUMNS), SeaChartRules.COLUMNS)
	return _shown_cells[row * SeaChartRules.COLUMNS + column] > 0


## 港名摆放（纯计算）：points 为港口画面位置，boxes 为各港名牌大小（零表示不写）。按离船位 fleet 由近到远，
## 依次试点的右、左、上、下（隔 gap），避开船位周围 fleet_half 的方块、各港口点周围 dot_half 的方块
## （dot_half 要小于 gap，免得挡住自己的牌）、已摆的牌与 bounds 外；返回每个港口的牌位置，摆不下的为空矩形。
static func place_labels(
	points: Array[Vector2],
	boxes: Array[Vector2],
	fleet: Vector2,
	bounds: Rect2,
	gap: float,
	fleet_half: float,
	dot_half: float = 0.0,
	frames: Array[Rect2] = []
) -> Array[Rect2]:
	var result: Array[Rect2] = []
	result.resize(points.size())
	var order: Array[int] = []
	for index: int in mini(points.size(), boxes.size()):
		if boxes[index] != Vector2.ZERO:
			order.append(index)
	order.sort_custom(
		func(a: int, b: int) -> bool:
			return points[a].distance_squared_to(fleet) < points[b].distance_squared_to(fleet)
	)
	var taken: Array[Rect2] = [
		Rect2(fleet - Vector2.ONE * fleet_half, Vector2.ONE * fleet_half * 2.0)
	]
	taken.append_array(frames)
	if dot_half > 0.0:
		for point: Vector2 in points:
			taken.append(Rect2(point - Vector2.ONE * dot_half, Vector2.ONE * dot_half * 2.0))
	for index: int in order:
		var box: Vector2 = boxes[index]
		var point: Vector2 = points[index]
		for spot: Vector2 in [
			point + Vector2(gap, -box.y * 0.5),
			point + Vector2(-gap - box.x, -box.y * 0.5),
			point + Vector2(-box.x * 0.5, -gap - box.y),
			point + Vector2(-box.x * 0.5, gap)
		]:
			var rect: Rect2 = Rect2(spot, box)
			if bounds.encloses(rect) and not _overlaps(rect, taken):
				taken.append(rect)
				result[index] = rect
				break
	return result


static func _overlaps(rect: Rect2, taken: Array[Rect2]) -> bool:
	for other: Rect2 in taken:
		if other.intersects(rect):
			return true
	return false


func _port_name(index: int) -> String:
	if index < _spec.port_custom.size() and not _spec.port_custom[index].is_empty():
		return _spec.port_custom[index]
	if index < _spec.port_names.size() and _spec.port_names[index] != null:
		return _text(_spec.port_names[index])
	return ""


## 2×2 金框；回绕时在左右各补画一份（由地图区裁剪，同 1AD71 的 x−540 副本）。
func _draw_cursor(size: Vector2, unit: float) -> void:
	var area: Rect2 = _cursor_rect()
	var origin: Vector2 = camera.to_screen(area.position, size)
	var extent: Vector2 = area.size * size * camera.zoom
	var world: float = size.x * camera.zoom
	for offset: float in [0.0, -world, world]:
		var rect: Rect2 = Rect2(origin + Vector2(offset, 0.0), extent)
		if not rect.intersects(Rect2(Vector2.ZERO, size)):
			continue
		if _drawer.survey.grid_on:
			_drawer.survey.draw_cursor(rect, unit)
			continue
		_overlay.draw_rect(rect.grow(unit), FRAME_SHADOW, false, 4.0 * unit)
		_overlay.draw_rect(rect, FRAME, false, 2.5 * unit)


func _layout() -> void:
	if not visible or _spec == null:
		return
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var safe: Rect2 = DisplayLayout.control_safe_rect(viewport)
	_scale = minf(safe.size.x / DESIGN.x, safe.size.y / DESIGN.y)
	var origin: Vector2 = safe.position + (safe.size - DESIGN * _scale) * 0.5
	if UiScale.mobile_layout:
		safe = _drawer.survey.reserve(safe)
		origin = _touch.layout(safe, self)
		# 横屏按整张纸的宽度排工具行，避免为了图例多扣一行地图高度。
		if not _spec.detail and _touch.row_y > Touch.ROW_Y:
			var enlarged := (safe.size.y * 0.89 - Touch.minimum()) / (Touch.ROW_Y + Touch.FOOT)
			var strip := _drawer._strip_width() + 5.6 * Touch.minimum() + 2 * ZOOM_GAP * enlarged
			if maxf(strip + UiScale.ui_px(24), PANEL.size.x * enlarged) <= safe.size.x * 0.86:
				_scale = enlarged
				_touch.row_y = Touch.ROW_Y
				origin = safe.get_center() - Vector2(DESIGN.x * _scale, safe.size.y * 0.89) / 2
	_decor_dirty = true
	_build_under(origin, viewport)
	var area: Rect2 = DETAIL if _spec.detail else MAP
	_place(_surface, area, origin)
	_place(_overlay, area, origin)
	var count: int = _zoom_buttons.size()
	# 移动端把缩放和返回沿地图下方两端排齐，给所有测绘格留出点选空间。
	var mobile := UiScale.mobile_layout
	var minimum := Touch.minimum() if mobile else maxf(UiScale.target(), UiScale.ui_px(40))
	var side := minimum / _scale
	var start := Vector2(ZOOM_BUTTON.end.x - side, ZOOM_BUTTON.position.y)
	var axis := Vector2.RIGHT if mobile else Vector2.DOWN
	if mobile:
		start = Vector2(DESIGN.x / 2 - _tools_half(), _touch.row_y)
	var column: Rect2 = Rect2(start, Vector2(side, count * side + (count - 1) * ZOOM_GAP))
	_zoom_tag.visible = not _spec.detail and not UiScale.mobile_layout
	_place(_zoom_tag, column.grow(PAD_ZOOM), origin)
	if _art != null and HdWidgets.has_cut(_art, "tag.paper"):
		_zoom_tag.add_theme_stylebox_override(
			&"panel", HdPaper.nine(_art, "tag.paper", 0.6, _scale)
		)
	for index: int in count:
		var button: Button = _zoom_buttons[index]
		button.visible = not _spec.detail
		var offset: Vector2 = axis * (side + ZOOM_GAP) * index
		if _art != null:
			HdWidgets.dress_action(button, _art, &"wood", ParchmentSkin.type_px(20))
			var key := "chart.hint.fit" if index == 2 else "chart.hint.zoom"
			button.accessibility_name = _text(TextRef.ui(key)) + button.text
			for pair: Array in ParchmentSkin.STATES:
				var state: StringName = pair[0]
				var skin := button.get_theme_stylebox(state) as HdSurface
				skin.inset_skin(Vector2.ONE * (side * _scale - UiScale.ui_px(40)) / 2)
		_place(button, Rect2(start + offset, Vector2.ONE * side), origin)
		Touch.floor_touch(button)
	var h := ceili(maxf(minimum, UiScale.ui_px(44)))
	if _art != null:
		HdWidgets.dress_action(_back, _art, &"ivory", ParchmentSkin.type_px(15))
	var back := BUTTON
	back.size = Vector2(ParchmentSkin.action_width(_back, h, Vector2(2.2, 2.25)), h) / _scale
	back.position.x = DESIGN.x / 2 + _tools_half() - back.size.x
	if mobile:
		back.position.y = _touch.row_y
	_place(_back, back, origin)
	Touch.floor_touch(_back)
	_build_above(origin, safe)
	move_child(_drawer, -1)
	_drawer.layout(_overlay.get_rect())
	_overlay.queue_redraw()


func _tools_half() -> float:
	var half := MAP.size.x / 2 + FRAME_OUT
	if not UiScale.mobile_layout or _spec.detail:
		return half
	var span := _drawer._strip_width()
	if _touch.row_y == Touch.ROW_Y:
		span += 5.6 * Touch.minimum() + 2 * ZOOM_GAP * _scale
	return maxf(half, span / (2 * _scale))


func _build_under(origin: Vector2, viewport: Vector2) -> void:
	if is_instance_valid(_under):
		remove_child(_under)
		_under.queue_free()
	_under = Control.new()
	_under.name = "Under"
	_under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_under)
	move_child(_under, 0)
	var shade: ColorRect = ColorRect.new()
	shade.name = "Shade"
	shade.color = Color(0, 0, 0, DIM)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader: Shader = Shader.new()
	shader.code = PreferencesPanel.BLUR_SHADER
	var blur: ShaderMaterial = ShaderMaterial.new()
	blur.shader = shader
	blur.set_shader_parameter(&"dim", 1.0 - DIM)
	shade.material = blur
	_under.add_child(shade)
	shade.global_position = Vector2.ZERO
	shade.size = viewport
	var paper: Panel = Panel.new()
	paper.name = "Paper"
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _art != null:
		# 中心整张拉伸，不平铺（平铺在细图两侧大片纸面上会露出一格格接缝，定稿是整张纸）。
		var sheet: StyleBoxTexture = HdPaper.panel(_art, _scale, Vector2.ZERO)
		sheet.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sheet.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		paper.add_theme_stylebox_override(&"panel", sheet)
	_under.add_child(paper)
	var margin := 0.0
	if UiScale.mobile_layout:
		var foot := maxf(Touch.minimum() / _scale, BUTTON.size.y) + Touch.FOOT
		margin = _touch.row_y + foot - PANEL.end.y
	var extra := maxf(0, _tools_half() + UiScale.ui_px(12) / _scale - PANEL.size.x / 2)
	var top := _drawer.survey.headroom(_scale)
	_place(paper, PANEL.grow_individual(extra, top, extra, margin), origin)
	var frame: Control = Control.new()
	frame.name = "MapFrame"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_under.add_child(frame)
	var area: Rect2 = DETAIL if _spec.detail else MAP
	_place(frame, area.grow(FRAME_OUT), origin)
	frame.draw.connect(_draw_frame.bind(frame))
	if not _spec.detail:
		return
	Drawer.add_ruler(self, origin)
	for pair: Array in [
		["chart.compass_rose", DETAIL_COMPASS], ["chart.decor.whale_b", DETAIL_WHALE]
	]:
		var key: String = pair[0]
		var spot: Rect2 = pair[1]
		var texture: Texture2D = HdWidgets._texture(_art, key) if _art != null else null
		if texture == null:
			continue
		var ornament: TextureRect = TextureRect.new()
		ornament.name = "Ornament"
		ornament.texture = texture
		ornament.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ornament.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ornament.modulate = DECOR_INK
		ornament.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_under.add_child(ornament)
		_place(ornament, spot, origin)


func _draw_frame(frame: Control) -> void:
	var width: float = maxf(1.0, roundf(1.5 * _scale))
	var outer: Rect2 = Rect2(Vector2.ZERO, frame.size)
	frame.draw_rect(outer, ParchmentSkin.INK, false, width)
	frame.draw_rect(outer.grow(-FRAME_GAP * _scale), ParchmentSkin.INK, false, width)


func _build_above(origin: Vector2, safe: Rect2) -> void:
	if is_instance_valid(_above):
		remove_child(_above)
		_above.queue_free()
	_above = Control.new()
	_above.name = "Above"
	_above.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_above)
	var bar: PanelContainer = PanelContainer.new()
	bar.name = "Title"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _art != null:
		bar.add_theme_stylebox_override(&"panel", HdPaper.scroll(_art, _scale, 75.0))
	_above.add_child(bar)
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", roundi(12 * _scale))
	bar.add_child(row)
	var icon: TextureRect = TextureRect.new()
	icon.texture = UiSkinHd.icon_or_blank(_art, "info.sea_chart") if _art != null else null
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(TITLE_ICON, TITLE_ICON) * _scale
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var words: String = _text(_spec.title) if _spec.title != null else ""
	_title = HdWidgets.line(row, words, 28, ParchmentSkin.INK, _scale, true)
	_title.name = "TitleText"
	if UiScale.mobile_layout:
		Touch.font(_title, 32 * _scale)
	var wide: float = maxf(240.0 * _scale, bar.get_combined_minimum_size().x)
	bar.size = Vector2(wide, TITLE_HEIGHT * _scale).round()
	var y := TITLE_TOP - (_drawer.survey.headroom(_scale) if UiScale.mobile_layout else 0.0)
	bar.position = (origin + Vector2(960.0 * _scale - wide * 0.5, y * _scale)).round()
	_hints = HdKeyHints.new()
	_hints.steady = true
	_hints.follows_input = true
	_hints.drawn_caps = true
	_hints.min_width = 0.0
	_above.add_child(_hints)
	if _art != null:
		_hints.set_art(_art)
	_hints.show_hints(_hint_sets())
	if UiScale.mobile_layout:
		if not _spec.detail:
			safe.position.x = _zoom_buttons[-1].get_rect().end.x + PAD_ZOOM * _scale
		safe.size.x = maxf(1, _back.position.x - safe.position.x - PAD_ZOOM * _scale)
	_hints.fit(safe, _scale)


func _hint_sets() -> Dictionary:
	var sets: Dictionary = {&"touch": []}
	var back: String = _text(TextRef.ui("common.back"))
	for pair: Array in [[&"keyboard", "keyboard"], [&"controller", "gamepad"]]:
		var kind: String = pair[1]
		var items: Array = []
		if _spec.detail:
			items.append(_cap(&"app_confirm", kind, _text(TextRef.ui("chart.hint.back_world"))))
		else:
			items.append(_pair(&"app_up", &"app_down", kind, ""))
			items.append(
				_pair(&"app_left", &"app_right", kind, _text(TextRef.ui("chart.hint.move")))
			)
			items.append(_cap(&"app_confirm", kind, _text(TextRef.ui("chart.hint.detail"))))
			items.append(
				_pair(&"app_page_up", &"app_page_down", kind, _text(TextRef.ui("chart.hint.zoom")))
			)
			_drawer.survey.append_hint(items, kind)
			items.append(_cap(&"app_menu", kind, _text(TextRef.ui("chart.hint.fit"))))
			items.append(_cap(&"app_cancel", kind, back))
		sets[pair[0]] = items
	var mouse: Array = []
	if _spec.detail:
		mouse.append(["mouse_left", "", _text(TextRef.ui("chart.hint.click_back_world"))])
	else:
		mouse.append(["mouse_wheel", "", _text(TextRef.ui("chart.hint.zoom"))])
		mouse.append(["mouse_left", "", _text(TextRef.ui("chart.hint.drag"))])
		mouse.append(["mouse_left", "", _text(TextRef.ui("chart.hint.click_detail"))])
		mouse.append(["mouse_right", "", back])
	sets[&"mouse"] = mouse
	return sets


func _cap(action: StringName, kind: String, words: String) -> Array:
	var caps: Array[PackedStringArray] = GameInputBindings.binding_caps(
		action, kind, host.text_service if host != null else null
	)
	if caps.is_empty():
		return ["", "", words]
	return [caps[0][0], caps[0][1], words]


func _pair(first: StringName, second: StringName, kind: String, words: String) -> Array:
	var lead: Array = _cap(first, kind, "")
	var item: Array = _cap(second, kind, words)
	item.append_array([lead[0], lead[1]])
	return item


func _place(control: Control, rect: Rect2, origin: Vector2) -> void:
	# 桌面缩放、返回与查港共用地图比例。撤掉换倍率时的通用下限，再由 floor_touch 补热区。
	if control is Button and not UiScale.mobile_layout:
		control.custom_minimum_size = Vector2.ZERO
	control.position = origin + rect.position * _scale
	control.size = rect.size * _scale


func _set_font(control: Control, units: float) -> void:
	var pixels := ceili(units * 1.5 * _scale)
	control.add_theme_font_size_override(&"font_size", pixels)
	control.set_meta(&"ui_logical_font", pixels / UiScale.factor)


func _text(ref: TextRef) -> String:
	return host.label(ref) if host != null else String(ref.id)
