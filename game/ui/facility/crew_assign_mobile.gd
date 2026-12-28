# 酒馆调配的全端排版。两层只滚正文，页眉、动作和单暗幕均由共享母件持有。
extends RefCounted

const STATIONS: Array[String] = ["drive", "lookout", "deck"]

var sliders: Array[HSlider] = []
var balance: Button
var _view: CrewAssignView
var _art: ArtResolver
var _compact: bool
var _tight: bool
var _side: int
var _main: HdOverlayCard
var _gauge: HSlider
var _entry: Button
var _status: Label
var _summary: Label
var _steps: Array[Button] = []
var _jobs: Array[PanelContainer] = []
var _counts: Array[Label] = []
var _percent: Array[Label] = []
var _minus: Array[Button] = []
var _plus: Array[Button] = []
var _highlighted := -1


func _init(view: CrewAssignView) -> void:
	_view = view
	_art = HdMenuLayout.art
	_compact = UiScale.is_compact()
	_tight = (
		_compact
		and UiScale.user_factor > 1
		and _view.get_viewport_rect().size.x < UiScale.ui_px(680)
	)
	_side = ceili(maxf(44 * UiScale.ui_unit(), UiScale.target()))


func _word(key: String, args: Array = []) -> String:
	return _view.host.label(TextRef.ui(key, args))


func overview(people: SpinBox) -> Button:
	var spec := _view.spec()
	var title := (
		_view.host.label(spec.title) + " · " + _word("ledger.assign") + _word("confirm.crew")
	)
	if _compact:
		title = _view.host.label(spec.title)
	_main = HdOverlayCard.new(
		_art, title, _word("common.back"), HdOverlayCard.Role.OVERVIEW, spec.cancellable
	)
	_main.name = "CrewAssignment"
	_main.slim = true
	_main.keep_subtitle = true
	_main.compact_form = true
	_main.long_list = true
	_main.preferred_units = 480 if _compact else 670
	_view.stack.facility = _view.host.facility_view
	_main.content_root.add_theme_constant_override(
		&"separation", UiScale.ui_px(3 if _compact else 10)
	)
	var info := _band(_main.content_root)
	info.custom_minimum_size.y = UiScale.ui_px(32 if _compact else 72)
	if not _compact:
		_profile(info, spec)
	if UiScale.user_factor <= 1.0:
		_line(info, "Current", _word("pub.crew.assign.now", [spec.current]), 15)
	_summary = _line(info, "Summary", "", 14 if _tight else 17, true)
	_spacer(info)
	if not _compact and UiScale.user_factor <= 1.0:
		_line(info, "Limit", _word("pub.crew.assign.cap", [spec.maximum]), 15)
	_line(info, "Required", _word("pub.crew.assign.need", [spec.required]), 13 if _tight else 15)
	_status = _line(info, "CrewStatus", "", 13 if _tight else 15, true)
	_gauge = _slider(_main.content_root, "CrewGauge", spec.capacity)
	_gauge.editable = spec.maximum > spec.minimum
	_gauge.value_changed.connect(_view._set_total)
	_gauge.draw.connect(_draw_scale)
	_main.gui_input.connect(_wheel)
	_gauge.gui_input.connect(_wheel)
	_amount(people)
	_entry = _button("AdjustJobs", "", _view._open_jobs)
	_entry.custom_minimum_size.y = _side
	_entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_entry.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	HdWidgets.dress_row(_entry, _art, false)
	_entry.add_theme_font_size_override(&"font_size", ParchmentSkin.type_px(14))
	for pair: Array in ParchmentSkin.STATES:
		var key: StringName = pair[0]
		var skin := _entry.get_theme_stylebox(key)
		skin.content_margin_left = UiScale.ui_px(10)
		skin.content_margin_right = UiScale.ui_px(26)
	_entry.draw.connect(_chevron)
	_main.footer_bar.add_child(_entry)
	var confirm := _action(_main, "Confirm", _word("common.confirm"), _view._submit_total, true)
	refresh()
	_push(_main, _view.host.cancel, confirm)
	return confirm


func _profile(parent: Control, spec: CrewAssignSpec) -> void:
	var candidates: Array[int] = spec.profile_candidates.duplicate()
	if candidates.is_empty():
		candidates.append(spec.ship_type)
	for id: int in candidates:
		var key := StringName("original:ship_type:%d:profile" % id)
		if id < 0 or not FacilityView.indexed(_art, key):
			continue
		var picture := TextureRect.new()
		picture.texture = _art.resolve(key, &"shared") as Texture2D
		picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.custom_minimum_size = Vector2(UiScale.ui_px(122), UiScale.ui_px(68))
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(picture)
		break


func _amount(people: SpinBox) -> void:
	var row := _band(_main.content_root)
	row.name = "NumberRow"
	for delta: int in [-10, -1, 1, 10]:
		if delta == 1:
			people.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			people.custom_minimum_size = Vector2(_side, _side)
			var edit := people.get_line_edit()
			for state: StringName in [&"normal", &"focus", &"read_only"]:
				edit.add_theme_stylebox_override(state, ParchmentSkin.well(_art, state == &"focus"))
			row.add_child(people)
		var caption := ("+" if delta > 0 else "−") + str(absi(delta))
		_steps.append(_step(row, caption, _view._step_total.bind(delta)))
	var maximum := _button(
		"Maximum", _word("harbor.quick.max"), _view._set_total.bind(_view.spec().maximum)
	)
	HdWidgets.dress_action(maximum, _art, &"ivory", ParchmentSkin.type_px(16))
	maximum.custom_minimum_size = Vector2(maxi(UiScale.ui_px(58), ceili(_side * 1.25)), _side)
	maximum.focus_mode = Control.FOCUS_NONE
	row.add_child(maximum)
	_steps.append(maximum)


func jobs() -> void:
	_jobs.clear()
	_counts.clear()
	_percent.clear()
	_minus.clear()
	_plus.clear()
	sliders.clear()
	_highlighted = -1
	var title := _view.host.label(_view.spec().title) + " · " + _word("pub.crew.assign.ratio_card")
	if _compact:
		title = _word("pub.crew.assign.ratio_card")
	var card := HdOverlayCard.new(_art, title, _word("common.back"), HdOverlayCard.Role.OVERVIEW)
	card.slim = true
	card.keep_subtitle = true
	card.compact_form = true
	card.long_list = true
	card.preferred_units = 480 if _compact else 620
	card.name = "CrewJobs"
	card.subtitle.text = _word("archive.total", [_view.total()])
	if _compact and UiScale.user_factor > 1.0:
		card.subtitle.text = (
			_word("confirm.crew") + " " + _word("pub.crew.assign.people", [_view.total()])
		)
	card.content_root.add_theme_constant_override(
		&"separation", 0 if _tight else UiScale.ui_px(1 if _compact else 6)
	)
	for i: int in CrewAssignSpec.ROWS:
		var panel := PanelContainer.new()
		panel.name = "Station%d" % i
		panel.custom_minimum_size.y = UiScale.ui_px(44 if _compact else 62)
		_jobs.append(panel)
		card.content_root.add_child(panel)
		var row := _band(panel)
		_line(row, "Job%d" % i, _word("pub.crew.panel." + STATIONS[i]), 14 if _tight else 16, true)
		_minus.append(_step(row, "−", _view._ratio.bind(i, -1)))
		var slider := _slider(row, "Ratio%d" % i, 100)
		slider.value_changed.connect(_view._preview_ratio.bind(i))
		slider.drag_ended.connect(_view._finish_ratio.bind(i))
		sliders.append(slider)
		_plus.append(_step(row, "+", _view._ratio.bind(i, 1)))
		_percent.append(_line(row, "Percent%d" % i, "100%", 14 if _tight else 17, true))
		_counts.append(
			_line(
				row,
				"Count%d" % i,
				_word("pub.crew.assign.people", [_view.spec().capacity]),
				13 if _tight else 15
			)
		)
		for label: Label in [_percent[i], _counts[i]]:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			label.custom_minimum_size.x = maxf(
				label.get_combined_minimum_size().x, UiScale.ui_px(54)
			)
	var caption := "均衡" if _tight else "34%/33%/33%"
	balance = _action(card, "Balance", caption, _view._balance, false)
	balance.accessibility_name = _word("ledger.assign") + " 34%/33%/33%"
	_spacer(card.footer_bar)
	var done := _action(card, "Done", _word("common.confirm"), _view._close_jobs, true)
	highlight()
	_push(card, _view._close_jobs, done)


## 两张卡的默认焦点都在固定页脚。待入栈后再交给按钮，避免滚动区定位外部控件。
func _push(card: HdOverlayCard, back: Callable, confirm: Button) -> void:
	card.initial_focus = card
	_view.stack.push(card, back)
	card.initial_focus = confirm
	confirm.grab_focus()
	# 总人数与池余量是操作依据，保留在页眉内，由标题让出宽度。
	card.subtitle.show()
	var font := ParchmentSkin.type_px(20)
	var floor_px := maxi(16, ceili(12 * UiScale.device_factor))
	TextFit.apply(card.heading, TextFit.Mode.SHRINK, minf(1.0, (floor_px + 0.01) / font), font)


func refresh() -> void:
	var spec := _view.spec()
	var total := _view.total()
	_main.subtitle.text = _word("fleet.crew.pool_line", [spec.remaining(total)])
	if _compact:
		_main.subtitle.text = (
			_word("pub.crew.assign.pool")
			+ "  "
			+ _word("pub.crew.assign.people", [spec.remaining(total)])
		)
	if _tight:
		_main.subtitle.text = _word("pub.crew.assign.pool") + " " + str(spec.remaining(total))
	_summary.text = _word("fleet.crew.row", [total, spec.capacity])
	var missing := spec.required - total
	_status.text = (
		_word("pub.crew.assign.short", [missing])
		if missing > 0
		else _word("pub.crew.assign.enough")
	)
	_status.add_theme_color_override(
		&"font_color", ParchmentSkin.CINNABAR if missing > 0 else Color("284b2b")
	)
	_gauge.set_value_no_signal(total)
	for i: int in _steps.size():
		_steps[i].disabled = total <= spec.minimum if i < 2 else total >= spec.maximum
	_entry.text = (
		"%s（%d%% / %d%% / %d%%）%s"
		% [
			_word("pub.crew.assign.ratio_card"),
			spec.ratios[0],
			spec.ratios[1],
			spec.ratios[2],
			_word("archive.adjust")
		]
	)
	if _compact or UiScale.user_factor > 1.0:
		_entry.text = (
			"%s  %d%%/%d%%/%d%%"
			% [_word("pub.crew.assign.ratio_card"), spec.ratios[0], spec.ratios[1], spec.ratios[2]]
		)
	if _tight:
		_entry.text = "%d%%/%d%%/%d%%" % [spec.ratios[0], spec.ratios[1], spec.ratios[2]]
	if _view.stack.depth() != 2:
		return
	var ratios := spec.ratios if _view._ratio_preview.is_empty() else _view._ratio_preview
	var counts := CrewRules.split(total, ratios[0], ratios[1])
	for i: int in CrewAssignSpec.ROWS:
		sliders[i].set_value_no_signal(ratios[i])
		_percent[i].text = _word("pub.crew.assign.percent", [ratios[i]])
		_counts[i].text = _word("pub.crew.assign.people", [counts[i]])
		_minus[i].disabled = ratios[i] == 0
		_plus[i].disabled = ratios[i] == 100
	highlight()


func highlight() -> void:
	if _highlighted == _view.selected_row():
		return
	_highlighted = _view.selected_row()
	for i: int in _jobs.size():
		var well := ParchmentSkin.well(_art, i + 1 == _highlighted)
		well.content_margin_left = UiScale.ui_px(5 if _tight else 12)
		well.content_margin_right = UiScale.ui_px(5 if _tight else 10)
		_jobs[i].add_theme_stylebox_override(&"panel", well)


func _band(parent: Control) -> HBoxContainer:
	var band := HBoxContainer.new()
	band.add_theme_constant_override(&"separation", UiScale.ui_px(3 if _compact else 8))
	parent.add_child(band)
	return band


func _line(parent: Control, key: String, caption: String, units: int, bold := false) -> Label:
	var label := Label.new()
	label.name = key
	label.text = caption
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ParchmentSkin.text(
		label, ParchmentSkin.INK if bold else ParchmentSkin.NOTE, ParchmentSkin.type_px(units), bold
	)
	parent.add_child(label)
	return label


func _spacer(parent: Control) -> void:
	var space := Control.new()
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(space)


func _slider(parent: Control, key: String, high: int) -> HSlider:
	var slider := HSlider.new()
	slider.name = key
	slider.focus_mode = Control.FOCUS_NONE
	slider.scrollable = false
	slider.max_value = maxi(1, high)
	slider.step = 1
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	HdWidgets.dress_slider(slider, _art)
	slider.custom_minimum_size = Vector2(_side, _side)
	parent.add_child(slider)
	return slider


func _button(key: String, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = key
	button.text = caption
	button.pressed.connect(action)
	return button


func _step(parent: Control, caption: String, action: Callable) -> Button:
	var button := _button("Step%d" % parent.get_child_count(), caption, action)
	button.focus_mode = Control.FOCUS_NONE
	HdWidgets.dress_action(
		button, _art, &"wood", ParchmentSkin.type_px(15 if caption.length() > 1 else 20)
	)
	if _compact and caption.length() == 1:
		# 岗位行仍保留整块 44 dp 热区，牌面内收以分开相邻三行。
		for pair: Array in ParchmentSkin.STATES:
			var key: StringName = pair[0]
			var plate := button.get_theme_stylebox(key) as HdSurface
			if plate != null:
				plate.inset_skin(Vector2.ONE * UiScale.ui_px(2))
	button.custom_minimum_size = Vector2.ONE * _side
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(button)
	return button


func _action(
	card: HdOverlayCard, key: String, caption: String, action: Callable, primary: bool
) -> Button:
	var button := _button(key, caption, action)
	card.add_action(button, &"brass" if primary else &"ivory")
	return button


func _wheel(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or _main.scroll.get_v_scroll_bar().visible:
		return
	if click.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_view._step_total(1 if click.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
		_main.accept_event()


func _chevron() -> void:
	var mid := Vector2(_entry.size.x - UiScale.ui_px(14), _entry.size.y * 0.5)
	var arm := Vector2(5, 5) * UiScale.ui_unit()
	_entry.draw_polyline(
		PackedVector2Array([mid - arm, mid, mid + Vector2(-arm.x, arm.y)]),
		ParchmentSkin.INK,
		UiScale.ui_px(2),
		true
	)


func _draw_scale() -> void:
	var spec := _view.spec()
	var d := UiScale.ui_unit()
	var capacity := maxi(1, spec.capacity)
	var width := _gauge.size.x - 20 * d
	var center := _gauge.size.y * 0.5
	var step := CrewAssignView.tick_step(capacity)
	for count: int in range(0, capacity + 1, step):
		var point := Vector2(10 * d + width * count / capacity, center + 12 * d)
		var height := 7 if count % (5 * step) == 0 else 4
		_gauge.draw_line(point, point + Vector2.DOWN * height * d, ParchmentSkin.WALNUT, d)
	if spec.required <= 0:
		return
	var flag := Vector2(10 * d + width * mini(spec.required, capacity) / capacity, center - 10 * d)
	var direction := 1 if spec.required * 2 < capacity else -1
	var top := flag - Vector2.DOWN * 12 * d
	_gauge.draw_line(flag, top, ParchmentSkin.CINNABAR, 2 * d)
	_gauge.draw_colored_polygon(
		PackedVector2Array([top, top + Vector2(13 * direction, 4) * d, top + Vector2.DOWN * 8 * d]),
		ParchmentSkin.CINNABAR
	)
