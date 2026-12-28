# #424 用户验收：HD 标题画面把“显示偏好”收成右上角齿轮，按下功能不变；
# 悬停或聚焦时在齿轮下方显示“显示偏好”，键盘与手柄可用上下键选到。
# 10-26 用户要求统一（“残留的显示偏好入口没有改成齿轮”）：HD 下所有画面都是同一个右上角齿轮，
# 位置与尺寸一致，菜单里上下键可选到，不抢默认焦点；海战时不获焦点，方向键留给指令面板。
class_name PreferenceGear
extends RefCounted

const GEAR: Vector2 = Vector2(56, 56)
const TEXT: Vector2 = Vector2(132, 44)
## 没有共用顶栏时，手机沿用海战顶栏的 22 点高度，48 点只用于触控。
const COMPACT_PLATE_DP: float = 22.0

var button: Button
var tip: PanelContainer
var on: bool = false
## 标题菜单要齿轮且可获焦点；HD 海战面板在场时（battle）也收成齿轮，但不抢面板的焦点。
var title: bool = false
var battle: bool = false
var _label: Label
var _art: ArtResolver
## 点过齿轮后提示收起，直到指针离开或焦点移走（#667 评审 10：设置页打开后提示不再挂在右上角）。
var _pressed: bool = false
## RC-278：最近一次输入是鼠标。用鼠标点“返回”关掉设置后，焦点会被还回齿轮；
## 这种焦点不是玩家用键盘、手柄移过来的，不该挂出提示，提示只跟悬停走。
var _pointer: bool = false
var _gear_boxes: Dictionary[StringName, StyleBoxTexture] = {}
var _paired := false
var _trim := -1.0
var _plate_side := -1.0
var _duel_mode := 0
var _last_header := Rect2()


## 记最近一次输入的设备；鼠标一动就按悬停重算，指针离开后提示当场收起。
class InputWatch:
	extends Node
	var gear: PreferenceGear

	func _input(event: InputEvent) -> void:
		if gear == null:
			return
		if event is InputEventMouse or event is InputEventScreenTouch:
			gear._pointer = true
			# 按钮在 mouse_entered 之后才记悬停；延到本帧末尾按真实悬停重算。
			gear.update.call_deferred()
		elif (
			event is InputEventKey
			or event is InputEventJoypadButton
			or event is InputEventJoypadMotion
		):
			if gear._pointer and event.is_pressed():
				gear._pointer = false


## RC-408：最近一次输入是鼠标或触屏；齿轮由指针点开时为真，协调器据此不把焦点还给齿轮。
func pointer_input() -> bool:
	return _pointer


func _init(target: Button, art: ArtResolver, host: Control) -> void:
	button = target
	MenuFocus.follow_pointer(button, func() -> bool: return title and not battle)
	_art = art
	tip = PanelContainer.new()
	tip.name = "PreferenceTip"
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.add_theme_stylebox_override(&"panel", UiSkin.box(art, &"hd2d.button.normal"))
	_label = Label.new()
	_label.add_theme_color_override(&"font_color", UiSkinHd.CREAM)
	tip.add_child(_label)
	tip.hide()
	host.add_child(tip)
	var watch: InputWatch = InputWatch.new()
	watch.name = "PreferenceTipWatch"
	watch.gear = self
	host.add_child(watch)
	for shown: Signal in [button.mouse_entered, button.focus_entered]:
		shown.connect(update, CONNECT_DEFERRED)
	for gone: Signal in [button.mouse_exited, button.focus_exited]:
		gone.connect(_rearm, CONNECT_DEFERRED)
	button.pressed.connect(
		func() -> void:
			_pressed = true
			update()
	)


## gear 为真时显示齿轮；focusable 为假时（HD 海战）齿轮不获焦点，方向键留给指令面板。
## caption 是“显示偏好”的当前语言文案。
func apply(gear: bool, caption: String, focusable: bool = true) -> void:
	on = gear
	button.text = "" if gear else caption
	button.icon = UiSkinHd.icon_or_blank(_art, "verb.settings") if gear else null
	button.expand_icon = gear
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if gear:
		UiSkinHd.icon_only(button)
		_gear_boxes.clear()
		_trim = -1.0
		for state: StringName in [
			&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"
		]:
			var box := button.get_theme_stylebox(state) as StyleBoxTexture
			if box != null:
				_gear_boxes[state] = box
	else:
		for state: StringName in [
			&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"
		]:
			button.remove_theme_stylebox_override(state)
	button.focus_mode = Control.FOCUS_ALL if gear and focusable else Control.FOCUS_NONE
	if button.focus_mode == Control.FOCUS_NONE and button.has_focus():
		button.release_focus()
	UiScale.touch_minimum(button, GEAR if gear else TEXT)
	_label.text = caption
	update()


## 标题菜单开合时由组合根调用；海战状态由 follow_battle 跟踪。HD 下一律是齿轮，只有海战时不获焦点。
func set_title(gear: bool, caption: String) -> void:
	title = gear
	apply(true, caption, not battle)


## 顶栏、齿轮共用同一条水平线。右侧以图标外框收边，额外热区向左下扩展。
static func hit_side() -> float:
	if UiScale.mobile_layout:
		return ceilf(48 * maxf(UiScale.device_factor, UiScale.factor))
	return UiScale.target(GEAR.x)


static func header(safe: Rect2, inset: Vector2, height: float) -> Rect2:
	var origin := safe.position + inset.ceil()
	var width := safe.size.x - 2 * ceilf(inset.x) - hit_side() - UiScale.px(8)
	return Rect2(origin, Vector2(floorf(width), ceilf(height)))


static func _header_rect(hud: GameHud, facility: FacilityView) -> Rect2:
	if (
		is_instance_valid(facility)
		and is_instance_valid(facility.hd_bar)
		and facility.hd_bar.is_visible_in_tree()
	):
		return facility.hd_bar.get_global_rect()
	if (
		is_instance_valid(hud)
		and is_instance_valid(hud.top_bar)
		and hud.top_bar.is_visible_in_tree()
	):
		return hud.top_bar.get_global_rect()
	return Rect2()


## 海上与倍速钮并排，两个控件都由顶栏定位，额外热区分别朝外。
static func _sea_pair(hud: GameHud, facility: FacilityView) -> bool:
	return (
		is_instance_valid(hud)
		and hud.is_sea()
		and is_instance_valid(hud.top_bar)
		and hud.top_bar.is_visible_in_tree()
		and not (
			is_instance_valid(facility)
			and is_instance_valid(facility.hd_bar)
			and facility.hd_bar.is_visible_in_tree()
		)
	)


## 进出设施、收起菜单时顶栏可在同一帧晚于齿轮布局。
func header_changed(hud: GameHud, facility: FacilityView) -> bool:
	var paired := _sea_pair(hud, facility)
	return (
		(UiScale.mobile_layout or paired or _paired)
		and on
		and not battle
		and _duel_mode == 0
		and (paired != _paired or _last_header != _header_rect(hud, facility))
	)


func layout(safe: Rect2, host: CombatViewHost, hud: GameHud, facility: FacilityView) -> void:
	var row := Rect2()
	var duel := false
	var paired := _sea_pair(hud, facility) and not (is_instance_valid(host) and host.has_hud())
	if on and (UiScale.mobile_layout or paired):
		button.custom_minimum_size = Vector2.ONE * hit_side()
		if is_instance_valid(host) and host.has_hud():
			if is_instance_valid(host.duel_hud) and host.duel_hud.root.visible:
				duel = true
				row = host.duel_hud.plates[1].get_global_rect()
				if not host.duel_hud.plates[1].visible:
					row.position.y = (
						HdDuelDeckHand.board_area(button.get_viewport_rect().size).position.y
					)
				row.size.y = hit_side()
			else:
				row = host.battle_hud.top_bar.get_global_rect()
		else:
			row = _header_rect(hud, facility)
		_last_header = row
		var height := row.size.y if row.has_area() else hit_side()
		# 单挑借名牌定位，名牌高度不是顶栏高度。无顶栏的菜单也要保留紧凑图标。
		if UiScale.is_compact() and (duel or not row.has_area()):
			height = ceilf(COMPACT_PLATE_DP * UiScale.device_factor)
		_fit_plate(height, paired)
	elif _paired:
		_fit_plate(hit_side())
	button.reset_size()
	button.position = Vector2(
		safe.end.x - button.size.x - UiScale.px(16), safe.position.y + UiScale.px(8)
	)
	if row.has_area():
		button.position.y = row.position.y
		if not duel:
			button.position.x = safe.end.x - (row.position.x - safe.position.x) - button.size.x


## 框与图标一起缩进，不缩小 Button 的命中范围。皮肤是 icon_only 已复制的独立资源。
func _fit_plate(height: float, paired: bool = false) -> void:
	var trim := maxf(0, hit_side() - (height if paired else roundf(height)))
	var plate_side := hit_side() - trim
	if _paired == paired and _trim == trim and _plate_side == plate_side:
		return
	_paired = paired
	var outer := SIDE_RIGHT if paired else SIDE_LEFT
	_trim = trim
	_plate_side = plate_side
	for box: StyleBoxTexture in _gear_boxes.values():
		for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			var inset := trim if side == outer or side == SIDE_BOTTOM else 0.0
			var pad := box.get_texture_margin(side)
			if UiScale.is_compact():
				# 图标至少占框宽的四分之三，放大界面时也不被九宫格切边挤小。
				pad = minf(pad, floorf(plate_side / 8.0))
			box.set_expand_margin(side, -inset)
			box.set_content_margin(side, pad + inset)


## 右上角齿轮热区底边，供没有组合根的面板预留空间。
static func bottom() -> float:
	return UiScale.px(8) + hit_side()


## 右上角齿轮占的横向宽度（含右侧留白与和顶栏的间隔）；满宽顶栏按此让出位置。
static func slot_width() -> float:
	# 先用原先的 8 点间隔容纳热区扩展，避免两侧都扣齿轮的窄屏三栏被迫缩字。
	return maxf(hit_side() + UiScale.px(16), UiScale.target(GEAR.x) + UiScale.px(24))


## 每帧跟踪 HD 海战面板是否在场；有变化时返回 true，组合根据此重新 set_title 并重排。
func follow_battle(host: CombatViewHost) -> bool:
	var active: bool = (
		is_instance_valid(host)
		and is_instance_valid(host.battle_hud)
		and host.battle_hud.root.visible
	)
	var mode := 0
	if (
		UiScale.mobile_layout
		and is_instance_valid(host)
		and is_instance_valid(host.duel_hud)
		and host.duel_hud.root.visible
	):
		mode = 1 if host.duel_hud.plates[1].visible else 2
	if active == battle and mode == _duel_mode:
		return false
	_duel_mode = mode
	battle = active
	return true


func update() -> void:
	# 悬停、焦点重算都延到帧末；那时齿轮或提示可能已随画面释放。
	if not is_instance_valid(tip) or not is_instance_valid(button):
		return
	tip.visible = (
		on
		and not UiScale.mobile_layout
		and not _pressed
		and button.is_visible_in_tree()
		and ((button.has_focus() and not _pointer) or button.is_hovered())
	)
	place()


func _rearm() -> void:
	if not is_instance_valid(button):
		return
	if not button.has_focus() and not button.is_hovered():
		_pressed = false
	update()


## 提示贴在齿轮下方、与右缘对齐。
func place() -> void:
	if not tip.visible:
		return
	tip.reset_size()
	var anchor: Rect2 = button.get_global_rect()
	tip.position = Vector2(anchor.end.x - tip.size.x, anchor.end.y + UiScale.px(6))


static func preference_position(
	safe: Rect2, button_size: Vector2, protected: Array[Rect2]
) -> Vector2:
	var margin: float = UiScale.px(8)
	var left: float = maxf(margin, UiScale.px(UiSkin.SELECTION_GUTTER))
	var candidates: Array[Vector2] = [
		safe.position + Vector2(left, safe.size.y - button_size.y - margin),
		safe.position + Vector2(left, (safe.size.y - button_size.y) * 0.5),
		safe.position + Vector2(left, margin),
		safe.end - button_size - Vector2.ONE * margin
	]
	var best: Vector2 = candidates[0]
	var least: float = INF
	for point: Vector2 in candidates:
		var rect: Rect2 = Rect2(point, button_size)
		if not safe.encloses(rect):
			continue
		var area: float = 0.0
		for region: Rect2 in protected:
			area += rect.intersection(region).get_area()
		if area < least:
			least = area
			best = point
	return best
