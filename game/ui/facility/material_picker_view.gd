# 造船厂选材。沿用上一页的首种材料报价和耐久，选定后只交回材料号。
class_name MaterialPickerView
extends UiScreen

## 材质号 0..5 对应的切图键（与 ShipyardNewFlow.HULL_MATERIALS 同序）。
const MATERIAL_KEYS: Array[String] = ["teak", "cedar", "beech", "oak", "copper", "iron"]
## 定稿帧 11 的占位色：柚木、杉木、山毛榉、橡木、铜皮、铁皮。
const SWATCHES: Array[Color] = [
	Color("9a6036"),
	Color("c8925f"),
	Color("c08a5c"),
	Color("6b4a2a"),
	Color("c06e42"),
	Color("6e7078")
]

var _stack := HdModalStack.new()
var _paper: HdOverlayCard
var _hints := HdKeyHints.new()
var _spec: MaterialPickSpec
var _art: ArtResolver
var _cards: Array[Button] = []
var _pick: Button
var _back: Button
var _compare: Label
var _current: int = 0
var _armed: int = -1
var _slot := 0.0
var _columns := 1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_stack)
	_stack.rejected.connect(func() -> void: host.ui_sound.emit(&"reject"))
	_hints.min_width = 0
	_hints.follows_input = true
	_hints.steady = true
	_hints.drawn_caps = true
	add_child(_hints)
	_hints.resized.connect(_dress_hints, CONNECT_DEFERRED)
	UiScale.listen(_rebuild)
	hide()


func present(menu: MenuSpec) -> bool:
	if not menu is MaterialPickSpec or HdMenuLayout.art == null:
		return false
	_spec = menu as MaterialPickSpec
	_art = HdMenuLayout.art
	_current = 0
	for index: int in menu.options.size():
		if menu.options[index].value == menu.initial_focus and menu.options[index].enabled:
			_current = index
			break
	show()
	_rebuild()
	return true


func covers_dialogue() -> bool:
	return true


func hides_dialogue() -> bool:
	return true


func spec() -> MaterialPickSpec:
	return _spec


func cards() -> Array[Button]:
	return _cards


func current() -> int:
	return _current


func pick_button() -> Button:
	return _pick


func back_button() -> Button:
	return _back


func compare_text() -> String:
	return _compare.text if is_instance_valid(_compare) else ""


## 以实际净宽和最宽的报价确定列数，方向键与排版共用同一结果。
func _measure_grid() -> void:
	var compact := UiScale.is_compact()
	var safe := DisplayLayout.control_safe_rect(get_viewport_rect().size)
	var room := _stack._area(_paper)
	var width := UiScale.popup_limit(_paper.role, safe.size, room.size).x
	# 四种材料只需两列。先量两列候选宽，再按最终可用宽决定是否降列。
	if _spec.options.size() == 4:
		_paper.preferred_units = minf(
			_paper.preferred_units, (426 if compact else 528) * maxf(1, UiScale.user_factor)
		)
		width = minf(width, UiScale.ui_px(_paper.preferred_units))
	var bar := ceili(7 * UiScale.device_factor) if UiScale.mobile_layout else UiScale.ui_px(14)
	var inner := width - 2 * UiScale.popup_pad() - UiScale.ui_px(ParchmentSkin.GUTTER) - bar
	var gap := UiScale.popup_gap()
	var font := UiSkinHd.font(true)
	var need := UiScale.ui_px(136 if compact else 196)
	for i: int in _spec.prices.size():
		var text := _coins(_spec.prices[i]) if compact else _price(i)
		var px := ParchmentSkin.type_px(15 if compact else 16)
		var cost := ceili(font.get_string_size(text, 0, -1, px).x)
		need = maxi(need, cost + UiScale.ui_px(41 if compact else 16))
	_columns = clampi(
		floori((inner + gap) / (need + gap)), 1, 2 if _spec.options.size() == 4 else 3
	)
	_slot = floorf((inner - gap * (_columns - 1)) / _columns)


## ←→ 换材料（到头绕回），↑↓ 按行换、最后一行再往下到按钮；确认键在卡上即选定。
func handle_input(event: InputEvent) -> bool:
	if _stack.handle_input(event):
		return true
	return _navigate(event) if not _cards.is_empty() else false


func _navigate(event: InputEvent) -> bool:
	var focused: Control = get_viewport().gui_get_focus_owner()
	var on_buttons: bool = focused == _pick or focused == _back
	for action: StringName in [&"app_left", &"app_right"]:
		if GameInputActions.pressed(event, action, true):
			var step: int = -1 if action == &"app_left" else 1
			if on_buttons:
				if _back != null:
					(_back if focused == _pick else _pick).grab_focus()
			else:
				_focus(posmod(_current + step, _cards.size()))
			return true
	if GameInputActions.pressed(event, &"app_down", true):
		if not on_buttons:
			if _current + _columns < _cards.size():
				_focus(_current + _columns)
			else:
				_pick.grab_focus()
		return true
	if GameInputActions.pressed(event, &"app_up", true):
		if on_buttons:
			_focus(_current)
		elif _current >= _columns:
			_focus(_current - _columns)
		return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		if focused == _back:
			host.cancel()
		else:
			_submit()
		return true
	return false


func _rebuild() -> void:
	if not visible or _spec == null:
		return
	HdNumberGhost.release(host)
	_stack.clear()
	_cards.clear()
	var title := "選擇船體材質" if UiSkinHd.locale == &"zh_Hant" else "选择船体材质"
	_paper = HdOverlayCard.new(
		_art,
		title,
		host.label(TextRef.ui("common.back")),
		HdOverlayCard.Role.OVERVIEW,
		_spec.cancellable
	)
	_paper.name = "MaterialsPaper"
	_stack.facility = host.facility_view
	_paper.slim = true
	_paper.preferred_units = 600 if UiScale.is_compact() else 760
	_measure_grid()
	_back = _paper.close_button
	if _back != null:
		_back.focus_mode = Control.FOCUS_ALL
	var compact := UiScale.is_compact()
	_paper.content_root.add_theme_constant_override(&"separation", UiScale.popup_gap())
	_summary()
	var grid := GridContainer.new()
	grid.name = "Materials"
	grid.columns = _columns
	grid.add_theme_constant_override(&"h_separation", UiScale.popup_gap())
	_paper.grid_gap = UiScale.ui_px(2) if compact else UiScale.popup_gap()
	grid.add_theme_constant_override(&"v_separation", _paper.grid_gap)
	_paper.content_root.add_child(grid)
	for index: int in _spec.options.size():
		var card := _material_card(index)
		grid.add_child(card)
		_paper.grid_row_height = maxi(_paper.grid_row_height, ceili(card.custom_minimum_size.y))
		_cards.append(card)
	for card: Button in _cards:
		card.custom_minimum_size.y = _paper.grid_row_height
	var scroll_note := compact and (_columns == 1 or UiScale.user_factor > 1)
	_compare = _label(_paper.footer_bar, "Compare", "", 15, true)
	if scroll_note:
		_compare.reparent(_paper.content_root, false)
		_paper.footer_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_compare.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_compare.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pick = Button.new()
	_pick.name = "Pick"
	_pick.text = host.label(TextRef.ui("shipyard.material.pick"))
	_pick.disabled = _cards.is_empty()
	_pick.pressed.connect(_submit)
	_paper.add_action(_pick, &"brass")
	if not _cards.is_empty():
		_paper.initial_focus = _cards[_current]
	_stack.push(_paper, host.cancel)
	_focus(_current)
	_paper.content_root.resized.connect(_reveal, CONNECT_DEFERRED)
	_show_hints()
	_layout()


func _layout() -> void:
	if visible and is_instance_valid(_paper):
		_stack.layout()


func _reveal() -> void:
	if visible and _current < _cards.size() and _cards[_current].has_focus():
		var reader := _paper.scroll
		var selected := _cards[_current]
		if not reader.get_global_rect().encloses(selected.get_global_rect()):
			reader.scroll_vertical = roundi(
				selected.global_position.y - _paper.content_root.global_position.y
			)


func _summary() -> void:
	var band: BoxContainer = VBoxContainer.new() if _columns == 1 else HBoxContainer.new()
	band.name = "Summary"
	band.add_theme_constant_override(&"separation", UiScale.popup_gap())
	_paper.content_root.add_child(band)
	var caption := (
		host.label(_spec.ship_name) if _spec.ship_name != null else host.label(_spec.title)
	)
	var ship := _label(band, "ShipName", caption, 17, true)
	ship.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TextFit.apply(ship, TextFit.Mode.WRAP)
	if _spec.prices.is_empty() or _spec.durabilities.is_empty():
		return
	var base := "基礎" if UiSkinHd.locale == &"zh_Hant" else "基础"
	_label(band, "BaseDurability", base + _durability(0), 15)
	_label(band, "BasePrice", base + _price(0), 15, true)


func _price(index: int) -> String:
	var amount := _spec.prices[index] if index < _spec.prices.size() else 0
	if UiScale.is_compact():
		return ("造價 " if UiSkinHd.locale == &"zh_Hant" else "造价 ") + _coins(amount)
	return host.label(TextRef.ui("shipyard.material.price", [amount]))


func _coins(amount: int) -> String:
	return DisplayFormat.money(amount) + (" 金幣" if UiSkinHd.locale == &"zh_Hant" else " 金币")


func _durability(index: int) -> String:
	var amount := _spec.durabilities[index] if index < _spec.durabilities.size() else 0
	return host.label(TextRef.ui("shipyard.material.durability", [amount]))


func _label(parent: Control, key: String, text: String, units: int, bold := false) -> Label:
	var line := Label.new()
	line.name = key
	line.text = text
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ParchmentSkin.text(line, ParchmentSkin.INK, ParchmentSkin.type_px(units), bold)
	parent.add_child(line)
	return line


func _material_card(index: int) -> Button:
	var compact := UiScale.is_compact()
	var card := Button.new()
	card.name = "Material%d" % index
	card.disabled = not _spec.options[index].enabled
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var gap := UiScale.ui_px(5 if compact else 10)
	var column := VBoxContainer.new()
	column.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override(&"separation", gap)
	card.add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(row)
	row.add_theme_constant_override(&"separation", gap)
	var swatch := _swatch(_spec.options[index].value)
	row.add_child(swatch)
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override(&"separation", UiScale.ui_px(0 if compact else 4))
	row.add_child(words)
	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", gap)
	words.add_child(head)
	var title := _label(
		head, "Name", host.label(_spec.options[index].label), 16 if compact else 18, true
	)
	var parent: Control = head if compact else words
	var sturdy := _label(parent, "Durability", _durability(index), 14 if compact else 15)
	var price := _price(index)
	if compact:
		# 横屏窄格统一按金币标价，免去金块与余币的双单位，仍保留精确总额。
		var amount := _spec.prices[index] if index < _spec.prices.size() else 0
		price = _coins(amount)
	var cost_parent: Control = words if compact else column
	var cost := _label(cost_parent, "Price", price, 15 if compact else 16, true)
	cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var slot := _slot
	var name_width := _measure(title).x
	title.custom_minimum_size.x = name_width
	TextFit.apply(title, TextFit.Mode.ELLIPSIS)
	var need := maxf(name_width, _measure(sturdy).x)
	var height := _measure(title).y + _measure(sturdy).y + UiScale.ui_px(4)
	if compact:
		need = maxf(_measure(cost).x, name_width + gap + _measure(sturdy).x)
		height = maxf(_measure(title).y, _measure(sturdy).y) + _measure(cost).y
		if slot - need - 3 * gap < UiScale.ui_px(26):
			sturdy.reparent(words, false)
			need = maxf(_measure(cost).x, maxf(name_width, _measure(sturdy).x))
			height += _measure(sturdy).y
	var width := clampf(
		slot - need - 3 * gap, UiScale.ui_px(26), UiScale.ui_px(56 if compact else 104)
	)
	swatch.custom_minimum_size = Vector2(width, roundf(width * 0.75))
	height = maxf(height, swatch.custom_minimum_size.y)
	if not compact:
		height += _measure(cost).y + gap
	card.custom_minimum_size.y = maxf(
		UiScale.ui_px(48 if compact else 136), height + UiScale.ui_px(2 if compact else 22)
	)
	card.focus_entered.connect(_on_card_focus.bind(index))
	card.pressed.connect(
		func() -> void:
			if _armed == index:
				_submit()
			else:
				_focus(index)
	)
	return card


func _measure(line: Label) -> Vector2:
	var size_px := line.get_theme_font_size(&"font_size")
	return (
		line
		. get_theme_font(&"font")
		. get_string_size(line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px)
		. ceil()
	)


func _swatch(material: int) -> Control:
	var key := (
		"shipyard.material." + MATERIAL_KEYS[material]
		if material >= 0 and material < MATERIAL_KEYS.size()
		else ""
	)
	var sample: Control
	if not key.is_empty() and HdWidgets.has_cut(_art, key):
		var picture := TextureRect.new()
		picture.texture = UiSkinHd.texture(_art, key)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sample = picture
	else:
		var block := ColorRect.new()
		block.color = SWATCHES[posmod(material, SWATCHES.size())]
		sample = block
	sample.name = "Swatch"
	sample.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var edge := Panel.new()
	edge.name = "Outline"
	edge.add_theme_stylebox_override(
		&"panel", HdSurface.new(Color.TRANSPARENT, ParchmentSkin.INK, ceili(UiScale.ui_unit()))
	)
	sample.add_child(edge)
	edge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return sample


func _paint_cards() -> void:
	for index: int in _cards.size():
		var selected := index == _current
		var card := _cards[index]
		HdWidgets.dress_row(card, _art, selected)
		if selected:
			for key: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
				var style := card.get_theme_stylebox(key) as HdSurface
				style.body.set_border_width_all(ceili(UiScale.ui_unit()))
				style.body.border_color = ParchmentSkin.COPPER
				style.inner_line(ParchmentSkin.GOLD, UiScale.ui_px(3))


func _show_hints() -> void:
	_stack.bottom_reserved = 0
	if UiScale.mobile_layout:
		_hints.clear()
		return
	_hints.set_art(_art)
	_hints.show_hints(FacilityChrome.hints(host))
	_dress_hints()


func _dress_hints() -> void:
	if not visible or not _hints.visible or UiScale.mobile_layout:
		return
	var safe := DisplayLayout.control_safe_rect(get_viewport_rect().size)
	_hints.fit(safe, UiScale.factor / 1.5)
	HdPickList.dress_hints(_hints, _art)
	_stack.bottom_reserved = safe.end.y - _hints.position.y + UiScale.ui_px(8)
	_layout()


func owns_hints() -> bool:
	return _hints.visible


func _focus(index: int) -> void:
	if index < 0 or index >= _cards.size() or _cards[index].disabled:
		return
	_armed = index
	_cards[index].grab_focus()
	_on_card_focus(index)


func _on_card_focus(index: int) -> void:
	_current = index
	_paint_cards()
	_compare.text = _comparison(index)
	if _columns == 1:
		# 单列大字保留金额与币种同一行，耐久另起一行。
		_compare.text = _compare.text.replace("　", "\n").replace(" ", "")
	elif UiScale.is_compact() and _columns == 2 and _compare.get_parent() == _paper.footer_bar:
		_compare.text = _compare.text.replace("　", "\n")
	_pick.disabled = _cards[index].disabled
	_layout.call_deferred()
	_reveal.call_deferred()


## “比柚木：造价 ▲ 2,400 金币　耐久 ▲ 15”；首种显示零变化。
func _comparison(index: int) -> String:
	if index < 0 or index >= _spec.prices.size() or _spec.durabilities.size() <= index:
		return ""
	var price: int = _spec.prices[index] - _spec.prices[0]
	var durability: int = _spec.durabilities[index] - _spec.durabilities[0]
	return host.label(
		TextRef.ui(
			"shipyard.material.compare",
			[host.label(_spec.options[0].label), _delta(price, true), _delta(durability)]
		)
	)


func _delta(amount: int, price: bool = false) -> String:
	var prefix: String = "±" if amount == 0 else ("▲ " if amount > 0 else "▼ ")
	if price and UiScale.is_compact():
		return prefix + _coins(absi(amount))
	return prefix + (host.label(DisplayFormat.purse(absi(amount))) if price else str(absi(amount)))


func _submit() -> void:
	if (
		visible
		and host.active
		and _current >= 0
		and _current < _spec.options.size()
		and _spec.options[_current].enabled
	):
		host.submit(Choice.answer(_spec.options[_current].value))
