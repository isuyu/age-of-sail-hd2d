# HD-2D 海战界面（docs/art/ui-hd2d.md §6.8）：顶栏（回合、风向风力、双方船数）、右上指令面板
# （甲板托盘与海图纸，行距 73，高度随行数变，子菜单同一面板）、左下我方舰栏、右下敌舰栏、顶部战斗记录条。
# 画面（海面、船只、目标光标）在视图的场景层，不在本层。
class_name HdBattleHud
extends HdCombatHud

## 界面短音（reject 等），由宿主接到 GameUi.ui_sound。
signal ui_sound(kind: StringName)

const TOP_BAR: Rect2 = Rect2(0, 0, 1920, 56)
const COMMAND: Rect2 = Rect2(1662, 96, 250, 672)
const OWN: Rect2 = Rect2(16, 784, 584, 208)
const ENEMY: Rect2 = Rect2(1392, 784, 512, 208)
const MESSAGE: Rect2 = Rect2(480, 72, 960, 48)
## A2 第 2、3 帧：羊皮纸目标卡宽（右下，底边与敌舰栏对齐）、钩索标记边长与上抬。
const TARGET_WIDTH: float = 520.0
const HOOK: float = 84.0
const HOOK_LIFT: float = 70.0
## 指令面板版式（1920 像素，ui-hd2d.md §4）：面板高 = LIST_TOP + 行数 × 行距 + LIST_BOTTOM。
const ROW: float = 73.0
## 行距下限：选项多时缩行距，不低于此值（移动九行时是 65）。
const MIN_ROW: float = 52.0
## 指令框与下方敌舰框的间隙，同左下舰队框到屏幕边的距离（用户 2026-10-22 看 #453）。
const GAP: float = 16.0
const MOBILE_EDGE: float = 0.055
const MOBILE_REPORT_WIDTH: float = 0.56
## 不挂 HD 面板时的独立罗盘边长。
const COMPASS: float = 160.0
const LIST_TOP: float = 86.0
const LIST_BOTTOM: float = 22.0
const ROW_INSET: float = 15.0
const ROW_GAP: float = 2.0
const TITLE_TOP: float = 12.0
const TITLE_HEIGHT: float = 54.0
const TITLE_WIDTH: float = 168.0
const TITLE_PAD: float = 64.0
const TITLE_TEXT: float = 30.0
const TEXT: float = 38.0
## 两字项的字距（用户 2026-11-06 要求去掉图标，字在按钮里放舒服）。
const WIDE_GAP: float = 10.0
## 长名字先缩到此字号，还放不下才截断，面板宽度不变。
const MIN_TEXT: float = 24.0
## 文字到行两端的最小距离。
const ROW_EDGE: float = 12.0
## 菜单 id → 标题文案；其余用“指令”。
const MENU_TITLES: Dictionary[StringName, String] = {
	&"combat.move": "battle.hud.action.move",
	&"combat.turn": "battle.hud.turn",
	&"combat.pick": "battle.hud.pick",
}
## RC-262：战利品分配阶段俘船选格的标题（选装货的船、选货走通用菜单，标题由分配流程给）。
const SPOILS_TITLES: Dictionary[StringName, String] = {
	&"combat.pick": "battle.hud.spoils.capture",
}
## 与视图的六向标签同序（BattleHudState.wind_direction）。风向罗盘到图前用箭头字。
const WIND_LABELS: Array[String] = ["↑", "↗", "↘", "↓", "↙", "↖"]

var minimap := HdBattleMinimap.new()
var home := HdBattleInspectBar.new()
var inspecting := false
var inspect_requested: Callable
var top_bar: HdTopBar
## 平板以两列四行的主指令为基准。视图在进入子面板前会清空菜单，不能从当前按钮反推原位。
var command_dock: Rect2
var command_panel: PanelContainer
var command_title: Label
var command_list: Container
var own_panel: HdCombatUnitPanel
var enemy_panel: HdCombatUnitPanel
var target_card: HdBattleTargetCard
var hint_strip: HdBattleHintStrip
var hook_icon: TextureRect
var hook_badge: PanelContainer
var message: Label
## A2 帧 11、12：撤退气泡、箭头与撤出横幅。
var locked: DisabledHint = DisabledHint.new()
var retreat: HdBattleRetreat
## A2 帧 06：信号面板与“已下达信号”短讯。
var signals: HdBattleSignals
## A2 帧 08：个别下令面板（打开时顶替指令面板）。
var orders: HdBattleOrders
## A2 帧 09：道具面板（打开时顶替指令面板）。
var items: HdBattleItems
## A2 帧 16：敌船详情卡（全屏压暗、聚光）。
var ship_card: HdBattleShipCard
## A2 帧 17：底部敌舰队名单。
var fleet_list: HdBattleFleetList
var state: BattleHudState
## RC-446：视图给的“交付本帧待交内容”（Hd2dBattleView.flush_hud）；处理输入前先调，点到的是最新菜单。
var flush_pending: Callable = Callable()
var _command_k: float = 0.0
var _drag_list: ScrollContainer
var _finger: int = -1
var _origin: Vector2
var _offset: int
var _dragging: bool = false


func _init() -> void:
	super()
	top_bar = HdTopBar.new()
	top_bar.parchment = true
	root.add_child(top_bar)
	message = HdCombatHud.message_strip()
	root.add_child(message)
	root.add_child(minimap)
	minimap.folded.connect(_layout)
	home.host = self
	home.hide()
	home.focus_mode = Control.FOCUS_NONE
	root.add_child(home)
	home.pressed.connect(_toggle_inspection)
	command_panel = PanelContainer.new()
	command_panel.hide()
	root.add_child(command_panel)
	var column: VBoxContainer = VBoxContainer.new()
	command_panel.add_child(column)
	command_title = Label.new()
	command_title.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(command_title)
	command_list = GridContainer.new() if UiScale.mobile_layout else VBoxContainer.new()
	command_list.add_theme_constant_override(&"separation", 0)
	column.add_child(command_list)
	own_panel = HdCombatUnitPanel.new()
	own_panel.hide()
	root.add_child(own_panel)
	enemy_panel = HdCombatUnitPanel.new(true)
	enemy_panel.hide()
	root.add_child(enemy_panel)
	target_card = HdBattleTargetCard.new()
	root.add_child(target_card)
	hint_strip = HdBattleHintStrip.new()
	hint_strip.mouse_filter = Control.MOUSE_FILTER_STOP
	hint_strip.set_texts(label)
	root.add_child(hint_strip)
	# 钩索标记：深底金边圆章托着图标，海面上看得清（主导 11-13）。
	hook_badge = PanelContainer.new()
	hook_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hook_badge.hide()
	root.add_child(hook_badge)
	hook_icon = TextureRect.new()
	hook_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hook_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hook_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hook_badge.add_child(hook_icon)
	retreat = HdBattleRetreat.new()
	retreat.host = self
	root.add_child(retreat)
	retreat.arrow_layer.reparent(root, false)
	root.move_child(retreat.arrow_layer, 0)
	root.add_child(locked)
	signals = HdBattleSignals.new()
	signals.host = self
	root.add_child(signals)
	orders = HdBattleOrders.new()
	orders.host = self
	root.add_child(orders)
	orders.panel.visibility_changed.connect(_orders_changed)
	orders.panel.visibility_changed.connect(_fit_compact_report)
	orders.panel.item_rect_changed.connect(_fit_compact_report)
	items = HdBattleItems.new()
	items.host = self
	root.add_child(items)
	fleet_list = HdBattleFleetList.new()
	fleet_list.host = self
	fleet_list.visibility_changed.connect(_sync_enemy_panel)
	root.add_child(fleet_list)
	ship_card = HdBattleShipCard.new()
	ship_card.host = self
	root.add_child(ship_card)
	hint_strip.device_changed.connect(ship_card.update_device)
	hint_strip.device_changed.connect(home.fit)
	ship_card.visibility_changed.connect(_orders_changed)
	retreat.banner.visibility_changed.connect(_fit_map)
	for overlay: Control in [
		signals.panel, signals.toast, fleet_list, items.panel, retreat.bubble, retreat.banner
	]:
		overlay.visibility_changed.connect(_orders_changed)


## 视图整份发来状态；null 表示收起全部面板（离开海战）。
func show_state(next: BattleHudState) -> void:
	state = next
	root.visible = next != null
	if next == null:
		_set_menu(null, command_list, false)
		return
	var wind: String = (
		WIND_LABELS[next.wind_direction]
		if next.wind_direction >= 0 and next.wind_direction < WIND_LABELS.size()
		else "—"
	)
	var right: Array[String] = [
		label(TextRef.ui("battle.hud.wind", [wind, next.wind_strength])),
		label(_ships_text(next)),
	]
	if next.spoils:
		# RC-262：分配阶段顶栏只写阶段标题，不再写回合、风与舰数。
		var none: Array[String] = []
		top_bar.set_fields(label(TextRef.ui("battle.hud.spoils")), none, {}, ["sea.battle"])
	else:
		top_bar.set_fields(
			label(TextRef.ui("battle.hud.round", [next.round])), right, {}, ["sea.battle", "", ""]
		)
	minimap.strength = next.wind_strength
	_show_unit(own_panel, next.own, false)
	_show_unit(enemy_panel, next.enemy, true)
	_show_pick(next)
	_sync_enemy_panel()
	message.text = next.message
	message.visible = not next.message.is_empty()
	_set_menu(next.menu, command_list, false)
	for index: int in buttons.size():
		var option: CombatHudOption = next.menu.options[index]
		if not option.enabled and not option.hint.is_empty() and not next.menu.held:
			locked.watch_combat(buttons[index], option.hint, self)
	command_panel.visible = next.menu != null and not orders.open and not items.open
	_orders_changed()
	_layout()


## 敌舰栏什么时候在场：选目标阶段只用羊皮纸目标卡，不回落到深底敌舰栏（主导 11-13）；
## RC-373（定稿帧 17）：敌舰队名单打开期间没有敌舰栏，关闭后恢复。
func _sync_enemy_panel() -> void:
	if state == null:
		return
	enemy_panel.visible = (
		state.enemy != null
		and not inspecting
		and not state.pick_attacking
		and not fleet_list.visible
		and not (UiScale.mobile_layout and (signals.open or ship_card.open))
		and not (UiScale.is_compact() and (orders.open or items.open))
	)


## 触屏子面板有独立出口，收起仅作展示的指令栏。底部通栏关闭时按当前战况恢复。
func _orders_changed() -> void:
	home.visible = inspecting and not ship_card.open
	if inspecting:
		command_panel.hide()
		own_panel.hide()
		enemy_panel.hide()
		return
	if not UiScale.mobile_layout or state == null:
		return
	if _finger >= 0 and not _list_active():
		_end_drag()
	var bottom: bool = signals.open or fleet_list.open or ship_card.open
	var modal: bool = (
		bottom or orders.open or items.open or retreat.asking or retreat.banner.visible
	)
	command_panel.visible = state.menu != null and not modal
	_dock_main_commands()
	own_panel.visible = state.own != null and not bottom
	message.visible = (
		not message.text.is_empty() and not signals.toast.visible and not ship_card.open
	)
	_sync_enemy_panel()


func _show_unit(panel: HdCombatUnitPanel, unit: CombatHudUnit, enemy: bool) -> void:
	if unit == null:
		panel.show_unit(null, "", null)
		return
	var title: String = (
		label(TextRef.ui("battle.hud.enemy", [unit.display_name])) if enemy else unit.display_name
	)
	var face: Texture2D = face(unit.captain_id)
	panel.show_unit(unit, title, face)


## A2 第 1～4 帧：悬停可选目标时敌舰栏换成目标卡；底部提示条；接舷时两船之间的钩索标记。
func _show_pick(next: BattleHudState) -> void:
	target_card.show_target(next.enemy, _face_of(next.enemy), next.pick_action, label)
	var verb: String = ""
	if next.pick_attacking:
		var key: String = (
			"battle.pick.verb.board" if next.pick_action == 2 else "battle.pick.verb.fire"
		)
		verb = label(TextRef.ui(key))
	hint_strip.show_hint(verb, next.pick_reason)
	hook_badge.visible = next.pick_hook.x >= 0.0 and hook_icon.texture != null
	if hook_badge.visible:
		var k: float = _k()
		var disc := (
			HdSurface.new(HdBattleSkin.WALNUT, HdBattleSkin.BRASS, maxi(2, roundi(3 * k))).body
		)
		disc.set_content_margin_all(14 * k)
		disc.shadow_color = Color(0, 0, 0, 0.45)
		disc.shadow_size = roundi(6 * k)
		hook_badge.add_theme_stylebox_override(&"panel", disc)
		hook_badge.size = Vector2.ONE * HOOK * k
		hook_badge.position = next.pick_hook - Vector2(HOOK * 0.5, HOOK * 0.5 + HOOK_LIFT) * k


func _face_of(unit: CombatHudUnit) -> Texture2D:
	return face(unit.captain_id) if unit != null else null


## A2 帧 11：问撤退时指令菜单仍在（CombatHudMenu.held，不接键），停在“撤退”行（选中铭牌）；index 为行号。
func hold_row(index: int) -> void:
	for row: int in buttons.size():
		var button: Button = buttons[row]
		if row == index:
			# RC-354：再点停住的这一行收起它打开的信号面板、敌舰队名单（不加返回钮，画面不变）。
			if not button.pressed.is_connected(_close_held):
				button.pressed.connect(_close_held)
			var chosen: StyleBox = button.get_theme_stylebox(&"focus")
			button.add_theme_stylebox_override(&"normal", chosen)
			button.add_theme_stylebox_override(&"disabled", chosen)
			button.add_theme_color_override(&"font_color", HdBattleSkin.SEAL)
			button.add_theme_color_override(&"font_disabled_color", HdBattleSkin.SEAL)


## 临时提示（到不了的原因）占用战况条；空串时回到最近一条战斗记录。
func show_hint(text: String) -> void:
	var shown: String = text
	if shown.is_empty() and state != null:
		shown = state.message
	message.text = shown
	message.visible = (
		not shown.is_empty()
		and not (UiScale.mobile_layout and (signals.toast.visible or ship_card.open))
	)
	TextFit.refresh(message)


## 常驻位置不随行数、消息显隐变化；原位子面板只在展开时另占空间。
func focus_keepouts(targeting: bool = false) -> Array[Rect2]:
	if inspecting:
		return visible_keepouts()
	var safe: Rect2 = DisplayLayout.control_safe_rect(get_viewport().get_visible_rect().size)
	var k: float = _k()
	var right: float = safe.end.x - (1920.0 - COMMAND.position.x) * k
	if UiScale.mobile_layout and command_panel.visible:
		right = minf(right, command_panel.position.x)
	for panel: Control in [orders.panel, items.panel]:
		if panel.is_visible_in_tree():
			right = minf(right, panel.get_global_rect().position.x)
	var top: float = maxf(top_bar.get_global_rect().end.y, message.get_global_rect().end.y)
	var own: Rect2 = own_panel.get_global_rect()
	var result: Array[Rect2] = [
		Rect2(safe.position, Vector2(safe.size.x, top - safe.position.y)),
		Rect2(right, safe.position.y, safe.end.x - right, safe.size.y),
		own,
		minimap.get_global_rect(),
		enemy_panel.get_global_rect()
	]
	if targeting or hint_strip.visible:
		result.append(hint_strip.get_global_rect())
	return result


## 两船相距很远时，只让出当下实际显示的区域。
func visible_keepouts(include_target: bool = true) -> Array[Rect2]:
	var result: Array[Rect2] = []
	for panel: Control in _panels():
		if panel.is_visible_in_tree() and (include_target or panel != target_card):
			result.append(panel.get_global_rect())

	for strip: Control in [message, hint_strip]:
		if strip.visible:
			result.append(strip.get_global_rect())
	return result


## 目标卡跟着选船避让。布局给出的右下原位优先，其次试指令栏左侧、己方舰栏上方。
func place_target(ships: Array[Rect2]) -> void:
	var safe: Rect2 = DisplayLayout.control_safe_rect(get_viewport().get_visible_rect().size)
	if UiScale.mobile_layout:
		safe = _inner(safe)
	var obstacles: Array[Rect2] = visible_keepouts(false)
	if UiScale.mobile_layout and hook_badge.visible:
		obstacles.append(hook_badge.get_global_rect())
	obstacles.append_array(ships)
	# 两船相距远、放大后的整卡放不下时，逐档收紧卡内排版，最多退回标准尺寸。
	var k: float = _card_scale(safe, _k()) if UiScale.mobile_layout else _k()
	var minimum: float = k / maxf(UiScale.user_factor, 1.0)
	while not target_card.place_clear(safe, obstacles, GAP * k):
		if k <= minimum:
			break
		k = maxf(minimum, k - minimum / 8.0)
		_fit_target(k)


## 方位箭头要避开的区域：舰栏和指令框没显示时也留出来；指令框按行数变高，留到敌舰框上方。箭头不随菜单开合跳动。
func arrow_keepouts() -> Array[Rect2]:
	if inspecting:
		return visible_keepouts()
	var result: Array[Rect2] = []
	for control: Control in _panels():
		result.append(control.get_global_rect())
	if _mobile_grid() == null:
		var column: Rect2 = command_panel.get_global_rect()
		column.end.y = enemy_panel.get_global_rect().position.y
		result.append(column)
	if message.visible:
		result.append(message.get_global_rect())
	return result


func _panels() -> Array[Control]:
	return [
		top_bar,
		minimap,
		home,
		command_panel,
		own_panel,
		enemy_panel,
		target_card,
		signals.panel,
		orders.panel,
		items.panel,
	]


func _apply_art() -> void:
	if art == null:
		retreat.set_art(null, _k())
		return
	top_bar.set_art(art)
	var k: float = _k()
	_style_command_frame(k)
	var plaque := HdBattleSkin.plaque(art)
	command_title.add_theme_stylebox_override(&"normal", plaque)
	command_title.add_theme_font_override(&"font", UiSkinHd.font(true))
	command_title.add_theme_color_override(&"font_color", ParchmentSkin.INK)
	command_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	command_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var captions: Array[String] = []
	for key: String in HdCombatUnitPanel.ROWS:
		captions.append(label(TextRef.ui(key)))
	for panel: HdCombatUnitPanel in [own_panel, enemy_panel]:
		panel.set_art(art)
		panel.set_captions(captions)
	target_card.set_art(art)
	target_card.set_captions(captions)
	hint_strip.set_art(art)
	hook_icon.texture = UiSkinHd.icon(art, "battle.board")
	retreat.set_art(art, k)
	signals.set_art(art, k)
	orders.set_art(art, k)
	items.set_art(art, k)
	ship_card.set_art(art, k)
	fleet_list.set_art(art, k)


func _style_command_frame(k: float) -> void:
	_command_k = k
	var frame: StyleBox = HdBattleSkin.frame(k)
	frame.set_content_margin(SIDE_LEFT, ROW_INSET * k)
	frame.set_content_margin(SIDE_RIGHT, ROW_INSET * k)
	frame.set_content_margin(SIDE_TOP, TITLE_TOP * k)
	frame.set_content_margin(SIDE_BOTTOM, (LIST_BOTTOM + ROW_GAP) * k)
	command_panel.add_theme_stylebox_override(&"panel", frame)
	var column: Control = command_title.get_parent()
	var title_gap: float = LIST_TOP - TITLE_TOP - TITLE_HEIGHT
	column.add_theme_constant_override(&"separation", roundi(title_gap * k))
	command_title.add_theme_font_size_override(&"font_size", ceili(TITLE_TEXT * k))


func _layout() -> void:
	if not is_inside_tree():
		return
	var k: float = _k()
	var safe: Rect2 = DisplayLayout.control_safe_rect(get_viewport().get_visible_rect().size)
	top_bar.position = safe.position
	# 右上角留给偏好齿轮（与其他画面同一位置）。
	var bar_size := Vector2(safe.size.x - PreferenceGear.slot_width(), TOP_BAR.size.y * k)
	if UiScale.mobile_layout:
		# 顶栏两端与下方舰栏共用边线，右上留出齿轮热区。
		var inset := Vector2(ceilf(safe.size.x * MOBILE_EDGE), UiScale.px(8))
		var row := PreferenceGear.header(safe, inset, maxf(bar_size.y, 22 * UiScale.device_factor))
		top_bar.position = row.position
		bar_size = row.size
		if top_bar.size != bar_size:
			# 降档时 Label 本帧还保留旧字号的最小尺寸，等主题通知完成再贴齐右缘。
			top_bar._arrange.call_deferred()
	top_bar.size = bar_size
	_place(message, MESSAGE)
	if UiScale.mobile_layout:
		message.position.y = maxf(top_bar.get_rect().end.y + ceilf(8 * k), _inner(safe).position.y)
	message.begin_bulk_theme_override()
	message.add_theme_font_override(&"font", UiSkinHd.serif(true))
	message.add_theme_stylebox_override(&"normal", HdBattleSkin.report(k))
	message.add_theme_color_override(&"font_color", UiSkinHd.CREAM)
	var message_size: int = ceili(UiSkinHd.MENU_SIZE * 1.5 * k)
	message.add_theme_font_size_override(&"font_size", message_size)
	message.end_bulk_theme_override()
	_fit_message(safe, k, message_size)
	_place(command_panel, COMMAND)
	command_panel.position.y = right_top(safe, k)
	var inner: Rect2 = _inner(safe)
	var card_k: float = _card_scale(inner, k) if UiScale.mobile_layout else k
	for panel: HdCombatUnitPanel in [own_panel, enemy_panel]:
		panel.fit(card_k)
	if UiScale.mobile_layout:
		# 舰栏对齐两侧，在中间给选船提示留出独立空间。按实际最小高度对齐底边。
		var side: Vector2 = OWN.size * card_k
		side.x = floorf(minf(inner.size.x * 0.335, maxf(side.x, 162 * UiScale.device_factor)))
		own_panel.size = side
		enemy_panel.size = side
		own_panel.position = Vector2(inner.position.x, inner.end.y - own_panel.size.y)
		enemy_panel.position = inner.end - enemy_panel.size
		command_panel.position.y = maxf(
			command_panel.position.y, message.get_rect().end.y + ceilf(8 * k)
		)
	else:
		_place(own_panel, OWN)
		_place(enemy_panel, ENEMY)
	_layout_commands(safe, k)
	_fit_map()
	if UiScale.mobile_layout:
		_orders_changed()
		if orders.open:
			orders._layout()
			_fit_compact_report()
		if signals.open or signals.toast.visible:
			signals._layout()
		if items.open:
			items._layout()
		if fleet_list.open:
			fleet_list._layout()
		if ship_card.open:
			ship_card.fit_mobile()
		if retreat.asking or retreat.banner.visible:
			retreat.fit_mobile()
	else:
		fleet_list.set_art(art, k)
		if fleet_list.open:
			fleet_list._layout()
	_fit_target(card_k)
	if UiScale.mobile_layout:
		var gap: float = ceilf(GAP * card_k)
		var left: float = ceilf(own_panel.get_rect().end.x + gap)
		var right: float = floorf(enemy_panel.position.x - gap)
		hint_strip.fit_between(left, right, inner.end.y, card_k)
	else:
		hint_strip.fit(safe, k)


static func _inner(safe: Rect2) -> Rect2:
	var pad: Vector2 = (safe.size * MOBILE_EDGE).ceil()
	return Rect2(safe.position + pad, safe.size - pad * 2)


static func _card_scale(inner: Rect2, k: float) -> float:
	var limit: float = minf(inner.size.x * 0.33 / OWN.size.x, inner.size.y / 1240.0)
	return minf(limit, maxf(k, UiScale.device_factor * 0.40))


## 命令容器在构造时选定，切换版式后原有的单列容器仍可能收到重排通知。
func _mobile_grid() -> GridContainer:
	return command_list as GridContainer if UiScale.mobile_layout else null


## 指令栏上让齿轮、下让敌舰卡。先按宽度求最少行数，再给每行保留触控高度。
func _layout_commands(safe: Rect2, k: float) -> void:
	command_dock = Rect2()
	var grid := _mobile_grid()
	# 移动、转向和选船沿用主指令热区。攻击时目标卡和战利品选格有各自的避让规则。
	var reserve := (
		grid != null
		and UiScale.is_tablet()
		and state != null
		and not state.spoils
		and not state.pick_attacking
		and (
			buttons.size() == 8
			or state.menu == null
			or (buttons.size() <= 4 and state.menu.id in MENU_TITLES)
		)
	)
	var count: int = 8 if reserve else buttons.size()
	var compact_main := grid != null and UiScale.is_compact() and count == 8
	command_title.visible = not compact_main
	var available: float = enemy_panel.position.y - GAP * k - command_panel.position.y
	var frame: float = LIST_TOP + LIST_BOTTOM
	var pitch: float = ROW * k
	var width: float = COMMAND.size.x * k
	var rows: int = count
	var menu_k: float = k
	if count > 0 and grid != null:
		var limit: float = _inner(safe).size.x
		var dpi: float = UiScale.device_factor
		var target: float = touch_action_size().y
		# 用完整行高计算容量。先换列，再缩框体，避免行距取整吃掉触点的最后一像素。
		menu_k = minf(maxf(k, 0.42 * dpi), safe.size.y / 1120.0)
		var gap: int = roundi(ROW_GAP * menu_k)
		var room: float = floorf(available - frame * menu_k - 3)
		var capacity: int = maxi(1, floori(room / (maxf(target, 60 * menu_k) + gap)))
		var columns: int = ceili(float(count) / capacity)
		# 主指令固定成完整矩形，常用的移动和攻击保持在首行。
		if count == 8:
			columns = 4 if compact_main or capacity < 4 else 2
		rows = ceili(float(count) / columns)
		columns = ceili(float(count) / rows)
		pitch = maxf(target + gap, minf(floorf(room / rows), ceilf(ROW * menu_k)))
		grid.columns = columns
		var cell := maxf(
			touch_action_size(pitch - gap).x, (COMMAND.size.x - ROW_INSET * 2) * menu_k
		)
		if compact_main:
			# 两字命令不套用长按钮比例。四列共用一块底板，省去重复的「指令」铭牌。
			cell = maxf(target, ceilf(56 * dpi))
			pitch = target + gap
			frame = TITLE_TOP + LIST_BOTTOM + ROW_GAP
		var border := ceilf(ROW_INSET * menu_k) * 2 + gap * (columns - 1)
		width = minf(limit, ceilf(cell) * columns + border)
	elif count > 0:
		# 已建好的移动网格切回桌面时也恢复单列。
		var desktop_grid := command_list as GridContainer
		if desktop_grid != null:
			desktop_grid.columns = 1
		pitch = floorf(clampf((available - frame * k) / count, MIN_ROW * k, ROW * k))
	if art != null and not is_equal_approx(_command_k, menu_k):
		_style_command_frame(menu_k)
	_fit_title(menu_k)
	_fit_rows(pitch, menu_k)
	# 标题间距、网格行距分别取整。使用前面预留的像素，避免有按钮时最小高度比空菜单多一像素。
	var frame_height := ceilf(frame * menu_k) + 2 if reserve else frame * menu_k
	command_panel.size = Vector2(width, frame_height + rows * pitch)
	if grid != null:
		var room := _inner(safe)
		if count == 8 and grid.columns == 2:
			var column_width := maxf(command_panel.size.x, enemy_panel.size.x)
			if column_width < room.size.x * 0.37:
				command_panel.size.x = column_width
				own_panel.size.x = column_width
				enemy_panel.size.x = column_width
				enemy_panel.position.x = room.end.x - column_width
		command_panel.position.x = room.end.x - command_panel.size.x
		if reserve and grid.columns == 2:
			command_dock = Rect2(room.end - command_panel.size, command_panel.size)
			if not buttons.is_empty() and buttons.size() <= rows:
				grid.columns = 1
				command_panel.size.y = frame_height + buttons.size() * pitch


## 平板敌舰卡始终留在四行指令上方，短菜单只收起顶部空行，换页和返回都不移动舰卡。
## 手机四列两行贴在舰卡上方，两侧读数保持原位。
func _dock_main_commands() -> void:
	if _mobile_grid() == null:
		return
	var gap := ceilf(GAP * _k())
	if command_dock.has_area():
		command_panel.position = command_dock.end - command_panel.size
		enemy_panel.position.y = command_dock.position.y - gap - enemy_panel.size.y
		return
	if buttons.size() != 8:
		return
	var bottom := own_panel.get_rect().end.y
	enemy_panel.position.y = bottom - enemy_panel.size.y
	if not command_panel.visible:
		return
	var above := enemy_panel.position.y - gap - command_panel.size.y
	if UiScale.is_compact() or command_panel.position.x < own_panel.get_rect().end.x + gap:
		command_panel.position.y = minf(above, own_panel.position.y - gap - command_panel.size.y)
	else:
		command_panel.position.y = bottom - command_panel.size.y
		enemy_panel.position.y = above


func _fit_target(k: float) -> void:
	target_card.fit(k)
	target_card.size = Vector2(TARGET_WIDTH * k, 0)
	target_card.reset_size()
	target_card.size.x = TARGET_WIDTH * k
	if UiScale.mobile_layout:
		target_card.size.x = maxf(target_card.size.x, enemy_panel.size.x)
	target_card.position = Vector2(
		enemy_panel.get_rect().end.x - target_card.size.x,
		enemy_panel.get_rect().end.y - target_card.size.y
	)


## 战况条（规划 C3）：按设计位置摆；界面放大到超出窗口（如 150%）时改为在安全区内居中、宽度收到
## 安全区减两侧 GAP，设计位置放得下时不动（100% 画面不变）。文字放不下先缩字（不低于 16 像素），
## 再放不下才加省略号并挂完整提示，不再只裁不加省略号。
func _fit_message(safe: Rect2, k: float, base: int) -> void:
	if UiScale.mobile_layout:
		var font: int = maxi(base, ceili(12 * UiScale.device_factor))
		message.size = Vector2(
			safe.size.x * MOBILE_REPORT_WIDTH, maxf(MESSAGE.size.y * k, ceilf(1.5 * font))
		)
		message.position.x = safe.get_center().x - message.size.x * 0.5
		TextFit.apply(message, TextFit.Mode.SHRINK, ceili(12 * UiScale.device_factor), font)
		return
	HdCombatHud.center_if_spills(message, safe, GAP * k)
	TextFit.apply(message, TextFit.Mode.SHRINK, TextFit.shrink_floor(base), base)


## 低矮手机扣除手势区后，四个热区加铭牌可能高于战报下方净空。
## 纵向间距不足时将战报放在命令框左侧，关闭后恢复居中，保留按钮和底部留白。
func _fit_compact_report() -> void:
	if not UiScale.mobile_layout or not UiScale.is_compact() or not is_inside_tree():
		return
	var safe := DisplayLayout.control_safe_rect(get_viewport().get_visible_rect().size)
	var gap := ceilf(8 * _k())
	var width := safe.size.x * MOBILE_REPORT_WIDTH
	var center := safe.get_center().x
	if (
		orders.open
		and orders.panel.position.y - orders.title.size.y * 0.3 < message.get_rect().end.y + gap
	):
		var left := _inner(safe).position.x
		var right := orders.panel.position.x - gap
		if right > left:
			width = minf(width, right - left)
			center = minf(center, right - width * 0.5)
	message.size.x = width
	message.position.x = center - message.size.x * 0.5


func _fit_map() -> void:
	if not is_inside_tree():
		return
	minimap.visible = not retreat.banner.visible and not (state != null and state.spoils)
	var k := _k()
	var x := own_panel.position.x
	var top := top_bar.get_rect().end.y + ceilf(GAP * k)
	var width := message.position.x - x - GAP * k
	if width < 170 * k:
		top = message.get_rect().end.y + GAP * k
		width = own_panel.size.x
	minimap.fit(Vector2(x, top), Vector2(width, own_panel.position.y - top - GAP * k), k)
	home.fit(hint_strip.device)


func _toggle_inspection() -> void:
	if inspect_requested.is_valid() and not paused:
		inspect_requested.call()


## 右侧面板（指令框及原位的命令、道具面板）的顶边：设计值 96，且在右上角齿轮下方至少留 GAP
## （用户 11-16：面板与铭牌不能压齿轮）。
static func right_top(safe: Rect2, k: float) -> float:
	return maxf(
		safe.position.y + COMMAND.position.y * k,
		safe.position.y + PreferenceGear.bottom() + GAP * k
	)


## 原位子面板（命令、道具）的版式：顶边让出铭牌探出的部分，底边停在敌舰框上方 GAP 处。
static func side_panel(safe: Rect2, k: float, design: Rect2, overhang: float) -> Rect2:
	var top: float = right_top(safe, k) + overhang
	# 规划 C3：界面放大（如 150%）后设计底边会落到窗口外，底边不低于安全区下缘上方 GAP（与指令框一样
	# 原位往下伸，敌舰框此时不显示）；放得下时不变。
	var bottom: float = minf(safe.position.y + (ENEMY.position.y - GAP) * k, safe.end.y - GAP * k)
	var x: float = safe.end.x - (1920.0 - design.position.x) * k
	return Rect2(x, top, design.size.x * k, minf(design.size.y * k, bottom - top))


func _fit_title(k: float) -> void:
	var id: StringName = _menu.id if _menu != null else &""
	var title: String = MENU_TITLES.get(id, "battle.hud.command")
	if state != null and state.spoils:
		title = SPOILS_TITLES.get(id, title)
	command_title.text = label(TextRef.ui(title))
	if UiScale.mobile_layout:
		var px: int = ceili(maxf(TITLE_TEXT * k, 12 * UiScale.device_factor))
		command_title.add_theme_font_size_override(&"font_size", px)
	var size: int = command_title.get_theme_font_size(&"font_size")
	var width: float = UiSkinHd.font(true).get_string_size(command_title.text, 0, -1, size).x
	command_title.custom_minimum_size = Vector2(
		maxf(TITLE_WIDTH * k, width + TITLE_PAD * k), TITLE_HEIGHT * k
	)


## 指令行：文字水平垂直居中，两字项加字距。字不超过行高六成，长名字先缩字号再截断。
func _fit_rows(pitch: float, k: float) -> void:
	if buttons.is_empty():
		return
	var gap: int = roundi(ROW_GAP * k)
	var height: float = pitch - gap
	if command_list is GridContainer:
		command_list.add_theme_constant_override(&"v_separation", gap)
		command_list.add_theme_constant_override(&"h_separation", gap)
	else:
		command_list.add_theme_constant_override(&"separation", gap)
	var least: int = ceili(MIN_TEXT * k)
	if UiScale.mobile_layout:
		least = maxi(least, ceili(12 * UiScale.device_factor))
	var font_size: int = maxi(mini(ceili(TEXT * k), floori(height * 0.6)), least)
	while font_size > least and not _rows_fit(font_size, k):
		font_size -= 1
	var wide: FontVariation = FontVariation.new()
	wide.base_font = UiSkinHd.font(true)
	wide.spacing_glyph = roundi(WIDE_GAP * k)
	var styles := HdBattleSkin.rows(art, k, ROW_EDGE * k)
	for index: int in buttons.size():
		var button := buttons[index]
		button.custom_minimum_size.y = height
		if command_list is GridContainer:
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.clip_text = true
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		# RC-412：按钮已在树里，十几项覆盖逐项设会各触发一次主题通知、重排文字；包成一次，取值不变。
		button.begin_bulk_theme_override()
		button.add_theme_font_override(
			&"font", wide if button.text.length() <= 2 else UiSkinHd.font(true)
		)
		button.add_theme_font_size_override(&"font_size", font_size)
		HdBattleSkin.dress(button, styles)
		if UiScale.mobile_layout and art != null:
			var action := _menu.options[index].action
			if action in [&"commit", &"pick", &"cancel", &"leave"]:
				var primary := action in [&"commit", &"pick"]
				HdBattleSkin.action(button, art, primary, k)
				button.clip_text = true
				button.add_theme_font_size_override(&"font_size", font_size)
		if UiScale.is_compact() and not command_title.visible:
			inset_touch_skin(button)
		button.end_bulk_theme_override()


## 手机只收进按钮底纹，保留整块 Control 供触摸和手柄聚焦。仅处理本轮新建的局部样式。
static func inset_touch_skin(button: Button) -> void:
	var inset := roundf(3 * UiScale.device_factor)
	for part: StringName in [
		&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"
	]:
		if not button.has_theme_stylebox_override(part):
			continue
		var box := button.get_theme_stylebox(part)
		if box is StyleBoxTexture:
			var texture := box as StyleBoxTexture
			texture.set_expand_margin(SIDE_TOP, -inset)
			texture.set_expand_margin(SIDE_BOTTOM, -inset)
		elif box is StyleBoxFlat:
			var mark := box as StyleBoxFlat
			mark.set_expand_margin(SIDE_TOP, -inset)
			mark.set_expand_margin(SIDE_BOTTOM, -inset)


func _rows_fit(font_size: int, k: float) -> bool:
	var width: float = (COMMAND.size.x - ROW_INSET * 2.0 - ROW_EDGE * 2.0) * k
	for button: Button in buttons:
		if UiSkinHd.font(true).get_string_size(button.text, 0, -1, font_size).x > width:
			return false
	return true


## 海战指令不放图标（用户 2026-11-06：和其他地方的风格不一致），禁用靠字色区分。
func _option_icon(_option: CombatHudOption, _framed: bool) -> Texture2D:
	return null


## 顶栏舰数：有友军援军时写“我方 8（友军 7）/ 敌方 6”（RC-270），否则“我方 1 / 敌方 6”。
static func _ships_text(next: BattleHudState) -> TextRef:
	if next.friend_ships > 0:
		return TextRef.ui(
			"battle.hud.ships_allied", [next.own_ships, next.friend_ships, next.enemy_ships]
		)
	return TextRef.ui("battle.hud.ships", [next.own_ships, next.enemy_ships])


## 停住的指令行被再点一次：收起信号面板或敌舰队名单（与右键、取消键同一出口）。
func _close_held() -> void:
	if paused:
		return
	if signals.open:
		signals.picked.emit(-1)
	elif fleet_list.open:
		fleet_list.back()


func _unhandled_input(event: InputEvent) -> void:
	_flush_pending()
	if not inspecting and not ship_card.open:
		super(event)


func _input(event: InputEvent) -> void:
	_flush_pending()
	if paused:
		return
	if UiScale.mobile_layout and _scroll_input(event):
		get_viewport().set_input_as_handled()
		return
	if ship_card.open:
		return
	if _waiting and _menu != null and GameInputActions.pressed(event, &"app_cancel", false):
		# GUI 会吞掉面板上的右键。根层只切换观察，选格、转向等子层仍交回流程。
		get_viewport().set_input_as_handled()
		if _menu.cancellable:
			_emit(&"cancel", 0)
		elif _menu.id == &"combat.command":
			_toggle_inspection()
		return
	if inspecting:
		if (
			event is InputEventKey
			or event is InputEventJoypadButton
			or event is InputEventJoypadMotion
		):
			get_viewport().set_input_as_handled()
		return
	super(event)


## 行按钮会截住模拟鼠标的拖动。只在可滚动的区域内认领原始触点，轻点仍交给按钮。
func _scroll_input(event: InputEvent) -> bool:
	if _finger >= 0 and not _list_active():
		_end_drag()
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.index == _finger and (not touch.pressed or touch.canceled):
			var consumed := _dragging
			_end_drag()
			return consumed
		_begin_drag(touch)
		return false
	if not event is InputEventScreenDrag or _finger < 0:
		return false
	var drag := event as InputEventScreenDrag
	if drag.index != _finger:
		return false
	var distance := _origin - drag.position
	var amount := distance.y if items.open else distance.x
	if not _dragging:
		if absf(amount) <= _drag_list.scroll_deadzone:
			return false
		_dragging = true
		_drag_list.propagate_notification(Control.NOTIFICATION_SCROLL_BEGIN)
	if items.open:
		_drag_list.scroll_vertical = _offset + roundi(amount)
	else:
		_drag_list.scroll_horizontal = _offset + roundi(amount)
	return true


func _begin_drag(touch: InputEventScreenTouch) -> void:
	if paused or not touch.pressed or touch.canceled or _finger >= 0:
		return
	var list := items.scroll if items.open else fleet_list._scroll
	if list == null or not list.is_visible_in_tree():
		return
	if not list.get_global_rect().has_point(touch.position):
		return
	var bar: ScrollBar = list.get_v_scroll_bar() if items.open else list.get_h_scroll_bar()
	if bar.max_value > bar.page + 1:
		_drag_list = list
		_finger = touch.index
		_origin = touch.position
		_offset = roundi(bar.value)


func _list_active() -> bool:
	return (
		not paused
		and is_instance_valid(_drag_list)
		and _drag_list.is_visible_in_tree()
		and (
			(items.open and _drag_list == items.scroll)
			or (fleet_list.open and _drag_list == fleet_list._scroll)
		)
	)


func _end_drag() -> void:
	if _dragging and is_instance_valid(_drag_list):
		_drag_list.propagate_notification(Control.NOTIFICATION_SCROLL_END)
		if _drag_list == items.scroll:
			items._align_rows()
		elif _drag_list == fleet_list._scroll:
			fleet_list._align_cards()
	_finger = -1
	_dragging = false
	_drag_list = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_end_drag()


func _flush_pending() -> void:
	if flush_pending.is_valid():
		flush_pending.call()
