# 分船补给。数量编辑不改变底表尺寸，宽屏有空位时并排，底表只订阅报价。
class_name SupplyTableView
extends UiScreen

const ROOM_GAP := 16.0
const PRICE_INK := Color("ffdf99")
const ALERT_INK := Color("ffc4b0")
const PAPER_ALERT := Color("681409")
const ICONS: Dictionary[StringName, String] = {
	&"water": "icon.status.water",
	&"food": "icon.status.food",
	&"materials": "icon.status.durability",
	&"ammunition": "icon.status.cannon",
}

var _spec: SupplyTableSpec
var _art: ArtResolver
var _cells: Array[Button] = []
var _tabs: HdTabs
var _highlight: HdSurface
var _quick: Button
var _current: int = 0
var _ship_column: float
var _gap: float
var _cell_width: float
var _bar: float
var _pitch: float
var _offset: int = 0
## 正在等这张表作答（选格、页签、返回）；作答后表留着给数量卡垫底，但不再接点击。
var _live: bool = false
var _spent: Label
var _cash: Label
var _quote_box: SpinBox
var _draft_pad: HdEditableNumber.TouchNumberPad
var _quote_count: int = -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiScale.listen(_rebuild)
	hidden.connect(_unbind_quote)
	hide()


func present(menu: MenuSpec) -> bool:
	if not menu is SupplyTableSpec or HdMenuLayout.art == null:
		return false
	if host != null and not host.menu_requested.is_connected(_other_menu):
		host.menu_requested.connect(_other_menu)
	_unbind_quote()
	_spec = menu as SupplyTableSpec
	_art = HdMenuLayout.art
	_current = maxi(0, _spec.focus)
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_ENABLED
	_live = true
	show()
	_rebuild()
	return true


## 别的菜单来了（离开补给、设施根菜单）：表收起。
func _other_menu(menu: MenuSpec) -> void:
	if not menu is SupplyTableSpec:
		_live = false
		hide()


## 选了格或页签后留着（数量卡垫底、重画前不闪）；买不起一份时规则层要先说一句单价，表让开。
## 数量框作答（确认或取消）后照旧留着，规则层随即重问这张表。
func lingers(choice: Choice) -> bool:
	if not _live:
		if _quote_count >= 0:
			_unbind_quote()
			_show_cost()
		return true
	_live = false
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	var scroll := find_child("ShipScroll", true, false) as ScrollContainer
	_offset = scroll.scroll_vertical if scroll != null else 0
	if choice.cancelled:
		return false
	if choice.value >= 0 and choice.value < _spec.cells.size():
		_current = choice.value
	return not _short_of_money(choice.value)


## A3 码-04：选格后叠加数量卡，表垫在底下不收；页签与预设重问时也不闪。
func keeps_for(kind: StringName) -> bool:
	return kind in [&"number", &"menu"]


func _short_of_money(index: int) -> bool:
	if _spec == null or _spec.dumping or index < 0 or index >= _spec.cells.size():
		return false
	var cell: Dictionary = _spec.cells[index]
	var price: int = cell.get("price", 0)
	return price > 0 and IntOps.s32(_spec.money) < price


## RC-355（主导 11-22）：提示条照定稿帧 15 放右下角，不压面板左下角。
func hints_right() -> bool:
	return true


func covers_dialogue() -> bool:
	return true


func hides_dialogue() -> bool:
	return true


func spec() -> SupplyTableSpec:
	return _spec


func cells() -> Array[Button]:
	return _cells


func current() -> int:
	return _current


## 返回数量卡的宽度预算，最终位置由 make_room 根据立绘与余量决定。
static func beside(ui: GameUi) -> Rect2:
	var view: SupplyTableView = A3Screens.of(ui).supply_table
	if not is_instance_valid(view) or not view.visible:
		return Rect2()
	var safe := view._table_area()
	var width := minf(UiScale.ui_px(376), safe.size.x - UiScale.ui_px(16))
	return Rect2(safe.end.x - width - ROOM_GAP, safe.position.y, width, 0)


static func make_room(ui: GameUi, _card_left: float) -> void:
	var view := A3Screens.of(ui).supply_table
	if not is_instance_valid(view) or not view.visible:
		return
	view._bind_quote(ui._number)
	var area := view._table_area()
	var card := ui._panel
	var bench := view.get_node("Bench") as Control
	var at := area.get_center() - card.size * 0.5
	var clerk := ui.facility_view.clerk
	var portrait := (
		not UiScale.mobile_layout and is_instance_valid(clerk) and clerk.is_visible_in_tree()
	)
	if not portrait and bench.size.x + ROOM_GAP + card.size.x <= area.size.x:
		at.x = area.end.x - card.size.x
	else:
		# 保留底部报价可见，遮罩截获空白区域和滚轮。
		var shade := view.get_node_or_null("Shade") as ColorRect
		if shade == null:
			shade = ColorRect.new()
			shade.name = "Shade"
			shade.color = Color(0, 0, 0, 0.45)
			shade.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_ENABLED
			view.add_child(shade)
			shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		at.y = maxf(area.position.y, minf(at.y, view._spent.global_position.y - card.size.y))
	card.global_position = at.round()


func handle_input(event: InputEvent) -> bool:
	if not _live or _cells.is_empty():
		return false
	var kinds: int = HarborRules.KINDS.size()
	if _quick_input(event, kinds):
		return true
	var moves: Dictionary[StringName, int] = {
		&"app_left": -1, &"app_right": 1, &"app_up": -kinds, &"app_down": kinds
	}
	for action: StringName in moves:
		if GameInputActions.pressed(event, action, true):
			var next: int = _current + moves[action]
			var sideways: bool = absi(moves[action]) == 1
			var same_row: bool = IntOps.div_trunc(next, kinds) == IntOps.div_trunc(_current, kinds)
			if next >= 0 and next < _cells.size() and (not sideways or same_row):
				_focus(next)
			return true
	for action: StringName in [&"app_page_up", &"app_page_down"]:
		if GameInputActions.pressed(event, action, true):
			_toggle()
			return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		_pick(_current)
		return true
	return false


func _quick_input(event: InputEvent, kinds: int) -> bool:
	if is_instance_valid(_quick):
		if _quick.has_focus():
			if GameInputActions.pressed(event, &"app_up", true):
				_focus(_current)
				return true
			if (
				GameInputActions.pressed(event, &"app_confirm")
				and not event is InputEventMouseButton
			):
				_open_quick()
				return true
		elif (
			_current + kinds >= _cells.size() and GameInputActions.pressed(event, &"app_down", true)
		):
			_quick.grab_focus()
			return true
	return false


static func work_area(view: UiScreen, title: String, cancel: Callable) -> Rect2:
	var safe := DisplayLayout.control_safe_rect(view.size)
	var bar := view.host.facility_view.hd_bar
	var back := Button.new()
	back.name = "Back"
	back.text = "← " + view.host.label(TextRef.ui("common.back"))
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(cancel)
	view.add_child(back)
	back.position = safe.position
	back.size = Vector2(UiScale.ui_px(84), HdNumberInput.touch_side())
	if bar.is_visible_in_tree():
		bar.place_back(back, title)
	else:
		HdWidgets.dress_action(back, HdMenuLayout.art, &"wood", ParchmentSkin.type_px(15))
		inset(back, 32)
		var label := Label.new()
		label.name = "HdTitle"
		label.text = title
		ParchmentSkin.text(label, ParchmentSkin.CREAM, ParchmentSkin.type_px(20), true)
		view.add_child(label)
		label.position = back.position + Vector2(back.size.x + UiScale.ui_px(12), 0)
		label.size.y = back.size.y
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return available(view)


static func available(view: UiScreen) -> Rect2:
	var area := DisplayLayout.control_safe_rect(view.size)
	var top := area.position.y + HdNumberInput.touch_side()
	var bar := view.host.facility_view.hd_bar
	if bar.is_visible_in_tree():
		top = maxf(top, bar.get_global_rect().end.y + UiScale.ui_px(2))
	var bottom := 0 if UiScale.mobile_layout else UiScale.ui_px(60)
	var edge := maxf(ROOM_GAP, UiScale.ui_px(8))
	var room := area.grow_individual(-edge, area.position.y - top, -edge, -bottom)
	# 桌面和平板把工作台留在立绘头肩左边。数量浮层沿用同一可用区。
	var clerk := view.host.facility_view.clerk
	if not UiScale.is_compact() and is_instance_valid(clerk) and clerk.is_visible_in_tree():
		var portrait := clerk.get_global_rect()
		var limit := portrait.position.x + portrait.size.x * 0.30 - edge
		room.size.x = minf(room.size.x, maxf(UiScale.ui_px(520), limit - room.position.x))
	return room


func _table_area() -> Rect2:
	return available(self)


func _k() -> float:
	return UiScale.ui_unit() / 1.5


## 两张补给卡共用同一暗木带和分段钮，牌面内收不缩小触控区。
static func gradient(first: Color, last: Color, vertical: bool) -> HdSurface:
	var texture := GradientTexture2D.new()
	texture.gradient = Gradient.new()
	texture.gradient.colors = PackedColorArray([first, last])
	texture.fill_to = Vector2.DOWN if vertical else Vector2.RIGHT
	var style := HdSurface.new()
	style.grain = StyleBoxTexture.new()
	style.grain.texture = texture
	return style


static func band(node: Control) -> void:
	var style := gradient(Color("492d19"), Color("2b190e"), true)
	style.top = ParchmentSkin.GOLD
	style.bottom = Color("c59b50")
	node.draw.connect(func() -> void: node.draw_style_box(style, Rect2(Vector2.ZERO, node.size)))


static func segment(button: Button, art: ArtResolver, chosen: bool) -> void:
	HdWidgets.dress_action(button, art, &"brass" if chosen else &"wood", ParchmentSkin.type_px(15))
	inset(button, 36)


static func inset(button: Button, height: float) -> void:
	var pad := maxf(0, HdNumberInput.touch_side() - UiScale.ui_px(height)) * 0.5
	for pair: Array in ParchmentSkin.STATES:
		var key: StringName = pair[0]
		var plate := button.get_theme_stylebox(key) as HdSurface
		plate.inset_skin(Vector2(0, pad))


## 纸面上的选中数字需要不透明衬底，避免系统白字落在浅金色底纹上。
static func dress_selection(edit: LineEdit) -> void:
	edit.add_theme_color_override(&"selection_color", ParchmentSkin.HINT)
	edit.add_theme_color_override(&"font_selected_color", ParchmentSkin.CREAM)


static func resource_icon(art: ArtResolver, kind: StringName) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = UiSkinHd.texture(art, ICONS[kind])
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


static func scrolling(scroll: ScrollContainer, rows: Control, art: ArtResolver) -> int:
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var bar := scroll.get_v_scroll_bar()
	FrameScrollController.dress_bar(bar, art)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_right", UiScale.ui_px(8))
	scroll.add_child(margin)
	margin.add_child(rows)
	return ceili(bar.get_combined_minimum_size().x) + UiScale.ui_px(8)


func _rebuild() -> void:
	if not visible or _spec == null:
		return
	var k := _k()
	size = get_viewport_rect().size
	_cells.clear()
	_quick = null
	var bench := HdWorkbench.build(self, _art, "", k)
	var area := work_area(self, host.label(TextRef.ui("harbor.table.title")), _back)
	var width := floorf(minf(area.size.x, UiScale.ui_px(832)))
	var paper := ParchmentSkin.panel(_art, k)
	var compact := UiScale.is_compact()
	var pad := UiScale.ui_px(10 if compact else 16)
	paper.set_content_margin_all(pad)
	if compact:
		paper.content_margin_top = UiScale.ui_px(6)
		paper.content_margin_bottom = UiScale.ui_px(9)
	bench.add_theme_stylebox_override(&"panel", paper)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 0)
	bench.add_child(column)
	var scroll := ScrollContainer.new()
	scroll.name = "ShipScroll"
	scroll.follow_focus = true
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.add_theme_constant_override(&"separation", 0)
	var reserve := scrolling(scroll, rows, _art)
	var inner := width - 2 * pad - reserve
	var kinds := HarborRules.KINDS.size()
	var narrow := inner < UiScale.ui_px(620)
	var gap := UiScale.ui_px(5 if narrow else 9)
	_gap = gap / k
	_bar = floorf(maxf(UiScale.ui_px(108), inner * 0.165)) / k
	var remaining := inner - _bar * k - gap * (kinds + 1)
	_cell_width = floorf((remaining - maxf(UiScale.ui_px(136), inner * 0.245)) / kinds) / k
	_ship_column = remaining / k - kinds * _cell_width
	_highlight = gradient(Color("efae4488"), Color("ffe19845"), false)
	_highlight.marker = UiScale.ui_px(3)
	var head := _header(k)
	column.add_child(head)
	column.add_child(scroll)
	var foot := _footer(k)
	column.add_child(foot)
	var fixed := (
		head.get_combined_minimum_size().y
		+ foot.get_combined_minimum_size().y
		+ paper.get_minimum_size().y
	)
	# 给标题和汇总留足高度，再按完整船行分配剩余空间。
	_pitch = UiScale.ui_px(60)
	if compact:
		var count := 4 if area.size.y - fixed >= 4 * HdNumberInput.touch_side() else 3
		_pitch = clampf(
			floorf((area.size.y - fixed) / count), HdNumberInput.touch_side(), UiScale.ui_px(56)
		)
	for ship: Dictionary in _spec.ships:
		rows.add_child(_ship_row(ship, k))
	var shown := mini(rows.get_child_count(), maxi(1, floori((area.size.y - fixed) / _pitch)))
	scroll.custom_minimum_size.y = shown * _pitch
	bench.size = Vector2(width, fixed + shown * _pitch)
	bench.position = (area.get_center() - bench.size * 0.5).round()
	if not UiScale.mobile_layout:
		bench.position.x = area.position.x
	scroll.set_deferred("scroll_vertical", _offset)
	if _cells.is_empty():
		return
	if _live:
		_focus(clampi(_current, 0, _cells.size() - 1))
		scroll.ensure_control_visible.call_deferred(_cells[_current])
	else:
		for at: int in _cells.size():
			_dress(_cells[at], at == _current)
		if host._kind == &"number":
			make_room(host, 0)


func _line(
	parent: Control, text: String, points: int, color: Color, k: float, bold: bool = false
) -> Label:
	var label := HdWidgets.line(parent, text, points, color, k, bold)
	label.add_theme_font_size_override("font_size", ParchmentSkin.type_px(points / 1.5))
	return label


func _header(k: float) -> HBoxContainer:
	var head := HBoxContainer.new()
	head.name = "Header"
	head.custom_minimum_size.y = maxf(HdNumberInput.touch_side(), UiScale.ui_px(46))
	head.add_theme_constant_override(&"separation", roundi(_gap * k))
	band(head)
	var labels := PackedStringArray(
		[host.label(TextRef.ui("supply.load")), host.label(TextRef.ui("supply.dump"))]
	)
	_tabs = HdTabs.make(_art, labels, k, 1 if _spec.dumping else 0)
	_tabs.name = "Tabs"
	_tabs.custom_minimum_size.x = roundf(_ship_column * k)
	_tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	_tabs.add_theme_constant_override(&"separation", UiScale.ui_px(2))
	_tabs.changed.connect(func(_index: int) -> void: _toggle())
	for tab: Button in _tabs.tabs:
		tab.focus_mode = Control.FOCUS_NONE
		tab.custom_minimum_size = Vector2(
			minf(UiScale.ui_px(75), floorf(_ship_column * k * 0.45)), HdNumberInput.touch_side()
		)
		tab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		segment(tab, _art, tab.get_index() == _tabs.current)
	head.add_child(_tabs)
	for kind: StringName in HarborRules.KINDS:
		var box := VBoxContainer.new()
		box.name = "Head_" + String(kind)
		box.draw.connect(_dividers.bind(box, kind == HarborRules.KINDS.back()))
		box.custom_minimum_size.x = roundf(_cell_width * k)
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_theme_constant_override(&"separation", UiScale.ui_px(1))
		var top := HBoxContainer.new()
		top.alignment = BoxContainer.ALIGNMENT_CENTER
		top.add_theme_constant_override(&"separation", UiScale.ui_px(3))
		var icon := resource_icon(_art, kind)
		icon.custom_minimum_size = Vector2.ONE * UiScale.ui_px(17)
		top.add_child(icon)
		var title := _line(
			top, host.label(TextRef.ui("supply." + String(kind))), 22, ParchmentSkin.CREAM, k, true
		)
		title.custom_minimum_size.x = minf(
			_cell_width * k - UiScale.ui_px(20), 2.1 * title.get_theme_font_size("font_size")
		)
		TextFit.apply(title, TextFit.Mode.SHRINK)
		box.add_child(top)
		var first_uid: int = _spec.ships[0].get("uid", -1) if not _spec.ships.is_empty() else -1
		var price := _line(box, _price_text(kind), 18, PRICE_INK, k)
		price.name = "Price"
		price.visible = not _spec.dumping
		price.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var tag := HdSurface.new(Color("50331a"), Color("c39856"))
		tag.content_margin_left = UiScale.ui_px(5)
		tag.content_margin_right = tag.content_margin_left
		if (
			UiScale.mobile_layout
			and not _spec.ships.is_empty()
			and _short_of_money(_spec.cell_index(first_uid, kind))
		):
			tag.body.bg_color = Color("60261c")
			price.add_theme_color_override(&"font_color", ALERT_INK)
		price.add_theme_stylebox_override(&"normal", tag)
		head.add_child(box)
	if not _spec.dumping:
		_quick = Button.new()
		_quick.text = host.label(TextRef.ui("harbor.quick.open"))
		_quick.name = "QuickSupply"
		_quick.custom_minimum_size = Vector2(roundf(_bar * k), HdNumberInput.touch_side())
		_quick.pressed.connect(_open_quick)
		_quick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		HdWidgets.dress_action(_quick, _art, &"brass", ParchmentSkin.type_px(15))
		inset(_quick, 44)
		head.add_child(_quick)
	else:
		var space := _line(
			head, host.label(TextRef.ui("harbor.table.space")), 21, ParchmentSkin.CREAM, k, true
		)
		space.custom_minimum_size.x = roundf(_bar * k)
		space.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return head


func _dividers(column: Control, last: bool) -> void:
	var pad := UiScale.ui_px(6)
	var half_gap := roundf(_gap * _k() * 0.5)
	var rule := Rect2(-half_gap, pad, maxf(1, UiScale.ui_px(0.65)), column.size.y - 2 * pad)
	column.draw_rect(rule, Color("c3985699"))
	if last:
		rule.position.x = column.size.x + half_gap
		column.draw_rect(rule, Color("c3985699"))


## 单价取第一格同项（各船同价）；卸下不收钱，单价行留空；淡水写“免费”。
func _price_text(kind: StringName) -> String:
	if _spec.dumping:
		return ""
	for cell: Dictionary in _spec.cells:
		if cell.get("kind", &"") == kind:
			var price: int = cell.get("price", 0)
			if price <= 0:
				return host.label(TextRef.ui("harbor.table.free"))
			return host.label(TextRef.ui("harbor.table.price", [price]))
	return ""


func _ship_row(ship: Dictionary, k: float) -> HBoxContainer:
	var uid: int = ship.get("uid", -1)
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Ship%d" % uid
	row.custom_minimum_size.y = _pitch
	row.add_theme_constant_override(&"separation", roundi(_gap * k))
	row.draw.connect(_paint_row.bind(row))
	var who := HBoxContainer.new()
	who.custom_minimum_size.x = roundf(_ship_column * k)
	who.add_theme_constant_override(&"separation", UiScale.ui_px(5))
	who.add_child(Control.new())
	var crest := PanelContainer.new()
	crest.name = "Crest"
	crest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crest.add_theme_stylebox_override(&"panel", ParchmentSkin.well(_art))
	var picture := TextureRect.new()
	picture.name = "Picture"
	var type_id: int = ship.get("ship_type", -1)
	picture.texture = ShipArt.thumbnail(_art, type_id)
	if picture.texture == null:
		picture.texture = UiSkinHd.icon(_art, "info.ships")
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = (
		Vector2(28 if _ship_column * k < UiScale.ui_px(155) else 38, 32) * UiScale.ui_unit()
	)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	RosterBoard._ink(picture)
	crest.add_child(picture)
	who.add_child(crest)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", UiScale.ui_px(3))
	names.add_child(line)
	var title := _line(
		line, host.label(TextRef.ui("ship.name", [uid])), 23, ParchmentSkin.INK, k, true
	)
	title.name = "Name"
	title.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	title.custom_minimum_size.x = minf(
		(
			ceilf(
				(
					title
					. get_theme_font("font")
					. get_string_size(
						title.text,
						HORIZONTAL_ALIGNMENT_LEFT,
						-1,
						title.get_theme_font_size("font_size")
					)
					. x
				)
			)
			+ 1
		),
		(
			who.custom_minimum_size.x
			- picture.custom_minimum_size.x
			- UiScale.ui_px(45 if uid == _spec.ships[0].uid else 12)
		)
	)
	TextFit.apply(title, TextFit.Mode.SHRINK)
	if uid == _spec.ships[0].uid:
		var flag := _line(
			line, host.label(TextRef.ui("chart.legend.flagship")), 18, ParchmentSkin.CREAM, k, true
		)
		flag.name = "Flagship"
		flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var seal := HdSurface.new(Color("842e21"), ParchmentSkin.GOLD)
		seal.content_margin_left = UiScale.ui_px(3)
		seal.content_margin_right = seal.content_margin_left
		flag.add_theme_stylebox_override("normal", seal)
	var type_name: Variant = ship.get("type_name")
	if type_name is TextRef:
		var ref: TextRef = type_name
		var sub := _line(names, host.label(ref), 19, ParchmentSkin.HINT, k)
		sub.name = "Type"
		TextFit.apply(sub, TextFit.Mode.SHRINK)
	who.add_child(names)
	row.add_child(who)
	for kind: StringName in HarborRules.KINDS:
		row.add_child(_cell(_spec.cell_index(uid, kind), k))
	row.add_child(_space(ship, k))
	return row


func _paint_row(row: Control) -> void:
	var rect := Rect2(Vector2.ZERO, row.size)
	if row.get_index() == IntOps.div_trunc(_current, HarborRules.KINDS.size()):
		row.draw_style_box(_highlight, rect)
	elif row.get_index() % 2:
		row.draw_rect(rect, Color("81511914"))
	row.draw_line(Vector2(0, row.size.y - 1), row.size - Vector2.DOWN, Color("87562360"), 1)


func _cell(index: int, k: float) -> Control:
	var holder: CenterContainer = CenterContainer.new()
	holder.custom_minimum_size.x = roundf(_cell_width * k)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if index < 0:
		return holder
	var cell: Dictionary = _spec.cells[index]
	var button: Button = Button.new()
	button.name = "Cell%d" % index
	var stock: int = cell.get("stock_units", 0)
	button.text = DisplayFormat.money(stock)
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = Vector2(roundf(_cell_width * k), UiScale.ui_px(44))
	if UiScale.mobile_layout:
		button.custom_minimum_size = button.custom_minimum_size.max(
			Vector2.ONE * HdNumberInput.touch_side()
		)
	button.add_theme_font_override(&"font", UiSkinHd.font(true))
	button.add_theme_font_size_override(&"font_size", TextFit.font_size(28, k))
	for state: StringName in [
		&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"
	]:
		button.add_theme_color_override(state, ParchmentSkin.INK)
	button.pressed.connect(_pick.bind(index))
	button.mouse_entered.connect(
		func() -> void:
			if _live and not UiScale.mobile_layout:
				_focus(index)
	)
	holder.add_child(button)
	_cells.append(button)
	button.set_meta(&"cell", index)
	return holder


## 行尾舱位条（已用／容量）与数字。
func _space(ship: Dictionary, k: float) -> PanelContainer:
	var used: int = ship.get("used", 0)
	var capacity: int = ship.get("capacity", 0)
	var frame := PanelContainer.new()
	frame.name = "Space"
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.custom_minimum_size.x = roundf(_bar * k)
	var style := ParchmentSkin.well(_art)
	style.set_content_margin_all(UiScale.ui_px(5))
	frame.add_theme_stylebox_override(&"panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", UiScale.ui_px(3))
	frame.add_child(box)
	var line := HBoxContainer.new()
	box.add_child(line)
	var caption := _line(
		line, host.label(TextRef.ui("harbor.table.space")), 18, ParchmentSkin.HINT, k
	)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var numbers := _line(
		line,
		"%s/%s" % [DisplayFormat.money(used), DisplayFormat.money(capacity)],
		20,
		ParchmentSkin.INK,
		k,
		true
	)
	numbers.name = "SpaceText"
	numbers.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	numbers.size_flags_stretch_ratio = 2.2
	numbers.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	TextFit.apply(numbers, TextFit.Mode.SHRINK)
	var track := Panel.new()
	track.name = "Bar"
	track.custom_minimum_size.y = UiScale.ui_px(6)
	track.add_theme_stylebox_override(&"panel", HdSurface.new(Color("c4a16b"), ParchmentSkin.HINT))
	box.add_child(track)
	var fill := Panel.new()
	fill.name = "Fill"
	fill.add_theme_stylebox_override(&"panel", HdSurface.new(Color("cb7424"), Color("86411c")))
	track.add_child(fill)
	fill.anchor_right = clampf(float(used) / capacity, 0, 1) if capacity > 0 else 0.0
	fill.anchor_bottom = 1
	fill.visible = fill.anchor_right > 0
	return frame


func _footer(k: float) -> HBoxContainer:
	var foot := HBoxContainer.new()
	foot.name = "Footer"
	foot.custom_minimum_size.y = UiScale.ui_px(24 if UiScale.is_compact() else 32)
	foot.add_theme_constant_override(&"separation", UiScale.ui_px(6))
	var count := host.label(TextRef.ui("harbor.quick.fleet", [_spec.ships.size()]))
	var fleet := _line(foot, count + "  ·", 20, ParchmentSkin.HINT, k)
	var margin := HdSurface.new()
	margin.content_margin_left = UiScale.ui_px(6)
	fleet.add_theme_stylebox_override("normal", margin)
	_spent = _line(foot, "", 20, ParchmentSkin.INK, k, true)
	_spent.name = "Spent"
	_cash = _line(
		foot,
		host.label(TextRef.ui("harbor.table.cash", [DisplayFormat.purse(_spec.money)])),
		20,
		ParchmentSkin.INK,
		k,
		true
	)
	_cash.name = "Cash"
	var right := HdSurface.new()
	right.content_margin_right = UiScale.ui_px(6)
	_cash.add_theme_stylebox_override("normal", right)
	_cash.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cash.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_show_cost()
	return foot


func _bind_quote(box: SpinBox) -> void:
	# 作答后表和旧数量框仍在树上，缩窗也会重排。只接当前尚未作答的数量题。
	if _live or _spec.dumping or not host.active or host._kind != &"number":
		return
	if not is_instance_valid(box) or box != host._number or box == _quote_box:
		return
	if _current < 0 or _current >= _spec.cells.size():
		return
	_unbind_quote()
	_quote_box = box
	box.value_changed.connect(_quote_value)
	box.child_entered_tree.connect(_quote_pad)
	box.tree_exiting.connect(_unbind_quote)
	_quote_value(box.value)


func _unbind_quote() -> void:
	_unbind_pad()
	if is_instance_valid(_quote_box):
		_quote_box.value_changed.disconnect(_quote_value)
		_quote_box.child_entered_tree.disconnect(_quote_pad)
		_quote_box.tree_exiting.disconnect(_unbind_quote)
	_quote_box = null
	_quote_count = -1


func _quote_pad(child: Node) -> void:
	var pad := child as HdEditableNumber.TouchNumberPad
	if pad == null or pad == _draft_pad:
		return
	_unbind_pad()
	_draft_pad = pad
	pad.draft_changed.connect(_quote_draft)
	pad.popup_hide.connect(_restore_quote)


func _unbind_pad() -> void:
	if is_instance_valid(_draft_pad):
		_draft_pad.draft_changed.disconnect(_quote_draft)
		_draft_pad.popup_hide.disconnect(_restore_quote)
	_draft_pad = null


func _restore_quote() -> void:
	_unbind_pad()
	if is_instance_valid(_quote_box):
		_quote_value(_quote_box.value)


func _quote_value(value: float) -> void:
	if not is_instance_valid(_quote_box):
		return
	_quote_draft(str(_quote_box.get_meta(&"dirty_text", roundi(value))))


func _quote_draft(raw: String) -> void:
	if not is_instance_valid(_quote_box) or _live:
		return
	var parsed := HdEditableNumber.parse_text(raw)
	var typed: int = parsed["value"]
	_quote_count = maxi(0, typed) if parsed["valid"] else roundi(_quote_box.value)
	_show_cost()


func _show_cost() -> void:
	var warning := false
	if _quote_count >= 0:
		var price: int = _spec.cells[_current].get("price", 0)
		var cost := maxi(0, price) * _quote_count
		warning = cost > 0 and cost > IntOps.s32(_spec.money)
		_spent.text = (
			host.label(TextRef.ui("trade.total"))
			+ " "
			+ host.label(TextRef.ui("harbor.quick.gold", [cost]))
		)
	else:
		_spent.text = host.label(TextRef.ui("harbor.table.spent", [_spec.spent]))
	TextFit.refresh(_spent)
	for line: Label in [_spent, _cash]:
		line.add_theme_color_override(&"font_color", PAPER_ALERT if warning else ParchmentSkin.INK)


func _back() -> void:
	if _live and host != null and host.active:
		host.cancel()


## 高度由容器统一分配；数量格宽度跟表头对齐。
func _focus(index: int) -> void:
	if index < 0 or index >= _cells.size():
		return
	_current = index
	for at: int in _cells.size():
		_dress(_cells[at], at == index)
	_cells[index].grab_focus()


## 选中格金框，其余细墨框（定稿帧 15）。
func _dress(button: Button, chosen: bool) -> void:
	if button.has_meta(&"chosen") and button.get_meta(&"chosen") == chosen:
		return
	button.set_meta(&"chosen", chosen)
	HdWidgets.dress_row(button, _art, chosen)
	button.get_parent_control().get_parent_control().queue_redraw()
	for pair: Array in ParchmentSkin.STATES:
		var key: StringName = pair[0]
		var plate := button.get_theme_stylebox(key) as HdSurface
		plate.marker = 0
		plate.inset_skin(Vector2(0, UiScale.ui_px(4)))
		if key != &"focus" and chosen:
			plate.body.bg_color = Color("ffda86")
			plate.body.border_color = ParchmentSkin.INK
			plate.body.set_border_width_all(UiScale.ui_px(1))


func _pick(index: int) -> void:
	if not _live or host == null or not host.active:
		return
	if index < 0 or index >= _spec.cells.size():
		return
	_current = index
	host.submit(Choice.answer(index))


func _open_quick() -> void:
	if not _live or host == null or not host.active:
		return
	host.submit(Choice.answer(SupplyTableSpec.QUICK))


func _toggle() -> void:
	if not _live or host == null or not host.active:
		return
	host.submit(Choice.answer(SupplyTableSpec.TOGGLE))
