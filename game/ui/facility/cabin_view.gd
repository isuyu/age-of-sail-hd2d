# A3 ⑧ 改造舱室一屏（定稿帧 12，分镜 船-07）：工作台左边船名、船型与船图，右边“船员舱”“炮舱”两条
# 数量调节（−／数量／＋、滑条、两端上下限），炮舱改小要拆炮时挂红字纸签；下面即时算载货量，收费时写
# “改造费　付后”。接管 CabinSpec；“确定”交回 Choice(船员舱)，炮舱写在 text 里，
# 由 CabinRelay 按原顺序依次作答；“取消”走取消。预览只读 CabinSpec.preview，不算规则。
class_name CabinView
extends UiScreen

const WARN_INK: Color = Color("a02416")

var _spec: CabinSpec
var _art: ArtResolver
var _crew: HdStepper
var _guns: HdStepper
var _removed: Control
var _cargo: Label
var _fee: Label
var _ok: Button
var _cancel: Button
## 0 船员舱、1 炮舱、2 按钮行。
var _row: int = 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	UiScale.listen(_rebuild)
	hide()


func present(menu: MenuSpec) -> bool:
	if not menu is CabinSpec or HdMenuLayout.art == null:
		return false
	_crew = null
	_guns = null
	_spec = menu as CabinSpec
	_art = HdMenuLayout.art
	_row = 0
	show()
	_rebuild()
	return true


func covers_dialogue() -> bool:
	return true


func hides_dialogue() -> bool:
	return true


func steppers() -> Array[HdStepper]:
	return [_crew, _guns]


func cargo_text() -> String:
	return _cargo.text if is_instance_valid(_cargo) else ""


func fee_text() -> String:
	return _fee.text if is_instance_valid(_fee) and _fee.visible else ""


func removed_tag() -> Control:
	return _removed


func ok_button() -> Button:
	return _ok


## ↑↓ 换滑条（再往下到按钮），←→ 调当前滑条或在按钮间换；确认键即“确定”。
func handle_input(event: InputEvent) -> bool:
	if (
		_row < 2
		and is_instance_valid(_crew)
		and HdEditableNumber.handle_digit(event, (_crew if _row == 0 else _guns).box)
	):
		return true
	if HdEditableNumber.digit_char(event) == "0":
		return true
	return _navigation_input(event)


func _navigation_input(event: InputEvent) -> bool:
	if _crew == null:
		return false
	for action: StringName in [&"app_up", &"app_down"]:
		if GameInputActions.pressed(event, action, true):
			_row = clampi(_row + (-1 if action == &"app_up" else 1), 0, 2)
			_mark_row()
			return true
	for action: StringName in [&"app_left", &"app_right"]:
		if GameInputActions.pressed(event, action, true):
			var step: int = -1 if action == &"app_left" else 1
			if _row < 2:
				var stepper: HdStepper = _crew if _row == 0 else _guns
				stepper.set_value(stepper.value + step)
			else:
				var focused: Control = get_viewport().gui_get_focus_owner()
				(_cancel if focused == _ok else _ok).grab_focus()
			return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		if _row == 2 and get_viewport().gui_get_focus_owner() == _cancel:
			host.cancel()
		else:
			_submit()
		return true
	return false


func _k() -> float:
	return UiScale.ui_unit() / 1.5


func _rebuild() -> void:
	if not visible or _spec == null:
		return
	var k: float = _k()
	HdNumberGhost.release(host)
	HdPickList.dress_hints.call_deferred(host.facility_view.key_hints, _art)
	var room := HdPickList.work_area(host)
	var narrow := room.size.x < UiScale.ui_px(540)
	var tight := room.size.y < UiScale.ui_px(246) and UiScale.user_factor > 1
	var pad := UiScale.ui_px(5 if tight else (9 if UiScale.is_compact() else 20))
	var gap := UiScale.ui_px(8)
	var width := minf(room.size.x, UiScale.ui_px(748))
	var right_width := roundf(maxf(width * 0.52, UiScale.ui_px(226 if narrow else 280)))
	size = get_viewport_rect().size
	var keep: Vector2i = (
		Vector2i(_crew.value, _guns.value)
		if is_instance_valid(_crew) and is_instance_valid(_guns)
		else Vector2i(_spec.crew, _spec.guns)
	)
	var bench := HdWorkbench.build(self, _art, "", k)
	var paper := ParchmentSkin.panel(_art, k)
	paper.set_content_margin_all(pad)
	bench.add_theme_stylebox_override(&"panel", paper)
	var body := HBoxContainer.new()
	body.add_theme_constant_override(&"separation", gap)
	bench.add_child(body)
	var left := width - 2 * pad - gap - right_width
	var side := _ship_side(left, k)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = left
	body.add_child(scroll)
	scroll.add_child(side)
	HdPickList.dress_scroll(scroll, side, _art)
	side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = right_width
	right.add_theme_constant_override(&"separation", 0 if UiScale.is_compact() else gap)
	body.add_child(right)
	_crew = _block(right, "shipyard.cabins.crew", _spec.crew_min, _spec.crew_max, keep.x, k, tight)
	_guns = _block(right, "shipyard.cabins.guns", 0, _spec.gun_slots, keep.y, k, tight)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override(&"separation", gap)
	right.add_child(buttons)
	_ok = Button.new()
	buttons.add_child(_ok)
	_ok.text = host.label(TextRef.ui("shipyard.cabins.ok"))
	_ok.name = "Ok"
	_ok.pressed.connect(_submit)
	_crew.guard_submit(_ok)
	_guns.guard_submit(_ok)
	_crew.box.get_line_edit().focus_entered.connect(func() -> void: _row = 0)
	_guns.box.get_line_edit().focus_entered.connect(func() -> void: _row = 1)
	_cancel = Button.new()
	buttons.add_child(_cancel)
	_cancel.text = host.label(TextRef.ui("common.cancel"))
	_cancel.name = "Cancel"
	_cancel.pressed.connect(host.cancel)
	var height := maxi(UiScale.ui_px(44), ceili(UiScale.target()))
	var compact := right_width - gap < 5.2 * height
	var band := Vector2(2.2, 3.0) if compact else Vector2(2.6, 3.6)
	for button: Button in [_ok, _cancel]:
		HdWidgets.dress_action(
			button, _art, &"brass" if button == _ok else &"ivory", ParchmentSkin.type_px(16)
		)
		var preferred := ParchmentSkin.action_width(button, height, band)
		button.custom_minimum_size = Vector2(
			minf(preferred, floorf((right_width - gap) / 2)), height
		)
		MenuFocus.follow_pointer(button)
		button.focus_entered.connect(func() -> void: _row = 2)
	for button: Button in [_crew.minus, _crew.plus, _guns.minus, _guns.plus]:
		MenuFocus.follow_pointer(button)
		var index: int = 0 if button in [_crew.minus, _crew.plus] else 1
		button.focus_entered.connect(func() -> void: _row = index)
	_crew.changed.connect(func(_value: int) -> void: _refresh())
	_guns.changed.connect(func(_value: int) -> void: _refresh())
	_refresh()
	bench.minimum_size_changed.connect(
		func() -> void:
			bench.size = Vector2(
				width,
				minf(
					room.size.y,
					(
						maxf(
							right.get_combined_minimum_size().y, side.get_combined_minimum_size().y
						)
						+ 2 * pad
					)
				)
			),
		CONNECT_DEFERRED
	)
	bench.size = Vector2(
		width,
		minf(
			room.size.y,
			maxf(right.get_combined_minimum_size().y, side.get_combined_minimum_size().y) + 2 * pad
		)
	)
	bench.global_position = room.position
	_mark_row()


func _ship_side(width: float, k: float) -> VBoxContainer:
	var side := VBoxContainer.new()
	side.name = "Ship"
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	side.custom_minimum_size.x = width
	side.add_theme_constant_override(&"separation", UiScale.ui_px(4))
	var title := HdWidgets.line(side, host.label(_spec.title), 30, ParchmentSkin.INK, k, true)
	title.name = "HdTitle"
	title.add_theme_font_size_override(&"font_size", ParchmentSkin.type_px(20))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	TextFit.apply(title, TextFit.Mode.WRAP)
	var rule := Panel.new()
	rule.add_theme_stylebox_override(&"panel", ParchmentSkin.rule(_art))
	rule.custom_minimum_size.y = UiScale.ui_px(2)
	side.add_child(rule)
	var names := PackedStringArray()
	for ref: TextRef in [_spec.ship_name, _spec.type_name]:
		if ref != null:
			names.append(host.label(ref))
	var heading := HdWidgets.line(side, "\n".join(names), 24, ParchmentSkin.INK, k, true)
	heading.add_theme_font_size_override(&"font_size", ParchmentSkin.type_px(15))
	heading.name = "ShipName"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.visible = not names.is_empty()
	TextFit.apply(heading, TextFit.Mode.WRAP)
	var picture := TextureRect.new()
	picture.name = "Picture"
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.texture = ShipArt.picture(_art, _spec.ship_type)
	ShipArt.fit(
		picture,
		Vector2(width, minf(width * 0.56, UiScale.ui_px(58 if UiScale.is_compact() else 132)))
	)
	picture.custom_minimum_size.x = 0
	picture.visible = width > UiScale.ui_px(130)
	side.add_child(picture)
	var cargo_row := HBoxContainer.new()
	cargo_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cargo_row.add_theme_constant_override(&"separation", UiScale.ui_px(6))
	side.add_child(cargo_row)
	var caption := HdWidgets.line(
		cargo_row, host.label(TextRef.ui("shipyard.detail_cargo")), 24, ParchmentSkin.NOTE, k
	)
	_cargo = HdWidgets.line(cargo_row, "", 24, ParchmentSkin.INK, k, true)
	_cargo.name = "Cargo"
	if width < UiScale.ui_px(130):
		for field: Label in [caption, _cargo]:
			field.add_theme_font_size_override(&"font_size", UiScale.ui_px(13))
	_fee = HdWidgets.line(side, "", 24, ParchmentSkin.INK, k, true)
	_fee.name = "Fee"
	_fee.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fee.add_theme_font_size_override(&"font_size", ParchmentSkin.type_px(13))
	TextFit.apply(_fee, TextFit.Mode.WRAP)
	_fee.visible = _spec.charge
	_removed = HBoxContainer.new()
	_removed.name = "Removed"
	(_removed as HBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	side.add_child(_removed)
	return side


## 标题与范围放入步进器首行，把下一整行留给滑轨。
func _block(
	parent: VBoxContainer, key: String, low: int, high: int, start: int, k: float, tight: bool
) -> HdStepper:
	var stepper := HdStepper.make(_art, k, low, high, start)
	stepper.name = "Crew" if parent.get_child_count() == 0 else "Guns"
	stepper.add_theme_constant_override(&"separation", 0)
	parent.add_child(stepper)
	var row := stepper.get_child(0) as HBoxContainer
	row.add_theme_constant_override(&"separation", UiScale.ui_px(4))
	var head := VBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override(&"separation", 0)
	row.add_child(head)
	row.move_child(head, 0)
	var title := HdWidgets.line(head, host.label(TextRef.ui(key)), 24, ParchmentSkin.INK, k, true)
	var span := host.label(TextRef.ui("shipyard.cabins.range", [low, high]))
	var limits := HdWidgets.line(head, span, 20, ParchmentSkin.NOTE, k)
	title.add_theme_font_size_override(
		&"font_size", UiScale.ui_px(16) if tight else ParchmentSkin.type_px(16)
	)
	limits.add_theme_font_size_override(
		&"font_size", UiScale.ui_px(13) if tight else ParchmentSkin.type_px(13)
	)
	var hit := maxf(UiScale.target(), UiScale.ui_px(44))
	for button: Button in [stepper.minus, stepper.plus]:
		HdWidgets.dress_action(button, _art, &"wood", ParchmentSkin.type_px(20))
		button.custom_minimum_size = Vector2.ONE * hit
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var field := row.get_node(^"HdStepperField") as PanelContainer
	field.add_theme_stylebox_override(&"panel", ParchmentSkin.well(_art))
	field.custom_minimum_size = Vector2.ONE * hit
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stepper.box.custom_minimum_size = Vector2.ONE * hit
	stepper.box.get_line_edit().add_theme_font_size_override(
		&"font_size", ParchmentSkin.type_px(16)
	)
	HdWidgets.dress_slider(stepper.slider, _art)
	stepper.slider.custom_minimum_size.x = 0
	stepper.slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stepper.slider.editable = high > low
	return stepper


func _refresh() -> void:
	if not _spec.preview.is_valid():
		return
	var preview: Dictionary = _spec.preview.call(_crew.value, _guns.value)
	if preview.get("valid", false) != true:
		return
	var overload: bool = preview.get("overload", false)
	var cargo: int = preview.get("cargo_capacity", 0)
	_cargo.text = host.label(TextRef.ui("shipyard.detail_number", [cargo]))
	_cargo.add_theme_color_override(&"font_color", WARN_INK if overload else ParchmentSkin.INK)
	for child: Node in _removed.get_children():
		_removed.remove_child(child)
		child.queue_free()
	var removed: int = preview.get("guns_removed", 0)
	if removed > 0:
		var text := host.label(TextRef.ui("shipyard.cabins.guns_removed", [removed]))
		var tag := HdWidgets.line(_removed, text, 21, WARN_INK, _k(), true)
		tag.name = "RemovedTag"
	if _spec.charge:
		var fee: int = preview.get("fee", 0)
		var after: int = preview.get("cash_after", 0)
		_fee.text = host.label(
			TextRef.ui(
				"shipyard.cabins.fee",
				[
					host.label(TextRef.ui("trade.coins", [fee])),
					host.label(DisplayFormat.purse(after))
				]
			)
		)
		_fee.text = _fee.text.replace("　", "\n")


func _mark_row() -> void:
	if _row == 0:
		_crew.plus.grab_focus()
	elif _row == 1:
		_guns.plus.grab_focus()
	elif get_viewport().gui_get_focus_owner() != _cancel:
		_ok.grab_focus()


func _submit() -> void:
	if not visible or _crew == null:
		return
	if _crew.corrected() or _guns.corrected():
		return
	var choice: Choice = Choice.answer(_crew.value)
	choice.text = str(_guns.value)
	host.submit(choice)
