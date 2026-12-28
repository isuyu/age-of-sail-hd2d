# 设置纸面。整行保留焦点、键盘与无障碍文字，行内控件单独处理直达操作。
class_name SettingsRows
extends RefCounted

const INK := ParchmentSkin.INK
const LINE := Color("a8733cb8")


static func px(value: float) -> float:
	return UiScale.px(value / 1.5)


## 触屏按物理点，桌面按 1280 设计单位。文字倍率独立于热区。
static func unit(value: float) -> float:
	return UiScale.ui_px(value)


static func hit() -> float:
	return ceili(
		maxf(
			44 * UiScale.ui_unit(),
			44 * UiScale.device_factor if UiScale.touch_probe.call() else 0.0
		)
	)


static func row_height() -> float:
	return unit(56.0 if UiScale.is_compact() else 72.0 * maxf(1.0, UiScale.user_factor))


static func label(text: String, points: float, bold: bool = false) -> Label:
	var node := Label.new()
	ParchmentSkin.text(
		node, INK if bold else ParchmentSkin.NOTE, ParchmentSkin.type_px(points), bold
	)
	node.text = text
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func rule(art: ArtResolver) -> Panel:
	var line := Panel.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.custom_minimum_size.y = unit(2)
	line.add_theme_stylebox_override(&"panel", ParchmentSkin.rule(art))
	return line


static func _text_width(button: Button) -> float:
	var font := button.get_theme_font(&"font")
	var size := button.get_theme_font_size(&"font_size")
	return ceilf(font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)


static func action(button: Button, art: ArtResolver) -> void:
	if button.name == &"Done":
		HdWidgets.dress_close(button, art)
		return
	var danger := button.name in [&"ReturnTitle", &"QuitGame"]
	HdWidgets.dress_action(
		button, art, &"danger" if danger else &"ivory", ParchmentSkin.type_px(15), 15
	)
	var height := ceili(maxf(hit(), UiScale.target()))
	var ratio := 1.65 if button.name == &"HelpFooter" else 2.2
	var width := ParchmentSkin.action_width(button, height, Vector2(1.6, ratio))
	button.custom_minimum_size = Vector2(width, height)


static func setup_tab(tab: Button, index: int) -> void:
	tab.focus_mode = Control.FOCUS_NONE
	tab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
	tab.add_theme_font_override(&"font", UiSkinHd.font(true))
	tab.add_theme_font_size_override(&"font_size", ParchmentSkin.type_px(15))
	var inset := unit(34 if UiScale.is_compact() else 44)
	var width := maxf(
		unit(116 if UiScale.is_compact() else 148), _text_width(tab) + inset + unit(6)
	)
	tab.custom_minimum_size = Vector2(width, hit())
	tab.draw.connect(_icon.bind(tab, index))


static func dress_tab(tab: Button, current: bool, art: ArtResolver) -> void:
	for pair: Array in ParchmentSkin.STATES:
		var state: StringName = pair[0]
		var box := ParchmentSkin.well(art)
		if state == &"focus":
			box = FocusStyle.ring(false)
		elif current:
			box = ParchmentSkin.brass(art, state) as HdSurface
			box.grain.set_expand_margin_all(0)
		elif state != &"normal":
			box = ParchmentSkin.ivory(art, state) as HdSurface
		box.content_margin_left = unit(34 if UiScale.is_compact() else 44)
		tab.add_theme_stylebox_override(state, box)
		var key := "font_color" if state == &"normal" else "font_%s_color" % state
		tab.add_theme_color_override(key, INK)
	tab.set_meta(&"current", current)
	tab.queue_redraw()


## 五枚线描图标随页签等比缩放。
static func _icon(tab: Button, index: int) -> void:
	if tab.get_meta(&"current", false):
		tab.draw_rect(Rect2(1, 2, unit(3), tab.size.y - 4), ParchmentSkin.WALNUT)
		tab.draw_line(Vector2(unit(4), 2), Vector2(tab.size.x - 3, 2), ParchmentSkin.CREAM)
	var c := Vector2(unit(18 if UiScale.is_compact() else 23), tab.size.y * 0.5)
	var r := unit(10)
	var w := maxf(1.5, unit(1.5))
	match index:
		0:
			tab.draw_arc(c, r, 0, TAU, 40, INK, w, true)
			var a := Vector2(0.5, -0.75) * r
			var b := a.orthogonal() * 0.35
			tab.draw_colored_polygon(PackedVector2Array([c + a, c + b, c - a, c - b]), INK)
		1:
			var horn := PackedVector2Array(
				[
					Vector2(-1, -0.35),
					Vector2(-0.6, -0.35),
					Vector2(0, -0.85),
					Vector2(0, 0.85),
					Vector2(-0.6, 0.35),
					Vector2(-1, 0.35),
					Vector2(-1, -0.35)
				]
			)
			tab.draw_polyline(Transform2D(0, Vector2.ONE * r, 0, c) * horn, INK, w, true)
			for size: float in [0.5, 0.9]:
				tab.draw_arc(c, r * size, -0.85, 0.85, 16, INK, w, true)
		2:
			tab.draw_rect(Rect2(c - Vector2(1, 0.8) * r, Vector2(2, 1.35) * r), INK, false, w, true)
			tab.draw_line(c + Vector2(-0.55, 0.95) * r, c + Vector2(0.55, 0.95) * r, INK, w, true)
		3:
			for i: int in [-1, 0, 1]:
				var p := c + Vector2(0, i * 0.7 * r)
				tab.draw_line(p - Vector2.RIGHT * r, p + Vector2.RIGHT * r, INK, w, true)
				tab.draw_circle(p + Vector2.RIGHT * r * (0.4 if i == 0 else -0.4), r * 0.26, INK)
		4:
			for i: int in 4:
				var d := Vector2.RIGHT.rotated(i * PI / 2) * r * 0.6
				tab.draw_circle(c + d, r * 0.33, INK, false, w, true)


## 行的整句文本保留给无障碍和程序读取。焦点仅改变纸槽及外环。
static func _paper(button: Button, art: ArtResolver) -> void:
	HdWidgets.dress_row(button, art, button.has_focus())
	# 窗口缩放重着装也要隐藏按钮原文，只绘制 SettingsRow 的名称、说明与值。
	button.set_meta(&"ui_dress", _paper.bind(button, art))
	for key: String in ["", "hover_", "focus_", "pressed_", "hover_pressed_", "disabled_"]:
		button.add_theme_color_override("font_" + key + "color", Color.TRANSPARENT)


static func dress(
	button: Button, caption: String, detail: String, kind: StringName, art: ArtResolver
) -> void:
	button.clip_text = true
	button.custom_minimum_size.y = hit()
	button.set_meta(&"settings_kind", kind)
	_paper(button, art)
	button.focus_entered.connect(_paper.bind(button, art))
	button.focus_exited.connect(_paper.bind(button, art))
	var row := Control.new()
	row.name = "SettingsRow"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(row)
	var title := label(caption, 15, true)
	title.name = "Name"
	row.add_child(title)
	var desc := label(detail, 13)
	desc.name = "Description"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_constant_override(&"line_spacing", -roundi(unit(2)))
	desc.minimum_size_changed.connect(_place_text.bind(row), CONNECT_DEFERRED)
	row.add_child(desc)
	var value := Control.new()
	value.name = "Value"
	value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(value)
	value.set_meta(&"art", art)
	if kind == &"volume":
		_slider(value, art)
	elif kind == &"entry":
		var more := label("›", 22, true)
		more.name = "More"
		more.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.add_child(more)
		more.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.resized.connect(_arrange.bind(row))


static func update_disabled(button: Button) -> void:
	var row: Control = button.get_node(^"SettingsRow")
	(row.get_node(^"Name") as Label).add_theme_color_override(
		&"font_color", ParchmentSkin.NOTE if button.disabled else INK
	)
	for step: Button in row.find_children("*", "Button", true, false):
		step.disabled = button.disabled


## 根据实测字宽分配每段热区，短标签不必为最长的“自动（高）”预留同样宽度。
static func segments(button: Button, labels: Array[String], stepper: bool = false) -> void:
	var value: Control = button.get_node(^"SettingsRow/Value")
	var base := Panel.new()
	base.name = "SegmentFrame"
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art: ArtResolver = value.get_meta(&"art")
	base.add_theme_stylebox_override(&"panel", ParchmentSkin.well(art))
	value.add_child(base)
	var widths: Array[float] = []
	if stepper or labels.size() > 5:
		var shown := label("", 14, true)
		shown.name = "Shown"
		shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		value.add_child(shown)
		labels = ["−", "+"]
	for index: int in labels.size():
		var part := Button.new()
		part.name = "Option%d" % index
		part.text = labels[index]
		part.focus_mode = Control.FOCUS_NONE
		part.add_theme_font_override(&"font", UiSkinHd.font(true))
		part.add_theme_font_size_override(&"font_size", ParchmentSkin.type_px(15))
		value.add_child(part)
		var delta := 0
		if value.has_node(^"Shown"):
			delta = -1 if index == 0 else 1
			part.name = "Previous" if index == 0 else "Next"
		if index > 0 or delta < 0:
			part.draw.connect(_divider.bind(part, delta < 0))
		part.pressed.connect(_choose.bind(button, index, delta))
		var padding := unit(14 if labels.size() <= 3 else 8)
		widths.append(maxf(hit(), _text_width(part) + padding))
	value.set_meta(&"widths", widths)


## 窗口尺寸的减号画右界，其他格画左界。分隔线不占用整行高的点击区。
static func _divider(part: Button, right: bool) -> void:
	var x := part.size.x if right else 0.0
	var middle := Vector2(x, part.size.y * 0.5)
	var half := Vector2.DOWN * unit(18 if UiScale.is_compact() else 21)
	part.draw_line(middle - half, middle + half, LINE, maxf(1, unit(0.7)))


static func _choose(button: Button, index: int, delta: int) -> void:
	if button.disabled:
		return
	button.grab_focus()
	if delta == 0:
		var selected: int = button.get_meta(&"selected")
		delta = index - selected
	if delta != 0:
		var adjust: Callable = button.get_meta(&"adjust")
		adjust.call(delta, false)


static func select(button: Button, index: int, text: String) -> void:
	button.set_meta(&"selected", index)
	var value: Control = button.get_node(^"SettingsRow/Value")
	var shown := value.get_node_or_null(^"Shown") as Label
	if shown != null:
		shown.text = text
	_style_parts(value, index)


static func _style_parts(value: Control, index: int) -> void:
	var art: ArtResolver = value.get_meta(&"art")
	for part: Button in value.find_children("*", "Button", false, false):
		var chosen := part.name == StringName("Option%d" % index)
		HdWidgets.dress_action(
			part, art, &"wood" if chosen else &"ivory", ParchmentSkin.type_px(15), 15
		)
		for pair: Array in ParchmentSkin.STATES:
			var state: StringName = pair[0]
			var surface := part.get_theme_stylebox(state) as HdSurface
			surface.inset_skin(Vector2(unit(1), unit(2)))
			surface.body.shadow_size = 0


static func _arrange(row: Control) -> void:
	var value: Control = row.get_node(^"Value")
	var title: Label = row.get_node(^"Name")
	var desc: Label = row.get_node(^"Description")
	if row.size.x < unit(200):
		return
	var narrow := row.size.x < unit(400)
	var pad := unit(8 if narrow else 12)
	if UiScale.is_compact() and not row.has_meta(&"compact_type"):
		row.set_meta(&"compact_type", true)
		for node: Label in [title, desc]:
			var face := FontVariation.new()
			face.base_font = UiSkinHd.font(node == title)
			face.spacing_top = -roundi(unit(2.25 if narrow else 1.5))
			face.spacing_bottom = face.spacing_top
			node.add_theme_font_override(&"font", face)
	var width := minf(unit(300), row.size.x * 0.46)
	if value.has_node(^"Track"):
		width = maxf(width, unit(88) - (value.get_node(^"Track") as Control).offset_right)
	var widths: Array[float] = value.get_meta(&"widths", [] as Array[float])
	var total := 0.0
	for part: float in widths:
		total += part
	if not widths.is_empty():
		if value.has_node(^"Shown"):
			width = maxf(width, total + unit(122))
		else:
			width = maxf(minf(width, widths.size() * unit(60 if total <= hit() * 2 else 90)), total)
	var stacked := (
		row.size.x - width - pad * 3
		< maxf(title.get_minimum_size().x, unit(70 * UiScale.user_factor))
	)
	if stacked:
		width = row.size.x - 2 * pad
	row.set_meta(&"stacked", stacked)
	value.position.x = row.size.x - pad - width
	value.size = Vector2(width, hit())
	var left := row.size.x - pad * 2 if stacked else maxf(1, value.position.x - pad * 2)
	title.position.x = pad
	title.size.x = left
	desc.position.x = pad
	desc.size.x = left
	# 仅差一两个字放不下时，把说明分成两段，避免句尾单字和句号独占一行。
	var font_size := desc.get_theme_font_size(&"font_size")
	var font := desc.get_theme_font(&"font")
	var length := font.get_string_size(desc.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if length > left and length - left <= 3 * font_size:
		desc.size.x = ceilf(length * 0.62)
	_place_text(row)
	if widths.is_empty():
		return
	var base: Control = value.get_node(^"SegmentFrame")
	var h := hit()
	base.position = Vector2(0, 0)
	base.size = Vector2(width, h)
	var shown := value.get_node_or_null(^"Shown") as Label
	var x := 0.0
	var index := 0
	for part: Button in value.find_children("*", "Button", false, false):
		var span := widths[index]
		if shown == null:
			span += (width - total) / widths.size()
		elif index == 1:
			shown.position = Vector2(x, 0)
			shown.size = Vector2(width - span - x, h)
			x = width - span
		part.position = Vector2(x, 0)
		part.size = Vector2(span, h)
		x += span
		index += 1


## 行宽改变后 Label 才会完成整形。以重算后的行高居中，避免使用上一帧的换行结果。
static func _place_text(row: Control) -> void:
	if not row.is_inside_tree() or not row.has_meta(&"stacked"):
		return
	var title: Label = row.get_node(^"Name")
	var desc: Label = row.get_node(^"Description")
	# 换列首帧不能沿用旧宽度的缓存高度，否则焦点会误将首行滚出视口。
	desc.size.y = desc.get_minimum_size().y
	title.size.y = title.get_minimum_size().y
	var value: Control = row.get_node(^"Value")
	var stacked: bool = row.get_meta(&"stacked", false)
	var text_height := title.size.y + desc.size.y
	var content := text_height + (hit() + unit(4) if stacked else 0.0)
	var minimum := row_height()
	row.get_parent_control().custom_minimum_size.y = maxf(
		minimum, content + unit(4 if UiScale.is_compact() else 6)
	)
	title.position.y = floorf((row.size.y - content) * 0.5)
	desc.position.y = title.position.y + title.size.y
	value.position.y = floorf((row.size.y - hit()) * 0.5)
	if stacked:
		value.position.y = desc.position.y + desc.size.y + unit(4)
	elif value.has_node(^"Hit"):
		var area: Control = value.get_node(^"Hit")
		area.offset_top = -value.position.y
		area.offset_bottom = row.size.y - hit() - value.position.y


## 滑轨仅负责绘制。Hit 是唯一指针入口，保留原有整行高度和十档取整。
static func _slider(value: Control, art: ArtResolver) -> void:
	var track := HSlider.new()
	track.name = "Track"
	HdWidgets.dress_slider(track, art)
	track.custom_minimum_size.y = hit()
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.focus_mode = Control.FOCUS_NONE
	track.step = 10
	track.anchor_right = 1.0
	track.anchor_bottom = 1.0
	value.add_child(track)
	var fill := Control.new()
	fill.name = "Fill"
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(fill)
	var amount := label("", 15, true)
	var font := amount.get_theme_font(&"font")
	var size := amount.get_theme_font_size(&"font_size")
	track.offset_right = (
		-ceilf(font.get_string_size("100%", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x) - unit(8)
	)
	amount.name = "Amount"
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.add_child(amount)
	amount.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var area := Control.new()
	area.name = "Hit"
	area.anchor_right = 1.0
	area.anchor_bottom = 1.0
	area.offset_right = track.offset_right
	area.set_meta(FrameScrollController.OWN_CLICK, true)
	value.add_child(area)


static func volume(button: Button, text: String, amount: int) -> void:
	var value: Control = button.get_node(^"SettingsRow/Value")
	(value.get_node(^"Track") as HSlider).value = amount
	(value.get_node(^"Amount") as Label).text = text
	(value.get_node(^"Track/Fill") as Control).anchor_right = amount / 100.0


## 直接在滚动区底层画，不向行列添加控件。切页后等容器排好再取末行的实际下沿。
static func _bind_compass(panel: PreferencesPanel) -> void:
	var scroll := panel._scroll
	var bar := scroll.get_v_scroll_bar()
	panel._column.sort_children.connect(scroll.queue_redraw)
	bar.visibility_changed.connect(scroll.queue_redraw)
	bar.value_changed.connect(scroll.queue_redraw.unbind(1))
	scroll.draw.connect(_draw_compass.bind(panel))


static func _compass_rect(panel: PreferencesPanel) -> Rect2:
	var scroll := panel._scroll
	if not UiScale.mobile_layout or PreferencesPanel.PAGES[panel.page] != "controls":
		return Rect2()
	if scroll.scroll_vertical != 0 or scroll.get_v_scroll_bar().visible:
		return Rect2()
	var rows := panel._frame_scroll.rows()
	if rows.is_empty() or rows.size() > 2:
		return Rect2()
	var top := panel._column.position.y + rows[-1].get_rect().end.y
	var spare := scroll.size.y - top
	# 至少留出一枚触控目标的高度。星芒上下各让出一成，左右航向线不越过纸边。
	var radius := minf(spare * 0.4, scroll.size.x / 6.0)
	if radius * 2.0 < UiScale.target():
		return Rect2()
	var center := Vector2(scroll.size.x * 0.5, top + spare * 0.5)
	var half := Vector2(2.6, 1.0) * radius
	return Rect2(center - half, half * 2.0)


static func _draw_compass(panel: PreferencesPanel) -> void:
	var box := _compass_rect(panel)
	if not box.has_area():
		return
	var paper := panel._scroll
	var center := box.get_center()
	var radius := box.size.y * 0.5
	var ink := Color(ParchmentSkin.INK, 0.11)
	var width := maxf(1.0, radius * 0.018)
	for ring: float in [0.13, 0.68, 0.76]:
		paper.draw_arc(center, radius * ring, 0.0, TAU, 64, ink, width, true)
	for tick: int in 32:
		var axis := Vector2.UP.rotated(tick * TAU / 32.0) * radius
		if tick % 4 != 0:
			paper.draw_line(center + axis * 0.7, center + axis * 0.75, ink, width, true)
			continue
		# 八方风玫瑰，正向长针、斜向短针，半边着墨。
		var tip := center + axis * (1.0 if tick % 8 == 0 else 0.61)
		var base := center + axis * 0.23
		var wing := axis.orthogonal() * 0.095
		var hub := center + axis * 0.13
		paper.draw_colored_polygon(PackedVector2Array([hub, base + wing, tip]), ink)
		paper.draw_polyline(PackedVector2Array([tip, base - wing, hub]), ink, width, true)
	for side: float in [-1.0, 1.0]:
		var axis := Vector2.RIGHT * side * radius
		paper.draw_line(center + axis * 1.12, center + axis * 2.45, ink, width, true)
		var mark := center + axis * 2.54
		var d := axis * 0.06
		var v := d.orthogonal()
		paper.draw_colored_polygon(
			PackedVector2Array([mark + d, mark + v, mark - d, mark - v]), ink
		)
