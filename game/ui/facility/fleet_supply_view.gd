# 一键补给与各船明细。共享顶部返回，报价与编辑提交语义由原计划持有。
class_name FleetSupplyView
extends UiScreen

const INK: Color = ParchmentSkin.INK
const MUTED: Color = ParchmentSkin.HINT
const GREEN: Color = Color("123820")
const RED: Color = Color("631f10")
const MODES: Array[String] = ["both", "water", "food"]
const GOALS: Array[String] = ["goal", "water_goal", "food_goal"]
const STEPS: Array[int] = [10, 30, 60, 90, 0]

var _plan: FleetSupplyPlan
var _mode: int
var _days: int
var _requested: int
var _pages: ScrollContainer
var _max_days: int
## 可预览的天数只放宽现金限制，成交上限仍由快照的 maximum 决定。
var _preview_days: int
var _details_button: Button
var _detail: bool
var _art: ArtResolver
var _k: float
var _width: float
var _hot: float
var _gap: float
var _line_height: float
var _body: Control
var _days_box: SpinBox
var _slider: HSlider
var _ok: Button
var _note: Label
var _cost: Label
var _balance: Label
var _space: Label
var _presets: Array[Button] = []
var _values: Array[Label] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiScale.listen(_build)
	hide()


func present(menu: MenuSpec) -> bool:
	if not menu is FleetSupplySpec or HdMenuLayout.art == null:
		return false
	_plan = (menu as FleetSupplySpec).plan
	_art = HdMenuLayout.art
	_mode = FleetSupplyPlan.Mode.BOTH
	_requested = FleetSupplySpec.DEFAULT_DAYS
	_detail = false
	show()
	_build()
	return true


func covers_dialogue() -> bool:
	return true


func hides_dialogue() -> bool:
	return true


func hints_right() -> bool:
	return true


func _word(key: String, args: Array = []) -> String:
	return host.label(TextRef.ui("harbor.quick." + key, args))


func _put(node: Control, rect: Rect2) -> void:
	node.position = (rect.position * _k).round()
	node.size = (rect.end * _k).round() - node.position


func _line(
	text: String,
	rect: Rect2,
	points: int = 15,
	color: Color = INK,
	bold: bool = false,
	align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT,
	parent: Control = null
) -> Label:
	var line := Label.new()
	line.text = text
	ParchmentSkin.text(line, color, ParchmentSkin.type_px(points), bold)
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.horizontal_alignment = align
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent != null else _body).add_child(line)
	TextFit.apply(line, TextFit.Mode.SHRINK)
	_put(line, rect)
	return line


func _button(text: String, rect: Rect2, callback: Callable, role: StringName = &"ivory") -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	_body.add_child(button)
	if role == &"tab" or role == &"selected":
		SupplyTableView.segment(button, _art, role == &"selected")
	else:
		HdWidgets.dress_action(button, _art, role, ParchmentSkin.type_px(16))
	TextFit.apply_button(button)
	_put(button, rect)
	TextFit.refresh_button(button)
	return button


func _build() -> void:
	if not visible or _plan == null:
		return
	_k = UiScale.ui_unit()
	size = get_viewport_rect().size
	_max_days = _plan.maximum(_mode)
	_preview_days = _preview_limit()
	_days = mini(_requested, _preview_days)
	_values.clear()
	_presets.clear()
	var bench := HdWorkbench.build(self, _art, "", _k / 1.5)
	var room := SupplyTableView.work_area(self, _word("detail" if _detail else "title"), _back)
	var compact := UiScale.is_compact()
	var pad := (12 if compact else 20) if _detail else (8 if compact else 16)
	var paper := ParchmentSkin.panel(_art, _k / 1.5)
	paper.set_content_margin_all(UiScale.ui_px(pad))
	bench.add_theme_stylebox_override(&"panel", paper)
	_body = Control.new()
	bench.add_child(_body)
	_width = minf(800, (room.size.x - paper.get_minimum_size().x) / _k)
	_hot = HdNumberInput.touch_side() / _k
	_gap = (2 if room.size.y < UiScale.ui_px(275) else 3) if compact else 8
	_line_height = maxf(
		18 if compact else 26, ceilf(UiSkinHd.font(true).get_height(ParchmentSkin.type_px(14)) / _k)
	)
	var budget := (room.size.y - paper.get_minimum_size().y) / _k
	var bottom := 0.0
	if _detail:
		bottom = _details(budget)
	else:
		bottom = _controls(budget)
		HdEditableNumber.bind_submit(_days_box, _slider, _change, [_ok])
	_ok.name = "ConfirmSupply"
	_refresh()
	bench.size = Vector2(_width, bottom) * _k + paper.get_minimum_size()
	bench.position = (room.get_center() - bench.size * 0.5).round()
	if not UiScale.mobile_layout:
		bench.position.x = room.position.x
	_sync_hints()


func _controls(budget: float) -> float:
	# 调量和账单各占一栏。短屏只减留白，不裁掉对账明细和触控区。
	var gap := 8.0 if _width < 600 else 12.0
	var top := _hot + gap
	var height := minf(budget - top, maxf(3 * _hot + 24, _width * 0.285))
	# 高 DPI 小窗口的字号下限由屏幕决定。让账单与调量平分净宽，同时容下货舱和整笔余额。
	var dense := not UiScale.mobile_layout and ParchmentSkin.type_px(13) > 16 * _k
	var left := floorf((_width - gap) * (0.50 if dense else 0.56))
	_mode_bar()
	_tray("Controls", Rect2(0, top, left, height), false)
	_tray("Bill", Rect2(left + gap, top, _width - left - gap, height), true)
	_target(Rect2(0, top, left, height).grow_individual(-gap, 0, -gap, 0))
	_summary(Rect2(left + gap, top, _width - left - gap, height).grow_individual(-gap, 0, -gap, 0))
	return top + height


func _tray(key: String, rect: Rect2, recessed: bool) -> void:
	var tray := Panel.new()
	tray.name = key
	tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := ParchmentSkin.well(_art)
	if recessed:
		style.body.bg_color = Color("79441919")
	tray.add_theme_stylebox_override("panel", style)
	_body.add_child(tray)
	_put(tray, rect)


func _mode_bar() -> void:
	var header := Control.new()
	header.name = "ModeHeader"
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(header)
	_put(header, Rect2(0, 0, _width, _hot))
	SupplyTableView.band(header)
	var span := clampf(_width * 0.153, 89, 114)
	for i: int in MODES.size():
		var tab := _button(
			_word(MODES[i]),
			Rect2(8 + span * i, 0, span - 2, _hot),
			_switch.bind(i),
			&"selected" if i == _mode else &"tab"
		)
		tab.name = "Mode%d" % i
	var link := minf(172, _width * 0.28)
	var start := 8 + span * MODES.size()
	var middle := _width - link - 8 - start
	if middle >= 140:
		var stats := _word("fleet", [_plan.ships.size()]) + "  ·  " + _word("crew", [_plan.crew])
		_line(
			stats,
			Rect2(start, 0, middle, _hot),
			14,
			ParchmentSkin.CREAM,
			false,
			HORIZONTAL_ALIGNMENT_CENTER
		)
	_details_button = _button(
		_word("detail") + "  ›", Rect2(_width - link - 8, 0, link, _hot), _toggle_detail, &"wood"
	)
	_details_button.name = "Details"
	_details_button.add_theme_font_size_override("font_size", ParchmentSkin.type_px(14))
	for pair: Array in ParchmentSkin.STATES:
		var key: StringName = pair[0]
		var face := HdSurface.new(Color("392312"), Color("d7ab62"))
		if key == &"hover":
			face.body.bg_color = Color("5b3617")
		_details_button.add_theme_stylebox_override(key, face)
	SupplyTableView.inset(_details_button, 32)
	TextFit.refresh_button(_details_button)


func _target(rect: Rect2) -> void:
	var pad := (rect.size.y - 3 * _hot) * 0.25
	var top := rect.position.y + pad
	var left := rect.position.x
	var width := rect.size.x
	var caption := minf(84, width * 0.24)
	var field := minf(116, width * 0.32)
	_line(_word(GOALS[_mode]), Rect2(left, top, caption - 5, _hot), 16, INK, true)
	_note = _line(
		"",
		Rect2(left + caption + field + 3, top, width - caption - field - 3, _hot),
		13,
		MUTED,
		false,
		HORIZONTAL_ALIGNMENT_RIGHT
	)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_days_box = SpinBox.new()
	_days_box.name = "Days"
	HdNumberInput._hide_spin_buttons(_days_box)
	_days_box.min_value = 1 if _preview_days > 0 else 0
	_days_box.max_value = _preview_days
	_days_box.value = _days
	_days_box.editable = _preview_days > 0
	_days_box.suffix = _word("day")
	_days_box.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var edit := _days_box.get_line_edit()
	SupplyTableView.dress_selection(edit)
	# 宋体的默认最小字符宽度会把步进框撑进右侧上限提示。
	edit.add_theme_constant_override(&"minimum_character_width", 1)
	edit.add_theme_font_override(&"font", UiSkinHd.serif(true))
	edit.add_theme_font_size_override(
		&"font_size", mini(ParchmentSkin.type_px(26), UiScale.ui_px(field / 4.1))
	)
	edit.add_theme_color_override(&"font_color", INK)
	edit.add_theme_color_override(&"font_uneditable_color", MUTED)
	edit.add_theme_stylebox_override(&"normal", ParchmentSkin.well(_art))
	edit.add_theme_stylebox_override(&"focus", FocusStyle.ring(false))
	_body.add_child(_days_box)
	_put(_days_box, Rect2(left + caption, top, field, _hot))
	top += _hot + pad
	for delta: int in [-1, 1]:
		var step := HdNumberInput.step_button(
			_art, "minus" if delta < 0 else "plus", _days_box, delta, _k / 1.5
		)
		step.disabled = _preview_days < 2
		step.name = "Less" if delta < 0 else "More"
		_body.add_child(step)
		step.button_down.connect(_commit_days_edit)
		var x := left if delta < 0 else rect.end.x - _hot
		_put(step, Rect2(x, top, _hot, _hot))
	_slider = HdNumberInput.slider(_days_box, _art, _k / 1.5)
	_slider.name = "DaySlider"
	_slider.editable = _preview_days > 1
	_body.add_child(_slider)
	var edge := _hot + 8
	_put(_slider, Rect2(left + edge, top, width - 2 * edge, _hot))
	_days_box.value_changed.connect(_change)
	HdEditableNumber.attach(_days_box, _slider, _change)
	top += _hot + pad
	var gap := 2 if width < 300 else 4
	var span := maxf(_hot, floorf((width - 78) / 4) - gap)
	for i: int in STEPS.size():
		var days := STEPS[i]
		var text := _word("days", [days]) if days > 0 else _word("max")
		if days == 0 and _preview_days > _max_days:
			text = _word("affordable")
		var x := left + (span + gap) * i
		var button := _button(
			text, Rect2(x, top, span if days else rect.end.x - x, _hot), _preset.bind(days)
		)
		button.name = "Days%d" % days
		button.disabled = days > _preview_days or (days == 0 and _max_days == 0)
		_presets.append(button)


func _tick(button: Button, selected: bool) -> void:
	HdWidgets.dress_action(
		button, _art, &"wood" if selected else &"ivory", ParchmentSkin.type_px(13)
	)
	if not selected:
		for pair: Array in ParchmentSkin.STATES:
			var key: StringName = pair[0]
			var face := HdSurface.new(Color("94622b20"), Color("83552698"))
			if key in [&"hover", &"pressed", &"hover_pressed"]:
				face.body.bg_color = Color("e6aa4a80")
			button.add_theme_stylebox_override(key, face)
	SupplyTableView.inset(button, 30)
	TextFit.refresh_button(button)


func _skipped(index: int) -> bool:
	return _mode == (FleetSupplyPlan.Mode.FOOD if index == 0 else FleetSupplyPlan.Mode.WATER)


func _summary(rect: Rect2) -> void:
	var left := rect.position.x
	var top := rect.position.y
	var width := rect.size.x
	# 先按实际字高预留账单行，放大字号时从行间留白回收空间。
	var line := ceilf(UiSkinHd.font().get_height(ParchmentSkin.type_px(13)) / _k)
	var pad := minf(
		clampf((rect.size.y - _hot) * 0.065, 6, 12), maxf(2, (rect.size.y - _hot - 4 * line) / 3)
	)
	var h := (rect.size.y - _hot - 3 * pad) / 4
	var narrow := width < 260
	var points := 13 if narrow else 15
	top += pad
	for i: int in 2:
		var icon := SupplyTableView.resource_icon(_art, &"water" if i == 0 else &"food")
		_body.add_child(icon)
		_put(icon, Rect2(left, top + h * 0.5 - 9, 18, 18))
		var tint := MUTED if _skipped(i) else INK
		_line(
			_word("fresh" if i == 0 else "grain"),
			Rect2(left + 20, top, width * 0.24 - 20, h),
			points,
			tint,
			true
		)
		var edges: Array[float] = [0.24, 0.55, 0.76, 1.0]
		for j: int in 3:
			var cell := Rect2(left + width * edges[j], top, width * (edges[j + 1] - edges[j]), h)
			var ink := GREEN if j == 1 and not _skipped(i) else tint
			_values.append(_line("", cell, points, ink, j != 0, HORIZONTAL_ALIGNMENT_RIGHT))
		top += h
	var rule := Panel.new()
	rule.add_theme_stylebox_override("panel", ParchmentSkin.rule(_art))
	_body.add_child(rule)
	_put(rule, Rect2(left, top + pad * 0.5 - 1, width, 2))
	top += pad
	_line(_word("cost"), Rect2(left, top, width * 0.36, h), points, INK, true)
	_cost = _line(
		"",
		Rect2(left + width * 0.36, top, width * 0.64, h),
		18,
		RED,
		true,
		HORIZONTAL_ALIGNMENT_RIGHT
	)
	top += h
	var split := width * 0.35
	var divider := Panel.new()
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	divider.add_theme_stylebox_override("panel", HdSurface.new(Color(ParchmentSkin.HINT, 0.48)))
	_body.add_child(divider)
	_put(divider, Rect2(left + split, top + h * 0.5 - 6, 0.8, 12))
	_space = _line("", Rect2(left, top, split - 5, h), 13, MUTED)
	_balance = _line(
		"",
		Rect2(left + split + 5, top, width - split - 5, h),
		13,
		MUTED,
		false,
		HORIZONTAL_ALIGNMENT_RIGHT
	)
	var action := _hot * 3.2
	_ok = _button(
		_word("ok"), Rect2(left + (width - action) * 0.5, top + h, action, _hot), _submit, &"brass"
	)


func _checkout(x: float, y: float, w: float, h: float) -> void:
	_line(_word("cost"), Rect2(x, y, w * 0.4, h / 2), 14, INK, true)
	_cost = _line(
		"", Rect2(x + w * 0.4, y, w * 0.6, h / 2), 15, INK, true, HORIZONTAL_ALIGNMENT_RIGHT
	)
	_balance = _line("", Rect2(x, y + h / 2, w, h / 2), 13, INK, false, HORIZONTAL_ALIGNMENT_RIGHT)


## 同一份报价按舱位、价格、现金依次诊断。只让资金不足的天数进入红字预览。
func _preview_limit() -> int:
	var low := _max_days
	var high := FleetSupplyPlan.LIMIT
	if low == high or _plan.quote(_mode, low + 1).problem != "funds":
		return low
	while low < high:
		var mid := low + ((high - low + 1) >> 1)
		if _plan.quote(_mode, mid).problem == "funds":
			low = mid
		else:
			high = mid - 1
	return low


func _quote() -> Dictionary:
	if _preview_days == 0:
		# 没有可选天数时，显示现有值，不能把第 0 天当成要购买的离港口粮。
		return {
			"water": 0,
			"food": 0,
			"free": _plan.free,
			"cost": 0,
			"can_load": false,
			"water_days": FleetSupplyPlan.endurance(_plan.water, _plan.daily_water),
			"food_days": FleetSupplyPlan.endurance(_plan.food, _plan.daily_food)
		}
	return _plan.quote(_mode, _days)


func _refresh() -> void:
	var q: Dictionary = _quote()
	_cost.text = _word("gold", [q.cost])
	var cost_total: int = q.cost
	var balance: int = _plan.money - cost_total
	var short_cash: bool = q.get("problem", "") == "funds"
	_cost.add_theme_color_override(
		&"font_color", SupplyTableView.PAPER_ALERT if short_cash else RED
	)
	if not _detail:
		_details_button.disabled = short_cash
	if not _values.is_empty():
		_values[5].add_theme_color_override(
			&"font_color",
			SupplyTableView.PAPER_ALERT if short_cash else (MUTED if _skipped(1) else INK)
		)
	if short_cash:
		_balance.text = host.label(
			TextRef.ui("harbor.table.cash", [DisplayFormat.purse(_plan.money)])
		)
	elif _detail:
		_balance.text = _word("balance", [DisplayFormat.purse(balance)])
	else:
		_balance.text = (
			host.label(TextRef.ui("trade.after_buy"))
			+ " "
			+ host.label(DisplayFormat.purse(balance))
		)
	_ok.disabled = not q.can_load or _days > _max_days
	var wd: int = q.water_days
	var fd: int = q.food_days
	var end: int = mini(wd, fd)
	var note := _word("fleet", [_plan.ships.size()]) if _detail else _word("bound", [_max_days])
	if _detail and _mode != FleetSupplyPlan.Mode.BOTH:
		var water_only: bool = _mode == FleetSupplyPlan.Mode.WATER
		note = _word(
			"same",
			[
				_word("grain" if water_only else "fresh"),
				q.food_days if water_only else q.water_days,
				end
			]
		)
	if short_cash:
		note = _word("funds", [_max_days])
		_note.add_theme_color_override(&"font_color", SupplyTableView.PAPER_ALERT)
	elif not _detail and _days_box.get_meta(&"outside", false) and _days == _max_days:
		note = _word("overflow", [_max_days])
		_note.add_theme_color_override(&"font_color", RED)
	elif _days == _max_days and q.can_load:
		note = _word("reached", [_max_days])
		_note.add_theme_color_override(&"font_color", INK)
	elif _max_days == 0:
		var problem: String = _plan.quote(_mode, 1).problem
		note = _word(problem, [_max_days] if problem in ["space", "funds"] else [])
		_note.add_theme_color_override(&"font_color", RED)
	else:
		_note.add_theme_color_override(&"font_color", MUTED)
		if not q.can_load:
			note = _word("none")
	_note.text = note
	for label: Label in [_note, _balance, _cost]:
		TextFit.refresh(label)
	if _detail:
		return
	var free: int = q.free
	_space.text = _word("hold") + " " + DisplayFormat.money(free)
	TextFit.refresh(_space)
	for i: int in IntOps.div_trunc(_values.size(), 3):
		var skip: bool = _skipped(i)
		var added: int = q.water if i == 0 else q.food
		var before := (
			FleetSupplyPlan.endurance(_plan.water, _plan.daily_water)
			if i == 0
			else FleetSupplyPlan.endurance(_plan.food, _plan.daily_food)
		)
		var after := _word("days", [q.water_days if i == 0 else q.food_days])
		_values[i * 3].text = after if skip else str(before) + "→" + after
		var amount: String = "＋" + DisplayFormat.money(added) if added > 0 else _word("enough")
		_values[i * 3 + 1].text = _word("skip") if skip else amount
		var cost: String = _word("free") if i == 0 else DisplayFormat.money(cost_total)
		_values[i * 3 + 2].text = "—" if skip else cost
	for value: Label in _values:
		TextFit.refresh(value)
	for i: int in STEPS.size():
		var selected: bool = (
			STEPS[i] == _days or (STEPS[i] == 0 and _days == _max_days and not _days in STEPS)
		)
		if not _presets[i].has_meta(&"selected") or _presets[i].get_meta(&"selected") != selected:
			_presets[i].set_meta(&"selected", selected)
			_tick(_presets[i], selected)


func _details(budget: float) -> float:
	var h := _line_height + 4
	_line(
		_word("detail_goal", [_word(MODES[_mode]), mini(_days, _max_days)]),
		Rect2(0, 0, _width * 0.5, h),
		16,
		INK,
		true
	)
	_line(
		_word("estimate"),
		Rect2(_width * 0.46, 0, _width * 0.54, h),
		13,
		MUTED,
		false,
		HORIZONTAL_ALIGNMENT_RIGHT
	)
	_pages = ScrollContainer.new()
	_pages.name = "AllocationScroll"
	_body.add_child(_pages)
	var list := VBoxContainer.new()
	list.add_theme_constant_override(&"separation", 0)
	var width := _width - SupplyTableView.scrolling(_pages, list, _art) / _k
	var pitch := UiScale.ui_px(56)
	var count := clampi(
		floori((budget - 3 * h - _hot - _gap) * _k / pitch), 1, mini(8, maxi(1, _plan.ships.size()))
	)
	var titles: Array[String] = ["ship", "sailors", "water_units", "food_units", "hold"]
	_line(_word(titles[0]), Rect2(0, h, width * 0.3, h), 14, INK, true)
	for i: int in 4:
		_line(
			_word(titles[i + 1]),
			Rect2(width * (0.32 + i * 0.17), h, width * 0.17, h),
			14,
			INK,
			true,
			HORIZONTAL_ALIGNMENT_RIGHT
		)
	_put(_pages, Rect2(0, 2 * h, _width, count * pitch / _k))
	var rows: Array[Dictionary] = _plan.distribute(_mode, _days) if _max_days > 0 else []
	for i: int in _plan.ships.size():
		var ship: Dictionary = _plan.ships[i]
		var row: Dictionary = (
			rows[i] if not rows.is_empty() else {"water": 0, "food": 0, "free": ship.free}
		)
		var slot := Control.new()
		slot.custom_minimum_size.y = pitch
		list.add_child(slot)
		var picture := TextureRect.new()
		var type_id: int = ship.type
		var crew: int = ship.crew
		picture.texture = ShipArt.thumbnail(_art, type_id)
		if picture.texture == null:
			picture.texture = UiSkinHd.icon(_art, "info.ships")
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		slot.add_child(picture)
		_put(picture, Rect2(0, 4, 48, 48))
		var label := _line(
			host.label(TextRef.ui("ship.name", [ship.uid])),
			Rect2(52, 0, width * 0.32 - 52, 56),
			15,
			INK,
			true,
			HORIZONTAL_ALIGNMENT_LEFT,
			slot
		)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_figures(slot, crew, row, 0, width, 56)
	var top := 2 * h + count * pitch / _k
	_line(_word("all"), Rect2(0, top, width * 0.3, h), 15, INK, true)
	_figures(_body, _plan.crew, _quote(), top, width, h)
	top += h + _gap
	var action := _hot * 3.2
	_note = _line("", Rect2(0, top, _width - action - 200, _hot), 13, MUTED, true)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_checkout(_width - action - 196, top, 188, _hot)
	_ok = _button(_word("ok"), Rect2(_width - action, top, action, _hot), _submit, &"brass")
	return top + _hot


func _figures(
	parent: Control, crew: int, row: Dictionary, y: float, width: float, h: float
) -> void:
	var amounts: Array[int] = [crew, row.water, row.food, row.free]
	for i: int in amounts.size():
		var added := i in [1, 2]
		var text := DisplayFormat.money(amounts[i])
		if added:
			text = "＋" + text if amounts[i] > 0 else "—"
		_line(
			text,
			Rect2(width * (0.32 + i * 0.17), y, width * 0.17, h),
			15,
			GREEN if added else INK,
			true,
			HORIZONTAL_ALIGNMENT_RIGHT,
			parent
		)


func _sync_hints() -> void:
	if (
		is_instance_valid(host)
		and is_instance_valid(host.facility_view)
		and host.facility_view.visible
	):
		FacilityChrome.show_hints(host.facility_view, FacilityChrome.hints(host))
		if not UiScale.mobile_layout:
			_dress_hints.call_deferred()


func _dress_hints() -> void:
	if is_visible_in_tree() and is_instance_valid(host):
		FleetPanelShell.dress_hints(host.facility_view.key_hints, _art)


func _commit_days_edit() -> bool:
	return not _detail and HdEditableNumber.consume_or_commit(_days_box, _slider, _change)


func _switch(mode: int) -> void:
	_commit_days_edit()
	_mode = mode
	_build()


func _change(value: float) -> void:
	_days = roundi(value)
	_requested = _days
	_refresh()


func _preset(days: int) -> void:
	var target: int = days if days > 0 else _max_days
	if is_instance_valid(_days_box):
		var edit: LineEdit = _days_box.get_line_edit()
		if edit.has_focus():
			edit.release_focus()
		HdEditableNumber.reset(_days_box)
		edit.text = str(target)
		_days_box.apply()
	_change(target)


func _toggle_detail() -> void:
	_commit_days_edit()
	if not _detail and _days > _max_days:
		return
	_detail = not _detail
	_build()


func _back() -> void:
	if _detail:
		_toggle_detail()
	else:
		host.cancel()


func _submit() -> void:
	if _commit_days_edit():
		return
	if host.active and not _ok.disabled:
		host.submit(Choice.answer(FleetSupplySpec.answer(_mode, _days)))


func handle_input(event: InputEvent) -> bool:
	if not _detail and HdEditableNumber.handle_digit(event, _days_box):
		return true
	if HdEditableNumber.digit_char(event) == "0":
		return true
	return _navigation_input(event)


func _navigation_input(event: InputEvent) -> bool:
	if GameInputActions.pressed(event, &"app_cancel"):
		_back()
		return true
	if event is InputEventMouseButton:
		return false
	if GameInputActions.pressed(event, &"app_confirm"):
		_submit()
		return true
	if (
		GameInputActions.pressed(event, &"app_page_down")
		or GameInputActions.pressed(event, &"app_page_up")
	):
		_toggle_detail()
		return true
	return _adjust(event)


func _adjust(event: InputEvent) -> bool:
	for direction: int in [-1, 1]:
		if _detail:
			if GameInputActions.pressed(event, &"app_up" if direction < 0 else &"app_down", true):
				_pages.scroll_vertical += direction * roundi(_pages.size.y)
				return true
			continue
		if GameInputActions.pressed(event, &"app_left" if direction < 0 else &"app_right", true):
			_commit_days_edit()
			_days_box.value += direction
			return true
		if GameInputActions.pressed(event, &"app_up" if direction < 0 else &"app_down", true):
			_switch(posmod(_mode + direction, MODES.size()))
			return true
	return false
