# 情报查询（05、06）、交易所行情（23）、登陆分货（24）。
# 左右两栏只有当前流程所问的一栏能提交。返回不跳过会计发言、货物选择、数量或丢弃确认。
class_name HdLedgerView
extends UiScreen

## 两个设施名单只预览当前已开放的发现物，确认后仍回原流程讲述或报告。
const DISCOVERY_ACTIONS: Dictionary[StringName, String] = {
	&"pub.waitress.story": "ledger.tell", &"world.discovery.report": "world.report"
}
const TITLES: Dictionary[StringName, String] = {
	LedgerSpec.DISCOVERIES: "ledger.discovery",
	LedgerSpec.GOODS: "ledger.goods",
	LedgerSpec.MARKET: "ledger.market",
	LedgerSpec.SHIPS: "ledger.cargo",
	LedgerSpec.ITEMS: "ledger.cargo",
}
const CELL_FONT: int = 30

var _discovery_action: String
var _art: ArtResolver
var _sheet: LedgerSpec
var _detail: MenuSpec
var _quantity_only: bool
var _current: int
var _rows: Array[Button] = []
var _back: Button
var _list: ScrollContainer
var _right: Control
var _reading: ScrollContainer
var _note: Label
var _k: float
var _list_top: int = 0
var _pinned_bottom: bool = false
var _last_sheet_id: StringName = &""
var _kept_top: bool = false
var _ensure_visible: bool = true
var _ensure_after_restore: bool = false


## 继续复用右页图文、徽章和业务取值，仅在账册宿主替换正文滚动方式。
class ReadingPage:
	extends HdLedgerDetail

	func _paragraph(text: String, box: Rect2, _font: int) -> void:
		scroll = ScrollContainer.new()
		scroll.name = "DetailScroll"
		scroll.position = box.position * _k
		scroll.size = box.size * _k
		_parent.add_child(scroll)
		var column := VBoxContainer.new()
		scroll.add_child(column)
		var label := HdWidgets.line(column, text, 28, ParchmentSkin.INK, _k)
		label.name = "Description"
		label.add_theme_font_size_override(&"font_size", ParchmentSkin.type_px(15))
		TextFit.apply(label, TextFit.Mode.WRAP)
		HdPickList.dress_scroll(scroll, column, _art)


func _ready() -> void:
	name = "Ledger"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	UiScale.listen(_rescale)
	hide()


func _exit_tree() -> void:
	UiScale.unlisten(_rescale)


func _rescale() -> void:
	if not visible or _sheet == null:
		return
	var active_scroll: ScrollContainer = (
		_list if is_instance_valid(_list) else find_child("Choices", true, false) as ScrollContainer
	)
	_capture_scroll(active_scroll)
	_ensure_visible = false
	_ensure_after_restore = true
	_rebuild()


func _capture_scroll(scroll: ScrollContainer) -> void:
	if not is_instance_valid(scroll):
		_pinned_bottom = false
		return
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	_list_top = scroll.scroll_vertical
	_pinned_bottom = (
		bar.max_value > bar.page + 0.5 and bar.value + bar.page >= bar.max_value - 1.0
	)


func covers_dialogue() -> bool:
	return true


func hides_dialogue() -> bool:
	return true


func owns_hints() -> bool:
	return true


func rows() -> Array[Button]:
	return _rows


func back_button() -> Button:
	return _back


func current() -> int:
	return _current


func present(menu: MenuSpec) -> bool:
	var sheet: LedgerSpec = menu as LedgerSpec
	_discovery_action = DISCOVERY_ACTIONS.get(menu.id, "ledger.read")
	if menu.id in DISCOVERY_ACTIONS:
		sheet = LedgerSpec.new(LedgerSpec.DISCOVERIES, menu.options)
		sheet.initial_focus = menu.initial_focus
	if sheet == null:
		sheet = menu.context.get("ledger")
	if HdMenuLayout.art == null or sheet == null or not TITLES.has(sheet.id):
		return false
	var keep: bool = (_kept_top or visible) and sheet.id == _last_sheet_id
	_kept_top = false
	if visible and is_instance_valid(_list) and sheet.id == _last_sheet_id:
		_capture_scroll(_list)
	if not keep:
		_list_top = 0
		_pinned_bottom = false
		_ensure_visible = true
		_ensure_after_restore = false
	_last_sheet_id = sheet.id
	_sheet = sheet
	_detail = menu if menu.context.has("ledger") else null
	_art = HdMenuLayout.art
	var book: bool = _preview_book()
	_current = -1 if book else 0
	var value: int = menu.context.get("ledger_value", sheet.initial_focus)
	for i: int in sheet.options.size():
		if book and not sheet.options[i].enabled:
			continue
		if _current < 0:
			_current = i
		if sheet.options[i].value == value:
			_current = i
			break
	show()
	_rebuild()
	return true


func handle_input(event: InputEvent) -> bool:
	if event is InputEventMouse:
		return false
	if GameInputActions.pressed(event, &"app_confirm"):
		if _detail != null:
			host.submit(Choice.answer(0))
		elif _current >= 0 and not _rows.is_empty():
			_pick(_current)
		return true
	for action: StringName in [
		&"app_up", &"app_down", &"app_page_up", &"app_page_down", &"app_left", &"app_right"
	]:
		if not GameInputActions.pressed(event, action, true):
			continue
		var step: int = -1 if action in [&"app_up", &"app_page_up", &"app_left"] else 1
		var arrow: bool = action in [&"app_up", &"app_down"]
		if arrow and _detail == null and not _rows.is_empty() and _current >= 0:
			var index: int = clampi(_current + step, 0, _rows.size() - 1)
			if _preview_book():
				while index >= 0 and index < _rows.size() and _rows[index].disabled:
					index += step
			if index >= 0 and index < _rows.size():
				_focus(index)
		elif is_instance_valid(_reading):
			_reading.scroll_vertical += step * roundi(_reading.size.y * (0.25 if arrow else 0.9))
		return true
	return false


func select_value(value: int) -> void:
	for i: int in _sheet.options.size():
		if _sheet.options[i].value == value:
			_pick(i)
			return


func _pick(i: int) -> void:
	if not visible or _detail != null:
		return
	var option: MenuOption = _sheet.options[i]
	if option.enabled:
		if _quantity_only:
			_focus(i)
			return
		_capture_scroll(_list)
		_kept_top = true
		_ensure_visible = false
		_ensure_after_restore = false
		_current = i
		host.submit(Choice.answer(option.value))


func lingers(choice: Choice) -> bool:
	if choice.cancelled:
		if choice.return_menu != _last_sheet_id:
			_kept_top = false
			_list_top = 0
			_pinned_bottom = false
			_ensure_after_restore = false
	return false


func _word(key: String) -> String:
	return host.label(TextRef.ui(key))


func _preview_book() -> bool:
	return _sheet.id in [LedgerSpec.MARKET, LedgerSpec.GOODS]


func _rebuild() -> void:
	if not visible or _sheet == null:
		return
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_rows.clear()
	_list = null
	_note = null
	_reading = null
	var safe: Rect2 = DisplayLayout.control_safe_rect(get_viewport_rect().size)
	var split := _sheet.id in [LedgerSpec.DISCOVERIES, LedgerSpec.GOODS]
	var room := safe.size * 0.88
	if not UiScale.mobile_layout:
		room.y = minf(room.y, safe.size.y - UiScale.ui_px(128))
	var size_px := room.min(Vector2(UiScale.ui_px(960), UiScale.ui_px(536))).floor()
	_k = minf(UiScale.ui_unit() / 1.5, minf(size_px.x / 1400, size_px.y / 732))
	var w := size_px.x / _k
	var h := size_px.y / _k
	var pad := UiScale.ui_px(12 if UiScale.is_compact() else 20) / _k
	var left := floorf(w * (0.37 if split else 0.34))
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.45)
	shade.size = get_viewport_rect().size
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var body := Control.new()
	body.name = "LedgerPaper"
	body.position = (safe.get_center() - size_px * 0.5).round()
	body.size = size_px
	add_child(body)
	_panel(body, Rect2(0, 0, w, h))
	_back = Button.new()
	_back.name = "LedgerBack"
	_back.focus_mode = Control.FOCUS_NONE
	_back.text = _word("hero_intro.continue" if _detail is InfoCardSpec else "common.back")
	body.add_child(_back)
	HdWidgets.dress_close(_back, _art)
	var side := maxf(_back.custom_minimum_size.x, ceili(48 * UiScale.device_factor))
	_back.size = Vector2.ONE * side
	_back.position = Vector2(size_px.x - pad * _k - side, pad * _k)
	if _detail is InfoCardSpec:
		_back.pressed.connect(host.submit.bind(Choice.answer(0)))
	else:
		_back.pressed.connect(host.cancel)
	var title := HdWidgets.line(body, _word(TITLES[_sheet.id]), 38, ParchmentSkin.HEADING, _k, true)
	title.name = "HdTitle"
	title.add_theme_font_size_override(&"font_size", ParchmentSkin.type_px(20))
	_place(title, Rect2(pad, pad, left - 2 * pad, side / _k))
	var rule := Panel.new()
	body.add_child(rule)
	rule.add_theme_stylebox_override(&"panel", ParchmentSkin.rule(_art))
	var top := pad + side / _k + UiScale.ui_px(4) / _k
	_place(rule, Rect2(pad, top, w - pad * 2, UiScale.ui_px(2) / _k))
	top += UiScale.ui_px(6) / _k
	_right = Control.new()
	_right.name = "Details"
	body.add_child(_right)
	_place(_right, Rect2(left + pad, top, w - left - 2 * pad, h - top - pad))
	if not split:
		var note_box := Rect2(left, pad, w - left - side / _k - 2 * pad, side / _k)
		_note = HdLedgerDetail.line(body, "", note_box, 28, _k, false, ParchmentSkin.NOTE)
		_note.name = "Statement"
	_choices(body, Rect2(pad, top, left - pad, h - top - pad))
	_render()
	_hints(safe)


func _place(node: Control, box: Rect2) -> void:
	node.position = (box.position * _k).round()
	node.size = (box.size * _k).round()


func _panel(parent: Control, box: Rect2) -> void:
	var paper: Panel = Panel.new()
	paper.add_theme_stylebox_override(&"panel", ParchmentSkin.panel(_art, _k))
	parent.add_child(paper)
	_place(paper, box)


func _choices(parent: Control, area: Rect2) -> void:
	var choosing_goods: bool = _sheet.id == LedgerSpec.ITEMS
	var options: Array[MenuOption] = _sheet.ships if choosing_goods else _sheet.options
	var locked: bool = choosing_goods or _detail != null
	var height := maxf(UiScale.target(), ceili(48 * UiScale.ui_unit())) / _k
	var gap := UiScale.ui_px(4) / _k
	var reserve := _reserve(area.size.y, height, gap, options.size())
	var scroll: ScrollContainer = _scroll(parent, area, "Choices")
	var column: VBoxContainer = _column(scroll, gap)
	var chosen: Button
	for i: int in options.size():
		var option: MenuOption = options[i]
		var row: Button = _row(column, height, -1 if locked else i)
		var active: bool = option.value == _sheet.selected_ship if choosing_goods else i == _current
		if locked and not active and option.enabled:
			# 副栏点击只申请换选，选择权仍在原父流程。
			var parent_id: StringName = LedgerSpec.SHIPS if choosing_goods else _sheet.id
			row.mouse_filter = Control.MOUSE_FILTER_PASS
			row.pressed.connect(
				func() -> void:
					_capture_scroll(scroll)
					_kept_top = true
					_ensure_visible = false
					_ensure_after_restore = false
					host.navigation.select_parent(parent_id, option.value)
			)
		if _preview_book() and not option.enabled:
			row.disabled = true
			row.modulate.a = 0.5
		_style(row, active, locked and active)
		if active:
			chosen = row
		_option(row, option, area.size.x - reserve, height, active and locked)
	_fit_scroll(scroll, column)
	var restore_check: bool = _ensure_after_restore
	_ensure_after_restore = false
	if not locked:
		_list = scroll
		if _ensure_visible and chosen != null:
			scroll.ensure_control_visible.call_deferred(chosen)
		elif _pinned_bottom or _list_top > 0 or restore_check:
			scroll.scroll_vertical = _list_top
			_restore_list_scroll.call_deferred(
				scroll, chosen, _list_top, _pinned_bottom, restore_check
			)
		_ensure_visible = false
	elif _pinned_bottom or _list_top > 0 or restore_check:
		scroll.scroll_vertical = _list_top
		_restore_list_scroll.call_deferred(scroll, chosen, _list_top, _pinned_bottom, restore_check)
	elif chosen != null:
		scroll.ensure_control_visible.call_deferred(chosen)


func _restore_list_scroll(
	scroll: ScrollContainer,
	chosen: Control,
	target_top: int,
	pin_bottom: bool,
	ensure_in_view: bool
) -> void:
	if not is_instance_valid(scroll):
		return
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	var max_scroll: int = maxi(0, roundi(bar.max_value - bar.page))
	scroll.scroll_vertical = max_scroll if pin_bottom else clampi(target_top, 0, max_scroll)
	if ensure_in_view and is_instance_valid(chosen):
		var top: float = float(scroll.scroll_vertical)
		var bottom: float = top + scroll.size.y
		var row_top: float = chosen.position.y
		var row_bottom: float = row_top + chosen.size.y
		if row_top < top - 0.5 or row_bottom > bottom + 0.5:
			scroll.ensure_control_visible(chosen)


func _option(row: Button, option: MenuOption, width: float, height: float, bold: bool) -> void:
	var id: int = option.value
	var texture: Texture2D
	var label: TextRef = option.label
	var icon_width: float = minf(70, height - 18)
	var reserve: float = 16
	match _sheet.id:
		LedgerSpec.GOODS:
			texture = UiSkinHd.goods_icon(_art, id)
			label = _sheet.goods_names[id]
			reserve = 110
			var count: String = str(_sheet.quantities[id])
			var pos: Rect2 = Rect2(width - reserve, 0, reserve - 24, height)
			var qty: Label = HdLedgerDetail.line(row, count, pos, CELL_FONT, _k, true)
			qty.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		LedgerSpec.DISCOVERIES:
			texture = HdLedgerDetail.square(_art, id)
		LedgerSpec.MARKET:
			texture = UiSkinHd.icon(_art, "goods_category.%d" % id)
		_:
			var type: int = _sheet.ship_types.get(id, -1)
			var key: StringName = StringName("original:ship_type:%d:card" % type)
			texture = (
				_art.resolve(key, &"shared") as Texture2D
				if FacilityView.indexed(_art, key)
				else ShipArt.thumbnail(_art, type)
			)
			icon_width = minf(138, width * 0.29)
	var box: Rect2 = Rect2(32, 10, icon_width, height - 20)
	HdLedgerDetail.icon(row, texture, box, _k)
	var x: float = box.end.x + 16
	var words: String = host.label(label)
	var name_label: Label = HdLedgerDetail.line(
		row, words, Rect2(x, 0, width - x - reserve, height), CELL_FONT, _k, bold
	)
	name_label.name = "Name"
	name_label.add_theme_font_size_override(&"font_size", ParchmentSkin.type_px(15))
	row.tooltip_text = words


func _scroll(parent: Control, area: Rect2, node_name: String) -> ScrollContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = node_name
	parent.add_child(scroll)
	_place(scroll, area)
	return scroll


func _reserve(height: float, row: float, gap: float, count: int) -> float:
	if (row + gap) * count - gap <= height:
		return 0
	var bar := ceili(7 * UiScale.device_factor) if UiScale.mobile_layout else UiScale.ui_px(14)
	return (bar + UiScale.ui_px(ParchmentSkin.GUTTER)) / _k


func _fit_scroll(scroll: ScrollContainer, column: VBoxContainer) -> void:
	scroll.size.y = HdPickList.whole_rows(column, scroll.size.y)
	HdPickList.dress_scroll(scroll, column, _art)


func _column(scroll: ScrollContainer, gap: float) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override(&"separation", roundi(gap * _k))
	scroll.add_child(box)
	return box


func _row(parent: Control, height: float, i: int) -> Button:
	var row: Button = Button.new()
	row.custom_minimum_size.y = roundf(height * _k)
	row.focus_mode = Control.FOCUS_NONE
	parent.add_child(row)
	if i >= 0:
		row.name = "Option%d" % i
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		row.set_meta(&"option", _sheet.options[i])
		row.disabled = not _sheet.options[i].enabled
		row.pressed.connect(_pick.bind(i))
		_rows.append(row)
	else:
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return row


func _style(row: Button, selected: bool, locked: bool = false) -> void:
	HdWidgets.dress_row(row, _art, selected)
	if locked:
		row.add_theme_stylebox_override(&"hover", row.get_theme_stylebox(&"normal"))


func _focus(index: int) -> void:
	if _current != index:
		_style(_rows[_current], false)
		_current = index
		_style(_rows[index], true)
		host.ui_sound.emit(&"move")
		if _sheet.id != LedgerSpec.ITEMS:
			_render()
		else:
			_note.text = host.label(_sheet.options[index].label)
			TextFit.refresh(_note)
	_ensure_visible = true
	_list.ensure_control_visible(_rows[index])


func _render() -> void:
	for child: Node in _right.get_children():
		_right.remove_child(child)
		child.queue_free()
	_reading = null
	_quantity_only = false
	if _current < 0 or _sheet.options.is_empty():
		return
	var option: MenuOption = _sheet.options[_current]
	var panel: InfoPanelSpec = _detail as InfoPanelSpec
	if _sheet.id in [LedgerSpec.DISCOVERIES, LedgerSpec.GOODS]:
		var card: HdLedgerDetail = ReadingPage.new(host, _right, _k)
		if _sheet.id == LedgerSpec.GOODS:
			if _preview_book() and panel == null:
				if _sheet.preview.is_valid():
					panel = _sheet.preview.call(option.value)
				_quantity_only = panel == null
			card.advice(
				_sheet.goods_names[option.value],
				option.value,
				panel,
				_sheet.quantities[option.value]
			)
		else:
			card.discovery(option, panel, _discovery_action)
			var read: Button = _right.get_node_or_null(^"Read") as Button
			if read != null:
				HdWidgets.dress_action(read, _art, &"brass", ParchmentSkin.type_px(16))
				var h := maxi(UiScale.ui_px(44), ceili(UiScale.target()))
				var w := ParchmentSkin.action_width(read, h, Vector2(2.8, 3.8))
				read.custom_minimum_size = Vector2(w, h)
				read.reset_size()
				read.position = Vector2((_right.size.x - w) * 0.5, _right.size.y - h).round()
		_reading = card.scroll
		return
	var market: bool = _sheet.id == LedgerSpec.MARKET
	var lines: Array[LedgerSpec.Line] = []
	_note.text = ""
	if market:
		var page: LedgerSpec
		if _sheet.statement != null and option.value == _sheet.initial_focus:
			page = _sheet
		elif _preview_book() and _sheet.preview.is_valid():
			page = _sheet.preview.call(option.value)
		elif _preview_book() and _sheet.initial_focus < 0 and _current == 0:
			# 仅附首屏数据的只读清单没有显式焦点。
			page = _sheet
		if page != null and page.statement != null:
			lines = page.quotes
			_note.text = host.label(page.statement).strip_edges()
	else:
		var uid: int = _sheet.selected_ship if _sheet.id == LedgerSpec.ITEMS else option.value
		var manifest: Array = _sheet.manifests.get(uid, [])
		lines.assign(manifest)
		_note.text = host.label(option.label)
	TextFit.refresh(_note)
	_table(lines, market)


func _table(lines: Array[LedgerSpec.Line], market: bool) -> void:
	var extent: Vector2 = _right.size / _k
	var first: String = _word("ledger.asking" if market else "ledger.aboard")
	var second: String = _word("ledger.paying" if market else "ledger.pending")
	var title: String = _word("market.header.goods" if market else "fleet.cargo.goods")
	var height := maxf(UiScale.ui_px(44), UiScale.target()) / _k
	var cell_width := extent.x - _reserve(extent.y - 92, height, 0, lines.size())
	_cells(_right, cell_width, 76, title, first, second, true)
	_place(HdWidgets.rule(_right, _art, _k), Rect2(0, 80, extent.x, 4))
	if lines.is_empty():
		var key: String = "ledger.quote" if _note.text.is_empty() else "ledger.empty"
		var area: Rect2 = Rect2(0, 114, extent.x, 64)
		HdLedgerDetail.line(_right, _word(key), area, 30, _k, false, ParchmentSkin.MUTED)
		return
	var region: Rect2 = Rect2(0, 92, extent.x, extent.y - 92)
	_reading = _scroll(_right, region, "Table")
	var column: VBoxContainer = _column(_reading, 0)
	var choose: bool = _sheet.id == LedgerSpec.ITEMS
	for index: int in lines.size():
		var item: LedgerSpec.Line = lines[index]
		var row: Button = _row(column, height, index if choose else -1)
		_style(row, choose and _current == index, not choose)
		var texture: Texture2D = (
			UiSkinHd.goods_icon(_art, item.goods_id)
			if item.icon_kind == &"goods"
			else UiSkinHd.texture(_art, LootDeskView.SUPPLY_ICONS[item.icon_kind])
		)
		var edge: float = minf(58, height - 10)
		HdLedgerDetail.icon(row, texture, Rect2(30, (height - edge) / 2, edge, edge), _k)
		var a: String = str(item.first)
		var b: String = str(item.second)
		if market:
			a = "—" if item.first < 0 else host.label(TextRef.ui("ledger.price", [item.first]))
			b = host.label(TextRef.ui("ledger.price", [item.second]))
		_cells(row, cell_width, height, host.label(item.label), a, b, false)
	_fit_scroll(_reading, column)
	if choose:
		_list = _reading
		_list.ensure_control_visible.call_deferred(_rows[_current])


func _cells(
	parent: Control,
	width: float,
	height: float,
	title: String,
	first: String,
	second: String,
	header: bool
) -> void:
	var x: float = 104
	# 行情两列都带金币单位，给卖价和买价相近的宽度。分货仍用原来的数量列。
	var split: float = 0.43 if _sheet.id == LedgerSpec.MARKET else 0.52
	var label: Label = HdLedgerDetail.line(
		parent, title, Rect2(x, 0, width * split - x, height), CELL_FONT, _k, header
	)
	label.name = "Item"
	parent.tooltip_text = title
	var ink: Color = ParchmentSkin.MUTED if header else ParchmentSkin.INK
	var a: Rect2 = Rect2(width * split, 0, width * (0.68 - split), height)
	var b: Rect2 = Rect2(width * 0.70, 0, width * 0.30 - 18, height)
	var left: Label = HdLedgerDetail.line(parent, first, a, CELL_FONT, _k, header, ink)
	left.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var right: Label = HdLedgerDetail.line(parent, second, b, CELL_FONT, _k, true, ink)
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for field: Label in [label, left, right]:
		TextFit.fit_line(field, ParchmentSkin.type_px(13 if header else 15))


func _hints(safe: Rect2) -> void:
	var hints: HdKeyHints = HdKeyHints.new()
	hints.follows_input = true
	hints.steady = true
	hints.min_width = 0
	add_child(hints)
	hints.set_art(_art)
	var cargo: bool = _sheet.id in [LedgerSpec.SHIPS, LedgerSpec.ITEMS]
	var action: String = _word("ledger.assign" if cargo else "ledger.read")
	if _sheet.id == LedgerSpec.DISCOVERIES:
		action = _word(_discovery_action)
	var keyboard: Array = []
	var pad: Array = []
	if _detail == null:
		keyboard.append(["", "↑↓", _word("hud.hint.select")])
		pad.append(["", "↑↓", _word("hud.hint.select")])
	else:
		action = _word("hero_intro.continue" if _detail is InfoCardSpec else "hud.hint.close")
	var back: String = _word("common.back")
	(
		hints
		. show_hints(
			{
				&"mouse": [["mouse_right", _word("preferences.hint.right_click"), back]],
				&"keyboard": keyboard + [["enter", "Enter", action], ["esc", "Esc", back]],
				&"controller": pad + [["a", "A", action], ["b", "B", back]],
			}
		)
	)
	hints.fit(safe, _k)
	HdPickList.dress_hints(hints, _art)
	if HdKeyHints.last_device == &"touch":
		hints.hide()
