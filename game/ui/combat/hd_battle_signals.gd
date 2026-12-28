# A2 海战子层帧 06（定稿 local/ui-spec/a2-battle/final/06_信号.png，用户 11-11 选 B）：信号面板。
# 底部居中横排面板（海图纸与黄铜铭牌）：撤离（开/关）、队形（集结/分散）、姿态（攻势/守势）
# 三组分段钮（row/select 拼），右上小字“对全舰队生效”；顶栏下深色短讯“已下达信号：集结”，约 2 秒后收起。
# 只是画面：当前开关与作答都由视图转来、交回视图（作答＝要切换的组号，-1 为收起），不读 core。
class_name HdBattleSignals
extends Control

## 点了与当前不同的一格：要切换的组号（0 撤离、1 队形、2 姿态）；-1 为收起（取消键、右键）。
signal picked(group: int)

## 面板版式（1920 像素，定稿帧 06：左缘 652（让开左下舰栏），底边距屏 18，宽 896，高 142）。
const PANEL_LEFT: float = 652.0
const PANEL: Vector2 = Vector2(896, 142)
const PANEL_BOTTOM: float = 18.0
const TITLE: Vector2 = Vector2(136, 46)
const TITLE_TEXT: float = 26.0
const LABEL: float = 24.0
const NOTE: float = 19.0
const BUTTON: Vector2 = Vector2(118, 46)
const BUTTON_TEXT: float = 24.0
const GROUP_GAP: float = 34.0
## 短讯（定稿帧 06：顶栏下 (600,68)，518×60）。
const TOAST: Vector2 = Vector2(518, 60)
const TOAST_TOP: float = 68.0
const TOAST_TEXT: float = 26.0
const TOAST_SECONDS: float = 2.0
const LABEL_COLOR: Color = ParchmentSkin.INK
const NOTE_COLOR: Color = ParchmentSkin.MUTED

## 宿主面板：偏好打开时（paused）不接键。
var host: HdCombatHud
var panel: PanelContainer
var title: Label
var note: Label
var labels: Array[Label] = []
## 六个钮，按组排：[组0第一项, 组0第二项, 组1…]；第一项是“置位”（开、集结、攻势）。
var buttons: Array[Button] = []
var toast: Label
var back_button: Button
var open: bool = false
## 三组当前是否置位（撤离开、集结、攻势）。
var state: Array[bool] = [false, false, false]
var _k: float = 1.0
## 主界面给的倍率；_k 只在面板放不下时比它小。
var _host_k: float = 1.0
var _art: ArtResolver
var _toast_token: int = 0
var _styles: Dictionary[StringName, StyleBox] = {}
var _chosen_styles: Dictionary[StringName, StyleBox] = {}


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel = PanelContainer.new()
	panel.hide()
	add_child(panel)
	var column: VBoxContainer = VBoxContainer.new()
	panel.add_child(column)
	var heads: HBoxContainer = HBoxContainer.new()
	column.add_child(heads)
	var row: HBoxContainer = HBoxContainer.new()
	column.add_child(row)
	for group: int in 3:
		var label: Label = Label.new()
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		heads.add_child(label)
		labels.append(label)
		var pair: HBoxContainer = HBoxContainer.new()
		pair.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(pair)
		for option: int in 2:
			var button: Button = Button.new()
			button.focus_mode = Control.FOCUS_ALL
			MenuFocus.follow_pointer(
				button, func() -> bool: return open and (host == null or not host.paused)
			)
			button.pressed.connect(_press.bind(group, option))
			pair.add_child(button)
			buttons.append(button)
	note = Label.new()
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heads.add_child(note)
	if UiScale.mobile_layout:
		var footer := HBoxContainer.new()
		column.add_child(footer)
		note.reparent(footer)
		note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		back_button = Button.new()
		back_button.focus_mode = Control.FOCUS_NONE
		back_button.pressed.connect(_back)
		footer.add_child(back_button)
		for label: Label in labels:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		for button: Button in buttons:
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title = Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.hide()
	add_child(title)
	toast = Label.new()
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.hide()
	add_child(toast)


func set_art(art: ArtResolver, k: float) -> void:
	_art = art
	_host_k = k
	_style(k)
	_layout()


## 按倍率 k 换样式；放不下时 _fit_width 用较小的 k 重排（规划 C3）。
func _style(k: float) -> void:
	_k = k
	if _art == null:
		return
	var art: ArtResolver = _art
	var frame: StyleBox = HdBattleSkin.frame(k)
	frame.set_content_margin(SIDE_LEFT, 36.0 * k)
	frame.set_content_margin(SIDE_RIGHT, 36.0 * k)
	frame.set_content_margin(SIDE_TOP, 32.0 * k)
	frame.set_content_margin(SIDE_BOTTOM, 18.0 * k)
	panel.add_theme_stylebox_override(&"panel", frame)
	var plaque := HdBattleSkin.plaque(art)
	title.add_theme_stylebox_override(&"normal", plaque)
	title.add_theme_font_override(&"font", UiSkinHd.font(true))
	title.add_theme_font_size_override(&"font_size", ceili(TITLE_TEXT * k))
	title.add_theme_color_override(&"font_color", ParchmentSkin.INK)
	for label: Label in labels:
		label.add_theme_font_override(&"font", UiSkinHd.font(true))
		label.add_theme_font_size_override(&"font_size", ceili(LABEL * k))
		label.add_theme_color_override(&"font_color", LABEL_COLOR)
	note.add_theme_font_override(&"font", UiSkinHd.font(false))
	note.add_theme_font_size_override(&"font_size", ceili(NOTE * k))
	note.add_theme_color_override(&"font_color", NOTE_COLOR)
	_styles = HdBattleSkin.rows(art, k, 8 * k)
	_chosen_styles = HdBattleSkin.rows(art, k, 8 * k, true)
	for button: Button in buttons:
		button.custom_minimum_size = BUTTON * k
		button.add_theme_font_override(&"font", UiSkinHd.font(true))
		button.add_theme_font_size_override(&"font_size", ceili(BUTTON_TEXT * k))
		(button.get_parent() as HBoxContainer).add_theme_constant_override(
			&"separation", roundi(4.0 * k)
		)
	# 短讯不跟面板缩放，始终按界面倍率 _host_k（主导 12-07）。
	# 短讯是 Label，复用共享回执面板的底和穿透行为。
	HdWidgets.dress_toast(toast, _art)
	var strip := toast.get_theme_stylebox(&"panel")
	strip.set_content_margin_all(10.0 * _host_k)
	toast.add_theme_stylebox_override(&"normal", strip)
	toast.add_theme_font_override(&"font", UiSkinHd.font(true))
	toast.add_theme_font_size_override(&"font_size", ceili(TOAST_TEXT * _host_k))
	toast.add_theme_color_override(&"font_color", UiSkinHd.CREAM)
	_restyle()


## 打开或刷新面板。texts：[标题, 三组名…, 六个钮字…, 说明]；current：三组当前是否置位。
func show_panel(texts: Array[String], current: Array[bool]) -> void:
	var was_open: bool = open
	open = true
	state = current.duplicate()
	title.text = texts[0]
	for group: int in 3:
		labels[group].text = texts[1 + group]
	for index: int in buttons.size():
		buttons[index].text = UiSkinHd.tighten(texts[4 + index])
	note.text = texts[10]
	panel.show()
	title.show()
	_restyle()
	_layout()
	if not was_open:
		buttons[0 if state[0] else 1].grab_focus.call_deferred()


func close() -> void:
	open = false
	panel.hide()
	title.hide()


## 短讯：顶栏下深色条，TOAST_SECONDS 后收起（计时挂在短讯自己身上）。
func show_toast(text: String) -> void:
	toast.text = text
	toast.show()
	_layout()
	_toast_token += 1
	var token: int = _toast_token
	if is_inside_tree():
		toast.create_tween().tween_interval(TOAST_SECONDS).finished.connect(_hide_toast.bind(token))


func _hide_toast(token: int) -> void:
	if token == _toast_token:
		toast.hide()


## 现行信号用朱墨底线，焦点另用侧线。
func _restyle() -> void:
	for index: int in buttons.size():
		var button: Button = buttons[index]
		var chosen: bool = state[index >> 1] == (index % 2 == 0)
		HdBattleSkin.dress(button, _chosen_styles if chosen else _styles, chosen)


func _layout() -> void:
	if UiScale.mobile_layout and back_button != null:
		_layout_mobile()
		return
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport_rect().size)
	var slot: Rect2 = _slot(safe)
	if _art != null and absf(slot.size.x / PANEL.x - _k) > 0.001:
		_style(slot.size.x / PANEL.x)
	panel.size = slot.size
	panel.position = slot.position
	title.size = TITLE * _k
	title.position = Vector2(
		panel.position.x + (panel.size.x - title.size.x) * 0.5,
		panel.position.y - title.size.y * 0.42
	)
	# 短讯不跟面板缩放，始终按界面倍率（主导 12-07）。
	toast.size = TOAST * _host_k
	toast.position = Vector2(
		safe.position.x + (safe.size.x - toast.size.x) * 0.5, safe.position.y + TOAST_TOP * _host_k
	)


func _back() -> void:
	if open and (host == null or not host.paused):
		picked.emit(-1)


func _layout_mobile() -> void:
	var safe := DisplayLayout.control_safe_rect(get_viewport_rect().size)
	var inner := HdBattleHud._inner(safe)
	var dpi := UiScale.device_factor
	_host_k = clampf(UiScale.factor / 1.5, 0.43 * dpi, 0.72 * dpi)
	var k := minf(_host_k, inner.size.x / PANEL.x)
	_style(k)
	var column := panel.get_child(0) as VBoxContainer
	column.add_theme_constant_override(&"separation", roundi(10 * k))
	for index: int in 2:
		var group := column.get_child(index) as HBoxContainer
		group.add_theme_constant_override(&"separation", roundi(GROUP_GAP * k))
	var font := ceili(maxf(14 * dpi, BUTTON_TEXT * k))
	for label: Label in labels:
		label.add_theme_font_size_override(&"font_size", font)
	for button: Button in buttons:
		button.custom_minimum_size = Vector2.ONE * HdCombatHud.touch_action_size().y
		button.add_theme_font_size_override(&"font_size", font)
	if host != null:
		back_button.text = host.label(TextRef.ui("common.back"))
	back_button.custom_minimum_size = HdCombatHud.touch_action_size()
	if _art != null:
		HdBattleSkin.action(back_button, _art, false, k)
	back_button.add_theme_font_size_override(&"font_size", font)
	note.add_theme_font_size_override(&"font_size", ceili(maxf(12 * dpi, NOTE * k)))
	title.add_theme_font_size_override(&"font_size", font)
	title.size = TITLE * k
	panel.size = Vector2(ceilf(PANEL.x * k), panel.get_combined_minimum_size().y)
	panel.position = Vector2(inner.get_center().x - panel.size.x / 2, inner.end.y - panel.size.y)
	title.position = Vector2(
		inner.get_center().x - title.size.x / 2, panel.position.y - title.size.y * 0.42
	)
	var hud := host as HdBattleHud
	toast.add_theme_font_size_override(&"font_size", font)
	toast.size = TOAST * k
	var top := hud.message.position.y if hud != null else safe.position.y + TOAST_TOP * k
	toast.position = Vector2(inner.get_center().x - toast.size.x / 2, top)


## 规划 C3（主导 12-07 定）：面板放哪、多大。
## 甲：设计位置（底边贴安全区下缘），夹在我方舰栏右侧与安全区右缘之间，原大小放得下就用（100%、125%）。
## 乙：甲放不下（如 150%）时整块上移到我方舰栏上沿之上，底边离舰栏上沿 PANEL_BOTTOM（同 100% 下离屏幕下缘），
## 左避开海图、右到指令框左缘，保持原大小；连这样也放不下（更窄的窗口）才等比缩，字号不小于 100% 档。
func _slot(safe: Rect2) -> Rect2:
	var k: float = _host_k
	var full: Vector2 = PANEL * k
	var hud: HdBattleHud = host as HdBattleHud
	var own: Rect2 = Rect2(safe.position + HdBattleHud.OWN.position * k, HdBattleHud.OWN.size * k)
	if hud != null and hud.own_panel != null:
		own = hud.own_panel.get_global_rect()
	var right: float = safe.end.x - PANEL_BOTTOM * k
	var left: float = own.end.x + HdBattleHud.GAP * k
	var design_x: float = safe.position.x + PANEL_LEFT * k
	if right - left >= full.x:
		var x: float = clampf(design_x, left, right - full.x)
		return Rect2(Vector2(x, safe.end.y - PANEL_BOTTOM * k - full.y), full)
	left = safe.position.x + HdBattleHud.GAP * k
	if hud != null and hud.minimap.visible:
		left = hud.minimap.get_global_rect().end.x + HdBattleHud.GAP * k
	if hud != null and hud.command_panel != null:
		right = minf(right, hud.command_panel.get_global_rect().position.x - HdBattleHud.GAP * k)
	var lowest: float = k / maxf(UiScale.user_factor, 1.0)
	var fit: float = clampf((right - left) / PANEL.x, lowest, k)
	var size_now: Vector2 = PANEL * fit
	var at_x: float = clampf(design_x, left, maxf(right - size_now.x, left))
	return Rect2(Vector2(at_x, own.position.y - PANEL_BOTTOM * k - size_now.y), size_now)


func _press(group: int, option: int) -> void:
	if not open:
		return
	# 点当前项不切换；点另一项＝切换这一组（原版每次作答切换一位）。
	if state[group] == (option == 0):
		return
	picked.emit(group)


func _input(event: InputEvent) -> void:
	if not open or (host != null and host.paused):
		return
	if GameInputActions.pressed(event, &"app_cancel", false):
		get_viewport().set_input_as_handled()
		picked.emit(-1)
		return
	if event is InputEventMouse:
		return
	if GameInputActions.pressed(event, &"app_confirm", false):
		for index: int in buttons.size():
			if buttons[index].has_focus():
				get_viewport().set_input_as_handled()
				_press(index >> 1, index % 2)
				return
		return
	var delta: int = 0
	if GameInputActions.pressed(event, &"app_left", true):
		delta = -1
	elif GameInputActions.pressed(event, &"app_right", true):
		delta = 1
	if delta == 0:
		return
	get_viewport().set_input_as_handled()
	var focused: int = 0
	for index: int in buttons.size():
		if buttons[index].has_focus():
			focused = index
	buttons[posmod(focused + delta, buttons.size())].grab_focus()
