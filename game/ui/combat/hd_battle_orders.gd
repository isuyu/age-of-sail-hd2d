# A2 海战子层帧 08（定稿 local/ui-spec/a2-battle/final/08_命令·下令.png，用户 11-11 选 B）：个别下令面板。
# 指令面板原位换成“命令·2号舰”（同位置同宽，海图纸与黄铜铭牌）：策略、战术、对象三行“标签 ◀ 值 ▶”，
# 下方“完成”“返回”。◀ ▶ 用字形（线 5 定，不出切图）。只是画面：作答交回视图（行号＝切换那一行，DONE、BACK）。
class_name HdBattleOrders
extends Control

signal picked(value: int)

const DONE: int = -1
const BACK: int = -2
## 版式（1920 像素，定稿帧 08：与指令面板同位置 (1564,96)，宽 346，高 664）。
const PANEL: Rect2 = Rect2(1564, 96, 346, 664)
const TITLE: Vector2 = Vector2(214, 46)
const TITLE_TEXT: float = 26.0
const ROW: Vector2 = Vector2(300, 56)
const ROW_GAP: float = 10.0
const LABEL: float = 24.0
const VALUE: float = 24.0
const BUTTON: Vector2 = Vector2(266, 54)
const BUTTON_TEXT: float = 28.0
const ARROWS: Array[String] = ["◀", "▶"]
## 宿主面板：偏好打开时（paused）不接键。
var host: HdCombatHud
var panel: PanelContainer
var title: Label
var rows: Array[Button] = []
## 每行四格标签平铺：第 i 行是 cells[i * 4 ..< i * 4 + 4]＝[标签, ◀, 值, ▶]。
var cells: Array[Label] = []
var done_button: Button
var back_button: Button
var open: bool = false
## 视图在等作答（选敌船等别的选格期间为 false，面板不抢键）。
var waiting: bool = false:
	set(value):
		waiting = value
		if UiScale.mobile_layout and is_instance_valid(panel):
			# 选敌船期间只保留面板挡点，不让暂不作答的按钮产生触感。
			_body.mouse_behavior_recursive = (
				Control.MOUSE_BEHAVIOR_INHERITED if value else Control.MOUSE_BEHAVIOR_DISABLED
			)
var _k: float = 1.0
## 主界面给的倍率；_k 只在面板放不下时比它小。
var _host_k: float = 1.0
var _body: BoxContainer
var _fields: VBoxContainer
var _actions: BoxContainer
var _art: ArtResolver
var _styles: Dictionary[StringName, StyleBox] = {}


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel = PanelContainer.new()
	panel.hide()
	add_child(panel)
	_fields = VBoxContainer.new()
	_body = _fields
	if UiScale.mobile_layout:
		_body = BoxContainer.new()
		_body.vertical = true
		_body.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		_fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_body.add_child(_fields)
	panel.add_child(_body)
	for index: int in 3:
		var row: Button = Button.new()
		row.focus_mode = Control.FOCUS_ALL
		row.pressed.connect(_emit.bind(index))
		_fields.add_child(row)
		rows.append(row)
		# 行内四格：标签靠左、◀、值居中、▶（定稿帧 08）。
		var line: HBoxContainer = HBoxContainer.new()
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(line)
		var parts: Array[Label] = []
		for part: int in 4:
			var cell: Label = Label.new()
			cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
			line.add_child(cell)
			parts.append(cell)
		parts[1].text = ARROWS[0]
		parts[3].text = ARROWS[1]
		parts[2].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		parts[2].horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cells.append_array(parts)
		MenuFocus.follow_pointer(
			row, func() -> bool: return open and waiting and (host == null or not host.paused)
		)
		row.focus_entered.connect(_tint.bind(index))
		row.focus_exited.connect(_tint.bind(index))
		row.mouse_entered.connect(_tint.bind(index))
		row.mouse_exited.connect(_tint.bind(index))
	var spacer: Control = Control.new()
	spacer.visible = not UiScale.mobile_layout
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_fields.add_child(spacer)
	done_button = Button.new()
	back_button = Button.new()
	_actions = _body
	if UiScale.mobile_layout:
		_actions = BoxContainer.new()
		_actions.vertical = true
		_body.add_child(_actions)
	for button: Button in [done_button, back_button]:
		MenuFocus.follow_pointer(
			button, func() -> bool: return open and waiting and (host == null or not host.paused)
		)
		button.focus_mode = Control.FOCUS_ALL
		_actions.add_child(button)
	done_button.pressed.connect(_emit.bind(DONE))
	back_button.pressed.connect(_emit.bind(BACK))
	title = Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.hide()
	add_child(title)


func set_art(art: ArtResolver, k: float) -> void:
	_art = art
	_host_k = k
	_restyle(k)
	_layout()


func _font(design: float) -> int:
	var px: int = ceili(design * _k)
	return maxi(px, ceili(12 * UiScale.device_factor)) if UiScale.mobile_layout else px


## 按倍率 k 换样式；放不下时 _fit_height 用较小的 k 重排（规划 C3）。
func _restyle(k: float, docked: bool = false) -> void:
	_k = k
	if _art == null:
		return
	var art: ArtResolver = _art
	var frame: StyleBox = HdBattleSkin.frame(k)
	frame.set_content_margin(SIDE_LEFT, 22.0 * k)
	frame.set_content_margin(SIDE_RIGHT, 22.0 * k)
	frame.set_content_margin(SIDE_TOP, 52.0 * k)
	frame.set_content_margin(SIDE_BOTTOM, 26.0 * k)
	panel.add_theme_stylebox_override(&"panel", frame)
	var plaque := HdBattleSkin.plaque(art)
	title.add_theme_stylebox_override(&"normal", plaque)
	title.add_theme_font_override(&"font", UiSkinHd.font(true))
	title.add_theme_font_size_override(&"font_size", _font(TITLE_TEXT))
	title.add_theme_color_override(&"font_color", ParchmentSkin.INK)
	_styles = HdBattleSkin.rows(art, k, 12 * k)
	_fields.add_theme_constant_override(&"separation", roundi(ROW_GAP * k))
	if _body != _fields:
		_body.vertical = true
		_body.add_theme_constant_override(&"separation", roundi(ROW_GAP * k))
	for index: int in rows.size():
		var row: Button = rows[index]
		row.custom_minimum_size = ROW * k
		if UiScale.mobile_layout:
			row.custom_minimum_size.y = HdCombatHud.touch_action_size(row.custom_minimum_size.y).y
		_style(row, VALUE)
		var line: HBoxContainer = row.get_child(0) as HBoxContainer
		line.offset_left = 16.0 * k
		line.offset_right = -16.0 * k
		line.add_theme_constant_override(&"separation", roundi(10.0 * k))
		for cell: Label in cells.slice(index * 4, index * 4 + 4):
			cell.add_theme_font_override(&"font", UiSkinHd.font(true))
			cell.add_theme_font_size_override(&"font_size", _font(LABEL))
		# 规划 C3：值（如“锁定 10号舰”）放不下先缩字、再加省略号，不把箭头挤出行外。
		var value_size: int = _font(VALUE)
		var value: Label = cells[index * 4 + 2]
		TextFit.apply(value, TextFit.Mode.SHRINK, TextFit.shrink_floor(value_size), value_size)
		_tint(index)
	# 桌面创建的按钮直接挂在固定竖排的主列，切换版式后也只有独立按钮容器能换向。
	if UiScale.mobile_layout and not _actions is VBoxContainer:
		_actions.vertical = not docked and UiScale.is_tablet() and UiScale.user_factor <= 1.25
		_actions.add_theme_constant_override(&"separation", roundi(ROW_GAP * k))
	for button: Button in [done_button, back_button]:
		HdBattleSkin.action(button, _art, button == done_button, k)
		var height := (
			HdCombatHud.touch_action_size().y if UiScale.mobile_layout else float(UiScale.ui_px(44))
		)
		var ratio := 2.2 if docked or UiScale.is_compact() else 2.6
		button.custom_minimum_size = Vector2(ceilf(ratio * height), height)
		if ratio < 2.6:
			# 窄侧栏保留整块热区，内收上下沿至紧凑双钮比例。
			for pair: Array in ParchmentSkin.STATES:
				var state: StringName = pair[0]
				var skin := button.get_theme_stylebox(state) as HdSurface
				var face_h := maxf(UiScale.ui_px(44), ceilf(button.custom_minimum_size.x / 3))
				skin.inset_skin(Vector2(0, maxf(0, height - face_h) / 2))
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER


## 打开或刷新：heading 为标题，lines 为三行 [标签, 值]。
func show_orders(heading: String, lines: Array[PackedStringArray]) -> void:
	var was_open: bool = open
	open = true
	title.text = heading
	for index: int in rows.size():
		var line: PackedStringArray = lines[index] if index < lines.size() else PackedStringArray()
		cells[index * 4].text = line[0] if line.size() > 0 else ""
		cells[index * 4 + 2].text = line[1] if line.size() > 1 else ""
		TextFit.refresh(cells[index * 4 + 2])
	if not was_open and UiScale.mobile_layout:
		# 海战宿主独立于通用菜单。铭牌与纸面是同级节点，同帧显隐，更新草稿不重播。
		MenuPress.watch_page(panel)
		MenuPress.Motion.watch_panel(title)
	panel.show()
	title.show()
	_layout()
	if not was_open:
		rows[0].grab_focus.call_deferred()


## 行内标签不继承按钮字色，随悬停与焦点同步朱墨。
func _tint(index: int) -> void:
	var row: Button = rows[index]
	var lit: bool = row.has_focus() or row.is_hovered()
	var ink: Color = HdBattleSkin.SEAL if lit else ParchmentSkin.INK
	for cell: Label in cells.slice(index * 4, index * 4 + 4):
		cell.add_theme_color_override(&"font_color", ink)


func set_done_text(done: String, back: String) -> void:
	done_button.text = done
	back_button.text = back


func close() -> void:
	open = false
	panel.hide()
	title.hide()


func _style(button: Button, text_size: float) -> void:
	button.add_theme_font_override(&"font", UiSkinHd.font(true))
	button.add_theme_font_size_override(&"font_size", _font(text_size))
	HdBattleSkin.dress(button, _styles)


func _layout() -> void:
	var safe: Rect2 = DisplayLayout.control_safe_rect(get_viewport_rect().size)
	if UiScale.mobile_layout:
		_host_k = UiScale.factor / 1.5
		if UiScale.is_compact() and _body != _fields:
			_layout_compact(safe)
			return
	var top: float = HdBattleHud.right_top(safe, _host_k)
	var bottom: float = safe.end.y - ceilf(safe.size.y * HdBattleHud.MOBILE_EDGE)
	var hud: HdBattleHud = host as HdBattleHud
	if UiScale.mobile_layout and hud != null:
		if UiScale.is_tablet() and hud.command_dock.has_area():
			_layout_docked(hud.command_dock)
			return
		var gap: float = ceilf(8 * _host_k)
		if UiScale.is_tablet():
			bottom = minf(bottom, hud.enemy_panel.position.y - gap)
		top = maxf(top, hud.message.get_rect().end.y + gap)
	_fit_height(safe, bottom - top)
	title.size = TITLE * _k
	if UiScale.mobile_layout:
		title.size = title.size.max(Vector2(114, 21) * UiScale.device_factor)
	var rect: Rect2 = HdBattleHud.side_panel(safe, _k, PANEL, title.size.y * 0.3)
	if UiScale.mobile_layout:
		var minimum: Vector2 = panel.get_combined_minimum_size()
		rect.position.y = top + title.size.y * 0.3
		rect.size.x = maxf(maxf(rect.size.x, minimum.x), 202 * UiScale.device_factor)
		if UiScale.is_tablet() and hud != null:
			rect.size.x = maxf(rect.size.x, hud.enemy_panel.size.x)
		rect.position.x = safe.end.x - ceilf(safe.size.x * HdBattleHud.MOBILE_EDGE) - rect.size.x
		# 列表和完成行之间只多留一行距，横排按钮时不拉长空白段。
		rect.size.y = minf(minimum.y + ceilf(ROW_GAP * _k), bottom - rect.position.y)
		rect.size.y = maxf(minimum.y, rect.size.y)
		rect.position.y = minf(rect.position.y, bottom - rect.size.y)
	panel.size = rect.size
	panel.position = rect.position
	title.position = Vector2(
		panel.position.x + (panel.size.x - title.size.x) * 0.5,
		panel.position.y - title.size.y * 0.3
	)


## 手机三项草稿保持原顺序，完成和返回排在右侧，省下一整行高度。
func _layout_compact(safe: Rect2) -> void:
	var dpi := UiScale.device_factor
	var k := clampf(_host_k, 0.34 * dpi, 0.44 * dpi)
	_restyle(k)
	var gap := ceilf(2 * dpi)
	var inset := ceilf(4 * dpi)
	var target := HdCombatHud.touch_action_size().y
	_body.vertical = false
	_actions.vertical = true
	for box: BoxContainer in [_fields, _actions, _body]:
		box.add_theme_constant_override(&"separation", int(gap))
	for row: Button in rows:
		row.custom_minimum_size = Vector2(0, target)
		var line := row.get_child(0) as HBoxContainer
		line.offset_left = inset
		line.offset_right = -inset
		line.add_theme_constant_override(&"separation", int(gap))
		HdBattleHud.inset_touch_skin(row)
	for button: Button in [done_button, back_button]:
		button.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
	title.size = Vector2(114, 21) * dpi
	var overhang := ceilf(title.size.y * 0.3)
	if panel.has_theme_stylebox_override(&"panel"):
		var frame := panel.get_theme_stylebox(&"panel")
		frame.set_content_margin_all(inset)
		frame.content_margin_top = ceilf(title.size.y - overhang) + gap
	panel.size = Vector2(
		minf(ceilf(256 * dpi), floorf(safe.size.x * 0.4)), panel.get_combined_minimum_size().y
	)
	var corner := safe.end - (safe.size * Vector2(HdBattleHud.MOBILE_EDGE, 0.07)).ceil()
	panel.position = corner - panel.size
	title.position = Vector2(
		panel.get_rect().get_center().x - title.size.x * 0.5, panel.position.y - overhang
	)


## 主指令的四行换成三行草稿和一行操作，铭牌探出的部分也留在原框内。
## 完成、返回按触控下限并排，窄窗只收紧框边，不能缩小按钮。
func _layout_docked(dock: Rect2) -> void:
	var target := HdCombatHud.touch_action_size()
	var spare := dock.size.y - 4 * target.y
	var fit := minf(_host_k, spare / (78.0 + 4 * ROW_GAP + TITLE.y * 0.3))
	_restyle(fit, true)
	title.size = (TITLE * fit).max(Vector2(114, 21) * UiScale.device_factor)
	var overhang := ceilf(title.size.y * 0.3)
	var gap := roundi(ROW_GAP * fit)
	if panel.has_theme_stylebox_override(&"panel"):
		var frame := panel.get_theme_stylebox(&"panel")
		var inset := floorf((dock.size.x - _actions.get_combined_minimum_size().x) * 0.5)
		frame.content_margin_left = minf(22 * fit, inset)
		frame.content_margin_right = frame.content_margin_left
		frame.content_margin_top = maxf(52 * fit, ceilf(title.size.y - overhang) + gap)
		frame.content_margin_bottom = minf(
			26 * fit, spare - overhang - frame.content_margin_top - 3 * gap
		)
	panel.size = dock.size - Vector2(0, overhang)
	panel.position = dock.end - panel.size
	title.position = Vector2(panel.get_rect().get_center().x - title.size.x / 2, dock.position.y)


## 规划 C3：界面放大（如 150%）后可用高度不够放下全部行与按钮时，整面板按比例缩小到刚好放下，
## 不让“返回”掉出窗口；放得下时用主界面倍率（100% 画面不变）。内容高按倍率线性换算。
func _fit_height(safe: Rect2, available: float) -> void:
	if _art == null or not panel.visible or _k <= 0.0:
		return
	if UiScale.mobile_layout:
		var rows_needed: int = 5 if _actions.vertical else 4
		var extra: float = available - rows_needed * HdCombatHud.touch_action_size().y
		var fit: float = clampf(
			extra / (78.0 + 5 * ROW_GAP + TITLE.y * 0.3), _host_k * 0.5, _host_k
		)
		if UiScale.is_tablet():
			# 150% 时字形与按钮自身可能高于触控下限，按实测最小高度收紧。
			var measured: float = panel.get_combined_minimum_size().y + TITLE.y * _k * 0.3
			fit = minf(fit, _k * (available - 4) / maxf(1.0, measured))
		if not is_equal_approx(fit, _k) and fit > 0:
			_restyle(fit)
		return
	var need: float = panel.get_combined_minimum_size().y * _host_k / _k
	var room: float = HdBattleHud.side_panel(safe, _host_k, PANEL, TITLE.y * _host_k * 0.3).size.y
	var target: float = _host_k * minf(1.0, room / need) if need > 0.0 else _host_k
	if absf(target - _k) > 0.001:
		_restyle(target)


func _emit(value: int) -> void:
	if open and waiting:
		picked.emit(value)


func _input(event: InputEvent) -> void:
	if not open or not waiting or (host != null and host.paused):
		return
	if GameInputActions.pressed(event, &"app_cancel", false):
		get_viewport().set_input_as_handled()
		_emit(BACK)
		return
	if event is InputEventMouse:
		return
	var focused: int = -1
	var buttons: Array[Button] = rows.duplicate()
	buttons.append(done_button)
	buttons.append(back_button)
	for index: int in buttons.size():
		if buttons[index].has_focus():
			focused = index
	if GameInputActions.pressed(event, &"app_confirm", false):
		get_viewport().set_input_as_handled()
		if focused >= 0:
			buttons[focused].pressed.emit()
		return
	# 行上按左右＝切换这一行（两态，左右同效）；上下在行与按钮间移焦点。
	for action: StringName in [&"app_left", &"app_right"]:
		if GameInputActions.pressed(event, action, true):
			get_viewport().set_input_as_handled()
			if focused >= 0 and focused < rows.size():
				_emit(focused)
			return
	var delta: int = 0
	if GameInputActions.pressed(event, &"app_up", true):
		delta = -1
	elif GameInputActions.pressed(event, &"app_down", true):
		delta = 1
	if delta != 0:
		get_viewport().set_input_as_handled()
		buttons[posmod(maxi(focused, 0) + delta, buttons.size())].grab_focus()
