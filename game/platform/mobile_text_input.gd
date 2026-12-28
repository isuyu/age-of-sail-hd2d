# #209：移动端系统软键盘覆盖层；只用DisplayServer虚拟键盘接口，不依赖原生插件（P1）。
# 覆盖层只负责收集文字，控制字符过滤与空名判断仍由调用方完成。
class_name MobileTextInput
extends CanvasLayer
signal finished(text: String)

const LAYER: int = 64
# 软键盘遮住屏幕下半部，输入框固定放在安全区上部。
const TOP_MARGIN: float = 16.0
const PANEL_WIDTH: float = 560.0
# 依赖可注入，便于无头测试替换真实键盘调用。
var keyboard_show: Callable = DisplayServer.virtual_keyboard_show
var keyboard_hide: Callable = DisplayServer.virtual_keyboard_hide
var edit: LineEdit
var confirm_button: Button
var cancel_button: Button
var restore_button: Button
var status: Label
var cancelled: bool = false
var _owner_ui: GameUi
var _panel: PanelContainer
var _title: Label
var _max_chars: int = 0
var _done: bool = false


## 设施与触屏共用一次输入。取消、缺字和默认值沿用 GameUi 的规则。
static func request(ui: GameUi) -> void:
	ui._panel.hide()
	ui._text_input_open = true
	if is_instance_valid(ui.facility_view) and ui.facility_view.visible:
		var dock := ui.facility_view.dialogue
		dock.state = dock.State.INPUT
		dock.hide()
	var overlay := MobileTextInput.new()
	overlay._owner_ui = ui
	var services := ui.platform as MobilePlatformServices
	if services != null:
		services.attach_input(overlay)
	else:
		overlay.keyboard_show = Callable()
		overlay.keyboard_hide = Callable()
		ui.add_child(overlay)
	overlay.open(
		ui._name_default,
		ui._max_chars,
		[
			ui._title.text,
			ui.label(TextRef.ui("common.confirm")),
			ui.label(TextRef.ui("name.back")),
			ui.label(TextRef.ui("name.restore"))
		]
	)
	ui._edit = overlay.edit
	ui._name_status = overlay.status
	var result: String = await overlay.finished
	ui._text_input_open = false
	if not ui.active or ui._kind != &"name" or ui._edit != overlay.edit:
		return
	if overlay.cancelled:
		ui._cancel_name()
		return
	ui._edit.text = result
	ui._accept_edit()


func _init() -> void:
	layer = LAYER


## captions依次为[标题, 确认, 取消]，缺项用通用符号，保证只用触屏也能结束输入（P7）。
func open(initial: String, max_chars: int, captions: PackedStringArray) -> void:
	_max_chars = max_chars
	var blocker: ColorRect = ColorRect.new()
	blocker.color = Color(0, 0, 0, 0.5)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(blocker)
	_panel = PanelContainer.new()
	add_child(_panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override(&"separation", UiScale.ui_px(4))
	_panel.add_child(column)
	var heading := HBoxContainer.new()
	column.add_child(heading)
	_title = Label.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.text = _caption(captions, 0, "")
	_title.clip_text = true
	_title.visible = not _title.text.is_empty()
	heading.add_child(_title)
	status = Label.new()
	heading.add_child(status)
	status.clip_text = true
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit = LineEdit.new()
	edit.text = _limit(initial)
	edit.max_length = maxi(0, max_chars)
	# 由本层显式调用DisplayServer，避免LineEdit聚焦时再弹一次。
	edit.virtual_keyboard_enabled = false
	edit.caret_column = edit.text.length()
	UiScale.touch_minimum(edit)
	edit.text_submitted.connect(func(_value: String) -> void: confirm())
	edit.gui_input.connect(_edit_input)
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.size_flags_stretch_ratio = 2.5
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", UiScale.ui_px(8))
	column.add_child(row)
	row.add_child(edit)
	edit.text_changed.connect(_validate)
	if captions.size() > 3:
		restore_button = _add_button(
			row,
			captions[3],
			func() -> void:
				edit.text = initial
				_validate(initial)
				NameText.focus(edit, true)
		)
	confirm_button = _add_button(row, _caption(captions, 1, "OK"), confirm)
	cancel_button = _add_button(row, _caption(captions, 2, "×"), cancel)
	for control: Control in [_title, edit, confirm_button, cancel_button]:
		control.add_theme_font_override(&"font", UiSkinHd.font())
	if HdMenuLayout.art != null:
		_style(HdMenuLayout.art)
	_validate(initial)
	_layout()
	_layout.call_deferred()
	if is_inside_tree():
		get_viewport().size_changed.connect(_layout)
	NameText.focus(edit)
	_show_keyboard()


func _style(art: ArtResolver) -> void:
	var size := ParchmentSkin.type_px(14)
	ParchmentSkin.text(status, ParchmentSkin.INK, size)
	var panel := ParchmentSkin.panel(art, UiScale.factor / 1.5)
	panel.set_content_margin_all(UiScale.ui_px(6 if UiScale.is_compact() else 10))
	_panel.add_theme_stylebox_override(&"panel", panel)
	ParchmentSkin.text(_title, ParchmentSkin.INK, size, true)
	var hit := ceilf(44 * UiScale.ui_unit())
	for action: Button in [restore_button, confirm_button, cancel_button]:
		if action == null:
			continue
		HdWidgets.dress_action(
			action, art, &"brass" if action == confirm_button else &"ivory", size
		)
		action.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		action.custom_minimum_size = Vector2(ceilf(hit * 2.25), hit)
	edit.custom_minimum_size.y = hit
	var field := ParchmentSkin.well(art)
	field.set_content_margin_all(UiScale.ui_px(6))
	edit.add_theme_stylebox_override(&"normal", field)
	edit.add_theme_stylebox_override(&"focus", field)
	edit.add_theme_color_override(&"font_color", ParchmentSkin.INK)
	edit.add_theme_color_override(&"caret_color", ParchmentSkin.INK)
	edit.add_theme_font_override(&"font", UiSkinHd.font(true))
	edit.add_theme_font_size_override(&"font_size", size)


func _input(event: InputEvent) -> void:
	if not _done and GameInputActions.pressed(event, &"app_cancel"):
		get_viewport().set_input_as_handled()
		cancel()


func _validate(value: String) -> void:
	var filtered := NameText.printable(_limit(value))
	if filtered != value:
		edit.text = filtered
		edit.caret_column = filtered.length()
	var missing := (
		""
		if not is_instance_valid(_owner_ui)
		else _owner_ui.missing_glyphs(NameText.trim(filtered))
	)
	confirm_button.disabled = not missing.is_empty()
	status.text = (
		_owner_ui.label(TextRef.ui("name.missing_glyph", [missing]))
		if confirm_button.disabled
		else "%d / %d" % [filtered.length(), _max_chars]
	)
	status.tooltip_text = status.text
	status.add_theme_color_override(
		"font_color", Color("942618") if confirm_button.disabled else ParchmentSkin.INK
	)


func confirm() -> void:
	if is_instance_valid(edit):
		_validate(edit.text)
		if confirm_button.disabled:
			return
	_finish(_limit(edit.text) if is_instance_valid(edit) else "")


func cancel() -> void:
	cancelled = true
	_finish("")


func is_open() -> bool:
	return not _done


func _add_button(parent: Control, caption: String, callback: Callable) -> Button:
	var button: Button = Button.new()
	button.text = caption
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiScale.touch_minimum(button)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _caption(captions: PackedStringArray, index: int, fallback: String) -> String:
	return (
		captions[index] if index < captions.size() and not captions[index].is_empty() else fallback
	)


func _limit(value: String) -> String:
	return value.left(_max_chars) if _max_chars > 0 else value


func _edit_input(event: InputEvent) -> void:
	# 玩家收起键盘后再点输入框要能重新弹出。
	var touch: InputEventScreenTouch = event as InputEventScreenTouch
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if (touch != null and touch.pressed) or (mouse != null and mouse.pressed):
		_show_keyboard()


func _show_keyboard() -> void:
	if _done or not keyboard_show.is_valid():
		return
	var limit: int = _max_chars if _max_chars > 0 else -1
	keyboard_show.call(
		edit.text, Rect2(), DisplayServer.KEYBOARD_TYPE_DEFAULT, limit, edit.text.length(), -1
	)


func _layout() -> void:
	if not is_inside_tree() or not is_instance_valid(_panel):
		return
	var safe: Rect2 = DisplayLayout.control_safe_rect(get_viewport().get_visible_rect().size)
	var width: float = maxf(
		44.0, minf(safe.size.x * 0.92, maxf(540 * UiScale.device_factor, UiScale.px(PANEL_WIDTH)))
	)
	_panel.size = Vector2(width, 0)
	var top := float(UiScale.px(TOP_MARGIN))
	if is_instance_valid(_owner_ui) and _owner_ui.facility_view.visible:
		top = (
			_owner_ui.facility_view.hd_bar.get_global_rect().end.y
			- safe.position.y
			+ 4 * UiScale.device_factor
		)
	_panel.position = (
		safe.position
		+ Vector2((safe.size.x - width) * 0.5, minf(top, safe.size.y * 0.48 - _panel.size.y))
	)


func _finish(text: String) -> void:
	if _done:
		return
	_done = true
	if keyboard_hide.is_valid():
		keyboard_hide.call()
	finished.emit(text)
	queue_free()
