# 通用压盖卡。页眉、动作固定，正文按最终实测高度滚动。
class_name HdOverlayCard
extends PanelContainer

enum Role { OVERVIEW, OVERLAY, DECISION = OVERLAY }

## 迁移期显式启用。手绘或锚点内容须提供期望宽，不能用已拉伸的控件尺寸反推。
var slim := false
var long_list := false
var compact_form := false
var paired := false
var keep_subtitle := false
## 页眉内嵌控件时，木纹包住整行并保留上下内边距；普通标题仍按字高收边。
var header_padding := 0
var preferred_units := 0.0
var grid_row_height := 0
var grid_gap := 0

var content_root := VBoxContainer.new()
var footer_bar := HBoxContainer.new()
var scroll := ScrollContainer.new()
var heading := Label.new()
var subtitle := Label.new()
var initial_focus: Control
var close_button: Button
var cancellable: bool
var close_on_backdrop := false
var role: Role
var _room: Rect2
var _cap: Vector2
var _art: ArtResolver
var _column := VBoxContainer.new()
var _header := PanelContainer.new()
var _gutter := MarginContainer.new()
var _primary: Button


func _init(
	art: ArtResolver, title: String, close_label: String, kind := Role.OVERLAY, allow_cancel := true
) -> void:
	_art = art
	cancellable = allow_cancel
	role = kind
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false
	add_child(_column)
	_header.name = "Header"
	_column.add_child(_header)
	var band := HBoxContainer.new()
	_header.add_child(band)
	heading.name = "Title"
	heading.text = title
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	band.add_child(heading)
	subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	band.add_child(subtitle)
	if cancellable:
		close_button = Button.new()
		close_button.name = "Close"
		close_button.accessibility_name = close_label
		close_button.focus_mode = Control.FOCUS_NONE
		band.add_child(close_button)
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_column.add_child(scroll)
	_gutter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_gutter)
	content_root.name = "Rows"
	_gutter.add_child(content_root)
	footer_bar.alignment = BoxContainer.ALIGNMENT_END
	_column.add_child(footer_bar)


## 摘要可直接放进 footer_bar。关闭只由页眉承接，主动作只允许一个。
func add_action(button: Button, style: StringName) -> void:
	if style == &"brass":
		if is_instance_valid(_primary) and _primary.get_parent() == footer_bar:
			push_warning("同一张叠层卡只能有一枚鎏金主钮")
			return
		_primary = button
	button.set_meta(&"overlay_style", style)
	footer_bar.add_child(button)
	_fit_actions()


func _fit_actions(width := INF) -> void:
	var actions: Array[Button] = []
	var height := ceili(maxf(UiScale.target(), HdNumberInput.touch_side()))
	for node: Node in footer_bar.get_children():
		if node is Button and node.has_meta(&"overlay_style") and (node as Button).visible:
			var button := node as Button
			actions.append(button)
			HdWidgets.dress_action(
				button,
				_art,
				StringName(str(button.get_meta(&"overlay_style"))),
				ParchmentSkin.type_px(16)
			)
			height = maxi(height, ceili(button.get_minimum_size().y))
	if slim:
		HdWidgets.popup_actions(actions, width, UiScale.popup_gap())
		return
	for button in actions:
		var band := Vector2(2.8, 3.8) if actions.size() == 1 else Vector2(2.6, 3.6)
		if actions.size() >= 3:
			band = Vector2(2.2, 3.0)
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.custom_minimum_size = Vector2(
			ParchmentSkin.action_width(button, height, band), height
		)


## 只对精简条目启用双列。横向分隔与竖向行距分别计入宽、高预算。
func list_parent(count: int, viewport: Vector2, cell_units := 0, pair_from := 4) -> Container:
	long_list = count >= pair_from
	var safe := DisplayLayout.control_safe_rect(viewport)
	paired = (
		cell_units > 0
		and long_list
		and UiScale.is_compact()
		and UiScale.user_factor <= 1.0
		and safe.size.x * 0.76 >= UiScale.ui_px(2 * cell_units + 48)
	)
	grid_row_height = 0
	if not paired:
		return content_root
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", UiScale.ui_px(6))
	grid_gap = content_root.get_theme_constant(&"separation")
	grid.add_theme_constant_override(&"v_separation", grid_gap)
	content_root.add_child(grid)
	return grid


func _uniform_rows() -> bool:
	if content_root.get_child_count() < 2:
		return false
	var height := -1.0
	for row: Node in content_root.get_children():
		if not row is Button or not (row as Button).visible:
			return false
		var measured := (row as Button).get_combined_minimum_size().y
		if height >= 0 and height != measured:
			return false
		height = measured
	return true


func fit(area: Rect2) -> void:
	var compact := UiScale.is_compact()
	var pad := UiScale.ui_px(12 if compact else 16)
	var gap := UiScale.ui_px(6 if compact else 8)
	if slim:
		pad = UiScale.popup_pad()
		gap = UiScale.ui_px(1) if compact_form and compact else UiScale.popup_gap()
		_room = area
		_cap = UiScale.popup_limit(
			role,
			DisplayLayout.control_safe_rect(get_viewport_rect().size).size,
			area.size,
			long_list
		)
	var paper := ParchmentSkin.panel(_art, UiScale.ui_unit() / 1.5)
	paper.set_content_margin_all(pad)
	if compact_form and compact:
		paper.content_margin_top = UiScale.ui_px(5)
		paper.content_margin_bottom = UiScale.ui_px(5)
	add_theme_stylebox_override(&"panel", paper)
	_column.add_theme_constant_override(&"separation", gap)
	var wood := HdSurface.new(Color("382418"), ParchmentSkin.GOLD, ceili(UiScale.ui_unit()))
	wood.content_margin_left = UiScale.ui_px(14)
	wood.content_margin_right = UiScale.ui_px(4)
	if header_padding > 0:
		wood.content_margin_top = UiScale.ui_px(header_padding)
		wood.content_margin_bottom = wood.content_margin_top
	_header.add_theme_stylebox_override(&"panel", wood)
	_header.custom_minimum_size.y = UiScale.ui_px(46 if compact else 48)
	(_header.get_child(0) as HBoxContainer).add_theme_constant_override(
		&"separation", UiScale.ui_px(8)
	)
	var font := ParchmentSkin.type_px(20)
	ParchmentSkin.text(heading, ParchmentSkin.CREAM, font, true)
	TextFit.fit_line(heading, font)
	ParchmentSkin.text(subtitle, ParchmentSkin.CREAM, ParchmentSkin.type_px(14))
	if close_button != null:
		HdWidgets.dress_close(close_button, _art, slim)
	FrameScrollController.dress_bar(scroll.get_v_scroll_bar(), _art)
	scroll.scroll_deadzone = ceili(UiScale.ui_unit() * 6)
	_gutter.add_theme_constant_override(&"margin_right", UiScale.ui_px(ParchmentSkin.GUTTER))
	_fit_actions(_cap.x - 2 * pad if slim else INF)
	footer_bar.visible = footer_bar.get_child_count() > 0
	footer_bar.add_theme_constant_override(&"separation", UiScale.ui_px(8))
	if slim:
		footer_bar.add_theme_constant_override(&"separation", gap)
		if not compact and footer_bar.visible and footer_bar.get_child(0) is Label:
			var inset := StyleBoxEmpty.new()
			inset.content_margin_left = UiScale.ui_px(18 if UiScale.user_factor > 1 else 5)
			(footer_bar.get_child(0) as Label).add_theme_stylebox_override(&"normal", inset)
		_header.custom_minimum_size.y = UiScale.ui_px(38)
		if not content_root.minimum_size_changed.is_connected(_measure_popup):
			content_root.minimum_size_changed.connect(_measure_popup, CONNECT_DEFERRED)
			footer_bar.minimum_size_changed.connect(_measure_popup, CONNECT_DEFERRED)
		_measure_popup()
		return
	var width := area.size.x - UiScale.ui_px(24)
	if role == Role.OVERVIEW:
		width = minf(width, minf(area.size.x * (0.92 if compact else 0.86), UiScale.ui_px(860)))
	else:
		width = minf(width, minf(area.size.x * 0.84, UiScale.ui_px(540 if compact else 640)))
	var caption := heading.get_theme_font(&"font").get_string_size(heading.text, 0, -1, font)
	subtitle.visible = (
		not subtitle.text.is_empty()
		and (
			caption.x + subtitle.get_combined_minimum_size().x + UiScale.ui_px(112)
			< width - 2 * pad
		)
	)
	var fixed := 2 * pad + gap + _header.get_combined_minimum_size().y
	if footer_bar.visible:
		fixed += gap + footer_bar.get_combined_minimum_size().y
	var body := content_root.get_combined_minimum_size().y
	var height := UiScale.decision_height(fixed + body, area.size.y)
	_place(area, width, height, body, fixed)


## 定宽后，Label 的换行改变自然高，下一次 minimum_size_changed 只收高，不重复穿皮。
func _measure_popup() -> void:
	if not is_inside_tree() or not scroll.visible:
		return
	var pad := UiScale.popup_pad()
	var gap := _column.get_theme_constant(&"separation")
	var bar := scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var content := _gutter.get_combined_minimum_size().x + bar
	var font := heading.get_theme_font(&"font")
	var caption := font.get_string_size(
		heading.text, 0, -1, heading.get_theme_font_size(&"font_size")
	)
	var title := caption.x + UiScale.ui_px(26)
	if close_button != null:
		title += close_button.get_combined_minimum_size().x
	var natural := maxf(content, title)
	if footer_bar.visible:
		natural = maxf(natural, footer_bar.get_combined_minimum_size().x)
	var width := minf(_cap.x, maxf(UiScale.ui_px(preferred_units), ceilf(natural) + 2 * pad))
	subtitle.visible = (
		not subtitle.text.is_empty()
		and (
			keep_subtitle or title + subtitle.get_combined_minimum_size().x + gap < width - 2 * pad
		)
	)
	var slot := _header.get_combined_minimum_size().y
	if header_padding == 0:
		var wood := _header.get_theme_stylebox(&"panel") as HdSurface
		wood.inset_skin(
			Vector2(0, floorf(maxf(0, slot - maxf(UiScale.ui_px(38), caption.y)) * 0.5))
		)
	var fixed := get_theme_stylebox(&"panel").get_minimum_size().y + gap + slot
	for child: Control in _column.get_children():
		if child.visible and child != _header and child != scroll and child != footer_bar:
			fixed += child.get_combined_minimum_size().y + gap
	if footer_bar.visible:
		fixed += gap + footer_bar.get_combined_minimum_size().y
	var body := content_root.get_combined_minimum_size().y
	_place(_room, width, mini(floori(_cap.y), ceili(fixed + body)), body, fixed)


func _place(area: Rect2, width: float, height: int, body: float, fixed: float) -> void:
	# 齐高名单只露整行。非列表表单保留全部可滚空间。
	if paired:
		var grid := content_root.get_child(0) as GridContainer
		grid_row_height = ceili((grid.get_child(0) as Control).get_combined_minimum_size().y)
	if body + fixed > height and grid_row_height > 0:
		var pitch := grid_row_height + grid_gap
		var count := floori((height - fixed + grid_gap) / pitch)
		if count > 0:
			height = ceili(fixed + count * pitch - grid_gap)
	elif body + fixed > height and _uniform_rows():
		var first := content_root.get_child(0) as Button
		if first != null:
			var sep := content_root.get_theme_constant(&"separation")
			var pitch := first.get_combined_minimum_size().y + sep
			var count := floori((height - fixed + sep) / pitch)
			if count > 0:
				height = ceili(fixed + count * pitch - sep)
	size = Vector2(floorf(width), height)
	position = (area.get_center() - size * 0.5).round()
