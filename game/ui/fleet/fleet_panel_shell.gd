# A3 ⑩ 舰队人事四帧共用的面板外壳（用户 11-20 批准定稿帧 17～20）：同一块细边羊皮纸面板（外框、四角花饰）、
# 左上标题与标题下细线、页脚细线、页脚左侧说明、右下金色主钮，四帧同位同款；顶栏改写“港名－根菜单”。
# 各帧的内容画在 body() 里（坐标相对面板左上角，1920 设计值乘倍率 k）。另给几样各帧共用的部件：
# 船卡与名单卡的底（选中只用金底、不画三角）、人数条、内框、羊皮纸滑条与刻度、胡桃方钮。
class_name FleetPanelShell
extends Control

signal done_pressed

const SystemPage = preload("res://game/ui/system_page.gd")

## 1920 设计值（定稿帧 18，相对安全区左上角）。
const PANEL: Rect2 = Rect2(236, 128, 1440, 812)
const TITLE: Vector2 = Vector2(44, 22)
const TITLE_SIZE: int = 36
const TITLE_RULE: float = 80.0
const FOOT_RULE: float = 724.0
const NOTE: Rect2 = Rect2(34, 738, 900, 60)
const DONE: Rect2 = Rect2(1196, 738, 218, 60)
const RULE_INSET: float = 22.0
const BODY_SIZE: int = 30
## 卡片底：常态浅纸面细边，悬停略深，选中金底深金边。
## 卡面与内栏：定稿 18、20 实测未选中船卡、名单行、右栏内栏约 #E3CFAC～#E5D3B1，只比面板纸面（#E0C59B）略浅、
## 同一暖米黄色相（主导 11-20：之前偏白的奶油色对比过强）；同一外壳的子部件用同一组色。
const CARD_FILL: Color = Color("e4d1af")
const CARD_HOVER: Color = Color("dcc7a2")
const CARD_EDGE: Color = Color("b89a64")
const PICKED_FILL: Color = Color("ddb052")
const PICKED_EDGE: Color = Color("8a6420")
const BAR_BACK: Color = Color("e7dcc2")
const BAR_FILL: Color = Color("c79a3e")
const BAR_EDGE: Color = Color("9a7a48")
const COIN_FILL: Color = Color("d9a83c")
const COIN_HOVER: Color = Color("e8bd55")
const COIN_EDGE: Color = Color("7d5a1c")
## 分隔线（标题下、页脚上、两栏之间）：定稿帧 18 是深棕细线。
const RULE_COLOR: Color = Color("7a5a32")
const RULE_WIDTH: float = 2.0
## 右栏内栏：浅纸面、深棕细边。
const INSET_FILL: Color = CARD_FILL
const INSET_EDGE: Color = Color("8f6c3c")
## 人数条：浅槽、细深边，金色填充内缩一圈。
const TRACK_FILL: Color = Color("efe4c8")
const TRACK_EDGE: Color = Color("8f6c3c")
## 滑条：定稿帧 18 是带边框的浅槽（约 18 高、2 像素深边）、金色填充（不用数量框 A 那条深木槽）。
const GROOVE: float = 18.0
const GROOVE_EDGE: float = 2.0
## 面板底：美术从定稿 19 抠的九宫面板（均匀浅纸面、深木细边、四角回纹角件，1920 档 1446×822；主导 11-20）。
## 四帧默认用带标题与页脚分隔线那张；九宫边距（1920 像素）左 32 上 96 右 32 下 96。没入库时退回 parchment.panel。
const PANEL_CUT: String = "fleet.panel.title_footer"
const PANEL_MARGINS: Array[float] = [32.0, 96.0, 32.0, 96.0]
## 正文字重：定稿帧 18 比随包的 Medium 细一档；随包没有 Regular，用字形变细（负的 embolden）贴近。
const TEXT_EMBOLDEN: float = -0.3
## 数字之间的空格加宽（定稿“水手  42  /  60”），1920 设计值。
const TEXT_SPACE: float = 4.0
## 页脚说明前的小图标（定稿帧 18 水手池前的水手像）。
const NOTE_ICON: float = 34.0
const NOTE_ICON_GAP: float = 12.0

## 舰队人事面板在场（港内压暗街景、收起门牌提示与指引签，同确认卡；主导 11-20）。
static var open: bool = false

var _art: ArtResolver
var _panel: PanelContainer
var _body: Control
var _done: Button
var _note: Label
var _note_icon: TextureRect


## 重画外壳，返回空的内容层（旧内容整层丢掉）。
func build(art: ArtResolver, title: String, k: float, touch_height: float = 0.0) -> Control:
	_art = art
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var safe: Rect2 = DisplayLayout.control_safe_rect(viewport)
	_panel = PanelContainer.new()
	_panel.name = "FleetPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var local_size := PANEL.size * k
	var done_height := maxf(HdNumberInput.touch_side(), touch_height)
	local_size.y = DONE.position.y * k + done_height + maxf(14 * k, UiScale.ui_px(10))
	var panel_size := local_size
	var style := _paper(art, k)
	_panel.add_theme_stylebox_override(&"panel", style)
	var x: float = safe.position.x + (safe.size.x - panel_size.x) * 0.5
	# 移动端按整张纸面居中，4:3 平板也不会继承桌面左偏移。
	if not UiScale.mobile_layout and safe.size.x <= safe.size.y * 16.0 / 9.0 + 1.0:
		x = safe.position.x + PANEL.position.x * k
	x = clampf(x, safe.position.x, maxf(safe.position.x, safe.end.x - panel_size.x))
	var y: float = (
		safe.position.y + clampf(PANEL.position.y * k, 0.0, maxf(0.0, safe.size.y - panel_size.y))
	)
	if UiScale.mobile_layout:
		y = safe.get_center().y - panel_size.y * 0.5
	_panel.position = Vector2(x, y)
	_panel.size = local_size
	_panel.custom_minimum_size = _panel.size
	add_child(_panel)
	_body = Control.new()
	_body.name = "Body"
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_body)
	var heading := HdWidgets.line(_body, title, TITLE_SIZE, ParchmentSkin.INK, k, true)
	heading.name = "Heading"
	heading.position = Vector2(TITLE.x * k, 0)
	heading.size = Vector2((PANEL.size.x - TITLE.x * 2) * k, TITLE_RULE * k)
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override(
		&"font_size", ParchmentSkin.type_px(16 if UiScale.is_compact() else 20)
	)
	var title_rule := Panel.new()
	title_rule.name = "TitleRule"
	title_rule.position = Vector2(RULE_INSET, TITLE_RULE) * k
	title_rule.size = Vector2((PANEL.size.x - 2 * RULE_INSET) * k, UiScale.ui_px(2))
	title_rule.add_theme_stylebox_override(&"panel", ParchmentSkin.rule(art))
	_body.add_child(title_rule)
	var footer := _rule(FOOT_RULE, k)
	footer.name = "FootRule"
	_body.add_child(footer)
	_note = HdWidgets.line(_body, "", BODY_SIZE, ParchmentSkin.INK, k)
	_note.name = "Note"
	_note.position = NOTE.position * k
	_note.size = NOTE.size * k
	_note_icon = TextureRect.new()
	_note_icon.name = "NoteIcon"
	_note_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_note_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_note_icon.position = (
		Vector2(NOTE.position.x, NOTE.position.y + (NOTE.size.y - NOTE_ICON) * 0.5) * k
	)
	_note_icon.size = Vector2.ONE * NOTE_ICON * k
	_note_icon.visible = false
	_body.add_child(_note_icon)
	_done = Button.new()
	_done.name = "Done"
	_done.position = DONE.position * k
	_done.size = Vector2(roundf(done_height * (2.7 if UiScale.is_compact() else 3.2)), done_height)
	_done.position.x = DONE.end.x * k - _done.size.x
	_done.custom_minimum_size = _done.size
	_note.size.x = _done.position.x - _note.position.x - UiScale.ui_px(8)
	_note.size.y = done_height
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fleet_plate(_done, art)
	_done.pressed.connect(func() -> void: done_pressed.emit())
	_body.add_child(_done)
	navigation(_panel, _body, art, k)
	return _body


## 触屏用标题旁的关闭钮或现有页脚返回，键鼠与手柄另在纸面外显示键位。
static func navigation(
	panel: PanelContainer, body_node: Control, art: ArtResolver, k: float
) -> void:
	var screen := panel.get_parent()
	if screen is FleetPanelShell:
		screen = screen.get_parent()
	if not screen is UiScreen:
		return
	var ui := (screen as UiScreen).host
	if not is_instance_valid(ui):
		return
	var heading := body_node.get_node("Heading") as Label
	if heading.size.y >= HdNumberInput.touch_side() and not screen is FleetWageBoard:
		var close := Button.new()
		close.name = "Close"
		close.text = ui.label(TextRef.ui("common.back"))
		close.focus_mode = Control.FOCUS_NONE
		HdWidgets.dress_close(close, art)
		close.size = close.custom_minimum_size
		close.position = Vector2(
			panel.size.x - close.size.x - UiScale.ui_px(10), (heading.size.y - close.size.y) * 0.5
		)
		close.pressed.connect(ui.cancel)
		body_node.add_child(close)
	if UiScale.mobile_layout:
		return
	var hints := HdKeyHints.detail(ui, art)
	var sets := HdKeyHints.detail_sets(ui)
	for row: Array in sets.values():
		var first: Array = row[0]
		first[2] = ui.label(TextRef.ui("hud.hint.confirm"))
	hints.show_hints(sets)
	body_node.add_child(hints)
	var area := Rect2(0, 0, panel.size.x, panel.size.y + 92 * k)
	hints.fit(area, k)
	dress_hints(hints, art)


static func dress_hints(hints: HdKeyHints, art: ArtResolver) -> void:
	HdWidgets.dress_key_strip(hints, art)
	for key: Label in hints.find_children("Keycap", "Label", true, false):
		key.add_theme_color_override(&"font_color", ParchmentSkin.CREAM)
	for words: Label in hints.find_children("Words", "Label", true, false):
		words.add_theme_color_override(&"font_color", ParchmentSkin.CREAM)
		words.add_theme_font_size_override(&"font_size", maxi(19, ParchmentSkin.type_px(13)))


static func _paper(art: ArtResolver, k: float, _panel_cut: String = PANEL_CUT) -> StyleBox:
	var paper := ParchmentSkin.panel(art, k)
	paper.set_content_margin_all(0)
	return paper


static func thin_text(root: Node, k: float) -> void:
	var font: FontVariation = FontVariation.new()
	font.base_font = UiSkinHd.font(false)
	font.variation_embolden = TEXT_EMBOLDEN
	font.spacing_space = roundi(TEXT_SPACE * k)
	for node: Node in root.find_children("*", "Label", true, false):
		(node as Label).add_theme_font_override(&"font", font)


static func _fleet_plate(target: Button, art: ArtResolver, kind: String = "primary") -> void:
	HdWidgets.dress_action(
		target, art, &"brass" if kind == "primary" else &"ivory", ParchmentSkin.type_px(16)
	)


static func scroll_list(scroll: ScrollContainer, list: Control, art: ArtResolver) -> void:
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	FrameScrollController.dress_bar(scroll.get_v_scroll_bar(), art)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override(&"margin_right", UiScale.ui_px(8))
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)
	margin.add_child(list)


## 两栏之间的竖分隔线（x 为面板内 1920 设计值），上下夹在标题线与页脚线之间。
static func divider(x: float, k: float) -> ColorRect:
	var line: ColorRect = ColorRect.new()
	line.name = "Divider"
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.color = RULE_COLOR
	var width: float = maxf(1.0, roundf(RULE_WIDTH * k))
	line.position = Vector2(x * k - width * 0.5, (TITLE_RULE + RULE_INSET) * k)
	line.size = Vector2(width, (FOOT_RULE - TITLE_RULE - RULE_INSET * 2) * k)
	return line


## 舰队面板切图在库（带标题与页脚分隔线那张）。
static func has_panel_cut(art: ArtResolver) -> bool:
	return HdWidgets.has_cut(art, PANEL_CUT)


func body() -> Control:
	return _body if is_instance_valid(_body) else null


func done_button() -> Button:
	return _done


## 页脚左侧说明（水手池、每月工资合计）；icon 为图标键（如 personnel.crew），有图时文字右移让出图标位。
func footer_note(text: String, icon: String = "") -> Label:
	if not is_instance_valid(_note):
		return _note
	_note.text = text
	var texture: Texture2D = (
		HdWidgets._texture(_art, "icon." + icon) if not icon.is_empty() else null
	)
	_note_icon.texture = texture
	_note_icon.visible = texture != null
	var k: float = _note_icon.size.x / NOTE_ICON
	var shift: float = (NOTE_ICON + NOTE_ICON_GAP) if texture != null else 0.0
	_note.position.x = (NOTE.position.x + shift) * k
	_note.size.x = (NOTE.size.x - shift) * k
	return _note


func set_done_text(text: String, enabled: bool = true) -> void:
	if is_instance_valid(_done):
		_done.text = text
		_done.disabled = not enabled


## 顶栏写“港名－根菜单”（同定稿帧 16 船长变更）；section 为空时恢复。
func title_bar(section: TextRef) -> void:
	var hud: GameHud = _hud()
	if hud == null:
		return
	var host: GameUi = _host()
	if section == null or host == null or hud.is_sea():
		hud.set_overlay("")
		return
	var root: String = host.label(section)
	hud.set_overlay(FacilityChrome._port_heading(hud.port_scene(), root, host.label))


func _host() -> GameUi:
	var node: Node = get_parent()
	while node != null:
		if node is UiScreen:
			return (node as UiScreen).host
		node = node.get_parent()
	return null


func _hud() -> GameHud:
	if not is_inside_tree():
		return null
	for node: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if node is GameHud:
			return node as GameHud
	return null


func _rule(y: float, k: float) -> ColorRect:
	var line: ColorRect = ColorRect.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.color = RULE_COLOR
	line.position = Vector2(RULE_INSET, y) * k
	line.size = Vector2((PANEL.size.x - RULE_INSET * 2) * k, maxf(1.0, roundf(RULE_WIDTH * k)))
	return line


static func card_style(card: Button, _k: float, picked: bool) -> void:
	if card.has_meta(&"picked") and card.get_meta(&"picked") == picked:
		return
	card.set_meta(&"picked", picked)
	HdWidgets.dress_row(card, HdMenuLayout.art, picked)


static func _flat(fill: Color, edge: Color, width: float, _radius: float) -> StyleBoxFlat:
	return HdSurface.new(fill, edge, roundi(width)).body


## 人数条：底色、填充按 value / total，细边。
static func bar(value: int, total: int, side: Vector2) -> Control:
	var back: Panel = Panel.new()
	back.name = "Bar"
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.custom_minimum_size = side
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.add_theme_stylebox_override(&"panel", _flat(TRACK_FILL, TRACK_EDGE, 1.0, side.y * 0.5))
	var fill: Panel = Panel.new()
	fill.name = "Fill"
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ratio: float = clampf(float(value) / float(total), 0.0, 1.0) if total > 0 else 0.0
	# 填充在槽里内缩一圈（定稿帧 18：有槽的短条）。
	var pad: float = maxf(2.0, roundf(side.y * 0.2))
	fill.position = Vector2(pad, pad)
	fill.size = Vector2(maxf(0.0, (side.x - pad * 2) * ratio), side.y - pad * 2)
	fill.add_theme_stylebox_override(&"panel", _flat(BAR_FILL, BAR_FILL, 0.0, side.y * 0.5))
	back.add_child(fill)
	return back


## 内框（右侧详情）：透明底、细边，内边距 24。
static func inset(area: Rect2, k: float) -> PanelContainer:
	var frame: PanelContainer = PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.position = area.position * k
	frame.size = area.size * k
	frame.custom_minimum_size = area.size * k
	var box := ParchmentSkin.well(HdMenuLayout.art)
	box.set_content_margin_all(24 * k)
	frame.add_theme_stylebox_override(&"panel", box)
	return frame


## 滑条：浅纸色细槽、金色填充、细边（定稿帧 18），滑块沿用羊皮纸切图。
static func slider(
	art: ArtResolver, low: int, high: int, start: int, width: float, k: float
) -> HSlider:
	var track: HSlider = HSlider.new()
	track.min_value = low
	track.max_value = maxi(low, high)
	track.step = 1
	track.value = clampi(start, low, maxi(low, high))
	track.focus_mode = Control.FOCUS_NONE
	track.custom_minimum_size = Vector2(width, 46 * k)
	track.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	HdWidgets.dress_slider(track, art)
	track.editable = high > low
	return track


## 滑条下的两端刻度（左下限、右上限）。
static func scale_marks(low: int, high: int, width: float, k: float) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Marks"
	row.custom_minimum_size.x = width
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var left: Label = HdWidgets.line(row, DisplayFormat.money(low), BODY_SIZE, ParchmentSkin.INK, k)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var right: Label = HdWidgets.line(
		row, DisplayFormat.money(high), BODY_SIZE, ParchmentSkin.INK, k
	)
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return row


## 调薪和编组共用的方形步进键。
static func round_step(art: ArtResolver, delta: int, side: float, _k: float) -> Button:
	var step := Button.new()
	step.name = "Step%+d" % delta
	step.text = ("+%d" % delta) if delta > 0 else ("−%d" % -delta)
	step.focus_mode = Control.FOCUS_NONE
	HdNumberInput.square(step, art, side)
	return step


## 积载用羊皮纸凹槽，焦点只提亮纸色。
static func style_amount(edit: LineEdit, _k: float) -> void:
	for state: StringName in [&"normal", &"read_only"]:
		edit.add_theme_stylebox_override(state, ParchmentSkin.well(HdMenuLayout.art))
	edit.add_theme_stylebox_override(&"focus", FocusStyle.ring(false))


## 船带和表头留在滚区外，由母件统一核算固定高度。
class Overview:
	extends HdOverlayCard
	var band := VBoxContainer.new()

	func _init(art: ArtResolver, title: String, back: String, allow_cancel: bool) -> void:
		super(art, title, back, Role.OVERVIEW, allow_cancel)
		name = "FleetPanel"
		slim = true
		preferred_units = 760
		_column.add_child(band)
		_column.move_child(band, 1)
		band.add_theme_constant_override(&"separation", 0)
		band.minimum_size_changed.connect(_measure_popup, CONNECT_DEFERRED)
		content_root.add_theme_constant_override(&"separation", 0)

	func fit(area: Rect2) -> void:
		band.visible = band.get_child_count() > 0
		compact_form = band.visible or (long_list and UiScale.user_factor > 1)
		super.fit(area)


## 三板共用输入、焦点和调量控件。旧队形面板仍只调用外壳原有的静态绘制入口。
class Board:
	extends UiScreen
	var shell := FleetPanelShell.new()
	var stack := HdModalStack.new()
	var overview: Overview
	var _list_parent: Container
	var _hints := HdKeyHints.new()
	var _art: ArtResolver
	var _rows: Array[Button] = []
	var _focus := 0
	var _field: SpinBox
	var _slider: HSlider
	var _value := 0
	var _steps: Array[Button] = []
	var _increment := 1

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(shell)
		shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shell.add_child(stack)
		stack.reflow_requested.connect(_rebuild)
		stack.rejected.connect(func() -> void: host.ui_sound.emit(&"reject"))
		_hints.min_width = 0
		_hints.follows_input = true
		_hints.steady = true
		_hints.drawn_caps = true
		shell.add_child(_hints)
		_hints.resized.connect(_dress_hints, CONNECT_DEFERRED)
		hide()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_VISIBILITY_CHANGED:
			FleetPanelShell.open = is_visible_in_tree()
			if not visible and is_instance_valid(shell):
				shell.title_bar(null)
		elif what == NOTIFICATION_EXIT_TREE and visible:
			FleetPanelShell.open = false

	func _show(section: TextRef) -> void:
		_art = HdMenuLayout.art
		show()
		move_to_front()
		shell.title_bar(section)
		_show_hints()

	func owns_hints() -> bool:
		return _hints.visible

	func _show_hints() -> void:
		stack.bottom_reserved = 0
		if UiScale.mobile_layout:
			_hints.clear()
			return
		var sets := HdKeyHints.detail_sets(host, "hud.hint.select")
		for entries: Array in sets.values():
			entries[1][2] = host.label(TextRef.ui("hud.hint.confirm"))
		_hints.set_art(_art)
		_hints.show_hints(sets)
		_dress_hints()

	func _dress_hints() -> void:
		if not visible or not _hints.visible or UiScale.mobile_layout:
			return
		var safe := DisplayLayout.control_safe_rect(get_viewport_rect().size)
		var k := UiScale.factor / 1.5
		_hints.fit(safe, k)
		FleetPanelShell.dress_hints(_hints, _art)
		_hints.get_theme_stylebox(&"panel").set_content_margin_all(UiScale.ui_px(8))
		_hints.fit(safe, k)
		stack.bottom_reserved = safe.end.y - _hints.position.y + UiScale.ui_px(8)

	func _zh(simple: String, traditional: String) -> String:
		return (
			traditional
			if host.text_service != null and host.text_service.locale() == &"zh_Hant"
			else simple
		)

	func _line(
		parent: Control, key: String, text: String, units := 16, bold := false, expand := false
	) -> Label:
		var label := Label.new()
		label.name = key
		label.text = text
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		parent.add_child(label)
		var font := ParchmentSkin.type_px(units)
		ParchmentSkin.text(label, ParchmentSkin.INK if bold else ParchmentSkin.NOTE, font, bold)
		if expand:
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			TextFit.apply(
				label,
				TextFit.Mode.SHRINK,
				minf(1, (maxf(16, ceili(12 * UiScale.device_factor)) + 0.01) / font),
				font
			)
		return label

	func _box(parent: Control, vertical := false, gap := 8) -> BoxContainer:
		var box: BoxContainer = VBoxContainer.new() if vertical else HBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.add_theme_constant_override(&"separation", UiScale.ui_px(gap))
		parent.add_child(box)
		return box

	func _action(
		card: HdOverlayCard, key: String, title: String, callback: Callable, style := &"brass"
	) -> Button:
		var button := Button.new()
		button.name = key
		button.text = title
		button.pressed.connect(callback)
		card.add_action(button, style)
		return button

	func _list_row(key: StringName, height: int, enabled := true) -> BoxContainer:
		var row := Button.new()
		var index := _rows.size()
		row.name = "Row%d" % index
		row.set_meta(&"focus_key", key)
		row.disabled = not enabled
		row.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
		row.custom_minimum_size.y = maxf(UiScale.target(), UiScale.ui_px(height))
		row.pressed.connect(_pick.bind(index))
		row.focus_entered.connect(_select.bind(index))
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_list_parent.add_child(row)
		_rows.append(row)
		FleetPanelShell.card_style(row, 1, index == _focus)
		var box := _box(row, false, 10 if UiScale.is_compact() else 16)
		box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		box.offset_left = UiScale.ui_px(12)
		box.offset_right = -box.offset_left
		return box

	func _select(index: int) -> void:
		if _focus >= 0 and _focus < _rows.size():
			FleetPanelShell.card_style(_rows[_focus], 1, false)
		_focus = index
		FleetPanelShell.card_style(_rows[index], 1, true)

	func _set_focus(index: int) -> void:
		if index >= 0 and index < _rows.size() and not _rows[index].disabled:
			_select(index)
			_rows[index].grab_focus()

	func _clear(parent: Control) -> void:
		for child: Node in parent.get_children():
			parent.remove_child(child)
			child.queue_free()

	func _refresh(title: String, cancellable: bool, keep: bool) -> void:
		if not keep:
			stack.clear()
			overview = Overview.new(_art, title, host.label(TextRef.ui("common.back")), cancellable)
		var scroll := overview.scroll
		var offset := scroll.scroll_vertical
		var bar := scroll.get_v_scroll_bar()
		var bottom := offset > 0 and offset >= bar.max_value - bar.page - 1
		var key: StringName = &""
		var shown := false
		if keep and _focus >= 0 and _focus < _rows.size():
			key = _rows[_focus].get_meta(&"focus_key")
			shown = scroll.get_global_rect().grow(1).encloses(_rows[_focus].get_global_rect())
		_rows.clear()
		_clear(overview.content_root)
		_clear(overview.footer_bar)
		_clear(overview.band)
		_list_parent = overview.content_root
		_fill()
		overview.long_list = _rows.size() >= 4
		_focus = clampi(_focus, 0, maxi(0, _rows.size() - 1))
		for i: int in _rows.size():
			if _rows[i].get_meta(&"focus_key") == key:
				_focus = i
		if not _rows.is_empty() and _rows[_focus].disabled:
			for i: int in _rows.size():
				if not _rows[i].disabled:
					_focus = i
					break
		shell._panel = overview
		shell._body = overview
		shell._done = _action(overview, "Done", host.label(TextRef.ui("fleet.panel.done")), _done)
		overview.initial_focus = _rows[_focus] if not _rows.is_empty() else shell._done
		for i: int in _rows.size():
			FleetPanelShell.card_style(_rows[i], 1, i == _focus)
		if not keep:
			stack.push(overview, host.cancel)
		else:
			if stack.depth() > 1:
				stack.pop()
			else:
				scroll.follow_focus = false
				overview.initial_focus.grab_focus()
				scroll.follow_focus = true
			stack.layout()
		if not get_tree().process_frame.is_connected(stack.layout):
			get_tree().process_frame.connect(stack.layout, CONNECT_ONE_SHOT)
		if keep:
			_restore_scroll(overview, offset, bottom, shown)

	func _restore_scroll(card: Overview, offset: int, bottom: bool, shown: bool) -> void:
		await get_tree().process_frame
		if card != overview or not visible:
			return
		card.scroll.scroll_vertical = (
			ceili(card.scroll.get_v_scroll_bar().max_value) if bottom else offset
		)
		if shown and not _rows.is_empty():
			_reveal_focus.call_deferred()

	func _reveal_focus() -> void:
		# 倍率通知可能与作答重问同帧，延迟任务只访问当前表的行。
		if visible and _focus >= 0 and _focus < _rows.size():
			overview.scroll.ensure_control_visible(_rows[_focus])

	func _rebuild() -> void:
		_show_hints()
		var editing := stack.depth() > 1
		_refresh(overview.heading.text, overview.cancellable, true)
		if editing:
			_detail()

	func _fill() -> void:
		pass

	func _pick(_index: int) -> void:
		pass

	func _detail() -> void:
		pass

	func _done() -> void:
		if host.active and visible and stack.top() == overview:
			host.cancel()

	func _decision(title: String, allow_cancel := true) -> HdOverlayCard:
		var card := HdOverlayCard.new(
			_art,
			title,
			host.label(TextRef.ui("common.back")),
			HdOverlayCard.Role.OVERLAY,
			allow_cancel
		)
		card.name = "Detail"
		card.slim = true
		card.preferred_units = 520
		if UiScale.is_compact():
			card.role = HdOverlayCard.Role.OVERVIEW
			card.compact_form = true
			card.long_list = true
		# 入树后以实际主题字体复测，避免 SpinBox 及中文行高晚一帧引入滚条。
		if not get_tree().process_frame.is_connected(stack.layout):
			get_tree().process_frame.connect(stack.layout, CONNECT_ONE_SHOT)
		card.content_root.add_theme_constant_override(
			&"separation", UiScale.ui_px(2 if UiScale.is_compact() else 10)
		)
		return card

	func _controls(
		card: HdOverlayCard,
		low: int,
		high: int,
		deltas: Array[int],
		tools: Array[String],
		slider_parent: Control = null
	) -> void:
		_steps.clear()
		_increment = deltas[2]
		var side := maxf(UiScale.target(), HdNumberInput.touch_side())
		_slider = FleetPanelShell.slider(_art, low, high, _value, 0, 1)
		_slider.name = "Slider"
		_slider.custom_minimum_size.y = side
		_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		(slider_parent if slider_parent != null else card.content_root).add_child(_slider)
		var steps := _box(card.content_root, false, 2 if UiScale.is_compact() else 8)
		steps.name = "Steps"
		var amount := PanelContainer.new()
		amount.name = "Amount"
		amount.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		amount.custom_minimum_size = Vector2(UiScale.ui_px(66), side)
		amount.add_theme_stylebox_override(&"panel", ParchmentSkin.well(_art))
		_field = HdEditableNumber.field(low, high, _value, ParchmentSkin.type_px(18), _set_value)
		amount.add_child(_field)
		_slider.value_changed.connect(
			func(raw: float) -> void: HdEditableNumber.adjust(_field, roundi(raw), _set_value)
		)
		for delta: int in deltas:
			if delta == deltas[2]:
				steps.add_child(amount)
			var step := FleetPanelShell.round_step(_art, delta, side, 1)
			step.add_theme_font_size_override(
				&"font_size", mini(ParchmentSkin.type_px(15), floori(side * 0.34))
			)
			step.pressed.connect(_step.bind(delta))
			steps.add_child(step)
			_steps.append(step)
		for i: int in tools.size():
			var tool := Button.new()
			tool.name = "Maximum" if i == 0 else "Empty"
			tool.text = tools[i]
			HdWidgets.dress_action(tool, _art, &"ivory", ParchmentSkin.type_px(15))
			tool.custom_minimum_size = Vector2(
				ceilf(side * (1.16 if UiScale.is_compact() else 1.8)), side
			)
			tool.focus_mode = Control.FOCUS_NONE
			tool.pressed.connect(_adjust.bind(high if i == 0 else low))
			steps.add_child(tool)
			_steps.append(tool)
		shell._done = _action(
			card, "Confirm", host.label(TextRef.ui("fleet.panel.confirm")), _confirm
		)
		card.initial_focus = shell._done
		HdEditableNumber.bind_submit(_field, _slider, _set_value, [shell._done])
		_set_value(_value)

	func _adjust(amount: int) -> void:
		HdEditableNumber.adjust(_field, amount, _set_value)

	func _step(delta: int) -> void:
		_adjust(_value + delta)

	func _set_value(amount: int) -> void:
		_value = clampi(amount, roundi(_field.min_value), roundi(_field.max_value))
		_field.set_value_no_signal(_value)
		_slider.set_value_no_signal(_value)
		for i: int in _steps.size():
			_steps[i].disabled = (
				_value == (_field.min_value if i in [0, 1, 5] else _field.max_value)
			)
		_preview()

	func _preview() -> void:
		pass

	func _confirm() -> void:
		if (
			visible
			and host.active
			and stack.depth() > 1
			and not HdEditableNumber.consume_or_commit(_field, _slider, _set_value)
		):
			_submit()

	func _submit() -> void:
		host.submit(Choice.answer(_value))

	func rows() -> Array[Button]:
		return _rows

	func value() -> int:
		return _value

	func handle_input(event: InputEvent) -> bool:
		if not visible or not host.active:
			return false
		if stack.depth() > 1 and HdEditableNumber.handle_digit(event, _field):
			return true
		if HdEditableNumber.digit_char(event) == "0" or stack.handle_input(event):
			return true
		if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
			if stack.depth() > 1:
				_confirm()
			elif shell._done.has_focus():
				_done()
			else:
				_pick(_focus)
			return true
		return _directions(event)

	func _directions(event: InputEvent) -> bool:
		if stack.depth() > 1:
			for action: StringName in [&"app_left", &"app_right"]:
				if GameInputActions.pressed(event, action, true):
					_step(-_increment if action == &"app_left" else _increment)
					return true
			return false
		var paired := overview != null and overview.paired
		if (
			paired
			and (
				GameInputActions.pressed(event, &"app_left", true)
				or GameInputActions.pressed(event, &"app_right", true)
			)
		):
			_set_focus(_focus + (-1 if GameInputActions.pressed(event, &"app_left", true) else 1))
			return true
		for action: StringName in [&"app_up", &"app_down"]:
			if GameInputActions.pressed(event, action, true):
				var delta := -1 if action == &"app_up" else 1
				if paired:
					delta *= 2
				var next := _focus + delta
				while next >= 0 and next < _rows.size() and _rows[next].disabled:
					next += delta
				_set_focus(next)
				return true
		return false


## 编组与调薪都由规则层发出「选对象 → 数字 → 重问」。
class Personnel:
	extends Board
	var _spec: FleetPanelSpec
	var _number: FleetNumberSpec
	var _chosen := -1

	func _present(menu: MenuSpec, kind: StringName, title: String) -> bool:
		if HdMenuLayout.art == null:
			return false
		if menu is FleetNumberSpec and _spec != null and _chosen >= 0:
			_number = menu as FleetNumberSpec
			_show(_spec.section if _spec.section != null else _spec.title)
			var start: int = _spec.row(_chosen).get("crew", _number.initial)
			_value = clampi(start, _number.minimum, _number.maximum)
			_detail()
			return true
		if not menu is FleetPanelSpec or (menu as FleetPanelSpec).kind != kind:
			return false
		var keep := _chosen >= 0 and stack.depth() > 0
		_spec = menu as FleetPanelSpec
		_number = null
		_chosen = -1
		if not keep:
			_focus = 0
		_show(_spec.section if _spec.section != null else _spec.title)
		_refresh(title, menu.cancellable, keep)
		return true

	func lingers(choice: Choice) -> bool:
		if _number != null or not choice.cancelled and _chosen >= 0:
			return true
		_chosen = -1
		return false

	func wants_number() -> bool:
		return visible and _spec != null and _chosen >= 0 and _number == null

	func spec() -> FleetPanelSpec:
		return _spec

	func number() -> FleetNumberSpec:
		return _number

	func _pick(index: int) -> void:
		if (
			not visible
			or not host.active
			or _number != null
			or index < 0
			or index >= _rows.size()
			or _rows[index].disabled
		):
			return
		_set_focus(index)
		_chosen = index
		host.submit(Choice.answer(_spec.options[index].value))
