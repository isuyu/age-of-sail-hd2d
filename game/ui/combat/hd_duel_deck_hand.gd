# 单挑甲板读招（docs/design/duel-deck.md §9，B 羊皮纸方案关键帧 05b–07b、12b、13b）的手牌区与出招状态机。
# 底部木托盘整行展示手牌，上沿是战术条（进步、退步、特技、奥义）。手牌与战术钮共用一套状态：
# - 悬停（鼠标移上、或键盘手柄左右移动）：牌抬起放大，界面另显详情卡；超出射程的牌仍可查看详情和出牌。
# - 单击选中：牌升起带金光，下方出“出招 / 取消”；再点一次选中的牌或点“出招”才出。
# - 快捷出牌（用户 2026-11-10 定）：双击一张牌，或按住确认键（手柄 A）不放约半秒，直接出。
# - 取消键（手柄 B）或右键：退掉选中；Y（app_stop）开关牌表。
class_name HdDuelDeckHand
extends Control

signal play(item: Control)
## 悬停或选中换了（null 为都没有），界面据此刷新详情卡。
signal focus_changed(item: Control)
signal table_toggled

const Haptics = preload("res://game/input/mobile_haptics.gd")
const DESIGN: Vector2 = Vector2(1920, 1080)
## 按住确认键多久算快捷出牌。
const HOLD_SECONDS: float = 0.45
## 托盘里摆牌的区域（设计稿坐标）：木托盘左端到战术钮之前，手牌在里面居中铺开，牌高约占托盘八成五（主导 11-10 第 4 轮）。
const TRAY: Rect2 = Rect2(48, 782, 1824, 280)
## 相邻两张牌的最大间距（占牌宽的倍数）：小于 1，相互略有重叠（B 方案）。
const GAP_MAX: float = 1.08
const LIFT_HOVER: float = 36.0
const LIFT_SELECT: float = 96.0
## 每张牌离中间一张的转角（度）与下沉。
const FAN_DEGREES: float = 0.28
const FAN_DROP: float = 0.2
const FOLLOW: float = 18.0
## 选中后“出牌／取消”两钮（相对抬起那张牌底下中点，设计像素），合起来不超过牌宽（±BUTTON_HALF）。
const CONFIRM_AT: Rect2 = Rect2(-98, 0, 108, 56)
const CANCEL_AT: Rect2 = Rect2(18, 0, 80, 48)
const BUTTON_HALF: float = 98.0
## 定稿 B 出牌木牌钮与取消小木牌（第二批 7，美术 11-21：play_* 211×90、cancel_* 119×62 九宫，按 PLANK 缩）。
## 有切图时两钮按下面摆（同样相对抬起那张牌底下中点、已含上提），邻牌照 PLANK_HALF 让开；没有切图照旧。
const PLANK_ART: String = "ui/duel_deck2/"
const PLANK: float = 0.76
const PLAY_AT: Rect2 = Rect2(-130, -28, 160, 68)
const PLAY_CANCEL_AT: Rect2 = Rect2(38, -20, 92, 52)
const PLANK_HALF: float = 130.0
const PLANK_INK: Color = Color("f3e6c8")
const DISC_BUTTONS: Vector2 = Vector2(1760, 746)
const TABLE_SPOT: Rect2 = Rect2(1697, 164, 180, 120)

var cards: Array[HdDuelDeckCard] = []
var discs: Array[HdDuelDeckRound] = []
## 导航顺序：手牌从左到右，再战术钮。
var items: Array[Control] = []
var hover: int = -1
var selected: int = -1
var active: bool = false
var paused: bool = false
## 焦点是不是玩家自己挪的（鼠标悬停、点击，键盘、手柄左右移）。询问开始时默认停在第一张牌不算，
## 说明卡只在为真时出（必修第一批：没悬停时说明卡不常驻）。
var announced: bool = false
## 手牌排布区与牌大小（设计坐标）：出牌时铺满托盘扇形排开；亮牌、结算时随托盘换摆法（定稿 B/09、B/10）。
var area: Rect2 = TRAY
var card_size: Vector2 = HdDuelDeckCard.BASE
var confirm_button: Button
var cancel_button: Button
var table_button: Button
var tactics := Panel.new()
var upper := Vector2.ZERO
var _hold: float = -1.0
var _origin: Vector2 = Vector2.ZERO
var _k: float = 1.0
var _fan_width: float = TRAY.size.x
var _wing := 0.0


func _init() -> void:
	tactics.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tactics.add_theme_stylebox_override(
		&"panel", HdSurface.new(Color("26180f"), ParchmentSkin.GOLD, 2)
	)
	tactics.hide()
	add_child(tactics)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	confirm_button = _button(30)
	confirm_button.pressed.connect(func() -> void: _commit(selected))
	cancel_button = _button(24, "step")
	cancel_button.pressed.connect(deselect)
	table_button = _button(24, "step")
	table_button.pressed.connect(_toggle_table)
	add_child(table_button)
	for button: Button in [confirm_button, cancel_button]:
		button.hide()
		add_child(button)


## 换排布区与牌大小；不在出牌摆法时战术钮收起、牌不成扇形（定稿 B/09、B/10）。
func set_layout(rect: Rect2, card: Vector2) -> void:
	area = rect
	card_size = card
	var play: bool = rect == TRAY
	for disc: HdDuelDeckRound in discs:
		disc.visible = play
	table_button.modulate.a = 1.0 if play else 0.0
	table_button.disabled = not play
	# 亮牌、结算两拍（定稿 B/09、B/10）托盘里的牌不压暗；仍是 freeze 后的不可点状态。
	if not play:
		for item: Control in items:
			item.modulate = Color.WHITE
	_place_static()


## 设计稿到屏幕的换算：左上角与缩放倍数（界面按窗口等比缩放后传进来）。
func set_frame(origin: Vector2, k: float) -> void:
	_origin = origin
	_k = k
	_place_static()


## 换一手：清掉旧牌和战术钮，放进新的（牌按传进来的顺序从左到右）。
func fill(new_cards: Array[HdDuelDeckCard], new_discs: Array[HdDuelDeckRound]) -> void:
	clear()
	cards = new_cards
	discs = new_discs
	for card: HdDuelDeckCard in cards:
		card.size = card_size * _k
		card.pivot_offset = Vector2(card.size.x * 0.5, card.size.y)
		card.picked.connect(_on_picked)
		card.pointed.connect(_on_pointed)
		add_child(card)
		items.append(card)
	for disc: HdDuelDeckRound in discs:
		disc.picked.connect(_on_picked)
		disc.pointed.connect(_on_pointed)
		add_child(disc)
		items.append(disc)
	move_child(confirm_button, -1)
	# 出招 / 取消永远在最上层，不被升起或旁边的牌压住。
	confirm_button.z_index = 10
	cancel_button.z_index = 10
	move_child(cancel_button, -1)
	_place_static()
	_snap()
	active = true
	hover = -1
	selected = -1
	_hold = -1.0
	announced = false
	_refresh()


func clear() -> void:
	tactics.hide()
	for item: Control in items:
		if item.get_parent() == self:
			remove_child(item)
			item.queue_free()
	items.clear()
	cards.clear()
	discs.clear()
	hover = -1
	selected = -1
	active = false
	confirm_button.hide()
	cancel_button.hide()


## 出了牌、等结算时：手牌留在托盘里压暗，不能点（主导 11-10：结算时不要空托盘）。
func freeze() -> void:
	hover = -1
	selected = -1
	active = false
	confirm_button.hide()
	cancel_button.hide()
	for item: Control in items:
		item.modulate = Color(0.55, 0.55, 0.55)
		if item.has_method(&"set_state"):
			item.call(&"set_state", false, false)
	_snap()


## 交出一张牌（扣牌动画要拿去飞到桌中间）：从手里摘下但不释放。
func take(item: Control) -> void:
	items.erase(item)
	var card: HdDuelDeckCard = item as HdDuelDeckCard
	if card != null:
		cards.erase(card)
	if item.get_parent() == self:
		remove_child(item)


## 键盘、手柄停到第一张能出的牌（询问一开始调用）；prefer 是引导点名的牌（RC-295），能出就先停在它上面。
func focus_first(prefer: StringName = &"") -> void:
	announced = false
	for index: int in items.size():
		var card: HdDuelDeckCard = items[index] as HdDuelDeckCard
		if not prefer.is_empty() and card != null and card.key == prefer and _playable(index):
			_point(index)
			return
	for index: int in items.size():
		if _playable(index):
			_point(index)
			return


func select(index: int) -> void:
	if not _playable(index):
		return
	if selected != index and active and not paused:
		Haptics.light()
	selected = index
	hover = index
	announced = true
	_refresh()


func deselect() -> void:
	selected = -1
	_refresh()


func _toggle_table() -> void:
	# 正按住手柄确认时切到牌表，撤销本次长按，避免在暗幕下出牌。
	if UiScale.mobile_layout:
		_hold = -1.0
	table_toggled.emit()


func _input(event: InputEvent) -> void:
	if not active or paused or not is_visible_in_tree():
		return
	if event is InputEventMouseButton:
		var press: InputEventMouseButton = event
		if press.pressed and press.button_index == MOUSE_BUTTON_RIGHT and selected >= 0:
			deselect()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouse or event is InputEventScreenTouch:
		return
	if GameInputActions.pressed(event, &"app_left", true):
		_step(-1)
	elif GameInputActions.pressed(event, &"app_right", true):
		_step(1)
	elif GameInputActions.pressed(event, &"app_confirm"):
		_hold = 0.0
	elif event.is_action_released(&"app_confirm", true) and _hold >= 0.0:
		_hold = -1.0
		_tap(hover)
	elif GameInputActions.pressed(event, &"app_cancel"):
		deselect()
	elif GameInputActions.pressed(event, &"app_stop"):
		_toggle_table()
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _hold >= 0.0 and active and not paused:
		_hold += delta
		if _hold >= HOLD_SECONDS:
			_hold = -1.0
			_commit(hover)
	_follow(1.0 - exp(-FOLLOW * delta))


## 确认键点一下：停在已选中的牌上就出，否则选中它。
func _tap(index: int) -> void:
	if index < 0:
		return
	if index == selected:
		_commit(index)
	else:
		select(index)


func _on_picked(item: Control, quick: bool) -> void:
	if not active or paused:
		return
	var index: int = items.find(item)
	if not _playable(index):
		_point(index)
		return
	if quick or index == selected:
		_commit(index)
	else:
		select(index)


func _on_pointed(item: Control, inside: bool) -> void:
	if not active or paused:
		return
	var index: int = items.find(item)
	# 鼠标只跟悬停：移进来就出说明卡，移出去就收（选中的牌也不留着说明卡）。
	if inside:
		announced = true
		_point(index)
	elif index == hover:
		announced = UiScale.mobile_layout and selected >= 0
		_point(selected)


func _point(index: int) -> void:
	hover = index
	_refresh()


func _step(delta: int) -> void:
	if items.is_empty():
		return
	announced = true
	var start: int = hover if hover >= 0 else (selected if selected >= 0 else -1)
	if start < 0:
		_point(0 if delta > 0 else items.size() - 1)
		return
	_point(clampi(start + delta, 0, items.size() - 1))


func _commit(index: int) -> void:
	if not active or paused or not _playable(index):
		return
	active = false
	_hold = -1.0
	confirm_button.hide()
	cancel_button.hide()
	play.emit(items[index])


func _playable(index: int) -> bool:
	if index < 0 or index >= items.size():
		return false
	var card: HdDuelDeckCard = items[index] as HdDuelDeckCard
	if card != null:
		return not card.locked and card.action >= 0
	var disc: HdDuelDeckRound = items[index] as HdDuelDeckRound
	return disc == null or not disc.locked


func _refresh() -> void:
	var lit: int = _lit()
	for index: int in items.size():
		var item: Control = items[index]
		item.call(&"set_state", index == lit, index == selected)
		item.z_index = 2 if index == selected else (1 if index == lit else 0)
	_place_confirm()
	var focus: int = hover if hover >= 0 else selected
	focus_changed.emit(items[focus] if focus >= 0 and focus < items.size() else null)


## 升起、描边的那张：焦点是玩家自己挪的才算（询问开始默认停第一张不升起，免得盖住状态条，定稿 B/05）。
func _lit() -> int:
	return hover if announced else -1


## 出招 / 取消：选中手牌时在牌下方居中，选中战术钮时在战术钮那一列上方。
func _place_confirm() -> void:
	var shown: bool = selected >= 0 and selected < items.size()
	confirm_button.visible = shown
	cancel_button.visible = shown
	if not shown:
		return
	if area == TRAY and _k > 0:
		_touch_confirm(items[selected])
		return
	var item: Control = items[selected]
	var center: Vector2
	if item is HdDuelDeckCard:
		var goal: Vector2 = (_card_goal(cards.find(item as HdDuelDeckCard)) - _origin) / _k
		center = Vector2(goal.x + HdDuelDeckCard.BASE.x * 0.5, 1012)
	else:
		# 战术钮：两钮放在战术钮那一列正上方（放左边会压到最右的手牌）。
		center = DISC_BUTTONS
	# 两钮收在抬起那张牌的牌宽之内（主导 11-21：出牌、取消与任何手牌不得相交），邻牌由 _card_goal 让开。
	var rects: Array[Rect2] = [
		Rect2(CONFIRM_AT.position - Vector2(0, 28), CONFIRM_AT.size),
		Rect2(CANCEL_AT.position - Vector2(0, 24), CANCEL_AT.size),
	]
	if planks():
		rects = [PLAY_AT, PLAY_CANCEL_AT]
	confirm_button.position = _origin + (center + rects[0].position) * _k
	confirm_button.size = rects[0].size * _k
	cancel_button.position = _origin + (center + rects[1].position) * _k
	cancel_button.size = rects[1].size * _k


## 居中缩进整个甲板，手牌、头像、教学与出牌动画继续使用同一个原点。
static func board_area(view: Vector2) -> Rect2:
	var safe: Rect2 = DisplayLayout.control_safe_rect(view)
	# 牌扇两端以底边中点旋转，下角会越过托盘，纵向再多留 1.5%。
	var pad := Vector2(safe.size.x * 0.055, safe.size.y * 0.07).ceil()
	pad.x = maxf(pad.x, PreferenceGear.slot_width())
	return Rect2(safe.position + pad, safe.size - 2 * pad)


## 矮宽屏将托盘向左展开，避免七张手牌的红签相互遮挡。右侧牌表键保持原位，让开浮层关闭钮。
static func tray_wing(view: Vector2, k: float) -> float:
	if not UiScale.mobile_layout or k <= 0:
		return 0
	var safe := DisplayLayout.control_safe_rect(view)
	return maxf(0, floorf((minf(safe.size.x * 0.88, 2220 * k) - DESIGN.x * k) / 2))


## 移动端用同一排木牌确认手牌与步法，边缘选牌时将整排夹回托盘内。
func _touch_confirm(_item: Control) -> void:
	var gap: float = ceilf(12 * _k)
	var height := maxf(HdCombatHud.touch_action_size().y, ceilf(68 * _k))
	var width_px := minf(ceilf(height * 2.8), floorf((_fan_width * _k - gap) * 0.5))
	confirm_button.size = Vector2(width_px, height)
	cancel_button.size = confirm_button.size
	var left: float = _origin.x + TRAY.position.x * _k - _wing
	var margin := UiScale.ui_px(4)
	width_px = minf(width_px, floorf((tactics.position.x - left - gap - margin) / 2))
	confirm_button.size.x = width_px
	cancel_button.size.x = width_px
	confirm_button.position = Vector2(left, tactics.get_rect().get_center().y - height / 2)
	cancel_button.position = confirm_button.position + Vector2(width_px + gap, 0)


## 有没有定稿 B 的出牌、取消木牌切图（第二批 7）。
static func planks() -> bool:
	var play: Texture2D = HdDuelDeckArt.tex(PLANK_ART + "play_normal")
	return play != null and HdDuelDeckArt.tex(PLANK_ART + "cancel_normal") != null


func _place_static() -> void:
	if _k <= 0:
		return
	var play := area == TRAY
	tactics.visible = play and not discs.is_empty()
	var view := get_viewport_rect().size if is_inside_tree() else DESIGN
	_wing = tray_wing(view, _k)
	_fan_width = TRAY.size.x + 2 * _wing / _k
	if play and not cards.is_empty():
		var slot := (_fan_width - 12 * (maxi(7, cards.size()) - 1)) / maxi(7, cards.size())
		var width := minf(slot, 286)
		card_size = Vector2(width, minf(328, width * 1.23))
	for card: HdDuelDeckCard in cards:
		card.size = card_size * _k
		card.pivot_offset = Vector2(card.size.x * 0.5, card.size.y)
	var height := (
		maxf(ceilf(48 * UiScale.device_factor), UiScale.target())
		if UiScale.mobile_layout
		else 76 * _k
	)
	var gap := maxf(2, roundf(6 * _k))
	var skin := tactics.get_theme_stylebox(&"panel") as HdSurface
	skin.inset_skin(Vector2(0, HdDuelDeckRound.face_inset(height)))
	var span := _fan_width * _k
	var wide := minf(height * 1.8, (span * 0.56 - gap * (discs.size() + 1)) / maxi(1, discs.size()))
	var right := _origin.x + TRAY.end.x * _k + _wing
	tactics.size = Vector2((wide + gap) * discs.size() + gap, height + 2 * gap)
	tactics.position = Vector2(right, _origin.y + 712 * _k) - tactics.size
	var ordered := discs.duplicate()
	for disc: HdDuelDeckRound in discs:
		if disc.get_meta(&"spot", &"") == &"back":
			ordered.erase(disc)
			ordered.push_front(disc)
	for i: int in ordered.size():
		var disc: HdDuelDeckRound = ordered[i]
		disc.size = Vector2(wide, height)
		disc.position = tactics.position + Vector2(gap + i * (wide + gap), gap)
		disc.pivot_offset = disc.size * 0.5
	for button: Button in [confirm_button, cancel_button, table_button]:
		button.add_theme_font_size_override(&"font_size", ParchmentSkin.type_px(14))
	table_button.position = upper + TABLE_SPOT.position * _k
	table_button.size = Vector2(
		maxf(TABLE_SPOT.size.x * _k, height), maxf(TABLE_SPOT.size.y * _k, height)
	)
	_place_confirm()


## 选中步法时手牌也会抬起，说明卡须同时避开手牌和战术钮。
func detail_top(target: Rect2, tray_top: float) -> float:
	var top: float = minf(target.position.y, tray_top)
	if UiScale.mobile_layout:
		for card: HdDuelDeckCard in cards:
			top = minf(top, goal_rect(card).position.y)
		for disc: HdDuelDeckRound in discs:
			top = minf(top, disc.position.y)
	return top


## 第 index 张牌该在的左上角（屏幕坐标）：扇形排开；选中的牌原位升起，其余不动。
func _card_goal(index: int) -> Vector2:
	var count: int = cards.size()
	var width: float = card_size.x
	var span: float = _fan_width if area == TRAY else area.size.x
	var gap: float = minf(width * GAP_MAX, (span - width) / maxf(count - 1, 1))
	if count == 7 and area == TRAY:
		gap = (span - width) / 6
	var total: float = width + gap * (count - 1)
	var x: float = area.position.x + (span - total) * 0.5 + gap * index
	var offset: float = index - (count - 1) * 0.5
	var y: float = area.position.y + (offset * offset * FAN_DROP if area == TRAY else 0.0)
	if area == TRAY:
		x -= _wing / _k
		y += HdDuelDeckCard.BASE.y - card_size.y
	var item: Control = cards[index]
	var at: int = items.find(item)
	var lit: int = _lit()
	if area == TRAY and (at == selected or at == lit):
		y -= minf(16, 1060 - card_size.y - 714)
	return _origin + Vector2(x, y) * _k


## 悬停或选中时这张牌（或战术钮）最终停的位置（屏幕坐标，含升起与放大），详情卡据此摆在它正上方。
func goal_rect(item: Control) -> Rect2:
	var card: HdDuelDeckCard = item as HdDuelDeckCard
	if card == null or not card in cards:
		return item.get_global_rect()
	var at: int = items.find(card)
	var lit: int = _lit()
	var grow: float = 1.02 if at == selected or at == lit else 1.0
	var base: Vector2 = card_size * _k
	var goal: Vector2 = _card_goal(cards.find(card))
	var wide: Vector2 = base * grow
	return Rect2(goal + Vector2((base.x - wide.x) * 0.5, base.y - wide.y), wide)


func _follow(weight: float) -> void:
	var count: int = cards.size()
	var lit: int = _lit()
	for index: int in count:
		var card: HdDuelDeckCard = cards[index]
		var at: int = items.find(card)
		var raised: bool = at == selected or at == lit
		var offset: float = index - (count - 1) * 0.5
		var fan: bool = not raised and area == TRAY and not UiScale.mobile_layout
		var turn: float = deg_to_rad(offset * FAN_DEGREES) if fan else 0.0
		var grow: float = 1.02 if at == selected or at == lit else 1.0
		card.position = card.position.lerp(_card_goal(index), weight)
		card.rotation = lerpf(card.rotation, turn, weight)
		card._note.rotation = -card.rotation
		card.scale = card.scale.lerp(Vector2(grow, grow), weight)


func _snap() -> void:
	_follow(1.0)


func _button(points: float, kind: String = "primary") -> Button:
	var button: Button = HdDuelDeckFrame.button(points, kind)
	button.focus_mode = Control.FOCUS_NONE
	return button
