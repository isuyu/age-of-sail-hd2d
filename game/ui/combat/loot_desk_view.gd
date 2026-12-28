# 海战结算：每次只呈现 LootDeskFlow 当前的一问。分船、调量是本地预览，确定才交回 LOAD。
class_name LootDeskView
extends UiScreen

const CargoBar = preload("res://game/ui/combat/loot_cargo_bar.gd")
const SUPPLY_ICONS: Dictionary[StringName, String] = {
	&"food": "parchment.loss.food",
	&"water": "parchment.loss.water",
	&"materials": "parchment.loss.materials",
	&"ammunition": "parchment.loss.ammunition",
}
const AMOUNT_KEYS: Dictionary[StringName, int] = {
	&"app_left": -1, &"app_right": 1, &"app_page_up": -10, &"app_page_down": 10
}

var stack: HdModalStack
var _spec: LootDeskSpec
var _art: ArtResolver
var _amount: SpinBox
var _slider: HSlider
var _load: Button
var _bar: CargoBar
var _direction: Label
var _reading: Label
var _choices: Array[Button] = []
var _cursor := 0
var _assigning := false
var _overview: HdOverlayCard
var _auto: LootDeskSpec
var _pair := 0


func covers_dialogue() -> bool:
	return true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


func present(menu: MenuSpec) -> bool:
	if menu.id != LootDeskSpec.MENU or not menu is LootDeskSpec or HdMenuLayout.art == null:
		return false
	var same := menu == _spec
	_spec = menu as LootDeskSpec
	_art = HdMenuLayout.art
	_assigning = false
	if _auto != menu or _spec.ask != null or _spec.stage != &"cargo":
		_auto = null
	var saved := 0
	if is_instance_valid(stack):
		if same and _spec.stage == &"cargo" and _overview.name == &"LootSheet":
			saved = _overview.scroll.scroll_vertical
		remove_child(stack)
		stack.queue_free()
	# 每次规则层重新提问都换一块板，UiWalker 据此识别下一轮。
	stack = HdModalStack.new()
	stack.name = "LootBoard"
	add_child(stack)
	stack.reflow_requested.connect(_rebuild)
	stack.rejected.connect(func() -> void: host.ui_sound.emit(&"reject"))
	show()
	_rebuild()
	if saved > 0:
		_overview.scroll.set_deferred(&"scroll_vertical", saved)
	if _auto != null:
		_fill_next.call_deferred(stack)
	return true


func spec() -> LootDeskSpec:
	return _spec


func _rebuild() -> void:
	stack.clear()
	_choices.clear()
	_cursor = 0
	match _spec.stage:
		&"summary":
			_summary()
		&"capture":
			_capture_page()
		&"cargo":
			_pool()
		&"result":
			_result()
	_push(_overview, host.cancel)
	if _spec.ask != null:
		_question()
	elif _assigning:
		_assignment()


func handle_input(event: InputEvent) -> bool:
	if not visible or _spec == null:
		return false
	if (
		_assigning
		and (
			HdEditableNumber.handle_digit(event, _amount)
			or HdEditableNumber.digit_char(event) == "0"
		)
	):
		return true
	if stack.handle_input(event):
		return true
	if _spec.ask != null:
		return _confirm_input(event, LootDeskSpec.YES)
	if _assigning:
		return _amount_input(event)
	return _overview_input(event)


func _overview_input(event: InputEvent) -> bool:
	for action: StringName in [&"app_up", &"app_down"]:
		if not _choices.is_empty() and GameInputActions.pressed(event, action, true):
			var step := -1 if action == &"app_up" else 1
			for i: int in _choices.size():
				_cursor = wrapi(_cursor + step, 0, _choices.size())
				if not _choices[_cursor].disabled:
					_choices[_cursor].grab_focus()
					break
			return true
	if event is InputEventMouseButton or not GameInputActions.pressed(event, &"app_confirm"):
		return false
	if _choices.is_empty():
		_answer(LootDeskSpec.NEXT)
	else:
		var button := _choices[_cursor]
		if not button.disabled:
			host._confirm_button(button)
	return true


func _amount_input(event: InputEvent) -> bool:
	for action: StringName in AMOUNT_KEYS:
		if GameInputActions.pressed(event, action, true):
			_step(AMOUNT_KEYS[action])
			return true
	if GameInputActions.pressed(event, &"app_stop") or GameInputActions.pressed(event, &"app_down"):
		_switch_ship(1)
		return true
	if GameInputActions.pressed(event, &"app_up"):
		_switch_ship(-1)
		return true
	return _confirm_input(event, LootDeskSpec.LOAD)


func _confirm_input(event: InputEvent, value: int) -> bool:
	if event is InputEventMouseButton or not GameInputActions.pressed(event, &"app_confirm"):
		return false
	_answer(value)
	return true


func _answer(value: int) -> void:
	if not visible or not host.active:
		return
	if value == LootDeskSpec.LOAD and _assigning:
		if HdEditableNumber.consume_or_commit(_amount, _slider, _preview_quantity):
			return
		if _spec.quantity == 0 or _spec.row() == null:
			return
	hide()
	host.submit(Choice.answer(value))


func _card(key: String, title: String, wide := false, cancel := true) -> HdOverlayCard:
	var role := HdOverlayCard.Role.OVERVIEW if wide else HdOverlayCard.Role.OVERLAY
	var card := HdOverlayCard.new(_art, title, _ui("common.back"), role, cancel)
	card.name = key
	card.slim = true
	card.preferred_units = 580 if wide else 440
	card.keep_subtitle = true
	card.long_list = wide
	card.content_root.add_theme_constant_override(&"separation", UiScale.ui_px(3))
	return card


# 栈会把初始焦点滚入正文，固定底栏的焦点须等压盖完成后再交接。
func _push(card: HdOverlayCard, back: Callable) -> void:
	var first := card.initial_focus
	if first != null and not card.scroll.is_ancestor_of(first):
		card.content_root.focus_mode = FOCUS_ALL
		card.initial_focus = card.content_root
	stack.push(card, back)
	if first != null and first != card.initial_focus and not (first as Button).disabled:
		first.grab_focus()
		card.scroll.set_deferred(&"scroll_vertical", 0)


func _action(
	card: HdOverlayCard, key: String, title: String, callback: Callable, primary := true
) -> Button:
	var button := Button.new()
	button.name = key
	button.text = title
	button.pressed.connect(callback)
	var height := maxf(UiScale.target(), UiScale.ui_px(44))
	button.custom_minimum_size = Vector2(roundf(height * (2.85 if primary else 2.6)), height)
	card.add_action(button, &"brass" if primary else &"ivory")
	return button


func _choice(button: Button) -> void:
	var index := _choices.size()
	_choices.append(button)
	button.focus_entered.connect(func() -> void: _cursor = index)


func _summary() -> void:
	_overview = _card("LootCard", _ui("combat.loot.summary"), false, _spec.cancellable)
	var body := _overview.content_root
	var reward := (
		_ui("combat.loot.gold", [_spec.money])
		if _spec.prize == null
		else _ui("combat.loot.reward", [_spec.money, _spec.prize])
	)
	_line(body, reward, 18, true).name = "LootReward"
	_line(body, _ui("combat.loot.capturable", [_spec.capture_left]), 16)
	_line(body, _ui("combat.loot.free", [_spec.free_slots, _spec.free_captains]), 14)
	var goods := GridContainer.new()
	goods.columns = 2
	goods.add_theme_constant_override(&"h_separation", UiScale.ui_px(16))
	body.add_child(goods)
	for line: LootDeskRow in _spec.rows:
		_goods(goods, line)
	_overview.initial_focus = _action(
		_overview, "LootStart", _ui("combat.loot.start"), _answer.bind(LootDeskSpec.NEXT)
	)


func _result() -> void:
	_overview = _card("LootCard", _ui("combat.loot.result"), false, _spec.cancellable)
	var body := _overview.content_root
	for note: TextRef in _spec.capture_notes:
		_line(body, host.label(note), 15, true).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var captured := _section(body, "combat.loot.captured", _spec.captured.is_empty())
	for ref: TextRef in _spec.captured:
		_line(captured, host.label(ref), 16)
	var loaded := _section(body, "combat.loot.loaded", _spec.loaded.is_empty())
	for entry: Array in _spec.loaded:
		var ship := _ui("combat.ship", [entry[0]])
		var goods: TextRef = entry[1]
		var text := _ui("combat.loot.amount", [host.label(goods), entry[2]])
		_line(loaded, _ui("combat.loot.ship_goods", [ship, text]), 16).autowrap_mode = (
			TextServer.AUTOWRAP_WORD_SMART
		)
	var dropped := _section(body, "combat.loot.discarded", _spec.discarded.is_empty())
	for line: LootDeskRow in _spec.discarded:
		_goods(dropped, line)
	_overview.initial_focus = _action(
		_overview, "LootContinue", _ui("combat.loot.continue"), _answer.bind(LootDeskSpec.NEXT)
	)


func _section(body: Control, key: String, empty: bool) -> VBoxContainer:
	var row := _box(body)
	_line(row, _ui(key), 16, true).custom_minimum_size.x = UiScale.ui_px(64)
	var content := _column(row)
	if empty:
		_line(content, _ui("combat.loot.none"), 16)
	return content


func _capture_page() -> void:
	_overview = _card("LootCapture", _ui("combat.loot.capture_title"), true, _spec.cancellable)
	_overview.subtitle.text = (
		_local("空船位 %d · 空闲船长 %d", "空船位 %d · 空閒船長 %d") % [_spec.free_slots, _spec.free_captains]
	)
	var body := _overview.content_root
	var row_units := 65 if UiScale.is_compact() else 88
	var lines := ceili(UiSkinHd.font(true).get_height(ParchmentSkin.type_px(18)))
	lines += ceili(UiSkinHd.font(false).get_height(ParchmentSkin.type_px(15)))
	row_units = maxi(row_units, ceili(lines / UiScale.ui_unit()) + 6)
	_overview.compact_form = UiScale.user_factor > 1
	for target: LootDeskTarget in _spec.targets:
		var row := _row(body, "Target%d" % target.id, row_units)
		row.disabled = _spec.capture_left <= 0
		row.pressed.connect(_capture.bind(target.id))
		var box := _row_box(row)
		var coordinator := host.navigation.coordinator
		var ship: Ship
		if is_instance_valid(coordinator) and coordinator.session != null:
			ship = coordinator.session.ctx.state.ship(target.ship_uid)
		var texture := ShipArt.thumbnail(_art, ship.type_id) if ship != null else null
		var size := UiScale.ui_px(58 if UiScale.is_compact() else 78)
		if UiScale.is_compact() and UiScale.user_factor > 1:
			size = UiScale.ui_px(44)
		var picture := _icon(box, texture if texture != null else _ship_icon(), size)
		picture.custom_minimum_size.x = roundf(size * 1.78)
		RosterBoard._ink(picture)
		var names := _column(box)
		_fit(_line(names, host.label(target.name), 18, true))
		if target.type_name != null:
			_fit(_line(names, host.label(target.type_name), 15))
		var stats := _column(box)
		stats.size_flags_stretch_ratio = 1.65 if UiScale.is_compact() else 1.25
		var values: Array = [target.durability, target.max_durability, target.crew]
		_fit(_line(stats, _ui("combat.loot.target", values), 15))
		stats.add_child(CargoBar.new(target.durability, target.max_durability))
		_choice(row)
	for ref: TextRef in _spec.captured:
		var done := _row(body, "Captured", row_units)
		done.disabled = true
		var box := _row_box(done)
		_icon(box, _ship_icon(), UiScale.ui_px(46))
		_fit(_line(box, host.label(ref), 17, true))
		_line(box, _local("已俘获", "已俘獲"), 16, true)
	var left := _line(
		_overview.footer_bar, _ui("combat.loot.capture_left", [_spec.capture_left]), 15
	)
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	_choice(
		_action(
			_overview,
			"LootCaptureFinish",
			_local("进入分货", "進入分貨"),
			_answer.bind(LootDeskSpec.FINISH)
		)
	)
	_overview.initial_focus = _choices[0] if _spec.capture_left > 0 else _choices.back()


func _capture(target: int) -> void:
	if _spec.capture_left > 0 and _spec.ask == null:
		_spec.target = target
		_answer(LootDeskSpec.CAPTURE)


func _question() -> void:
	var card := _card("LootAsk", host.label(_spec.ask), false, _spec.cancellable)
	var body := card.content_root
	body.name = "AskItems"
	if _spec.stage == &"capture":
		for target: LootDeskTarget in _spec.targets:
			var row := _box(body)
			_icon(row, _ship_icon(), UiScale.ui_px(34))
			_line(row, host.label(target.name), 16)
	else:
		for line: LootDeskRow in _spec.rows:
			if line.amount != 0:
				_goods(body, line)
	_action(card, "LootNo", _ui("common.no"), _answer.bind(LootDeskSpec.NO), false)
	card.initial_focus = _action(card, "LootYes", _ui("common.yes"), _answer.bind(LootDeskSpec.YES))
	_push(card, host.cancel)


func _pool() -> void:
	_overview = _card("LootSheet", _local("战利品分货", "戰利品分貨"), true, _spec.cancellable)
	_overview.subtitle.text = _ui("combat.loot.unassigned", [_spec.unassigned()])
	var badge := HdSurface.new(Color("604325"), ParchmentSkin.GOLD)
	badge.content_margin_left = UiScale.ui_px(8)
	badge.content_margin_right = UiScale.ui_px(8)
	_overview.subtitle.add_theme_stylebox_override(&"normal", badge)
	var body := _overview.content_root
	body.name = "LootPool"
	body.add_theme_constant_override(&"separation", UiScale.ui_px(2))
	var height := 44
	var fleet := _row(body, "FleetSpace", height)
	fleet.focus_mode = FOCUS_NONE
	fleet.disabled = true
	var box := _row_box(fleet)
	var total := 0
	var ships := PackedStringArray()
	for ship: LootDeskShip in _spec.ships:
		total += ship.space()
		ships.append("%s %d" % [host.label(ship.name).left(3), ship.space()])
	_line(box, _ui("trade.group_free", [total]), 16, true)
	var summary := _line(box, "", 15)
	summary.size_flags_horizontal = SIZE_EXPAND_FILL
	summary.clip_text = true
	summary.resized.connect(_fleet_page.bind(fleet, summary, ships, false))
	fleet.pressed.connect(_fleet_page.bind(fleet, summary, ships, true))
	for index: int in _spec.rows.size():
		var line := _spec.rows[index]
		var row := _row(body, "Pool%d" % index, height)
		row.pressed.connect(_pick.bind(index))
		var cells := _row_box(row)
		_icon(cells, _goods_icon(line), UiScale.ui_px(36))
		_fit(_line(cells, _item_name(line), 17, true))
		_line(cells, str(line.amount), 18, true)
		_choice(row)
	var fill := _action(_overview, "LootAll", _local("全部装入", "全部裝入"), _load_all, false)
	fill.disabled = total == 0 or _spec.unassigned() == 0
	_choice(fill)
	_choice(
		_action(
			_overview, "LootFinish", _ui("combat.loot.finish"), _answer.bind(LootDeskSpec.FINISH)
		)
	)
	_overview.initial_focus = _choices[_spec.selected] if _spec.row() != null else _choices.back()


# 按当前字库测量简称和余舱，整船分页，不在横向滚动边缘截掉数字。
func _fleet_page(button: Button, label: Label, entries: PackedStringArray, advance: bool) -> void:
	var start: int = button.get_meta(&"next_ship", 0) if advance else 0
	var font := label.get_theme_font(&"font")
	var px := label.get_theme_font_size(&"font_size")
	var last := start
	while last < entries.size():
		var text := "  ·  ".join(entries.slice(start, last + 1))
		if start > 0 or last + 1 < entries.size():
			text += "  →"
		if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > label.size.x:
			break
		label.text = text
		last += 1
	button.disabled = start == 0 and last == entries.size()
	button.set_meta(&"next_ship", 0 if last == entries.size() else last)


# 只提交单笔正向增量。每次等核心重新发布同一张清单，按船序推进，拒绝的组合也只尝试一次。
func _load_all() -> void:
	_auto = _spec
	_pair = 0
	_fill_next(stack)


func _fill_next(board: HdModalStack) -> void:
	if board != stack or _auto == null or not visible or not host.active:
		return
	var count := _spec.rows.size()
	while _pair < _spec.ships.size() * count:
		@warning_ignore("integer_division")
		var ship := _spec.ships[_pair / count]
		var index := _pair % count
		_pair += 1
		var amount := mini(ship.space(), _spec.rows[index].amount)
		if amount > 0:
			_spec.selected = index
			_spec.ship = ship.uid
			_spec.quantity = amount
			_answer(LootDeskSpec.LOAD)
			return
	_auto = null
	_spec.quantity = 0


func _pick(index: int) -> void:
	if stack.depth() != 1 or _spec.ships.is_empty():
		return
	_spec.selected = index
	_assigning = true
	if _spec.find_ship(_spec.ship) == null:
		_spec.ship = _spec.ships[0].uid
	_spec.quantity = _default_quantity()
	_assignment()


func _close_assignment() -> void:
	_assigning = false
	_spec.quantity = 0
	stack.pop()


func _switch_ship(step: int) -> void:
	for i: int in _spec.ships.size():
		if _spec.ships[i].uid == _spec.ship:
			_pick_ship(_spec.ships[wrapi(i + step, 0, _spec.ships.size())].uid)
			return


func _pick_ship(uid: int) -> void:
	if not _assigning or uid == _spec.ship:
		return
	_spec.ship = uid
	_spec.quantity = _default_quantity()
	var card := stack.top()
	for child: Node in card.content_root.get_children():
		card.content_root.remove_child(child)
		child.queue_free()
	_build_amount(card)
	stack.layout()


func _bounds() -> Vector2i:
	var line := _spec.row()
	var ship := _spec.find_ship(_spec.ship)
	if line == null or ship == null:
		return Vector2i.ZERO
	return Vector2i(-ship.held(line), mini(line.amount, ship.space()))


func _default_quantity() -> int:
	var span := _bounds()
	return span.y if span.y > 0 else span.x


func _step(delta: int) -> void:
	_set_quantity(_spec.quantity + delta)


func _set_quantity(value: int) -> void:
	HdEditableNumber.adjust(_amount, value, _preview_quantity)


func _preview_quantity(value: int) -> void:
	var span := _bounds()
	_spec.quantity = clampi(value, span.x, span.y)
	_amount.set_value_no_signal(_spec.quantity)
	_slider.set_value_no_signal(_spec.quantity)
	_load.disabled = _spec.quantity == 0
	_bar.preview(_spec.quantity)
	var ship := _spec.find_ship(_spec.ship)
	var direction := _ui("combat.loot.unload" if _spec.quantity < 0 else "combat.loot.load")
	_direction.text = "%s %d" % [direction, absi(_spec.quantity)]
	_reading.text = (
		"%s %d　%s"
		% [
			_local("已装", "已裝"),
			ship.held(_spec.row()),
			_ui("trade.group_free", [ship.space() - _spec.quantity])
		]
	)
	TextFit.refresh(_reading)


func _assignment() -> void:
	var line := _spec.row()
	var title := "%s · %s（剩 %d）" % [_ui("ledger.assign"), _item_name(line), line.amount]
	var card := _card("LootAmount", title, UiScale.is_compact())
	card.compact_form = true
	_direction = card.subtitle
	for delta: int in [-10, -1, 1, 10]:
		_tool(
			card.footer_bar,
			"Step%d" % delta,
			"−%d" % -delta if delta < 0 else "+%d" % delta,
			_step.bind(delta)
		)
	var fill := _tool(
		card.footer_bar, "Fill", _local("装满", "裝滿"), func() -> void: _set_quantity(_bounds().y)
	)
	fill.custom_minimum_size.x = UiScale.ui_px(72)
	_load = _action(card, "LootLoad", _ui("fleet.panel.confirm"), _answer.bind(LootDeskSpec.LOAD))
	_build_amount(card)
	_push(card, _close_assignment)


func _build_amount(card: HdOverlayCard) -> void:
	var span := _bounds()
	var ship := _spec.find_ship(_spec.ship)
	var top := _box(card.content_root)
	top.name = "LootFleet"
	var prev := _tool(top, "Prev", "←", _switch_ship.bind(-1))
	prev.disabled = _spec.ships.size() == 1
	var info := _column(top)
	var stacked := UiScale.user_factor > 1 or get_viewport_rect().size.x < UiScale.ui_px(680)
	var names: BoxContainer = _column(info) if stacked else _box(info)
	var index := _spec.ships.find(ship) + 1
	_fit(_line(names, "%d/%d  %s" % [index, _spec.ships.size(), host.label(ship.name)], 16, true))
	_reading = _line(names, "", 14)
	_reading.name = "SpaceReading"
	_fit(_reading)
	_reading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bar = CargoBar.new(ship.used, ship.capacity)
	info.add_child(_bar)
	_tool(top, "Next", "→", _switch_ship.bind(1)).disabled = prev.disabled
	var field := PanelContainer.new()
	field.add_theme_stylebox_override(&"panel", ParchmentSkin.well(_art, false))
	field.custom_minimum_size.x = UiScale.ui_px(76)
	_amount = HdEditableNumber.field(
		span.x, span.y, _spec.quantity, ParchmentSkin.type_px(18), _preview_quantity
	)
	_amount.custom_minimum_size = Vector2.ONE * UiScale.target()
	field.add_child(_amount)
	top.add_child(field)
	_slider = HSlider.new()
	_slider.focus_mode = FOCUS_NONE
	HdWidgets.dress_slider(_slider, _art)
	_slider.step = 1
	_slider.min_value = span.x
	_slider.max_value = span.y
	_slider.editable = span.x < span.y
	_slider.value_changed.connect(func(value: float) -> void: _set_quantity(roundi(value)))
	card.content_root.add_child(_slider)
	(card.footer_bar.get_node("Fill") as Button).disabled = span.y == 0
	HdEditableNumber.bind_submit(_amount, _slider, _preview_quantity, [_load])
	_preview_quantity(_spec.quantity)
	card.initial_focus = _load


func _tool(parent: Control, key: String, title: String, callback: Callable) -> Button:
	var button := Button.new()
	button.name = key
	button.text = title
	button.custom_minimum_size = Vector2.ONE * UiScale.target()
	button.size_flags_vertical = SIZE_SHRINK_CENTER
	button.pressed.connect(callback)
	button.focus_mode = FOCUS_NONE
	HdWidgets.dress_action(button, _art, &"wood", ParchmentSkin.type_px(16))
	parent.add_child(button)
	return button


func _goods(parent: Control, line: LootDeskRow) -> void:
	var row := _box(parent)
	row.size_flags_horizontal = SIZE_EXPAND_FILL
	_icon(row, _goods_icon(line), UiScale.ui_px(30))
	_fit(_line(row, _item_name(line), 16))
	_line(row, str(line.amount), 16, true)


func _ship_icon() -> Texture2D:
	return UiSkinHd.icon(_art, "ship_thumb", "loot")


func _item_name(line: LootDeskRow) -> String:
	if SUPPLY_ICONS.has(line.kind):
		return _ui("supply." + String(line.kind))
	return host.label(line.name)


func _goods_icon(line: LootDeskRow) -> Texture2D:
	if line.kind == &"goods":
		return UiSkinHd.goods_icon(_art, line.goods_id)
	var key: String = SUPPLY_ICONS.get(line.kind, "parchment.loss.cargo")
	return UiSkinHd.texture(_art, key)


func _row(parent: Control, key: String, height: int) -> Button:
	var button := Button.new()
	button.name = key
	button.custom_minimum_size.y = maxf(UiScale.target(), UiScale.ui_px(height))
	button.mouse_filter = MOUSE_FILTER_PASS
	HdWidgets.dress_row(button, _art, false)
	parent.add_child(button)
	return button


func _row_box(row: Button) -> HBoxContainer:
	var box := _box(row)
	box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	box.offset_left = UiScale.ui_px(12)
	box.offset_right = -UiScale.ui_px(12)
	return box


func _box(parent: Control) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_theme_constant_override(&"separation", UiScale.ui_px(8))
	parent.add_child(box)
	return box


func _column(parent: Control) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override(&"separation", UiScale.ui_px(2))
	parent.add_child(column)
	return column


func _icon(parent: Control, texture: Texture2D, side: int) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2.ONE * side
	parent.add_child(icon)
	return icon


func _line(parent: Control, title: String, units: int, bold := false) -> Label:
	var label := Label.new()
	label.text = title
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = MOUSE_FILTER_IGNORE
	ParchmentSkin.text(
		label, ParchmentSkin.INK if bold else ParchmentSkin.NOTE, ParchmentSkin.type_px(units), bold
	)
	parent.add_child(label)
	return label


func _fit(label: Label) -> void:
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	TextFit.fit_line(label, label.get_theme_font_size(&"font_size"))


func _ui(key: String, args: Array = []) -> String:
	return host.label(TextRef.ui(key, args))


func _local(simplified: String, traditional: String) -> String:
	return traditional if UiSkinHd.locale == &"zh_Hant" else simplified
