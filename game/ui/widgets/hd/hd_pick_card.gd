# A3 ③ 名单右侧的详情卡（定稿帧 05 人物卡、06 委托书、13 船况卡）：羊皮纸底，内容由各批注册的填卡函数排；
# 卡内动作钮由 HdPickList 统一放在卡底。各段字号与信息卡（InfoCardView）一致，文字一律 TextFit。
class_name HdPickCard
extends PanelContainer

## 头像框（定稿帧 05：方框立像）与图标（定稿帧 06：火漆）的边长；船图（定稿帧 13）宽高。
const PORTRAIT: float = 210.0
const ICON: float = 96.0
const PICTURE: Vector2 = Vector2(360, 180)
const WARN_INK: Color = Color("a02416")

var labeler: Callable
var art: ArtResolver
var k: float = 1.0
var body: VBoxContainer
var actions: HFlowContainer
var _reader: ScrollContainer


func _init() -> void:
	name = "PickCard"
	mouse_filter = Control.MOUSE_FILTER_PASS
	var column: VBoxContainer = VBoxContainer.new()
	column.name = "Column"
	add_child(column)
	body = VBoxContainer.new()
	body.name = "Body"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_reader = ScrollContainer.new()
	_reader.name = "Details"
	column.add_child(_reader)
	_reader.add_child(body)

	actions = HFlowContainer.new()
	actions.name = "Actions"
	actions.alignment = FlowContainer.ALIGNMENT_CENTER
	column.add_child(actions)


func dress(resolver: ArtResolver, scale: float) -> void:
	art = resolver
	k = scale
	if not _reader.has_meta(&"dressed"):
		HdPickList.dress_scroll(_reader, body, art)
		_reader.set_meta(&"dressed", true)
	FrameScrollController.dress_bar(_reader.get_v_scroll_bar(), art)
	body.add_theme_constant_override(&"separation", UiScale.popup_gap())
	actions.add_theme_constant_override(&"h_separation", UiScale.ui_px(8))
	actions.add_theme_constant_override(&"v_separation", UiScale.ui_px(4))
	(get_node(^"Column") as Control).add_theme_constant_override(&"separation", UiScale.ui_px(8))
	clear()


func _pad() -> int:
	return UiScale.popup_pad()


func action_minimum(count: int) -> float:
	var face := UiScale.ui_px(38)
	return _pad() * 2 + count * ceili(2.8 * face) + (count - 1) * UiScale.ui_px(8)


## 动作常驻，短屏仅正文滚动。三钮空间不足时同一组换到第二行。
func fit(width: float, height: float, buttons: Array[Button]) -> void:
	var inner := width - 2 * _pad()
	var gap := UiScale.ui_px(8)
	var reserved := 0
	if not buttons.is_empty():
		var n := buttons.size()
		var columns := n if width >= action_minimum(n) else maxi(1, n - 1)
		HdWidgets.popup_actions(buttons, inner, gap, columns)
		var hit := buttons[0].custom_minimum_size.y
		reserved = gap + hit if columns == n else gap + 2 * hit + UiScale.ui_px(4)
	_reader.custom_minimum_size.y = minf(
		body.get_combined_minimum_size().y, maxf(0, height - reserved - 2 * _pad())
	)
	size = Vector2(width, 0)


func clear() -> void:
	if art != null:
		var paper_style := ParchmentSkin.panel(art, k)
		paper_style.set_content_margin_all(_pad())
		add_theme_stylebox_override(&"panel", paper_style)
	_reader.scroll_vertical = 0
	for child: Node in body.get_children():
		body.remove_child(child)
		child.queue_free()


## 换卡底（定稿帧 06 委托书的撕边信纸 commission.card）；内边距不变。每次换卡时 clear() 会换回羊皮纸。
func paper(key: String) -> void:
	if art == null or not HdWidgets.has_cut(art, key):
		return
	var style: StyleBoxTexture = StyleBoxTexture.new()
	style.texture = UiSkinHd.texture(art, key)
	style.set_content_margin_all(_pad())
	add_theme_stylebox_override(&"panel", style)


## 卡头：picture 为人物头像（方框，定稿帧 05）、火漆图标（与标题同行，定稿帧 06）或船图（定稿帧 13）；
## kind 取 &"portrait"、&"icon"、&"picture"；tags 是名下一排纸签（国籍、年龄、航海等级）。
func heading(
	title: String,
	picture: Texture2D = null,
	kind: StringName = &"portrait",
	tags: Array[String] = []
) -> void:
	if kind == &"icon":
		var row: HBoxContainer = HBoxContainer.new()
		row.name = "Heading"
		row.add_theme_constant_override(&"separation", roundi(20 * k))
		if picture != null:
			row.add_child(
				_texture(
					picture,
					Vector2.ONE * (float(UiScale.ui_px(50)) if UiScale.is_compact() else ICON * k),
					false
				)
			)
		var head: Label = HdWidgets.line(row, title, 36, ParchmentSkin.INK, k, true)
		head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_theme_font_size_override(&"font_size", ParchmentSkin.type_px(20))
		TextFit.apply(head, TextFit.Mode.WRAP)
		body.add_child(row)
	else:
		var holder: CenterContainer = CenterContainer.new()
		holder.name = "Heading"
		if picture != null:
			var side: Vector2 = (
				Vector2.ONE * (100 if UiScale.is_compact() else PORTRAIT) * k
				if kind == &"portrait"
				else PICTURE * k
			)
			holder.add_child(_texture(picture, side, kind == &"portrait"))
		body.add_child(holder)
		# 船况卡（定稿帧 13）只有船图、不写标题。
		if not title.is_empty():
			var head: Label = HdWidgets.line(body, title, 36, ParchmentSkin.INK, k, true)
			head.name = "Title"
			head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			head.add_theme_font_size_override(&"font_size", ParchmentSkin.type_px(20))
			TextFit.apply(head, TextFit.Mode.WRAP)
	if not tags.is_empty():
		var strip := HFlowContainer.new()
		strip.name = "Tags"
		strip.alignment = FlowContainer.ALIGNMENT_CENTER
		strip.add_theme_constant_override(&"h_separation", UiScale.ui_px(4))
		for tag: String in tags:
			var note := HdWidgets.line(strip, tag, 24, ParchmentSkin.INK, k)
			note.add_theme_font_size_override(&"font_size", ParchmentSkin.type_px(13))
			var well := ParchmentSkin.well(art)
			well.content_margin_left = UiScale.ui_px(5)
			well.content_margin_right = UiScale.ui_px(5)
			note.add_theme_stylebox_override(&"normal", well)
		body.add_child(strip)


## 两栏：每项 [label, value, warn]，与 InfoCardSpec.pairs 同口径；第三项也可指定船况分级墨色。
func pairs(rows: Array) -> void:
	var grid: GridContainer = GridContainer.new()
	grid.name = "Pairs"
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", roundi(24 * k))
	grid.add_theme_constant_override(&"v_separation", roundi(10 * k))
	for item: Variant in rows:
		if not item is Array:
			continue
		var cells: Array = item
		var ink := ParchmentSkin.INK
		if cells.size() > 2:
			if cells[2] is Color:
				ink = cells[2]
			elif cells[2] == true:
				ink = WARN_INK
		var caption: Label = HdWidgets.line(grid, _text(cells[0]), 26, ParchmentSkin.MUTED, k)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		TextFit.apply(caption, TextFit.Mode.ELLIPSIS)
		var value: Label = HdWidgets.line(
			grid, _text(cells[1]) if cells.size() > 1 else "", 28, ink, k, true
		)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	body.add_child(grid)


## 进度条一行（耐久等）：说明字在左，条在中，“现值／上限”在右。
func bar(label: String, value: int, maximum: int, color: String = "green") -> HdProgressBar:
	var progress: HdProgressBar = HdProgressBar.new()
	progress.name = "Bar"
	progress.caption = label
	progress.set_art(art, color)
	progress.ink = ParchmentSkin.INK
	progress.fit(k)
	progress.set_value(value, maximum)
	body.add_child(progress)
	return progress


## 正文行（说明），按词折行；muted 为淡墨小字。
func lines(texts: Array[String], muted: bool = false) -> void:
	for text: String in texts:
		var label: Label = HdWidgets.line(
			body, text, 24 if muted else 26, ParchmentSkin.MUTED if muted else ParchmentSkin.INK, k
		)
		label.add_theme_font_size_override(&"font_size", ParchmentSkin.type_px(14 if muted else 16))
		TextFit.apply(label, TextFit.Mode.WRAP)


func _texture(texture: Texture2D, side: Vector2, framed: bool) -> Control:
	if framed:
		return HdPickCard.framed(art, texture, side)
	var picture: TextureRect = TextureRect.new()
	picture.name = "Picture"
	picture.texture = texture
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = side
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture


## 方形木框头像（定稿帧 05：卡上大头像与名单行首小头像同一种框）：头像内缩一圈，框叠在上面。
static func framed(resolver: ArtResolver, texture: Texture2D, side: Vector2) -> Control:
	var holder: Control = Control.new()
	holder.name = "Framed"
	holder.custom_minimum_size = side
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var picture: TextureRect = TextureRect.new()
	picture.name = "Picture"
	picture.texture = texture
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.clip_contents = true
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	var inset: float = side.x * 0.08
	picture.offset_left = inset
	picture.offset_top = inset
	picture.offset_right = -inset
	picture.offset_bottom = -inset
	holder.add_child(picture)
	if resolver != null and HdWidgets.has_cut(resolver, "portrait.frame_square"):
		var frame: TextureRect = TextureRect.new()
		frame.name = "Frame"
		frame.texture = UiSkinHd.texture(resolver, "portrait.frame_square")
		frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		frame.stretch_mode = TextureRect.STRETCH_SCALE
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.set_anchors_preset(Control.PRESET_FULL_RECT)
		holder.add_child(frame)
	return holder


func _text(value: Variant) -> String:
	if value is TextRef and labeler.is_valid():
		var ref: TextRef = value
		return labeler.call(ref)
	return str(value)


## 手机由外层卡统一滚正文和固定动作，船图、头像与说明左右排，委托书保留信纸。
func embed() -> void:
	var column := _reader.get_parent() as VBoxContainer
	_reader.hide()
	body.reparent(column, false)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.custom_minimum_size = Vector2.ZERO
	var heading_box := body.get_node_or_null(^"Heading") as CenterContainer
	if heading_box == null or not heading_box.get_child_count():
		if not body.get_node_or_null(^"Heading") is HBoxContainer:
			add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
		return
	add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	var layout := HBoxContainer.new()
	layout.add_theme_constant_override(&"separation", UiScale.ui_px(12))
	column.add_child(layout)
	heading_box.reparent(layout, false)
	body.reparent(layout, false)
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	var image := heading_box.get_child(0) as Control
	if image is TextureRect:
		image.custom_minimum_size = Vector2(UiScale.ui_px(162), UiScale.ui_px(112))
	else:
		image.custom_minimum_size = Vector2.ONE * UiScale.ui_px(88)
	var grid := body.get_node_or_null(^"Pairs") as GridContainer
	if grid != null:
		grid.add_theme_constant_override(&"v_separation", UiScale.ui_px(2))
		for label: Label in grid.get_children():
			label.add_theme_font_size_override(&"font_size", ParchmentSkin.type_px(15))
	for line: Label in body.get_children().filter(func(n: Node) -> bool: return n is Label):
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
