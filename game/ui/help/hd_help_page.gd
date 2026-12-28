# A4 帮助页的 HD 版式（分镜 local/ui-spec/A4-其余四项分镜.md 第 3 节，定稿帧 帮-02、03、04、06、07；
# 用户 2026-11-18 选 帮-1 A 顶部六页签）。内容、翻页与关闭的口径沿用 ModernHelp，只换画面：
# 羊皮纸面板、六个页签；“操作”页是两栏键位表（只显示当前设备，页内小页签可切鼠标／键盘／手柄）加三段说明；
# 其余页是分区小标题加正文；“许可证”页是长文，右侧滚动条、上下沿渐隐，翻页键改作整屏翻、左右换页。
# 仅依赖文案和输入映射，不持有会话、交互或随机流。矩形按 1920×1080 写，乘界面倍率 k。
class_name HdHelpPage
extends ModernHelp

const PANEL: Rect2 = Rect2(260, 110, 1400, 860)
const TITLE_HEIGHT: float = 64.0
const TITLE_LIFT: float = 26.0
const TAB: Vector2 = Vector2(200, 66)
const TAB_GAP: float = 8.0
const TAB_Y: float = 186.0
const RULE_Y: float = 254.0
## 操作页正文区（页签下到页脚上），内容超出时在这里滚。
## 说明三段排到“返回”钮左侧那一截（定稿帧 帮-02），所以比文字页的正文区长。
const KEYS_VIEW: Rect2 = Rect2(320, 262, 1260, 640)
const DEVICE_TAB: Vector2 = Vector2(118, 50)
const KEY_ROW: float = 46.0
const KEY_NAME: float = 120.0
## 文字页（存档、时限、设置、致谢）与许可证页的正文区。
const TEXT_VIEW: Rect2 = Rect2(380, 362, 1160, 496)
const LONG_VIEW: Rect2 = Rect2(340, 336, 1200, 522)
## 触点下限（像素）：1280 档按 2/3 缩后不到 44 的按钮补到 44。
const TOUCH: float = 44.0
## 操作页的十二行：动作与取键位的输入动作（全屏是系统键，固定不能改）。
const KEY_ROWS: Array[StringName] = [
	&"app_confirm",
	&"app_cancel",
	&"app_menu",
	&"app_page_up",
	&"app_page_down",
	&"app_info",
	&"app_sidebar_1",
	&"app_fleet",
	&"app_sidebar_2",
	&"app_destination",
	&"app_stop",
	&"app_preferences",
	&"app_fullscreen",
]
## 鼠标固定键：确认左键、取消右键、翻页滚轮；其余点画面上的按钮。
const MOUSE_CAPS: Dictionary[StringName, String] = {
	&"app_confirm": "mouse_left",
	&"app_cancel": "mouse_right",
	&"app_page_up": "mouse_wheel",
	&"app_page_down": "mouse_wheel",
}
const DEVICE_KEYS: Array[StringName] = [&"mouse", &"keyboard", &"controller"]

## 操作页显示哪种设备的键位：跟着最近一次输入走，点小页签可改。
var device: StringName = &"touch" if UiScale.mobile_layout else &"keyboard"
## RC-470：指针按着时收到的换设备请求（空表示没有待换的）。
var _pending_device: StringName = &""
var _art: ArtResolver
var _k: float = 1.0
var _origin: Vector2 = Vector2.ZERO
var _area: Rect2 = Rect2()
var _canvas: Control
var _page_root: Control
var _tabs: Array[Button] = []
var _device_tabs: Array[Button] = []
var _clip: ScrollContainer
var _keys: Control
var _units: Array[Vector2] = []
var _body_clip: ScrollContainer
var _jump := RivetInput.new()
var _paper: Rect2
var _progress: VScrollBar
var _finger := -1
var _press_y := 0.0
var _scroll_from := 0.0
var _hints: HdKeyHints


func open(text: TextService, layout: StringName) -> void:
	GameInputActions.ensure()
	_text = text
	_layout = layout
	page = 0
	_build()
	show()
	_done.grab_focus()


func fit_area(area: Rect2) -> void:
	# 帮助页铺满整屏（面板在屏幕中央的固定位置），不随安全区缩进。
	var screen: Rect2 = get_viewport().get_visible_rect() if is_inside_tree() else area
	if screen == _area and is_instance_valid(_canvas):
		return
	_area = screen
	if _text != null:
		_build()
		if visible:
			_done.grab_focus()


func turn_page(direction: int) -> void:
	var previous: int = page
	page = clampi(page + direction, 0, PAGES.size() - 1)
	ui_sound.emit(&"cursor" if previous != page else &"reject")
	_refresh()


## 操作页的键位表里，这一行在当前设备下列出的键帽 [图形键名, 键帽文字]。
func row_caps(action: StringName) -> Array[PackedStringArray]:
	if device == &"mouse":
		var result: Array[PackedStringArray] = []
		if MOUSE_CAPS.has(action):
			result.append(PackedStringArray([MOUSE_CAPS[action], ""]))
		return result
	# 只列单键：带修饰键的组合（Shift+=、全屏的两组组合键）一行里放不下，全部键位在“按键设置”里看。
	var kind: String = "keyboard" if device == &"keyboard" else "gamepad"
	var caps: Array[PackedStringArray] = []
	var seen: PackedStringArray = []
	for event: InputEvent in InputMap.action_get_events(action):
		var key: InputEventKey = event as InputEventKey
		var pad: InputEventJoypadButton = event as InputEventJoypadButton
		if (kind == "keyboard" and key == null) or (kind == "gamepad" and pad == null):
			continue
		if (
			key != null
			and (key.shift_pressed or key.ctrl_pressed or key.alt_pressed or key.meta_pressed)
		):
			continue
		var cap: PackedStringArray = GameInputBindings.event_cap(event, _text)
		if cap[0] + "|" + cap[1] not in seen:
			seen.append(cap[0] + "|" + cap[1])
			caps.append(cap)
	return caps


## RC-470：指针按着时不换（“操作”页换设备会重建整页，按中的设备分页被换掉，键盘操作过后第一次用鼠标
## 点分页没反应）；与提示条同一做法，推迟到松开后那一帧，按住期间只认最后一次请求。
func set_device(value: StringName) -> void:
	if UiScale.mobile_layout:
		_pending_device = &"controller" if value == &"controller" else &"touch"
	else:
		_pending_device = &"mouse" if value == &"touch" else value
	_settle_device()


func _settle_device() -> void:
	if _pending_device.is_empty() or UiScale.wait_release(_settle_device):
		return
	var value: StringName = _pending_device
	_pending_device = &""
	if value == device or (value not in DEVICE_KEYS and value != &"touch"):
		return
	device = value
	if is_instance_valid(_canvas) and PAGES[page] == "controls":
		_refresh()
	elif is_instance_valid(_hints):
		_refresh_hints()


func _px(rect: Rect2) -> Rect2:
	return Rect2((_origin + rect.position * _k).round(), (rect.size * _k).round())


func _put(node: Control, rect: Rect2) -> void:
	var placed: Rect2 = _px(rect)
	node.position = placed.position
	node.size = placed.size


func _build() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	if _art == null:
		_art = ArtResolver.new()
	if not _area.has_area():
		_area = get_viewport().get_visible_rect() if is_inside_tree() else Rect2(0, 0, 1920, 1080)
	add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	position = _area.position
	size = _area.size
	_k = minf(_area.size.x / 1920.0, _area.size.y / 1080.0)
	_origin = ((_area.size - Vector2(1920, 1080) * _k) * 0.5).round()
	if UiScale.is_compact():
		var safe: Rect2 = DisplayLayout.control_safe_rect(_area.size)
		_k = minf(safe.size.x / 1920, safe.size.y / 1080)
		_origin = (safe.get_center() - Vector2(960, 540) * _k).round()
	_canvas = Control.new()
	_canvas.name = "Canvas"
	_canvas.size = size
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_canvas)
	# 背后画面模糊压暗，与设置面板同一处理（设置面板此时已收起）。
	var shade: ColorRect = ColorRect.new()
	shade.name = "Shade"
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var blur: Shader = Shader.new()
	blur.code = PreferencesPanel.BLUR_SHADER
	var blurred: ShaderMaterial = ShaderMaterial.new()
	blurred.shader = blur
	shade.material = blurred
	_canvas.add_child(shade)
	var paper: Panel = Panel.new()
	paper.name = "Paper"
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.add_theme_stylebox_override(&"panel", HdPaper.panel(_art, _k, Vector2.ZERO))
	_canvas.add_child(paper)
	var usable := DisplayLayout.control_safe_rect(size)
	var extent := (usable.size * Vector2(0.86, 0.85)).min(Vector2(920, 556) * UiScale.ui_unit())
	if UiScale.is_compact():
		extent.x = minf(extent.x, usable.size.x - 2 * ceilf(PreferenceGear.slot_width() + 1))
	_paper = Rect2((usable.get_center() - extent / 2).round(), extent.round())
	paper.position = _paper.position
	paper.size = _paper.size
	_build_title()
	_build_tabs()
	_page_root = Control.new()
	_page_root.name = "Page"
	_page_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.add_child(_page_root)
	# 长文正文：沿用 ModernHelp 的 _body（各页文字都写进它，操作页时收起）。
	_body = RichTextLabel.new()
	_body.name = "Body"
	_body.bbcode_enabled = false
	_body.scroll_active = false
	_body.fit_content = true
	_body.selection_enabled = false
	_body.focus_mode = Control.FOCUS_NONE
	_body.add_theme_stylebox_override(&"normal", StyleBoxEmpty.new())
	_body.add_theme_font_override(&"normal_font", UiSkinHd.font(false))
	_body.add_theme_color_override(&"default_color", ParchmentSkin.INK)
	_body_clip = _scroll(_canvas, "BodyClip")
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body_clip.add_child(_body)
	_done = _foot_button()
	# 页签取代了“上一页”“下一页”；两个钮留着不显示，给按钮口径的调用方（走查、验收用例）用。
	_previous = Button.new()
	_next = Button.new()
	for hidden: Button in [_previous, _next]:
		hidden.hide()
		_canvas.add_child(hidden)
	_previous.pressed.connect(func() -> void: turn_page(-1))
	_next.pressed.connect(func() -> void: turn_page(1))
	_hints = HdKeyHints.new()
	_hints.steady = true
	_hints.drawn_caps = true
	_hints.min_width = 0.0
	_canvas.add_child(_hints)
	_hints.set_art(_art)
	_refresh()


func _build_title() -> void:
	_title = HdWidgets.line(_canvas, _label("heading"), 28, ParchmentSkin.HEADING, _k, true)
	ParchmentSkin.text(_title, ParchmentSkin.HEADING, ParchmentSkin.type_px(21), true)
	_title.name = "Title"
	_title.position = _paper.position + Vector2(UiScale.ui_px(20), UiScale.ui_px(8))
	_title.size = Vector2(_paper.size.x - UiScale.ui_px(94), UiScale.ui_px(44))


func _build_tabs() -> void:
	_tabs.clear()
	var pad := UiScale.ui_px(16)
	var width := (_paper.size.x - 2 * pad) / PAGES.size()
	var h := maxf(UiScale.target(), ceilf(44 * UiScale.ui_unit()))
	var y := _paper.position.y + UiScale.ui_px(56)
	for index: int in PAGES.size():
		var tab := _tab(_label("tab." + PAGES[index]), 26)
		tab.name = "Tab_" + PAGES[index]
		_canvas.add_child(tab)
		tab.position = Vector2(_paper.position.x + pad + roundf(width * index), y)
		tab.size = Vector2(roundf(width * (index + 1)) - roundf(width * index), h)
		tab.pressed.connect(_pick_page.bind(index))
		_tabs.append(tab)


func _tab(text: String, size: int) -> Button:
	var tab: Button = Button.new()
	tab.text = text
	tab.focus_mode = Control.FOCUS_NONE
	tab.add_theme_font_override(&"font", UiSkinHd.font(true))
	tab.add_theme_font_size_override(&"font_size", TextFit.font_size(size, _k))
	for color: StringName in [
		&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"
	]:
		tab.add_theme_color_override(color, ParchmentSkin.INK)
	return tab


func _dress_tab(tab: Button, chosen: bool) -> void:
	HdWidgets.dress_action(tab, _art, &"wood" if chosen else &"ivory", ParchmentSkin.type_px(15))
	tab.add_theme_font_override(&"font", UiSkinHd.font(chosen))


func _foot_button() -> Button:
	var button := Button.new()
	button.name = "CloseHelp"
	button.accessibility_name = _text.plain(TextRef.ui("common.back"))
	_canvas.add_child(button)
	HdWidgets.dress_close(button, _art)
	button.size = button.custom_minimum_size
	button.position = Vector2(
		_paper.end.x - UiScale.ui_px(12) - button.size.x, _paper.position.y + UiScale.ui_px(8)
	)
	button.pressed.connect(_close)
	return button


func _scroll(parent: Control, id: String) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.name = id
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	FrameScrollController.dress_bar(scroll.get_v_scroll_bar(), _art)
	return scroll


func _pick_page(index: int) -> void:
	if index != page:
		turn_page(index - page)


func _refresh() -> void:
	if not is_instance_valid(_canvas):
		return
	for index: int in _tabs.size():
		_dress_tab(_tabs[index], index == page)
	for child: Node in _page_root.get_children():
		_page_root.remove_child(child)
		child.queue_free()
	_clip = null
	_keys = null
	_device_tabs.clear()
	_previous.disabled = page == 0
	_next.disabled = page == PAGES.size() - 1
	var kind: String = PAGES[page]
	_body.visible = kind != "controls"
	_body_clip.visible = _body.visible
	match kind:
		"controls":
			_body.text = "" if device == &"touch" else controls_text()
			_controls_page()
		"licenses":
			_long_page()
		_:
			_text_page(kind)
	_progress = (_clip if _clip != null else _body_clip).get_v_scroll_bar()
	_finger = -1
	_progress.value = 0
	_refresh_hints()


func _text_page(kind: String) -> void:
	_body.text = _label(kind)
	_dress_body(26, 13, 22)


func _long_page() -> void:
	_body.text = licenses_text()
	_dress_body(24, 12, 12)


func _dress_body(size: int, line_gap: int, paragraph_gap: int) -> void:
	_body_clip.position = _reading_view().position
	_body_clip.size = _reading_view().size
	_body.custom_minimum_size.x = _content_width(_body_clip)
	_body.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_body.size.x = _body.custom_minimum_size.x
	_body.add_theme_font_size_override(
		&"normal_font_size", ParchmentSkin.type_px(15 if size == 26 else 14)
	)
	_body.add_theme_constant_override(&"line_separation", roundi(line_gap * _k))
	_body.add_theme_constant_override(&"paragraph_separation", roundi(paragraph_gap * _k))


## 操作页：左上“键位”、右上设备小页签；两栏键位表；下面三段说明。
func _controls_page() -> void:
	_clip = _scroll(_page_root, "Keys")
	_clip.position = _reading_view().position
	_clip.size = _reading_view().size
	_keys = Control.new()
	_keys.name = "Content"
	_keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.add_child(_keys)
	_keys.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var wide := _content_width(_clip)
	var head: float = maxf(DEVICE_TAB.y * _k, UiScale.ui_px(44))
	var title: Label = HdWidgets.line(_keys, _label("keys"), 26, ParchmentSkin.INK, _k, true)
	title.position = Vector2(0, 14.0 * _k).round()
	title.size = Vector2(300.0 * _k, head)
	if UiScale.mobile_layout:
		title.text = _label("device.touch" if device == &"touch" else "device.controller")
		if device == &"touch":
			# 设备名是静态小标题，无需额外撑到按钮热区高度。
			title.position.y = roundf(4 * _k)
			title.size.y = DEVICE_TAB.y * _k
			_touch_rows(wide, title.size.y)
			_keys.custom_minimum_size = _keys.size
			return
	var tab_wide: float = maxf(DEVICE_TAB.x * _k, UiScale.ui_px(100))
	for index: int in 0 if UiScale.mobile_layout else DEVICE_KEYS.size():
		var tab: Button = _tab(_label("device." + String(DEVICE_KEYS[index])), 24)
		tab.name = "Device_" + String(DEVICE_KEYS[index])
		_keys.add_child(tab)
		tab.size = Vector2(tab_wide, head).round()
		tab.position = (Vector2(wide - (3 - index) * (tab_wide + 4.0 * _k), 14.0 * _k).round())
		_dress_tab(tab, DEVICE_KEYS[index] == device)
		tab.pressed.connect(set_device.bind(DEVICE_KEYS[index]))
		_device_tabs.append(tab)
	var y: float = 14.0 * _k + head + 6.0 * _k
	y = _line(0.0, y, wide, 2.0, 0.55) + 12.0 * _k
	var head_bottom: float = y
	var rows_top: float = y
	var row_tall: float = maxf(KEY_ROW * _k, TOUCH)
	var column: float = (wide - 40.0 * _k) * 0.5
	var per: int = ceili(KEY_ROWS.size() / 2.0)
	for index: int in KEY_ROWS.size():
		var at: Vector2 = Vector2(
			floori(float(index) / per) * (column + 40.0 * _k), y + (index % per) * row_tall
		)
		_key_row(KEY_ROWS[index], at, column, row_tall)
	var middle: ColorRect = ColorRect.new()
	middle.color = Color(ParchmentSkin.INK, 0.28)
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.position = Vector2(column + 20.0 * _k, y + 4.0 * _k).round()
	middle.size = Vector2(maxf(1.0, roundf(_k)), per * row_tall - 10.0 * _k)
	_keys.add_child(middle)
	y += per * row_tall + 12.0 * _k
	y = _line(0.0, y, wide, 1.0, 0.35) + 12.0 * _k
	_units.assign([Vector2(0, head_bottom)])
	for index: int in per:
		_units.append(Vector2(rows_top + index * row_tall, rows_top + (index + 1) * row_tall))
	_keys.custom_minimum_size = Vector2(wide, _notes(y, wide) + 4.0 * _k)


## 按任务说明手势，窄屏让说明自然换行，翻页始终以完整任务为单位。
func _touch_rows(wide: float, head: float) -> void:
	var y: float = head + 16 * _k
	var inset: float = 28 * _k
	var gap: float = (clampf(12 * _k, 8, 12) if UiScale.is_compact() else 20) * _k
	_units.assign([Vector2(0, y)])
	for key: String in ["menu", "travel", "city", "number"]:
		var start: float = y
		y = _line(0, y, wide, 2, 0.35) + gap
		var title: Label = HdWidgets.line(
			_keys, _label(key + ".touch"), 30, ParchmentSkin.INK, _k, true
		)
		title.position = Vector2(inset, y)
		var note: String = key + "_body.touch"
		if key == "travel" and TravelInput.touch_mode != "tap":
			note = "travel_" + TravelInput.touch_mode + ".touch"
		# 先定换行宽度再填字，避免入树时的单行最小宽度撑破裁切区。
		var body: Label = HdWidgets.line(_keys, "", 28, ParchmentSkin.INK, _k)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		# 宽纸上按比例分栏，单行以约 33 个汉字为限，长手势仍能分两行读完。
		body.position = Vector2(maxf(272 * _k, wide * 0.26), y).round()
		body.size.x = floorf(minf(wide - body.position.x - inset, 33 * 28 * _k))
		body.text = _label(note)
		body.size.y = body.get_minimum_size().y
		y = body.position.y + maxf(56 * _k, body.size.y) + gap
		_units.append(Vector2(start, y))
	_keys.size = Vector2(wide, y)


func _line(x: float, y: float, wide: float, thick: float, alpha: float) -> float:
	var line: ColorRect = ColorRect.new()
	line.color = Color(ParchmentSkin.INK, alpha)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.position = Vector2(x, y).round()
	line.size = Vector2(wide, maxf(1.0, roundf(thick * _k)))
	_keys.add_child(line)
	return line.position.y + line.size.y


func _key_row(action: StringName, at: Vector2, wide: float, tall: float) -> void:
	var row: Control = Control.new()
	row.name = String(action)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.position = at.round()
	row.size = Vector2(wide, tall)
	_keys.add_child(row)
	var name_label: Label = HdWidgets.line(
		row, _label("row." + String(action)), 24, ParchmentSkin.INK, _k, true
	)
	name_label.name = "Action"
	name_label.position = Vector2(8.0 * _k, 0).round()
	name_label.size = Vector2((KEY_NAME - 12.0) * _k, tall)
	var caps: Control = Control.new()
	caps.name = "Caps"
	caps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(caps)
	var x: float = KEY_NAME * _k
	for pair: PackedStringArray in row_caps(action):
		var cap: HdKeycap = HdKeycap.make(_art, pair[0], pair[1], 40.0 * _k)
		cap.position = Vector2(x, (tall - cap.custom_minimum_size.y) * 0.5).round()
		caps.add_child(cap)
		x += cap.custom_minimum_size.x + 6.0 * _k
	var remark: String = _remark(action, caps.get_child_count() > 0)
	var room: float = wide
	if action == &"app_fullscreen" and device == &"keyboard":
		var fixed: PanelContainer = HdWidgets.tag(row, _art, _label("fixed"), &"paper", _k)
		fixed.name = "Fixed"
		fixed.reset_size()
		fixed.position = (
			Vector2(wide - fixed.size.x - 4.0 * _k, (tall - fixed.size.y) * 0.5).round()
		)
		room = fixed.position.x
	if not remark.is_empty():
		var note: Label = HdWidgets.line(row, remark, 24, ParchmentSkin.OFF, _k)
		note.name = "Remark"
		note.position = Vector2(x + (8.0 * _k if caps.get_child_count() > 0 else 0.0), 0).round()
		note.size = Vector2(maxf(0.0, room - note.position.x - 4.0 * _k), tall)
		TextFit.apply(note, TextFit.Mode.ELLIPSIS)
	_line(at.x, at.y + tall - 1.0, wide, 1.0, 0.22)


## 行尾的小字说明：手柄肩键兼作翻页、手柄没有全屏键、鼠标没有对应键、键位未分配。
func _remark(action: StringName, has_caps: bool) -> String:
	if device == &"controller":
		if action == &"app_sidebar_1":
			return _label("remark.pad_staff")
		if action == &"app_sidebar_2":
			return _label("remark.pad_orders")
		if action == &"app_fullscreen":
			return _label(
				"remark.pad_fullscreen",
				[GameInputBindings.binding_caps(&"app_fullscreen", "keyboard", _text)[0][1]]
			)
	if has_caps:
		return ""
	if device == &"mouse":
		return _label("remark.mouse")
	return _text.plain(TextRef.ui("modern.unassigned"))


## 三段说明：八方向移动（配小键盘或十字键示意）、数字输入、鼠标操作。返回内容底边。
func _notes(top: float, wide: float) -> float:
	var picture: Control = _direction_picture()
	picture.position = Vector2(8.0 * _k, top).round()
	_keys.add_child(picture)
	var pad: bool = device == &"controller"
	var left: float = picture.position.x + picture.size.x + 22.0 * _k
	var line_tall: float = 36.0 * _k
	var y: float = top
	y = _note_line(left, y, wide - left, _label("note.directions"), true, line_tall)
	y = _note_line(
		left,
		y,
		wide - left,
		_label("note.directions_pad" if pad else "note.directions_keys") + _run_note(pad),
		false,
		line_tall
	)
	y = maxf(y, picture.position.y + picture.size.y) + 8.0 * _k
	_units.append(Vector2(top, y))
	var name_wide: float = 128.0 * _k
	for pair: Array in [
		["note.number", "note.number_pad" if pad else "note.number_keys"],
		["note.mouse", "note.mouse_text"],
	]:
		if UiScale.mobile_layout and pair[0] == "note.mouse":
			continue
		var line_top: float = y
		_note_line(8.0 * _k, y, name_wide, _label(str(pair[0])), true, line_tall)
		y = _note_line(
			8.0 * _k + name_wide,
			y,
			wide - name_wide - 8.0 * _k,
			_label(str(pair[1])),
			false,
			line_tall
		)
		_units.append(Vector2(line_top, y))
	return y


## 城市里走跑怎么切（按当前键位取名；设置“默认跑步”打开时说法反过来）。
func _run_note(pad: bool) -> String:
	var key: String = "run.pad" if pad else "run.keys"
	if TravelInput.default_run:
		key += "_run"
	return _label(key, [] if pad else [CityGuide.run_key(_text)])


func _note_line(x: float, y: float, wide: float, text: String, bold: bool, tall: float) -> float:
	var label: Label = HdWidgets.line(_keys, text, 24, ParchmentSkin.INK, _k, bold)
	label.position = Vector2(x, y).round()
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size = Vector2(wide, tall)
	label.size.y = maxf(tall, label.get_minimum_size().y)
	return label.position.y + label.size.y


## 键盘、鼠标：3×3 小键盘示意（中间红菱形是自己，外圈八个数字对应八方向）；手柄：十字键整体。
func _direction_picture() -> Control:
	var box: Control = Control.new()
	box.name = "Directions"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if device == &"controller":
		var cross: HdKeycap = HdKeycap.make(_art, "dpad", "", 86.0 * _k)
		box.add_child(cross)
		box.size = cross.custom_minimum_size
		return box
	var side: float = 28.0 * _k
	var pitch: float = side + 3.0 * _k
	var digits: PackedStringArray = ["7", "8", "9", "4", "", "6", "1", "2", "3"]
	for index: int in digits.size():
		var at: Vector2 = Vector2(index % 3, floori(index / 3.0)) * pitch
		if digits[index].is_empty():
			var mark: Polygon2D = Polygon2D.new()
			var centre: Vector2 = at + Vector2(side, side) * 0.5
			var reach: float = side * 0.28
			mark.polygon = PackedVector2Array(
				[
					centre + Vector2(0, -reach),
					centre + Vector2(reach, 0),
					centre + Vector2(0, reach),
					centre + Vector2(-reach, 0)
				]
			)
			mark.color = Color8(150, 40, 30)
			box.add_child(mark)
			continue
		var cap: HdKeycap = HdKeycap.make(_art, "", digits[index], side)
		cap.position = at.round()
		box.add_child(cap)
	box.size = Vector2(pitch * 3, pitch * 3)
	return box


## 手机页签为满足触高会撑宽纸面，正文和阅读进度都以实际纸宽为准。
func _reading_view() -> Rect2:
	var edge := _paper.grow(-UiScale.ui_px(20))
	var top := _tabs[0].get_rect().end.y + UiScale.ui_px(10)
	return Rect2(edge.position.x, top, edge.size.x, edge.end.y - top)


func _content_width(scroll: ScrollContainer) -> float:
	return scroll.size.x - scroll.get_v_scroll_bar().custom_minimum_size.x - UiScale.ui_px(8)


func _step(direction: int) -> void:
	_progress.value += direction * UiScale.ui_px(48)


func _page_scroll(direction: int) -> void:
	_progress.value += direction * maxf(1, _progress.page - UiScale.ui_px(24))


func _whole_screen_keys() -> bool:
	return PAGES[page] == "licenses"


func _cap_item(action: StringName, kind: String, words: String) -> Array:
	var caps: Array[PackedStringArray] = GameInputBindings.binding_caps(action, kind, _text)
	if caps.is_empty():
		return ["", _text.plain(TextRef.ui("modern.unassigned")), words]
	return [caps[0][0], caps[0][1], words]


func _pair_item(first: StringName, second: StringName, kind: String, words: String) -> Array:
	var lead: Array = _cap_item(first, kind, "")
	var item: Array = _cap_item(second, kind, words)
	item.append_array([lead[0], lead[1]])
	return item


func _refresh_hints() -> void:
	if not is_instance_valid(_hints):
		return
	var back: String = _text.plain(TextRef.ui("common.back"))
	var can_scroll: bool = PAGES[page] in ["controls", "credits", "licenses"]
	var sets: Dictionary = {}
	for pair: Array in [[&"keyboard", "keyboard"], [&"controller", "gamepad"]]:
		var kind: String = pair[1]
		var items: Array = []
		if _whole_screen_keys():
			items.append(_pair_item(&"app_left", &"app_right", kind, _label("hint.page")))
			items.append(_pair_item(&"app_up", &"app_down", kind, _label("hint.scroll")))
			items.append(_pair_item(&"app_page_up", &"app_page_down", kind, _label("hint.screen")))
		else:
			items.append(_pair_item(&"app_page_up", &"app_page_down", kind, _label("hint.page")))
			if can_scroll:
				items.append(_pair_item(&"app_up", &"app_down", kind, _label("hint.scroll")))
		items.append(_cap_item(&"app_cancel", kind, back))
		sets[pair[0]] = items
	var mouse: Array = []
	if can_scroll:
		mouse.append(["mouse_wheel", "", _label("hint.scroll")])
	mouse.append(["mouse_left", "", _label("hint.pick_tab")])
	mouse.append(["mouse_right", "", back])
	sets[&"mouse"] = mouse
	_hints.set_device(device)
	_hints.show_hints(sets)
	_hints.fit(Rect2(Vector2.ZERO, size), _k)
	HdWidgets.dress_key_strip(_hints, _art)
	for words: Label in _hints.find_children("Words", "Label", true, false):
		words.add_theme_color_override(&"font_color", ParchmentSkin.CREAM)
		var restore := words.add_theme_color_override.bind(&"font_color", ParchmentSkin.CREAM)
		var group := words.get_parent_control()
		if group.name == &"Back" and not group.mouse_exited.is_connected(restore):
			group.mouse_exited.connect(restore)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	# 手指按下时记住当前滚动位置，拖动和松手交给同一滚动区。
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.index == _finger and not touch.pressed:
			_finger = -1
		elif (
			touch.pressed
			and _finger < 0
			and (_progress.get_parent() as Control).get_global_rect().has_point(touch.position)
			and not _progress.get_global_rect().has_point(touch.position)
		):
			_finger = touch.index
			_press_y = touch.position.y
			_scroll_from = _progress.value
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if _finger == drag.index and absf(_press_y - drag.position.y) >= UiScale.ui_px(6):
			_progress.value = _scroll_from + _press_y - drag.position.y
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton:
		var click: InputEventMouseButton = event
		if not click.pressed:
			return
		# 触屏模拟的左键仍交给 GUI 拾取，避免按下时切换设备重建操作页。
		if UiScale.mobile_layout and click.device == InputEvent.DEVICE_ID_EMULATION:
			return
		set_device(&"mouse")
		if click.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_step(-1 if click.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
			get_viewport().set_input_as_handled()
		elif click.button_index == MOUSE_BUTTON_RIGHT:
			get_viewport().set_input_as_handled()
			_close()
		return
	if event is InputEventKey and event.is_pressed():
		set_device(&"keyboard")
	elif event is InputEventJoypadButton and event.is_pressed():
		set_device(&"controller")
	super._input(event)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	var back: bool = (
		GameInputActions.pressed(event, &"app_page_up", true)
		or GameInputActions.pressed(event, &"app_left", true)
	)
	var forth: bool = (
		GameInputActions.pressed(event, &"app_page_down", true)
		or GameInputActions.pressed(event, &"app_right", true)
	)
	var paging: bool = (
		GameInputActions.pressed(event, &"app_page_up", true)
		or GameInputActions.pressed(event, &"app_page_down", true)
	)
	if GameInputActions.pressed(event, &"app_cancel"):
		_close()
	elif paging and _whole_screen_keys():
		_page_scroll(-1 if back else 1)
	elif back or forth:
		if not event.is_echo():
			turn_page(-1 if back else 1)
	elif not event is InputEventMouse and GameInputActions.pressed(event, &"app_confirm"):
		var focus: Control = get_viewport().gui_get_focus_owner()
		if focus is Button and is_ancestor_of(focus) and not (focus as Button).disabled:
			(focus as Button).pressed.emit()
	elif (
		GameInputActions.pressed(event, &"app_up", true)
		or GameInputActions.pressed(event, &"app_down", true)
	):
		_step(-1 if GameInputActions.pressed(event, &"app_up", true) else 1)
	elif RivetInput.jump_key(event):
		var jump := _jump.jump(event)
		if jump != 0:
			_progress.value = _progress.max_value if jump > 0 else 0
	else:
		return
	get_viewport().set_input_as_handled()
