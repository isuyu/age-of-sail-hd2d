# HD-2D 单挑界面（docs/art/ui-hd2d.md §6.9）：左上我方名牌、右上敌方名牌（镜像，头像在右），
# 居中回合牌，底部一排指令按钮 232×136（间距 16，图标 48 加 22 号字，按选项数居中）。
# 名牌体力条宽 448，数值写在条内；我方绿、敌方红。人物在视图的场景层，不在本层。
class_name HdDuelHud
extends HdCombatHud

const PLAYER: Rect2 = Rect2(16, 16, 640, 152)
const OPPONENT: Rect2 = Rect2(1264, 16, 640, 152)
const ROUND: Rect2 = Rect2(848, 72, 224, 56)
const BUTTONS: Rect2 = Rect2(464, 888, 992, 136)
const MESSAGE: Rect2 = Rect2(480, 184, 960, 48)
const BUTTON: Vector2 = Vector2(232, 136)
const BUTTON_GAP: float = 16.0
const BUTTON_ICON: float = 64.0
## 单挑指令按原版 MAIN 0x473A8（攻：劈刺、横斩、力劈）、0x473DC（守：化解、力敌、闪躲）各三项，
## 图标键按选项值排（美术待出，未交付时留空位）。
const DUEL_ICONS: Dictionary = {
	&"duel.attack": ["duel.thrust", "duel.slash", "duel.cleave"],
	&"duel.defend": ["duel.parry", "duel.block", "duel.dodge"],
}
const FACE: float = 136.0
const BAR: float = 448.0

var plates: Array[PanelContainer] = []
var faces: Array[TextureRect] = []
var names: Array[Label] = []
var bars: Array[HdProgressBar] = []
var round_plate: Label
var button_row: HBoxContainer
var message: Label
var state: DuelHudState
## 奥义特写（盖在出牌界面之上）。
var ult: HdDuelUltCloseup
var _frames: Array[TextureRect] = []


func _init() -> void:
	super()
	for side: int in 2:
		_make_plate(side == 1)
	round_plate = Label.new()
	round_plate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	round_plate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	round_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	round_plate.add_theme_color_override(&"font_color", UiSkinHd.TITLE)
	round_plate.hide()
	root.add_child(round_plate)
	message = HdCombatHud.message_strip()
	# RC-103：回合结果长句（双方姓名、招式、命中）不截两头，放不下就换行。
	TextFit.apply(message, TextFit.Mode.WRAP)
	root.add_child(message)
	button_row = HBoxContainer.new()
	button_row.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(button_row)
	ult = HdDuelUltCloseup.new()
	# 选中的手牌 z_index 10 抬高显示；特写要盖住整个出牌界面。
	ult.z_index = 100
	root.add_child(ult)


## 名牌：头像框 + 名字与体力条。敌方镜像：头像在右，名字右对齐。
func _make_plate(mirrored: bool) -> void:
	var plate: PanelContainer = PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(plate)
	var row: HBoxContainer = HBoxContainer.new()
	plate.add_child(row)
	var slot: Control = Control.new()
	var frame: TextureRect = TextureRect.new()
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	slot.add_child(frame)
	var face: TextureRect = TextureRect.new()
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	face.clip_contents = true
	slot.add_child(face)
	var column: VBoxContainer = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	var title: Label = Label.new()
	title.clip_text = true
	title.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_RIGHT if mirrored else HORIZONTAL_ALIGNMENT_LEFT
	)
	title.add_theme_color_override(&"font_color", UiSkinHd.CREAM)
	column.add_child(title)
	var bar: HdProgressBar = HdProgressBar.new()
	bar.warn_low = false
	bar.ink = UiSkinHd.CREAM
	bar.write_inside()
	column.add_child(bar)
	if mirrored:
		row.add_child(column)
		row.add_child(slot)
	else:
		row.add_child(slot)
		row.add_child(column)
	plates.append(plate)
	faces.append(face)
	names.append(title)
	bars.append(bar)
	_frames.append(frame)


## 视图整份发来状态；null 表示收起全部面板（离开单挑）。
func show_state(next: DuelHudState) -> void:
	state = next
	root.visible = next != null
	if next == null:
		_set_menu(null, button_row, true)
		return
	var sides: Array[DuelHudSide] = [next.player, next.opponent]
	var caption: String = label(TextRef.ui("duel.hud.stamina"))
	for index: int in 2:
		var side: DuelHudSide = sides[index]
		plates[index].visible = side != null
		if side == null:
			continue
		names[index].text = side.display_name
		faces[index].texture = face(side.person_id)
		bars[index].caption = caption
		bars[index].set_value(side.value, side.max_value)
	round_plate.visible = next.exchange > 0
	round_plate.text = label(TextRef.ui("duel.hud.round", [next.exchange]))
	message.text = next.message
	message.visible = not next.message.is_empty()
	_set_menu(next.menu, button_row, true)
	_layout()


func _panels() -> Array[Control]:
	var result: Array[Control] = []
	result.append_array(plates)
	result.append(round_plate)
	if not buttons.is_empty():
		result.append(button_row)
	return result


func _apply_art() -> void:
	if art == null:
		return
	for index: int in 2:
		_frames[index].texture = UiSkinHd.texture(art, "portrait.slot")
		bars[index].set_art(art, "green" if index == 0 else "red")
	round_plate.add_theme_stylebox_override(&"normal", UiSkin.box(art, &"hd2d.nameplate"))
	ult.art = art


func _layout() -> void:
	if not is_inside_tree():
		return
	var k: float = _k()
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var safe: Rect2 = DisplayLayout.safe_rect(viewport)
	var floor_px := ceili(12 * UiScale.device_factor) if UiScale.mobile_layout else 0
	var edge: float = 0.0
	if UiScale.mobile_layout:
		safe = DisplayLayout.control_safe_rect(viewport)
		# 两侧名牌对称收进齿轮内侧，回合牌始终在安全区中线。
		edge = maxf(ceilf(safe.size.x * 0.055), PreferenceGear.slot_width() + 2)
		# 窄屏优先留出中央回合数，两侧名牌按剩余空间对称收紧。
		var span: float = 2 * PLAYER.size.x + ROUND.size.x + 96
		k = minf(k, minf((safe.size.x - 2 * edge) / span, safe.size.y / 960.0))
	_place(plates[0], PLAYER)
	_place(plates[1], OPPONENT)
	for index: int in 2:
		var side: float = FACE * k
		var slot: Control = _frames[index].get_parent() as Control
		slot.custom_minimum_size = Vector2.ONE * side
		_frames[index].size = Vector2.ONE * side
		var inset: float = side * 14.0 / 176.0
		faces[index].position = Vector2.ONE * inset
		faces[index].size = Vector2.ONE * (side - inset * 2)
		var row: HBoxContainer = slot.get_parent() as HBoxContainer
		row.add_theme_constant_override(&"separation", roundi(16 * k))
		names[index].add_theme_font_override(&"font", UiSkinHd.font(true))
		names[index].add_theme_font_size_override(
			&"font_size", maxi(floor_px, ceili(UiSkinHd.TITLE_SIZE * 1.5 * k))
		)
		bars[index].fit(k)
		if UiScale.mobile_layout:
			outline_reading(bars[index].value_label)
		bars[index].bar_width(BAR * k)
		bars[index].bar_height(maxf(44 * k, floor_px * 1.5))
		bars[index].value_label.add_theme_font_override(&"font", UiSkinHd.font(true))
		bars[index].value_label.add_theme_font_size_override(
			&"font_size", maxi(floor_px, ceili(UiSkinHd.TOPBAR_SIZE * 1.5 * k))
		)
	_place(round_plate, ROUND)
	round_plate.add_theme_font_override(&"font", UiSkinHd.font(true))
	round_plate.add_theme_font_size_override(
		&"font_size", maxi(floor_px, ceili(UiSkinHd.TOPBAR_SIZE * 1.5 * k))
	)
	_place(message, MESSAGE)
	if UiScale.mobile_layout:
		var top: float = safe.position.y + ceilf(safe.size.y * 0.055)
		for index: int in 2:
			var panel: PanelContainer = plates[index]
			panel.size = (PLAYER.size * k).ceil()
			panel.position = Vector2(safe.position.x + edge, top)
			if index == 1:
				panel.position.x = safe.end.x - edge - panel.size.x
		round_plate.size = Vector2(ROUND.size.x * k, plates[0].size.y)
		round_plate.position = Vector2(
			safe.get_center().x - round_plate.size.x * 0.5,
			top + (plates[0].size.y - round_plate.size.y) * 0.5
		)
		message.size.x = minf(safe.size.x - 2 * edge, MESSAGE.size.x * k)
		message.position = Vector2(safe.get_center().x - message.size.x * 0.5, top)
	message.add_theme_font_override(&"font", UiSkinHd.serif(true))
	message.add_theme_stylebox_override(&"normal", UiSkinHd.parchment_strip(k))
	message.add_theme_font_size_override(
		&"font_size", maxi(floor_px, ceili(UiSkinHd.MENU_SIZE * 1.5 * k))
	)
	# 名牌按内容撑高时会超过设计稿的 152；结果行压在两块名牌实际下沿之下，不被挡住（RC-103）。
	var below: float = 0.0
	for plate: PanelContainer in plates:
		var height: float = maxf(plate.size.y, plate.get_combined_minimum_size().y)
		below = maxf(below, plate.position.y + height)
	# 8 即线 4 的 UiSkin.HD_INNER_PAD（ui/hd-text-padding 合并后改引用该常量）。
	message.position.y = maxf(message.position.y, below + 8.0 * k)
	center_if_spills(message, safe, 16.0 * k)
	message.size.y = 0.0
	# 按钮行横向居中，宽度随按钮数增减；底边对齐设计稿。
	var count: int = buttons.size()
	var width: float = (count * BUTTON.x + maxi(0, count - 1) * BUTTON_GAP) * k
	button_row.add_theme_constant_override(&"separation", roundi(BUTTON_GAP * k))
	button_row.size = Vector2(width, BUTTON.y * k)
	button_row.position = Vector2(
		safe.get_center().x - width * 0.5, safe.end.y - (1080.0 - BUTTONS.position.y) * k
	)
	for button: Button in buttons:
		button.custom_minimum_size = BUTTON * k
		button.alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.expand_icon = false
		button.add_theme_constant_override(&"icon_max_width", roundi(BUTTON_ICON * k))
		button.add_theme_constant_override(&"h_separation", roundi(12 * k))
		button.add_theme_font_override(&"font", UiSkinHd.font(true))
		# 字号对齐确认稿（用户 2026-10-22 看 #453）。
		button.add_theme_font_size_override(
			&"font_size", maxi(floor_px, ceili(UiSkinHd.TITLE_SIZE * 2.0 * k))
		)
		_focus_fill(button)
	if UiScale.mobile_layout:
		# 保留金框与武器图标，触屏缩短过高的底板，避免三枚方块挤占人物下方空间。
		var action := touch_action_size(96 * k)
		action.x = maxf(action.x, ceilf(BUTTON.x * k))
		for button: Button in buttons:
			button.custom_minimum_size = action
			# 宽按钮上图标与文字作为一组居中，选中和普通状态保留相同缩进。
			var font := button.get_theme_font(&"font")
			var text_width := (
				font.get_string_size(button.text, 0, -1, button.get_theme_font_size(&"font_size")).x
			)
			var content := text_width + (BUTTON_ICON + 12) * k
			var padding := maxf(0, floorf((action.x - content) * 0.5))
			for part: StringName in [&"normal", &"hover", &"focus", &"pressed", &"disabled"]:
				var style := button.get_theme_stylebox(part).duplicate() as StyleBox
				style.content_margin_left = padding
				style.content_margin_right = padding
				button.add_theme_stylebox_override(part, style)
		button_row.reset_size()
		button_row.position = Vector2(
			safe.get_center().x - button_row.size.x * 0.5,
			safe.end.y - ceilf(safe.size.y * 0.065) - button_row.size.y
		)


## 选中按钮：button.focus 框加金底（§6.9），字用深色。
func _focus_fill(button: Button) -> void:
	if art == null or button.has_theme_stylebox_override(&"focus"):
		return
	var fill: StyleBox = UiSkin.box(art, &"hd2d.select.bar")
	for state_name: StringName in [&"focus", &"hover"]:
		button.add_theme_stylebox_override(state_name, fill)
	for color: StringName in [&"font_focus_color", &"font_hover_color"]:
		button.add_theme_color_override(color, UiSkinHd.SELECTED)


func _default_icon(option: CombatHudOption) -> String:
	var keys: Array = DUEL_ICONS.get(_menu.id, []) if _menu != null else []
	return str(keys[option.value]) if option.value >= 0 and option.value < keys.size() else ""


## 本次交锋打出的奥义：closeups、finals 按玩家、对手排（combat.duel_clash_steps），有特写键的依次播。
## 暗牌交锋的出牌界面已退役（只剩 core 默认值还会走到暗牌规则，视图退回右栏按钮菜单作答），这里只留奥义特写。
func play_ults(closeups: Array, finals: Array, speed: float) -> void:
	for side: int in mini(closeups.size(), finals.size()):
		var key: StringName = closeups[side]
		if key.is_empty():
			continue
		var card: StringName = finals[side]
		var heading: String = label(TextRef.ui("duel.ult.title"))
		await ult.play(key, heading, label(TextRef.ui("duel.card.%s.name" % card)), speed)
