# 单货柜台数量与讲价出价输入框（UX-016）：复用与码头一键补给同款的可见可编辑 SpinBox，
# 支持点击与裸按数字键 0–9 直接输入，拦截裸按 0 避免穿透为 app_cancel 关闭整页。
class_name TradeDeskNumber
extends RefCounted


static func action_height(_k: float) -> float:
	return ceilf(44 * UiScale.ui_unit())


static func action_y(desk: TradeDeskView) -> float:
	var pad := UiScale.ui_px(8 if UiScale.is_compact() else 16)
	return floorf(desk._card_rect.end.y * desk._k) - pad - action_height(desk._k)


static func ship_height(k: float) -> float:
	return action_height(k)


static func _side(k: float) -> float:
	return action_height(k)


static func status_height(desk: TradeDeskView) -> float:
	if desk._spec.mode == &"market_buy" and desk._spec.ships.size() > 1:
		return ShipSelector.summary_height()
	if UiScale.is_compact() and desk._spec.ships.size() == 1:
		return UiScale.ui_px(29)
	return ship_height(desk._k)


static func ship_y(desk: TradeDeskView) -> float:
	var k := desk._k
	var end := TradeDeskMarks._summary_top(desk) * k
	var ideal := desk._card_rect.position.y * k + UiScale.ui_px(56 if UiScale.is_compact() else 87)
	return floorf(minf(ideal, end - status_height(desk) - 2 * _side(k) - 2))


static func build(
	board: Control,
	art: ArtResolver,
	k: float,
	low: int,
	high: int,
	value: int,
	on_changed: Callable,
	apply_cb: Callable
) -> Array[Range]:
	var upper: int = maxi(low, high)
	var box: SpinBox = SpinBox.new()
	box.name = "TradeNumber"
	HdNumberInput._hide_spin_buttons(box)
	box.min_value = low
	box.max_value = upper
	box.step = 1
	box.value = clampi(value, low, upper)
	box.editable = upper > low
	box.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var edit: LineEdit = box.get_line_edit()
	edit.add_theme_constant_override(&"minimum_character_width", 1)
	edit.add_theme_font_override(&"font", UiSkinHd.font(true))
	edit.add_theme_font_size_override(&"font_size", TextFit.font_size(40, k))
	edit.add_theme_color_override(&"font_color", ParchmentSkin.INK)
	edit.add_theme_color_override(&"font_uneditable_color", ParchmentSkin.MUTED)
	var field_box := ParchmentSkin.well(art)
	edit.add_theme_font_size_override(&"font_size", ParchmentSkin.type_px(18))
	for state: StringName in [&"normal", &"focus", &"read_only"]:
		edit.add_theme_stylebox_override(state, field_box)
	board.add_child(box)
	var slider := HdNumberInput.slider(box, art, k)
	slider.name = "TradeSlider"
	HdWidgets.dress_slider(slider, art)
	slider.custom_minimum_size.y = _side(k)
	slider.editable = upper > low
	board.add_child(slider)
	box.value_changed.connect(on_changed)
	HdEditableNumber.attach(box, slider, apply_cb)
	var side := _side(k)
	for delta: int in [-1, 1]:
		var step := Button.new()
		step.text = "−" if delta < 0 else "+"
		step.focus_mode = Control.FOCUS_NONE
		step.size = Vector2.ONE * side
		HdWidgets.dress_action(step, art, &"wood", ParchmentSkin.type_px(20))
		step.disabled = upper <= low
		step.name = "TradeMinus" if delta < 0 else "TradePlus"
		board.add_child(step)
		step.button_down.connect(
			func() -> void:
				HdEditableNumber.clear_blocked(box)
				HdEditableNumber.commit_edit(box, slider, apply_cb)
		)
		step.pressed.connect(func() -> void: HdNumberInput.adjust(box, box.value + delta))
	return [box, slider]


## 轨道居于船况和数字行之间，整行透明触区与左右按钮不重叠。
static func arrange(desk: TradeDeskView) -> void:
	var board := desk._board
	var k := desk._k
	var side := _side(k)
	var pad := UiScale.ui_px(10 if UiScale.is_compact() else 20)
	var left := roundf(desk._card_rect.position.x * k) + pad
	var right := roundf(desk._card_rect.end.x * k) - pad
	var top := ship_y(desk) + status_height(desk)
	var end := TradeDeskMarks._summary_top(desk) * k
	var gap := maxf(0, end - top - 2 * side)
	var y := floorf(end - side - gap * 0.38)
	var rail_y := floorf((top + y - side) * 0.5)
	place_controls(desk, board, k, left, right, y, rail_y)


static func place_controls(
	desk: TradeDeskView,
	board: Control,
	k: float,
	left: float,
	right: float,
	y: float,
	rail_y: float
) -> void:
	var side := _side(k)
	var space := float(UiScale.ui_px(4 if right - left < side * 5.4 else 8))
	var max_w := floorf(clampf(right - left - side * 3.2 - 3 * space, side * 1.26, side * 1.8))
	var plus_x := right - max_w - space - side
	var minus := board.get_node("TradeMinus") as Button
	var plus := board.get_node("TradePlus") as Button
	minus.position = Vector2(left, y)
	plus.position = Vector2(plus_x, y)
	desk._number.position = Vector2(left + side + space, y)
	desk._number.size = Vector2(plus_x - left - side - 2 * space, side)
	var maximum := roundi(desk._number.max_value)
	var limit := Button.new()
	limit.name = "TradeMax"
	limit.text = desk._ui("number.hint.max")
	limit.focus_mode = Control.FOCUS_NONE
	limit.position = Vector2(right - max_w, y)
	limit.size = Vector2(max_w, side)
	HdWidgets.dress_action(limit, desk._art, &"ivory", ParchmentSkin.type_px(15))
	limit.disabled = maximum <= 0
	limit.pressed.connect(_preset.bind(desk, maximum))
	board.add_child(limit)
	desk._slider.position = Vector2(left, rail_y)
	desk._slider.size = Vector2(right - left, side)
	desk._slider.set_block_signals(true)
	desk._slider.min_value = 1 if maximum > 0 and desk._spec.stage == &"trade" else 0
	desk._slider.set_block_signals(false)


static func _preset(desk: TradeDeskView, value: int) -> void:
	HdEditableNumber.clear_blocked(desk._number)
	desk._commit_amount_edit()
	HdNumberInput.adjust(desk._number, value)
