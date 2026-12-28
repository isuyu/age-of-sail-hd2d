# 本港资料沿用信息卡的羊皮纸与模态层。标题、归属和关闭常驻，只有正文可滚动。
class_name PortInfoLayout
extends RefCounted

## InfoCardView 的方向键入口保持 .rivets.turn，正文改用原生连续滚动。
var rivets: PortInfoLayout:
	get:
		return self
var _body: ScrollContainer
var _host: GameUi
var _art: ArtResolver
var _k: float
var _size: Vector2


func turn(direction: int) -> void:
	_body.scroll_vertical += direction * roundi(_body.size.y * 0.85)


func fill(
	column: VBoxContainer,
	host: GameUi,
	art: ArtResolver,
	card: PortInfoCard,
	dismiss: Callable,
	paper: StyleBoxTexture
) -> void:
	_host = host
	_art = art
	var screen: Vector2 = host.get_viewport().get_visible_rect().size
	var safe: Rect2 = DisplayLayout.control_safe_rect(screen)
	var short := card.metrics.is_empty()
	var inset := UiScale.ui_px(12 if UiScale.is_compact() else 20)
	var margin := (safe.size * 0.055).ceil()
	var room := safe.size - margin * 2
	_size = room.min(
		Vector2(UiScale.ui_px(424 if short else 840), UiScale.ui_px(194 if short else 468))
	)
	_k = minf(UiScale.ui_unit() / 1.5, _size.x / (670 if short else 1210))
	paper.set_content_margin_all(inset)
	column.add_theme_constant_override(&"separation", UiScale.ui_px(6))
	var head: HBoxContainer = HBoxContainer.new()
	head.name = "PortHead"
	head.add_theme_constant_override(&"separation", roundi(20 * _k))
	column.add_child(head)
	_flag(head, card.crest, Vector2(64, 64) if card.crest == &"status.port" else Vector2(96, 64))
	var title: Label = HdWidgets.line(head, host.label(card.title), 40, ParchmentSkin.INK, _k, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TextFit.apply(title, TextFit.Mode.WRAP)
	var badge: PanelContainer = HdWidgets.tag(head, art, host.label(card.owner), &"paper", _k)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.add_theme_font_size_override(&"font_size", ParchmentSkin.type_px(20))
	var close := Button.new()
	head.add_child(close)
	close.text = host.label(TextRef.ui("task.card.close"))
	close.name = "Close"
	HdWidgets.dress_close(close, art)
	close.custom_minimum_size = close.custom_minimum_size.max(
		Vector2.ONE * ceili(48 * UiScale.device_factor)
	)
	for pair: Array in ParchmentSkin.STATES:
		var state: StringName = pair[0]
		var surface := close.get_theme_stylebox(state) as HdSurface
		surface.inset_skin(Vector2.ONE * (close.custom_minimum_size.y - UiScale.ui_px(40)) * 0.5)
	close.pressed.connect(dismiss)
	close.grab_focus()
	var rule := Panel.new()
	rule.add_theme_stylebox_override(&"panel", ParchmentSkin.rule(art))
	rule.custom_minimum_size.y = UiScale.ui_px(2)
	column.add_child(rule)
	_body = ScrollContainer.new()
	_body.name = "PortBody"
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_body)
	var grid := GridContainer.new()
	grid.name = "PortColumns"
	grid.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	grid.columns = 1 if short or _size.x < UiScale.ui_px(480) else 2
	grid.add_theme_constant_override(&"h_separation", UiScale.ui_px(20))
	grid.add_theme_constant_override(&"v_separation", UiScale.ui_px(12))
	var rows := VBoxContainer.new()
	rows.name = "PortRows"
	_body.add_child(rows)
	rows.add_child(grid)
	HdPickList.dress_scroll(_body, rows, art)
	if short:
		_note(grid, card.note)
		return
	_development(_column(grid, "port_info.development"), card)
	_support(_column(grid, "port_info.support"), card)


func fit(panel: PanelContainer, safe: Rect2) -> void:
	panel.size = _size
	panel.global_position = (safe.get_center() - panel.size * 0.5).round()


func _column(grid: GridContainer, key: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override(&"separation", UiScale.ui_px(3 if UiScale.is_compact() else 6))
	grid.add_child(box)
	var title := HdWidgets.line(box, _host.label(TextRef.ui(key)), 26, ParchmentSkin.INK, _k, true)
	title.add_theme_font_size_override(&"font_size", ParchmentSkin.type_px(16))
	title.add_theme_stylebox_override(&"normal", ParchmentSkin.well(_art))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return box


func _development(box: VBoxContainer, card: PortInfoCard) -> void:
	for metric: PortInfoCard.Metric in card.metrics:
		var item: VBoxContainer = VBoxContainer.new()
		item.add_theme_constant_override(&"separation", roundi(6 * _k))
		box.add_child(item)
		var row: HBoxContainer = HBoxContainer.new()
		item.add_child(row)
		var investment: bool = metric.investment
		var ink: Color = ParchmentSkin.MUTED if investment else ParchmentSkin.INK
		var title: Label = HdWidgets.line(row, _host.label(metric.name), 27, ink, _k)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var amount: Label = HdWidgets.line(
			row, _host.label(metric.value), 28, ParchmentSkin.INK, _k, true
		)
		var limit: Vector2i = metric.progress
		var bar: HdProgressBar = HdProgressBar.new()
		bar.set_art(_art, "gold" if investment else "green")
		bar.fit(_k)
		bar.bar_height(18 * _k)
		bar.value_label.hide()
		bar.warn_low = false
		bar.set_value(limit.x, limit.y)
		bar.bar_width(0)
		item.add_child(bar)
	_note(box, card.note)


func _support(box: VBoxContainer, card: PortInfoCard) -> void:
	for index: int in card.countries.size():
		var country: PortInfoCard.Country = card.countries[index]
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override(&"separation", roundi(18 * _k))
		box.add_child(row)
		_flag(row, country.icon, Vector2(60, 40))
		var name: Label = HdWidgets.line(
			row, _host.label(country.name), 28, ParchmentSkin.INK, _k, country.home
		)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if country.home:
			HdWidgets.tag(row, _art, _host.label(TextRef.ui("port_info.home")), &"paper", _k)
		var ink: Color = InfoCardView.WARN_INK if country.control else ParchmentSkin.INK
		var value: Label = HdWidgets.line(row, _host.label(country.value), 28, ink, _k, true)
		value.custom_minimum_size.x = 92 * _k
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_note(box, card.support_note)


func _flag(parent: Control, key: StringName, side: Vector2) -> void:
	var flag: TextureRect = TextureRect.new()
	flag.texture = (
		UiSkinHd.icon(_art, key) if key == &"status.port" else UiSkinHd.texture(_art, key)
	)
	flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	flag.custom_minimum_size = side * _k
	flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(flag)


func _note(parent: Control, ref: TextRef) -> void:
	var label: Label = HdWidgets.line(parent, _host.label(ref), 24, ParchmentSkin.MUTED, _k)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TextFit.apply(label, TextFit.Mode.WRAP)
