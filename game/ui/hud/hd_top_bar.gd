# HD-2D 顶栏（docs/art/ui-hd2d.md §4.1）：港内、设施、海战顶栏与海上资源条共用。
# 细金线框（方案乙，用户 2026-11-02）加 1 像素竖分隔线，不再拼木纹端饰。
# 左侧一个场景字段（港名或日期），右侧若干字段从右往左排（日期、资金；海上为补给与仪表）。
# 图标是下一批交付：每个字段前留 24 设计单位的空位，缺图不用文字代替（§4.2）。
# 字段可带进度条（海上粮食、淡水，用户 2026-10-21 定“进度条加数值”）：条放在字段文字右侧，
# 存量数字写在条右端。
# A2（用户 2026-11-11 批准城市 A、海上 B 定稿）：城市与海上改用一条羊皮纸细条（topbar.parchment），
# 深墨字、切图分隔线（topbar.sep）；设施与海战顶栏仍是细金线框，等 A3、A4 重做。
class_name HdTopBar
extends Control

signal port_map_requested

const ICON: float = 24.0
const ICON_GAP: float = 8.0
const FIELD_GAP: float = 20.0
## 两端内边距：字段从这里开始排，数字不贴框（方案乙 10+18 像素 / 1920）。
const CAP_PADDING: float = 20.0
## 竖分隔线：1 像素，高为栏高的 5/8（方案乙 40/64）。
const SEP_COLOR: Color = Color("6e5028")
const SEP_RATIO: float = 0.625
## 海上告警用静态深红底，不向纸边溢出。
const ALERT_INK := Color("fff2da")
const ALERT_BG := Color("781e19")
## 内容放不下时字号最多缩到这个比例（11-02：长港名、年末日期、大额金钱）。
const MIN_FONT_RATIO: float = 0.75

## 羊皮纸分隔线：高为栏高的 1/2，宽 4 设计单位（切图 8×56 源像素）。
const PAPER_SEP_RATIO: float = 0.5
const PAPER_SEP_WIDTH: float = 4.0
## A2 城市 15（主导 11-20 定）：右侧数值变了（资金、日期）那一格闪一次金色，约 0.4 秒。
const FLASH_SECONDS: float = 0.4
## 字保持墨色，那一格底下亮一片淡金再渐隐（主导 11-20：金字压羊皮纸反而更淡；光斑只在这一格、顶栏内框以内、
## 四边羽化，不盖边框与角件）。
## 11-20 实拍：#f6dc98 与羊皮纸几乎同色看不出，改成更亮更暖的淡金；FLASH_ALPHA 为中心的合计遮盖率。
const FLASH_COLOR: Color = Color("ffe278")
const FLASH_ALPHA: float = 0.8
## 羽化层数与羽化宽度（占格高的比例）。
const FLASH_FEATHER_STEPS: int = 8
const FLASH_FEATHER: float = 0.45
## 内框：上下各让出格高的比例，右端再让出格高的比例（躲开边框与右端角件）。不用纸条切图的九宫边距：
## topbar.parchment 上下各 24 像素拉伸边距放大后上下沿重合，光斑高度为零画不出来（11-20 实拍）。
const FLASH_INSET: float = 0.2
const FLASH_RIGHT: float = 0.4

## 字号（1280 设计单位）；海上资源条用小一号（方案乙 22/25 像素 / 1920）。
var font_design: float = UiSkinHd.TOPBAR_SIZE

## 城市、海上为真：画羊皮纸细条、深墨字；缺切图时退回细金线框。
var parchment: bool = false:
	set(value):
		if value == parchment:
			return
		parchment = value
		_restyle()

var port_button: BaseButton
var port_map_button: BaseButton
var left_label: Label
var right_labels: Array[Label] = []
## 字段图标（§4.2）：下标 0 为左侧场景字段，1 起依次为右侧字段；缺图为 null，只留空位。
var icons: Array[Texture2D] = []
## 右侧字段下标 → 进度条。
var meters: Dictionary[int, HdProgressBar] = {}
## 补给不足、数字要变红的字段下标（0 为场景字段，1 起为右侧字段）。
var alerts: Array[int] = []
## 数值变化时闪金：港内顶栏开，海上（每天都在变）与设施顶栏不开。
var flash_changes: bool = false
## 正在闪的格（右侧序号），供用例与截图核对。
var flashing: Array[int] = []
var arrangements: int = 0
## 各格光斑强度（1 → 0）。
var _flash_level: Dictionary[int, float] = {}
var _crumb: String
var _back: Button
var _header_height: float = 0
var _art: ArtResolver
var _map_icon: Texture2D
var _detail_icon: Texture2D
var _detail_side := 0.0
var _map_badge: Control
var _map_frame: StyleBoxFlat
var _icon_keys: Array[String] = []
var _icon_scale: float = -1.0
var _batch: int = 0
var _dirty: bool = false
var _widths: Dictionary = {}
## 上次 set_fields 的参数；没变就不重排（RC-180：协调器每个游戏事件都调一次，海上每步十几次）。
var _fields: Array = []
var _frame: HdPanelStyle
## 羊皮纸底（缓存，界面倍率变了重取）。
var _paper: StyleBoxTexture
var _paper_k: float = -1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_label = _make_label()
	set_process(false)


## 港口与设施共用一套纸面边距，给同排齿轮留足实际热区。
func fit_header(safe: Rect2, inset: Vector2, height: float) -> void:
	if UiScale.mobile_layout:
		var row := PreferenceGear.header(safe, inset, height)
		position = row.position
		_header_height = row.size.y
		size = Vector2(row.size.x, _slot_height())
	else:
		position = safe.position + inset
		size = Vector2(safe.size.x - inset.x * 2 - PreferenceGear.slot_width(), height)


## 槽位由当前页面持有按钮，页面关闭后自动让还标题空间。
func place_back(button: Button, crumb: String = "") -> void:
	_crumb = crumb
	if _art != null:
		HdWidgets.dress_action(button, _art, &"wood", ParchmentSkin.type_px(15))
		for pair: Array in ParchmentSkin.STATES:
			var state: StringName = pair[0]
			var surface := button.get_theme_stylebox(state) as HdSurface
			surface.inset_skin(Vector2(0, (button.size.y - UiScale.ui_px(32)) / 2))
	_back = button
	if not button.visibility_changed.is_connected(_sync_slot):
		button.visibility_changed.connect(_sync_slot)
	if not button.tree_exited.is_connected(_sync_slot):
		button.tree_exited.connect(_sync_slot)
	_sync_slot()


func _slot_height() -> float:
	if _back_width() > 0:
		return maxf(_header_height, ceilf(34 * UiScale.device_factor))
	return _header_height


func _sync_slot() -> void:
	if UiScale.mobile_layout and _header_height > 0:
		size.y = _slot_height()
	_request_layout()


func _back_width() -> float:
	if not is_instance_valid(_back) or not _back.is_visible_in_tree():
		return 0.0
	return _back.size.x + UiScale.px(ICON_GAP)


## 热区可使用安全区内顶栏上方与目标条前的空隙，剩余高度才加到纸条本身。
static func port_height(k: float) -> float:
	var paper: float = GameHud.TOP_BAR.size.y * k
	return (
		paper + maxf(0.0, ceilf(48 * UiScale.device_factor) - floorf(GoalStrip.AREA.position.y * k))
	)


## 只给漫步顶栏接热区，键盘、手柄继续走情报菜单，避免抢走行走焦点。
func bind_port(open: Callable) -> void:
	port_button = _port_action("PortButton")
	port_button.pressed.connect(open)
	port_button.draw.connect(_draw_port_hover)
	port_map_button = _port_action("PortMap")
	port_map_button.pressed.connect(port_map_requested.emit)
	# 徽标独立于热区，展开菜单后仍留在原处，不能拦截菜单外的点击。
	_map_badge = Control.new()
	_map_badge.name = "PortMapBadge"
	_map_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_badge.hide()
	add_child(_map_badge)
	_map_frame = StyleBoxFlat.new()
	_map_frame.border_color = Color("916127")
	_map_badge.draw.connect(_draw_map_icon)
	port_map_button.draw.connect(_map_badge.queue_redraw)


func _port_action(id: String) -> BaseButton:
	var button := BaseButton.new()
	button.name = id
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.hide()
	add_child(button)
	return button


func show_port_actions(port: bool, busy: bool = false, menu_open: bool = false) -> void:
	var shown := port and not busy and not menu_open
	var available := flash_changes and _map_icon != null and port_map_button.size.x > 0
	port_button.visible = shown
	port_map_button.visible = shown and available
	_map_badge.visible = port and available and (shown or menu_open)
	if _map_badge.visible:
		_map_badge.modulate.a = 1.0 if shown else 0.58


## 热区借用纸条上下空白，铜框只占纸条中段。短边制约图标，避免挤到框线。
func _fit_map_badge() -> void:
	var hit := port_map_button.get_rect()
	var height := minf(floorf(size.y * 0.68), floorf(hit.size.x * 0.82))
	_map_badge.size = Vector2(minf(hit.size.x, roundf(height * 1.45)), height)
	_map_badge.position = Vector2(hit.get_center().x, size.y * 0.5) - _map_badge.size * 0.5
	_map_frame.set_corner_radius_all(ceili(height * 0.5))
	_map_frame.set_border_width_all(maxi(1, roundi(height * 0.034)))
	_map_badge.queue_redraw()


func _draw_map_icon() -> void:
	if _map_icon == null or _map_badge.size.x <= 0:
		return
	var fill := Color("f6e3b6")
	if port_map_button.visible:
		if port_map_button.is_pressed():
			fill = Color("d6a75a")
		elif port_map_button.is_hovered():
			fill = Color("ffefc1")
	_map_frame.bg_color = fill
	_map_badge.draw_style_box(_map_frame, Rect2(Vector2.ZERO, _map_badge.size))
	var icon_size := Vector2.ONE * floorf(_map_badge.size.y * 0.84)
	var slot := Rect2((_map_badge.size - icon_size) * 0.5, icon_size)
	_map_badge.draw_texture_rect(_map_icon, slot, false)


func _draw_port_hover() -> void:
	if _detail_side > 0 and _detail_icon != null:
		var x := left_label.get_rect().end.x + UiScale.px(ICON_GAP * 0.5)
		var y := (size.y - _detail_side) * 0.5 - port_button.position.y
		var badge := Rect2(Vector2(x, y).round(), Vector2.ONE * _detail_side)
		port_button.draw_texture_rect(_detail_icon, badge, false)
	if _detail_side == 0 or port_button.is_hovered() or port_button.is_pressed():
		var ink_color: Color = Color(ParchmentSkin.MUTED, 0.85 if port_button.is_pressed() else 0.5)
		var y: float = size.y * 0.80 - port_button.position.y
		port_button.draw_line(
			Vector2(left_label.position.x, y),
			Vector2(left_label.get_rect().end.x, y),
			ink_color,
			UiScale.px(1)
		)


func set_art(art: ArtResolver) -> void:
	_frame = null
	_paper = null
	_art = art
	_icon_scale = -1.0
	_map_icon = null
	_detail_icon = null
	for meter: HdProgressBar in meters.values():
		meter.set_art(art, "gold")
	_restyle()


## right 从左到右书写（如 [日期, 资金]），排版时贴右端。values：字段下标 → (当前, 上限) 的进度条。
## icon_keys：图标键（“组.键”，如 status.gold），场景字段在前、右侧字段依次在后；空串不配图标。
func set_fields(
	left: String,
	right: Array[String],
	values: Dictionary = {},
	icon_keys: Array[String] = [],
	owners: Array[String] = []
) -> void:
	var fields: Array = [left, right, values, icon_keys, owners]
	if fields == _fields:
		return
	var changed: Array[int] = _changed_fields(right, icon_keys)
	_fields = fields.duplicate(true)
	if icon_keys != _icon_keys:
		_icon_keys = icon_keys.duplicate()
		_icon_scale = -1.0
	left_label.text = left
	while right_labels.size() < right.size():
		right_labels.append(_make_label())
	for index: int in right_labels.size():
		right_labels[index].visible = index < right.size()
		if index < right.size():
			right_labels[index].text = right[index]
	for index: int in values:
		if not meters.has(index):
			var meter: HdProgressBar = HdProgressBar.new()
			meter.warn_low = false
			meter.stock_only = true
			meter.ink = ink()
			add_child(meter)
			if _art != null:
				meter.set_art(_art, "gold")
			meters[index] = meter
		var pair: Vector2i = values[index]
		meters[index].set_value(pair.x, pair.y)
	for index: int in meters:
		meters[index].visible = values.has(index)
	_request_layout()
	for index: int in changed:
		_flash(index)


## 右侧哪些格的文字变了：同一套图标（同一组字段）下、原先有字的格才算，刚出现的不闪。
func _changed_fields(right: Array[String], icon_keys: Array[String]) -> Array[int]:
	var result: Array[int] = []
	if not flash_changes or _fields.is_empty() or icon_keys != _icon_keys:
		return result
	var before: Array = _fields[1]
	for index: int in mini(before.size(), right.size()):
		var old_text: String = before[index]
		if not old_text.is_empty() and old_text != right[index]:
			result.append(index)
	return result


func _flash(index: int) -> void:
	if not flashing.has(index):
		flashing.append(index)
	var tween: Tween = create_tween()
	tween.tween_method(
		func(level: float) -> void: _set_flash(index, level), 1.0, 0.0, FLASH_SECONDS
	)
	tween.finished.connect(
		func() -> void:
			_flash_level.erase(index)
			flashing.erase(index)
			queue_redraw()
	)


func _set_flash(index: int, level: float) -> void:
	_flash_level[index] = level
	queue_redraw()


## 闪金光斑：从这一格左边那道分隔线到下一道分隔线（最后一格到内框右沿），上下收在内框里；
## 一层层往里叠半透明淡金，边缘羽化、中间最亮，字仍是墨色画在上面。
func _draw_flash(index: int, level: float) -> void:
	if index >= right_labels.size() or not right_labels[index].visible:
		return
	var area: Rect2 = flash_area(index)
	if area.size.x <= 0.0 or area.size.y <= 0.0:
		return
	var feather: float = area.size.y * FLASH_FEATHER
	var step: float = feather / FLASH_FEATHER_STEPS
	# 每层透明度取 1-(1-合计)^(1/层数)，叠满时中心正好是 FLASH_ALPHA×level。
	var alpha: float = 1.0 - pow(1.0 - FLASH_ALPHA * level, 1.0 / FLASH_FEATHER_STEPS)
	for layer: int in FLASH_FEATHER_STEPS:
		var inner: Rect2 = area.grow(-step * layer)
		if inner.size.x <= 0.0 or inner.size.y <= 0.0:
			break
		draw_rect(inner, Color(FLASH_COLOR, alpha))


## 光斑范围（顶栏本地坐标）：横向夹在这一格两侧分隔线之间，纵向收在纸条（或金线框）内框里。
func flash_area(index: int) -> Rect2:
	var cuts: Array[float] = separators()
	var label: Label = right_labels[index]
	var left: float = 0.0
	var right: float = size.x
	for x: float in cuts:
		if x < label.position.x:
			left = maxf(left, x)
		elif x > label.position.x:
			right = minf(right, x)
	var top: float = size.y * FLASH_INSET
	var bottom: float = size.y * (1.0 - FLASH_INSET)
	right = minf(right, size.x - size.y * FLASH_RIGHT)
	var line: float = maxf(2.0, roundf(UiScale.px(PAPER_SEP_WIDTH)))
	return Rect2(left + line, top, right - left - line * 2.0, bottom - top)


## 原生文字层保持可见，胶囊由父层绘制在字后。
func set_alerts(fields: Array[int]) -> void:
	alerts = fields.duplicate()
	var labels := _labels()
	for index: int in labels.size():
		labels[index].add_theme_color_override(
			&"font_color", ALERT_INK if index in alerts else ink()
		)
	queue_redraw()


func _labels() -> Array[Label]:
	var labels: Array[Label] = [left_label]
	labels.append_array(right_labels)
	return labels


static func alert_rect(label: Label) -> Rect2:
	var rect := label.get_rect()
	var inset := floorf(rect.size.y * .16)
	var pad := floorf(UiScale.px(ICON_GAP) * .68)
	return rect.grow_individual(pad, -inset, pad, -inset)


func _draw_alert(label: Label) -> void:
	var box := alert_rect(label)
	var pill := StyleBoxFlat.new()
	pill.bg_color = ALERT_BG
	pill.set_corner_radius_all(roundi(box.size.y * .36))
	draw_style_box(pill, box)


func _sea_mobile() -> bool:
	return UiScale.mobile_layout and port_button != null and not flash_changes


func minimum_font() -> int:
	var smallest := floori(UiScale.font_size(font_design) * MIN_FONT_RATIO)
	return maxi(smallest, ceili(13 * UiScale.device_factor)) if _sea_mobile() else smallest


func _make_label() -> Label:
	var label: Label = Label.new()
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override(&"font_color", ink())
	label.add_theme_font_override(&"font", UiSkinHd.font())
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_request_layout()


func begin_update() -> void:
	_batch += 1


func end_update() -> void:
	_batch -= 1
	if _batch == 0 and _dirty:
		_dirty = false
		_arrange()


func _request_layout() -> void:
	if _batch > 0:
		_dirty = true
	else:
		_arrange()


func _refresh_icons() -> void:
	if _icon_scale == UiScale.factor:
		return
	_icon_scale = UiScale.factor
	_map_icon = null
	_detail_icon = null
	# 图标按当前倍率缩放并缓存，倍率变化时随排版重取。
	icons.clear()
	for key: String in _icon_keys:
		if key.begins_with("flag.") and _art != null:
			icons.append(UiSkinHd.texture(_art, key))
		else:
			icons.append(UiSkinHd.icon(_art, key))


func _arrange() -> void:
	arrangements += 1
	_refresh_icons()
	var font_size: int = UiScale.font_size(font_design)
	var port: bool = port_button != null and flash_changes
	if port_button != null and not port:
		show_port_actions(false)
	if meters.is_empty() and not port:
		var smallest := minimum_font()
		if font_size > smallest:
			font_size = _fit_font(font_size, smallest)
	var reserved := _back_width()
	if not _fields.is_empty():
		var title: String = _fields[0]
		left_label.text = title
		if reserved > 0 and not _crumb.is_empty():
			left_label.text = title + "  ›  " + _crumb
			if needed_width(font_size) > size.x:
				left_label.text = title
	if reserved > 0 and is_visible_in_tree():
		var top := DisplayLayout.control_safe_rect(get_viewport_rect().size).position.y
		_back.global_position = (
			Vector2(
				global_position.x + UiScale.px(CAP_PADDING),
				maxf(top, global_position.y + (size.y - _back.size.y) * 0.5)
			)
			. round()
		)
	var x: float = reserved + UiScale.px(CAP_PADDING) + _slot_width(0)
	left_label.clip_text = port or reserved > 0
	left_label.text_overrun_behavior = (
		TextServer.OVERRUN_TRIM_ELLIPSIS if left_label.clip_text else TextServer.OVERRUN_NO_TRIMMING
	)
	left_label.add_theme_font_size_override(&"font_size", font_size)
	left_label.position = Vector2(x, 0)
	left_label.size = Vector2(_text_width(left_label, font_size), size.y)
	var right: float = size.x - UiScale.px(CAP_PADDING)
	for index: int in range(right_labels.size() - 1, -1, -1):
		var label: Label = right_labels[index]
		if not label.visible:
			continue
		label.add_theme_font_size_override(&"font_size", font_size)
		if meters.has(index) and meters[index].visible:
			var meter: HdProgressBar = meters[index]
			meter.fit(UiScale.factor / 1.5)
			# 存量数字与字段同字号、同色，不用条上次要字。
			meter.value_label.add_theme_font_size_override(&"font_size", font_size)
			meter.bar_width(160 * UiScale.factor / 1.5)
			var span: Vector2 = meter.get_combined_minimum_size()
			meter.position = Vector2(right - span.x, (size.y - span.y) * 0.5)
			meter.size = span
			right = meter.position.x - UiScale.px(ICON_GAP)
		var width: float = _text_width(label, font_size)
		label.position = Vector2(right - width, 0)
		label.size = Vector2(width, size.y)
		right = label.position.x - _slot_width(index + 1) - UiScale.px(FIELD_GAP)
	if reserved > 0:
		# 日期和资金按实际字宽从右向左占位，只有过长的标题可以收缩。
		left_label.size.x = minf(left_label.size.x, maxf(0, right - x))
	if port:
		# 日期、资金先排满，地图独立于原有本港资料按钮，长港名省略。
		if _map_icon == null:
			_map_icon = UiSkinHd.icon(_art, "info.port_map")
		var target: float = ceilf(48 * UiScale.device_factor)
		var width: float = maxf(target, UiScale.px(ICON + ICON_GAP * 2))
		if _map_icon == null or right < width + target:
			width = 0.0
		right -= width
		_fit_port_title(right - x, font_size)
		# 与 PreferenceGear.header 的顶部取整一致，否则手机热区会多伸入目标条一像素。
		var inset: float = GameHud.TOP_BAR.position.y * UiScale.factor / 1.5
		var above: float = ceilf(inset) if UiScale.mobile_layout else floorf(inset)
		port_button.position.y = -minf(above, maxf(0.0, target - size.y))
		port_button.size = Vector2(
			minf(
				right,
				maxf(target, left_label.get_rect().end.x + _detail_side + UiScale.px(ICON_GAP))
			),
			maxf(target, size.y)
		)
		port_button.queue_redraw()
		port_map_button.position = Vector2(port_button.size.x, port_button.position.y)
		port_map_button.size = Vector2(width, port_button.size.y)
		_fit_map_badge()
	queue_redraw()


## 地图、日期、资金先占位，港名优先于归属。窄时以常显细线保留点击提示。
func _fit_port_title(room: float, font_size: int) -> void:
	_detail_side = 0.0
	if _fields.is_empty():
		return
	if _detail_icon == null:
		_detail_icon = UiSkinHd.icon(_art, "verb.port_info")
	var side := minf(UiScale.ui_px(18), floorf(size.y * 0.55))
	var gap := UiScale.px(ICON_GAP)
	if _detail_icon != null and left_label.size.x + side + gap <= room:
		_detail_side = side
		room -= side + gap
	# 宽屏先试完整归属，再试短国名；不让附加信息挤掉港名。
	if not UiScale.is_compact():
		var joiner := " · "
		for owner: String in _fields[4]:
			left_label.text = _fields[0] + joiner + owner
			if _text_width(left_label, font_size) <= room:
				break
			left_label.text = _fields[0]
			joiner = "·"
	left_label.size.x = minf(_text_width(left_label, font_size), maxf(0.0, room))


## 宽度随内容伸缩（设施顶栏）：按标准字号排下全部字段要多宽，夹在 minimum..maximum 之间；
## 夹到 maximum 还放不下时，_arrange 再把字号缩小（最多到 MIN_FONT_RATIO）。
func fit_width(minimum: float, maximum: float) -> void:
	# 实际尺寸改变时由 NOTIFICATION_RESIZED 请求排版。
	size.x = clampf(needed_width(UiScale.font_size(font_design)), minimum, maximum)


## 扣除不随字号变化的间距与图标，以正文宽度估算字号。第二次测宽校正字形取整。
func _fit_font(normal: int, smallest: int) -> int:
	var width := needed_width(normal)
	if width <= size.x:
		return normal
	var fixed := _back_width() + UiScale.px(CAP_PADDING) * 2.0 + _slot_width(0)
	for i: int in right_labels.size():
		if right_labels[i].visible:
			fixed += UiScale.px(FIELD_GAP) + _slot_width(i + 1)
	var estimate := clampi(
		roundi(normal * (size.x - fixed) / maxf(1.0, width - fixed)), smallest, normal - 1
	)
	if estimate > smallest and needed_width(estimate) > size.x:
		estimate -= 1
	return estimate


## 按给定字号排下场景字段与全部右侧字段（含图标位、间距、两端饰件）需要的宽度；不含进度条。
func needed_width(font_size: int) -> float:
	var total: float = (
		_back_width()
		+ UiScale.px(CAP_PADDING) * 2.0
		+ _slot_width(0)
		+ _text_width(left_label, font_size)
	)
	for index: int in right_labels.size():
		var label: Label = right_labels[index]
		if label.visible:
			total += UiScale.px(FIELD_GAP) + _slot_width(index + 1) + _text_width(label, font_size)
	return total


## 字段前的图标位宽度（含间隔）；图标键给了空串的字段（海上天数、航速、健康）不留位。
func _slot_width(field: int) -> float:
	if field < _icon_keys.size() and _icon_keys[field].is_empty():
		return 0.0
	return _icon_width(field) + UiScale.px(ICON_GAP)


func _icon_width(field: int) -> float:
	var flag: bool = field < _icon_keys.size() and _icon_keys[field].begins_with("flag.")
	if _sea_mobile():
		return ceilf(18 * UiScale.device_factor)
	return UiScale.px(ICON * 1.5 if flag else ICON)


## 按字体直接量文字宽度：刚改过文字、字号时 Label 的最小尺寸要等下一帧才更新，
## 拿旧值排版会让日期与资金叠在一起（11-02 用户发现）。
func _text_width(label: Label, font_size: int) -> float:
	var font: Font = label.get_theme_font(&"font")
	if font == null or label.text.is_empty():
		return 0.0
	# 同一字段每档字号仅保留最新文本，避免航行日期无限增长。
	var key := Vector2i(label.get_index(), font_size)
	var cached: Array = _widths.get(key, [])
	if not cached.is_empty() and cached[0] == font and cached[1] == label.text:
		return cached[2]
	var width := ceilf(
		font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	)
	_widths[key] = [font, label.text, width]
	return width


## 图标位：每个可见字段文字左侧 ICON 见方、间隔 ICON_GAP，与栏的中线垂直居中。
## 顺序与 icons 相同（左侧字段在前）；左侧字段为空（海上）时不留图标位。
func icon_slots() -> Array[Rect2]:
	var result: Array[Rect2] = []
	for field: int in _slot_fields():
		result.append(_slot(field))
	return result


## 留图标位的字段下标（0 为场景字段）。
func _slot_fields() -> Array[int]:
	var result: Array[int] = []
	var labels: Array[Label] = [left_label]
	labels.append_array(right_labels)
	for index: int in labels.size():
		if labels[index].visible and not labels[index].text.is_empty() and _slot_width(index) > 0:
			result.append(index)
	return result


func _slot(field: int) -> Rect2:
	var label: Label = left_label if field == 0 else right_labels[field - 1]
	var side: float = _icon_width(field) if _sea_mobile() else UiScale.px(ICON)
	return Rect2(
		Vector2(
			label.position.x - UiScale.px(ICON_GAP) - _icon_width(field), (size.y - side) * 0.5
		),
		Vector2(_icon_width(field), side)
	)


## 分隔线位置：每个右侧字段（含图标空位）左边再让出半个字段间距。
func separators() -> Array[float]:
	var result: Array[float] = []
	for index: int in right_labels.size():
		var label: Label = right_labels[index]
		if label.visible:
			result.append(label.position.x - _slot_width(index + 1) - UiScale.px(FIELD_GAP * 0.5))
	return result


## 字色：羊皮纸上深墨，细金线框（深底）上奶油色。
func ink() -> Color:
	return ParchmentSkin.INK if _paper_ready() else UiSkinHd.CREAM


## 羊皮纸模式且切图在库。
func _paper_ready() -> bool:
	return parchment and HdWidgets._has(_art, "topbar.parchment")


## 换底后重设各字段与进度条的字色。
func _restyle() -> void:
	var color: Color = ink()
	for label: Label in _labels():
		label.add_theme_color_override(&"font_color", color)
	for meter: HdProgressBar in meters.values():
		meter.ink = color
		if meter.value_label != null:
			meter.value_label.add_theme_color_override(&"font_color", color)
	queue_redraw()


func _draw() -> void:
	if _art == null:
		return
	var height: float = size.y
	var k: float = UiScale.factor / 1.5
	var paper: bool = _paper_ready()
	if paper:
		if _paper == null or not is_equal_approx(_paper_k, k):
			_paper = UiSkin.box(_art, &"hd2d.topbar.parchment")
			_paper_k = k
		_paper.draw(get_canvas_item(), Rect2(Vector2.ZERO, size))
	else:
		# 界面倍率变了线宽要重取。
		if _frame == null or not is_equal_approx(_frame.k, k):
			_frame = UiSkinHd.panel(_art)
		_frame.draw(get_canvas_item(), Rect2(Vector2.ZERO, size))
	var sep: Texture2D = HdWidgets._texture(_art, "topbar.sep") if paper else null
	var tall: float = roundf(height * (PAPER_SEP_RATIO if paper else SEP_RATIO))
	for x: float in separators():
		var top: float = roundf((height - tall) * 0.5)
		if sep != null:
			var wide: float = maxf(2.0, roundf(UiScale.px(PAPER_SEP_WIDTH)))
			draw_texture_rect(
				sep, Rect2(Vector2(roundf(x - wide * 0.5), top), Vector2(wide, tall)), false
			)
		else:
			draw_rect(Rect2(Vector2(roundf(x), top), Vector2(1, tall)), SEP_COLOR)
	for index: int in _flash_level:
		_draw_flash(index, _flash_level[index])
	for field: int in _slot_fields():
		if field < icons.size() and icons[field] != null:
			draw_texture_rect(icons[field], _slot(field), false)
	var labels: Array[Label] = _labels()
	for field: int in alerts:
		if field < labels.size() and labels[field].visible:
			_draw_alert(labels[field])
