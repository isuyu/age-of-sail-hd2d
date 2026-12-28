# 银行及通用调量共用同一牌面。保留 SpinBox 与原有提交链，仅调整排版。
class_name BankAmountCard
extends RefCounted


static func compact(ui: GameUi, art: ArtResolver, k: float, width: float) -> void:
	var list := ui._list
	var tight := UiScale.is_compact()
	var bank := tight and BankLedger.below(ui.facility_view).size.x > 0
	var supply := SupplyTableView.beside(ui).size.x > 0
	var pad := UiScale.ui_px((8 if tight else 12) if UiScale.mobile_layout else 18)
	var gap := UiScale.ui_px(2 if tight else 8)
	var inner := floorf(width - 2 * pad)
	var hot := HdNumberInput.touch_side()
	var plate := ParchmentSkin.panel(art, UiScale.ui_unit() / 1.5)
	plate.set_content_margin_all(pad)
	ui._panel.add_theme_stylebox_override(&"panel", plate)
	list.add_theme_constant_override(&"separation", gap)
	ui._menu_column.add_theme_constant_override(&"separation", gap)
	var head := ui._menu_column.get_node_or_null("ParchmentHead") as HBoxContainer
	if head != null:
		if supply:
			ui._title.hide()
		_font(head.get_child(0) as Label, ParchmentSkin.type_px(20), k)
		if head.get_child_count() > 1:
			var status := head.get_child(1) as Label
			_font(status, ParchmentSkin.type_px(14), k)
			if supply:
				status.add_theme_color_override(&"font_color", ParchmentSkin.HINT)
			if (
				status.text == ui._title.text
				or (BankLedger.below(ui.facility_view).size.x > 0 and not status.text.is_empty())
			):
				ui._title.hide()
			if head.get_combined_minimum_size().x > inner:
				HdNumberInput._status_below(ui)
	var row := list.get_node("NumberRow") as HBoxContainer
	row.add_theme_constant_override(&"separation", gap)
	var bet := is_instance_valid(ui.facility_view.gamble) and ui.facility_view.gamble.on_table()
	if not bet and not row.has_node("Maximum"):
		var maximum := Button.new()
		maximum.name = "Maximum"
		maximum.text = ui.label(TextRef.ui("harbor.quick.max"))
		maximum.focus_mode = Control.FOCUS_NONE
		maximum.disabled = not ui._number.editable
		maximum.pressed.connect(
			func() -> void: HdNumberInput.adjust(ui._number, ui._number.max_value)
		)
		row.add_child(maximum)
	for child: Node in row.get_children():
		var button := child as Button
		if button != null:
			if button.name == &"Maximum":
				var w := minf(
					UiScale.ui_px(80),
					maxf(UiScale.ui_px(60), inner - 2 * hot - 3 * gap - UiScale.ui_px(94))
				)
				_minimum(button, Vector2(w, hot), k)
				HdWidgets.dress_action(button, art, &"ivory", ParchmentSkin.type_px(15))
				HdNumberInput.inset(button, hot, false)
			else:
				_minimum(button, Vector2.ONE * hot, k)
				HdNumberInput.square(button, art, hot)
	_minimum(ui._number, Vector2(hot, hot), k)
	ui._number.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item: Control in [ui._number.get_line_edit(), ui._number.get_node("Shown")]:
		_font(item, ParchmentSkin.type_px(18), k)
	if bank:
		# 千分位金额随数值变化重新适配，避免标签撑出输入框。
		var shown := ui._number.get_node("Shown") as Label
		shown.offset_left = UiScale.ui_px(3)
		shown.offset_right = -shown.offset_left
		TextFit.fit_line(shown, ParchmentSkin.type_px(18))
		var refresh := TextFit.refresh.bind(shown).unbind(1)
		if not ui._number.value_changed.is_connected(refresh):
			ui._number.value_changed.connect(refresh)
	var slider := list.get_node_or_null("NumberSlider") as HSlider
	if slider == null:
		slider = list.get_node("NumberBounds/NumberSlider") as HSlider
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_minimum(slider, Vector2(hot, hot), k)
	var bounds := list.get_node("NumberBounds") as HBoxContainer
	bounds.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bounds.custom_minimum_size = Vector2.ZERO
	# 矮屏分船调量的页眉已经写明库存和上限，省下一行让底表实时报价露出。
	if supply:
		SupplyTableView.dress_selection(ui._number.get_line_edit())
		var heading: Array = list.get_meta(&"heading", ["", ""])
		var safe := DisplayLayout.control_safe_rect(ui.get_viewport().get_visible_rect().size)
		bounds.visible = safe.size.y >= UiScale.ui_px(300) or str(heading[1]).is_empty()
	# 矮屏投资卡上方已展示本港投资上限，优先保证归属和支持度预演完整。
	if tight and ui._menu_column.has_node("ParchmentProgress"):
		var safe := DisplayLayout.control_safe_rect(ui.get_viewport().get_visible_rect().size)
		if safe.size.y < UiScale.ui_px(300):
			bounds.hide()
			list.add_theme_constant_override(&"separation", 0)
			ui._menu_column.add_theme_constant_override(&"separation", 0)
			_minimum(slider, Vector2(hot, UiScale.ui_px(44)), k)
	for child: Node in bounds.get_children():
		var label := child as Label
		if label == null:
			continue
		if bank:
			label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_font(label, ParchmentSkin.type_px(13), k)
		label.add_theme_color_override(
			&"font_color", ParchmentSkin.HINT if supply else ParchmentSkin.NOTE
		)
	# 上下限分列滑轨两端，留出完整一行预演，触控槽保持原高。
	if bank and slider.get_parent() == list:
		# 上下双纸先露出可输入的整行，以免滑轨独占首屏。
		if not BankLedger.stacked(BankLedger.stage(ui.facility_view)):
			list.move_child(bounds, slider.get_index())
		slider.reparent(bounds, false)
		bounds.move_child(slider, 1)
	if not UiScale.mobile_layout and not ui.facility_view.visible and not supply:
		for chip: Button in list.get_node("NumberSteps").get_children():
			HdWidgets.dress_action(chip, art, &"ivory", ParchmentSkin.type_px(15))
			chip.custom_minimum_size = Vector2(UiScale.ui_px(78), hot)
	else:
		(list.get_node("NumberSteps") as Control).hide()
	for key: String in ["PadHint"]:
		(list.get_node(key) as Control).hide()
	for item: Node in ui._menu_column.get_children() + list.get_children():
		if item is Label and (item as Label).visible:
			var label := item as Label
			_font(label, ParchmentSkin.type_px(14 if tight else 15), k)
			if label.name in [&"Result", &"Total"] and not label.has_node("Alliance"):
				TextFit.apply(
					label, TextFit.Mode.SHRINK, 0.7, label.get_theme_font_size("font_size")
				)
			label.size.x = inner
			TextFit.refresh(label)
			if label.has_node("Alliance"):
				if tight:
					_font(label, ParchmentSkin.type_px(12), k)
				var accent := label.get_node("Alliance") as Label
				_font(accent, label.get_theme_font_size("font_size"), k)
				HdNumberInput._mark_alliance(label, accent)
	var grid := ui._menu_column.get_node_or_null("ParchmentRows")
	if grid != null:
		for item: Label in grid.get_children():
			_font(item, ParchmentSkin.type_px(14), k)
	var actions := _buttons(ui)
	if actions != null:
		if bank:
			var buttons: Array[Button] = []
			actions.alignment = BoxContainer.ALIGNMENT_CENTER
			actions.add_theme_constant_override(&"separation", UiScale.popup_gap())
			for button: Button in actions.get_children():
				var primary: bool = button.get_meta(&"primary_action", false)
				HdWidgets.dress_action(
					button, art, &"brass" if primary else &"ivory", ParchmentSkin.type_px(16)
				)
				buttons.append(button)
			HdWidgets.popup_actions(buttons, inner, UiScale.popup_gap())
			for button: Button in buttons:
				_minimum(button, button.custom_minimum_size, k)
		else:
			dress_actions(actions, art, inner, k)
		if UiScale.mobile_layout and not bet and actions.get_parent() == list:
			actions.reparent(ui._menu_column, false)


static func dress_actions(row: HBoxContainer, art: ArtResolver, inner: float, k: float) -> void:
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var gap := UiScale.ui_px(8)
	row.add_theme_constant_override(&"separation", gap)
	var count := row.get_child_count()
	var h := HdNumberInput.touch_side()
	var room := floorf((inner - gap * (count - 1)) / count)
	var band := Vector2(2.8, 3.8) if count == 1 else Vector2(2.6, 3.6)
	if count == 2 and room < ceili(2.6 * h):
		band = Vector2(2.2, 3.0)
	for button: Button in row.get_children():
		var primary: bool = button.get_meta(&"primary_action", false)
		HdWidgets.dress_action(
			button, art, &"brass" if primary else &"ivory", ParchmentSkin.type_px(16)
		)
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var w := minf(room, ParchmentSkin.action_width(button, roundi(h), band))
		_minimum(button, Vector2(w, h), k)
		if is_equal_approx(band.x, 2.2):
			HdNumberInput.inset(button, h, false)


static func _buttons(ui: GameUi) -> HBoxContainer:
	var footer := ui._menu_column.get_node_or_null("NumberActions") as HBoxContainer
	return footer if footer != null else ui._list.get_node_or_null("NumberActions") as HBoxContainer


## 尺寸与字号都登记逻辑值，免得宿主换倍率时被 UiScale.rescale_controls 再放大一次。
## 按设施版式倍率（k×1.5，1280 设计单位）折算，不读 UiScale.factor：宿主可能还没刷新倍率。
static func _minimum(control: Control, pixels: Vector2, k: float) -> void:
	if UiScale.touch_probe.call() and (control is Button or control is Slider):
		pixels.y = maxf(pixels.y, UiScale.target())
	control.custom_minimum_size = pixels
	control.set_meta(&"ui_logical_minimum", pixels / (k * 1.5))


static func _font(control: Control, pixels: int, k: float) -> void:
	control.add_theme_font_size_override(&"font_size", pixels)
	control.set_meta(&"ui_logical_font", pixels / (k * 1.5))


## 银-03 左下提示条（FacilityChrome.hints 在账本卡在场的数量输入时转到这里）。
## 手柄按 NumberPadInput：←→ ±1、LB/RB 一档、Y 直达上限；键盘直接键入数字（数量框不接上下键）。
static func hints(ui: GameUi) -> Dictionary:
	var word: Callable = func(id: String) -> String: return ui.label(TextRef.ui(id))
	var amount: String = word.call("number.hint.amount")
	var confirm: String = word.call("hud.hint.confirm")
	var back: String = word.call("common.back")
	return {
		&"mouse":
		[
			["mouse_wheel", word.call("number.hint.wheel"), amount],
			["mouse_left", word.call("hud.hint.left_click"), confirm],
			["mouse_right", word.call("preferences.hint.right_click"), back],
		],
		&"keyboard": [["", "0–9", amount], ["enter", "Enter", confirm], ["esc", "Esc", back]],
		&"controller":
		[
			["", "←→", amount],
			["", "LB/RB", ui.label(TextRef.ui("number.hint.step", [ui.number_big_step()]))],
			["y", "Y", word.call("number.hint.max")],
			["a", "A", confirm],
			["b", "B", back],
		],
	}
