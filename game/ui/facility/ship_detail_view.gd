# RC-156：造船厂买船、造船的单件画面（ui-hd2d.md §6.6.1，用户 2026-10-31 选 C 版加属性区 S1）。
# 接管 ShipDetailSpec。背景、老板立绘、顶栏与名牌仍由 FacilityView 画，
# 本视图叠在上面画船图卡面板（标题、船图、翻页、属性表、价格）和对话框（介绍、问句、是/否）。
# 数据全由规则层下发：翻页只回 PREV / NEXT，由规则层算出新一项再问；界面只排版、加千分位与金块拆分。
# 键鼠与手柄：←→、LB/RB（PageUp/PageDown）、滚轮翻页；↑↓ 在是/否之间切换焦点；右键、Esc、B 取消（经 GameUi）。
class_name ShipDetailView
extends UiScreen

const BRASS: Color = ParchmentSkin.COPPER
const CARD_FILL: Color = Color("cfc092")
## 属性行：图标键、标签键。
const STATS: Array[Array] = [
	["status.durability", "shipyard.detail_durability"],
	["status.crew", "shipyard.detail_crew"],
	["info.cargo", "shipyard.detail_cargo"],
	["status.cannon", "shipyard.detail_cannons"],
]
var _spec: ShipDetailSpec
var _art: ArtResolver
var _back: Button
var _reading: ScrollContainer
var _words: VBoxContainer
var _panel: PanelContainer
var _title_bar: Panel
var _name: Label
var _subtitle: Label
var _ready_note: Label
## RC-410 不耐暴风雨红签。
var _storm: Label
var _card: Control
var _picture: TextureRect
var _previous: Button
var _next: Button
var _page: Label
var _rules: Control
var _stat_icons: Array[TextureRect] = []
var _stat_labels: Array[Label] = []
var _stat_values: Array[Label] = []
var _price_box: Panel
var _price_icon: TextureRect
var _price_label: Label
var _price: Label
var _dialog: Panel
var _plate: Label
var _intro: Label
var _question: Label
var _yes: Button
var _no: Button
## 翻页作答时焦点在“否”：规则层再问下一页时焦点仍落在“否”（GameUi 作答时会先收起本视图）。
var _keep_no: bool = false


func covers_dialogue() -> bool:
	return true


func hides_dialogue() -> bool:
	return true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_title_bar = _box()
	_name = _label(ParchmentSkin.INK, true)
	_subtitle = _label(ParchmentSkin.MUTED)
	_ready_note = _label(ParchmentSkin.MUTED)
	_ready_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_storm = _label(ParchmentSkin.CREAM, true)
	_storm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_storm.hide()
	_card = Control.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.draw.connect(_draw_card)
	add_child(_card)
	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_picture)
	_previous = _arrow("←", _turn.bind(ShipDetailSpec.PREV))
	_next = _arrow("→", _turn.bind(ShipDetailSpec.NEXT))
	_page = _label(ParchmentSkin.INK)
	_page.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rules = Control.new()
	_rules.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rules.draw.connect(_draw_rules)
	add_child(_rules)
	for _row: Array in STATS:
		_stat_icons.append(_icon())
		_stat_labels.append(_label(ParchmentSkin.MUTED))
		var value: Label = _label(ParchmentSkin.INK, true)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_stat_values.append(value)
	_price_box = _box()
	_price_icon = _icon()
	_price_label = _label(ParchmentSkin.MUTED)
	_price = _label(ParchmentSkin.BODY_INK, true)
	_price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_dialog = _box()
	_plate = _label(ParchmentSkin.NOTE, true)
	_plate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_intro = _label(ParchmentSkin.INK)
	_intro.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_question = _label(ParchmentSkin.HEADING, true)
	_question.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reading = ScrollContainer.new()
	add_child(_reading)
	_words = VBoxContainer.new()
	_reading.add_child(_words)
	_intro.reparent(_words)
	_question.reparent(_words)
	_yes = _button(_answer.bind(ShipDetailSpec.YES))
	_no = _button(_answer.bind(ShipDetailSpec.NO))
	_yes.focus_neighbor_bottom = _no.get_path()
	_no.focus_neighbor_top = _yes.get_path()
	UiScale.listen(_layout)
	hide()


## 接管船只单件画面；翻页后再次收到时原地刷新，焦点留在原来的是/否上。
func present(menu: MenuSpec) -> bool:
	if menu.id != ShipDetailSpec.MENU or not menu is ShipDetailSpec:
		return false
	if HdMenuLayout.art == null:
		return false
	var keep_no: bool = _keep_no
	_keep_no = false
	_spec = menu as ShipDetailSpec
	if _art != HdMenuLayout.art:
		_set_art(HdMenuLayout.art)
	HdNumberGhost.release(host)
	if not is_instance_valid(_back) or _back.get_parent() != self:
		_back = Button.new()
		_back.name = "ShipBack"
		_back.pressed.connect(host.cancel)
		add_child(_back)
	_back.visible = _spec.cancellable
	_refresh()
	_reading.scroll_vertical = 0
	show()
	_layout()
	(_no if keep_no else _yes).grab_focus()
	return true


func can_turn() -> bool:
	return visible and _spec != null and _spec.pages > 1


func spec() -> ShipDetailSpec:
	return _spec


## ←→、LB/RB、滚轮翻页；↑↓ 切换是/否；确认按下焦点按钮。取消交 GameUi。
func handle_input(event: InputEvent) -> bool:
	if (
		event is InputEventMouseButton
		and _reading.get_v_scroll_bar().visible
		and _reading.get_global_rect().has_point((event as InputEventMouseButton).position)
	):
		return false
	for action: StringName in [&"app_left", &"app_page_up", &"app_scroll_up"]:
		if GameInputActions.pressed(event, action, true):
			_turn(ShipDetailSpec.PREV)
			return true
	for action: StringName in [&"app_right", &"app_page_down", &"app_scroll_down"]:
		if GameInputActions.pressed(event, action, true):
			_turn(ShipDetailSpec.NEXT)
			return true
	if (
		GameInputActions.pressed(event, &"app_up", true)
		or GameInputActions.pressed(event, &"app_down", true)
	):
		(_yes if get_viewport().gui_get_focus_owner() == _no else _no).grab_focus()
		return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		var focused: Button = get_viewport().gui_get_focus_owner() as Button
		if focused in [_yes, _no]:
			focused.pressed.emit()
		return true
	return false


func _set_art(art: ArtResolver) -> void:
	_art = art
	HdPickList.dress_scroll(_reading, _words, art)
	for index: int in STATS.size():
		var icon_key: String = STATS[index][0]
		_stat_icons[index].texture = UiSkinHd.icon_or_blank(art, icon_key)
	_price_icon.texture = UiSkinHd.icon_or_blank(art, "status.gold")


func _refresh() -> void:
	_name.text = _text(_spec.title)
	_subtitle.text = _text(
		(
			TextRef.ui("shipyard.detail_new")
			if _spec.stock_no <= 0
			else TextRef.ui("shipyard.detail_used", [_spec.stock_no])
		)
	)
	_ready_note.text = _ready_text()
	_storm.visible = _spec.storm_prone
	_storm.text = _text(TextRef.ui("shipyard.detail_storm"))
	# 船-03（用户 11-16 选 C 墨线稿）：羊皮纸单件画面与选船名单同用 ShipArt，先取线稿、未入库退回彩图；
	# 两样都没有时只画空卡（ShipArt 先查共享索引，免得严格模式报缺图）。
	_picture.texture = ShipArt.picture(_art, _spec.ship_type)
	var lineart: bool = ShipArt.is_lineart(_picture.texture)
	_picture.self_modulate = ShipArt.LINEART_INK if lineart else Color.WHITE
	# 用户 11-18 选 A：线稿直接印在面板羊皮纸上（不铺底色、只留细描边），墨线深褐。
	_picture.material = ShipArt.ink_material() if lineart else null
	_card.queue_redraw()
	_page.text = _text(TextRef.ui("shipyard.detail_page", [_spec.page, _spec.pages]))
	_previous.accessibility_name = _text(TextRef.ui("shipyard.detail_prev"))
	_next.accessibility_name = _text(TextRef.ui("shipyard.detail_next"))
	var paged: bool = _spec.pages > 1
	for arrow: Button in [_previous, _next]:
		arrow.disabled = not paged
	var values: Array[TextRef] = [
		(
			TextRef.ui("shipyard.detail_number", [_spec.durability_max])
			if _spec.stock_no <= 0
			else TextRef.ui("shipyard.detail_pair", [_spec.durability, _spec.durability_max])
		),
		TextRef.ui("shipyard.detail_crew_range", [_spec.crew_min, _spec.crew_max]),
		TextRef.ui("shipyard.detail_number", [_spec.cargo]),
		TextRef.ui("shipyard.detail_number", [_spec.cannons]),
	]
	for index: int in STATS.size():
		var caption: String = STATS[index][1]
		_stat_labels[index].text = _text(TextRef.ui(caption))
		_stat_values[index].text = _text(values[index])
	_price_label.text = _text(TextRef.ui("shipyard.detail_price"))
	_price.text = _text(DisplayFormat.purse(_spec.price))
	_sync_plate()
	_intro.text = _text(_spec.intro) if _spec.intro != null else ""
	_question.text = _text(_spec.question) if _spec.question != null else ""
	_yes.text = _text(TextRef.ui("common.yes"))
	_no.text = _text(TextRef.ui("common.no"))
	_card.queue_redraw()
	_rules.queue_redraw()


## 宿主改界面倍率（UiScale.rescale_controls）后按设计稿重排，字号以本视图为准。
func refresh_ui_scale() -> void:
	_layout()


func _layout() -> void:
	if not visible or _spec == null:
		return
	if _back.visible:
		HdPickList.place_back(host, _back, _name.text)
	var room := HdPickList.work_area(host)
	var bottom := room.end.y
	if _back.visible:
		room.position.y = maxf(room.position.y, _back.get_global_rect().end.y + UiScale.ui_px(4))
	room.end.y = bottom
	var compact := UiScale.is_compact()
	var pad := UiScale.ui_px(10 if compact else 20)
	var gap := UiScale.ui_px(6 if compact else 10)
	var unit := UiScale.ui_unit()
	var width := minf(room.size.x, UiScale.ui_px(780))
	var height := minf(room.size.y, UiScale.ui_px(552))
	var hit := maxf(UiScale.target(), UiScale.ui_px(48 if UiScale.mobile_layout else 44))
	# 近方形平板在肩线左侧预留一行折行高度。
	var lines_height := 148 if width < UiScale.ui_px(540) else 118
	var dialogue_height := minf(
		height * 0.34, maxf(hit + 2 * pad, UiScale.ui_px(76 if compact else lines_height))
	)
	var action_width := width
	if compact and host.facility_view.visible and host.facility_view.clerk.visible:
		var bust := host.facility_view.clerk.get_global_rect()
		var below := floorf(room.position.y + height - bust.position.y - bust.size.y * 0.51)
		if below >= hit + UiScale.ui_px(8):
			dialogue_height = minf(dialogue_height, below)
			var safe := DisplayLayout.control_safe_rect(get_viewport_rect().size)
			action_width = maxf(width, minf(UiScale.ui_px(660), safe.size.x - UiScale.ui_px(16)))
	var text_width := action_width - 2 * pad - 2 * roundf(hit * 2.7) - 3 * gap
	var sheet := Rect2(room.position, Vector2(width, height - dialogue_height - gap))
	var dialogue := Rect2(room.position.x, sheet.end.y + gap, action_width, dialogue_height)
	_panel.add_theme_stylebox_override(&"panel", ParchmentSkin.panel(_art, unit / 1.5))
	_dialog.add_theme_stylebox_override(&"panel", ParchmentSkin.panel(_art, unit / 1.5))
	_title_bar.add_theme_stylebox_override(&"panel", ParchmentSkin.rule(_art))
	_price_box.add_theme_stylebox_override(&"panel", ParchmentSkin.well(_art))
	FrameScrollController.dress_bar(_reading.get_v_scroll_bar(), _art)
	_place(_panel, sheet)
	_place(_dialog, dialogue)
	_fonts()
	var top := _header(sheet, pad, gap)
	var content := Rect2(sheet.position.x + pad, top, width - 2 * pad, sheet.end.y - pad - top)
	var stats_width := maxf(
		content.size.x * 0.45, _price.get_minimum_size().x + UiScale.ui_px(22) + 3 * gap
	)
	stats_width = minf(stats_width, content.size.x - 2 * hit - 3 * gap - _page.get_minimum_size().x)
	var stats := Rect2(content.end.x - stats_width, top, stats_width, content.size.y)
	_stats(stats, gap)
	content.end.x = stats.position.x - gap
	_picture_page(content, hit, gap)
	_answers(dialogue, pad, gap, hit, text_width)
	_card.queue_redraw()
	_rules.queue_redraw()


func _fonts() -> void:
	for label: Label in [_subtitle, _ready_note, _plate, _price_label]:
		_set_font(label, 13)
	for label: Label in _stat_labels:
		_set_font(label, 14)
	for label: Label in [_price, _intro, _question, _page] + _stat_values:
		_set_font(label, 15)
	if UiScale.is_compact():
		_set_font(_intro, 14)
		_set_font(_question, 14)
	_set_font(_name, 20)
	HdWidgets.dress_seal(_storm, _art)
	_storm.get_theme_stylebox(&"normal").content_margin_left = UiScale.ui_px(6)
	_storm.get_theme_stylebox(&"normal").content_margin_right = UiScale.ui_px(6)
	HdWidgets.dress_action(_yes, _art, &"brass", ParchmentSkin.type_px(16))
	HdWidgets.dress_action(_no, _art, &"ivory", ParchmentSkin.type_px(16))
	for arrow: Button in [_previous, _next]:
		HdWidgets.dress_action(arrow, _art, &"ivory", ParchmentSkin.type_px(18))


func _header(sheet: Rect2, pad: float, gap: float) -> float:
	var left := sheet.position.x + pad
	var right := sheet.end.x - pad
	var y := sheet.position.y + pad
	var h := _name.get_minimum_size().y
	_ready_note.text = _ready_text()
	for label: Label in [_name, _subtitle, _storm]:
		if not label.visible:
			continue
		var w := label.get_minimum_size().x
		_place(label, Rect2(left, y, w, h))
		left += w + gap
	if _ready_note.get_minimum_size().x > right - left:
		_ready_note.text = _two_lines(_ready_note.text)
	if _ready_note.get_minimum_size().x > right - left:
		left = sheet.position.x + pad
		y += h
	h = maxf(h, _ready_note.get_minimum_size().y)
	_place(_ready_note, Rect2(left, y, maxf(0, right - left), h))
	_place(
		_title_bar, Rect2(sheet.position.x + pad, y + h, sheet.size.x - 2 * pad, UiScale.ui_px(2))
	)
	return _title_bar.get_rect().end.y + gap


func _stats(area: Rect2, gap: float) -> void:
	var row := area.size.y / 5.25
	var icon := minf(row * 0.84, UiScale.ui_px(22))
	for i: int in STATS.size():
		var y := area.position.y + row * i
		var x := area.position.x
		_place(_stat_icons[i], Rect2(x, y + (row - icon) / 2, icon, icon))
		x += icon + gap
		var split := x + _stat_labels[i].get_minimum_size().x
		_place(_stat_labels[i], Rect2(x, y, split - x, row))
		_place(_stat_values[i], Rect2(split, y, area.end.x - split, row))
	var price := area.grow_side(SIDE_TOP, -row * 4)
	_place(_price_box, price)
	var label_width := _price_label.get_minimum_size().x
	var line := label_width + icon + 4 * gap + _price.get_minimum_size().x <= price.size.x
	if not line and price.size.y < _price.get_minimum_size().y * 2:
		_price_label.hide()
		line = true
		label_width = 0
	else:
		_price_label.show()
	var h := price.size.y if line else price.size.y / 2
	_place(
		_price_icon, Rect2(price.position.x + gap, price.position.y + (h - icon) / 2, icon, icon)
	)
	_place(_price_label, Rect2(price.position.x + icon + 2 * gap, price.position.y, label_width, h))
	var x := price.position.x + gap
	if line:
		x += icon + gap + (label_width + gap if _price_label.visible else 0)
	_price_icon.visible = not line or x + _price.get_minimum_size().x <= price.end.x - gap
	if not _price_icon.visible:
		x = price.position.x + gap
	_place(_price, Rect2(x, price.end.y - h, price.end.x - gap - x, h))


func _picture_page(area: Rect2, hit: float, gap: float) -> void:
	var center := area.get_center().x
	var height := maxf(1, minf(area.size.y - hit - gap, area.size.x * 9 / 16))
	var extent := Vector2(height * 16 / 9, height)
	var top := area.position.y + (area.size.y - hit - gap - height) / 2
	var picture := Rect2(Vector2(center - extent.x / 2, top), extent)
	_place(_picture, picture)
	_place(_card, picture.grow(1))
	var page := _page.get_minimum_size().x
	var y := area.end.y - hit
	_place(_page, Rect2(center - page / 2, y, page, hit))
	for arrow: Button in [_previous, _next]:
		var left := center - page / 2 - gap - hit if arrow == _previous else center + page / 2 + gap
		_place(arrow, Rect2(left, y, hit, hit))
		for pair: Array in ParchmentSkin.STATES:
			var state: StringName = pair[0]
			var surface := arrow.get_theme_stylebox(state) as HdSurface
			surface.inset_skin(Vector2.ONE * (hit - UiScale.ui_px(44)) * 0.5)


func _answers(area: Rect2, pad: float, gap: float, hit: float, text_width: float) -> void:
	var w := roundf(hit * 2.7)
	var y := area.get_center().y - hit / 2
	_place(_yes, Rect2(area.end.x - pad - w, y, w, hit))
	_place(_no, Rect2(_yes.position.x - gap - w, y, w, hit))
	var left := area.position.x + pad
	var inset := minf(pad, (area.size.y - hit) / 2)
	# 按两行介绍加一行提问保留字高，手机名牌同行，大屏名牌另占一行。
	var plate_height := _plate.get_minimum_size().y if _plate.visible else 0.0
	var needed := 2 * _intro.get_line_height() + _question.get_line_height()
	needed += _intro.get_theme_constant(&"line_spacing") + UiScale.ui_px(2)
	if not UiScale.is_compact():
		needed += ceili(plate_height)
	inset = clampf(floorf((area.size.y - needed) / 2), 0, inset)
	var top := area.position.y + inset
	_place(_plate, Rect2(left, top, _plate.get_minimum_size().x, plate_height))
	if _plate.visible and UiScale.is_compact() and text_width >= UiScale.ui_px(120):
		left += _plate.size.x + gap
		text_width -= _plate.size.x + gap
	else:
		top += plate_height
	_intro.visible = not _intro.text.is_empty()
	_question.visible = not _question.text.is_empty()
	_words.add_theme_constant_override(&"separation", UiScale.ui_px(2))
	_place(_reading, Rect2(left, top, text_width, area.end.y - inset - top))


## 在第一个逗号后断行（中文“，”或西文“, ”）；没有逗号原样返回。
static func _two_lines(text: String) -> String:
	for mark: String in ["，", ", "]:
		var at: int = text.find(mark)
		if at >= 0 and at + mark.length() < text.length():
			return (
				text.substr(0, at + mark.length()).strip_edges()
				+ "\n"
				+ text.substr(at + mark.length())
			)
	return text


## 二手船与新造的差别写在标题栏（RC-219）：本港能造写要等几天，造不了只写立刻到手；新造页不写。
func _ready_text() -> String:
	if _spec.stock_no <= 0:
		return ""
	if _spec.build_days < 0:
		return _text(TextRef.ui("shipyard.detail_used_now"))
	return _text(TextRef.ui("shipyard.detail_used_wait", [_spec.build_days]))


## 设施自己的名牌只随它的对话框出现；这里另画一块，文字取设施当前称呼。
## 设施名牌露出时只留它一块，免得两块叠在一起。它收起时要补上：刚打开时台词还在，随后才收。
func _sync_plate() -> void:
	var facility: FacilityView = host.facility_view if host != null else null
	if not is_instance_valid(facility):
		_plate.text = ""
		_plate.visible = false
		return
	if not facility.nameplate.visibility_changed.is_connected(_sync_plate):
		facility.nameplate.visibility_changed.connect(_sync_plate)
	_plate.text = facility.nameplate.text
	_plate.visible = not _plate.text.is_empty() and not facility.nameplate.is_visible_in_tree()


## 彩图外描 3 像素黄铜线；没有船图时画纸色空卡；线稿（方案 A）不铺底色、只描细线。
func _draw_card() -> void:
	var stroke := 1.0 if ShipArt.is_lineart(_picture.texture) else 2.0
	var inner := Rect2(Vector2.ZERO, _card.size).grow(-stroke * 0.5)
	if _picture.texture == null:
		_card.draw_rect(inner, CARD_FILL)
	_card.draw_rect(inner, BRASS, false, stroke)


func _draw_rules() -> void:
	for i: int in STATS.size() - 1:
		var y := _stat_labels[i].get_rect().end.y
		_rules.draw_line(
			Vector2(_stat_icons[i].position.x, y),
			Vector2(_price_box.get_rect().end.x, y),
			ParchmentSkin.LINE
		)


func _turn(value: int) -> void:
	if visible and host != null and _spec != null and _spec.pages > 1:
		_keep_no = get_viewport().gui_get_focus_owner() == _no
		host.submit(Choice.answer(value))


func _answer(value: int) -> void:
	if visible and host != null:
		host.submit(Choice.answer(value))


func _place(control: Control, rect: Rect2) -> void:
	control.custom_minimum_size = Vector2.ZERO
	control.position = rect.position.round()
	control.size = rect.size if control == _picture else rect.size.round()


func _set_font(control: Control, units: float) -> void:
	var pixels := ParchmentSkin.type_px(units)
	control.add_theme_font_size_override(&"font_size", pixels)
	control.set_meta(&"ui_logical_font", pixels / UiScale.factor)


func _label(color: Color, bold: bool = false) -> Label:
	var label: Label = Label.new()
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_font_override(&"font", UiSkinHd.font(bold))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


func _box() -> Panel:
	var box: Panel = Panel.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	return box


func _icon() -> TextureRect:
	var picture: TextureRect = TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(picture)
	return picture


func _arrow(glyph: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = glyph
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	add_child(button)
	return button


func _button(callback: Callable) -> Button:
	var button: Button = Button.new()
	button.theme_type_variation = &"HdFramedButton"
	button.clip_text = true
	button.add_theme_font_override(&"font", UiSkinHd.font())
	MenuFocus.follow_pointer(button)
	button.pressed.connect(callback)
	add_child(button)
	return button


func _text(ref: TextRef) -> String:
	if host != null:
		return host.label(ref)
	return String(ref.id)
