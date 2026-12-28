# CITY-8：酒馆赌博的 G-table 子画面（docs/art/facilities.md §3.3）。原版用 DATA1 第 9 号图形画牌和骰子；
# 这里在桌面图 facility:g_table 上由代码画牌面与骰面。只读赌博流程已经发给界面的文本参数
# （TextRef 的 args），不读 core 状态、不抽随机、不改流程。
# 二十一点：pub.blackjack.first [首牌]、pub.blackjack.player [手牌]、
# pub.blackjack.result [手牌, 庄家, 现金]；牌号 0–51，点数 = 牌号 % 13 + 1，花色 = 牌号 / 13。
# 骰子：pub.dice.hand [角色, 五颗点数, 五个保留标志]；角色 2 为玩家，0、1 为两名对手；点数 0 即 6。
# A3 酒-14（主导 11-20）：右上读数牌只写本局赌注（现金顶栏已有）。赌注取流程附在文本末参的数：
# pub.blackjack.player 第 3 参、pub.blackjack.result 第 5 参、pub.dice.hand 第 4 参、pub.dice.result 第 2 参；
# 发牌（pub.blackjack.first）与问赌注（pub.dice.bet_prompt）时清零，下注卡出来时读数牌不在。
class_name GambleTable
extends Control

const STARTS: Dictionary = {&"ui:pub.blackjack.start": &"blackjack", &"ui:pub.dice.start": &"dice"}
const RANKS: Array[String] = ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
const SUITS: Array[String] = ["♠", "♥", "♦", "♣"]
const RED: Color = Color("b8322a")
const INK: Color = Color("1e1a16")
const PAPER: Color = Color("f4ecd8")
const EDGE: Color = Color("6b4a2a")
const HOLD: Color = Color("e8c478")
const BACK: Color = Color("6e1f1a")
## 1920×1080 设计稿上的牌与骰子尺寸，及桌面中心（菜单在左、对话框在右下，中区留给牌）。
const CARD: Vector2 = Vector2(112, 160)
const CARD_GAP: float = 20.0
const DIE: float = 84.0
const DIE_GAP: float = 18.0
const ROW_GAP: float = 52.0
## A3 酒-14：整体上移 10，问句卡放牌区下方时与对白框留出空隙（主导 11-20）。
const CENTER: Vector2 = Vector2(1080, 430)
## 牌区（二十一点玩家一行、骰子玩家一行连序号）的下沿；问句卡放在它下面。
const TABLE_BOTTOM: float = 618.0
const CARD_GAP_Y: float = 12.0
## 读数牌（1920 设计值）：右上，顶栏下方；宽 380，每行高 52。
const PLAQUE_TOP: float = 112.0
const PLAQUE_WIDTH: float = 488.0
const PLAQUE_ROW: float = 52.0
const PLAQUE_PAD: Vector2 = Vector2(64, 24)
const CHIP_RADIUS := 23.0
const CHIP_SPACE := 2 * CHIP_RADIUS + 14
const PLAQUE_EDGE: float = 40.0
## 读数牌标签与数值的字号（1080 设计值）。
const PLAQUE_LABEL_SIZE: float = 26.0
const PLAQUE_VALUE_SIZE: float = 34.0
## 下注卡（紧凑数量卡）宽与顶（1920 设计值），贴右、离屏幕边 HdNumberInput.EDGE。
const BET_WIDTH: float = 624.0
const BET_TOP: float = 420.0
## 读数牌各行：[标签文本键, 取值键]。用户改口要加行（如现金）只在这里加一项、在 _plaque_value 里给值。
const PLAQUE_ROWS: Array = [["pub.table.stake", &"stake"]]
const PIPS: Dictionary = {
	1: [Vector2(0.5, 0.5)],
	2: [Vector2(0.27, 0.27), Vector2(0.73, 0.73)],
	3: [Vector2(0.27, 0.27), Vector2(0.5, 0.5), Vector2(0.73, 0.73)],
	4: [Vector2(0.27, 0.27), Vector2(0.73, 0.27), Vector2(0.27, 0.73), Vector2(0.73, 0.73)],
	5:
	[
		Vector2(0.27, 0.27),
		Vector2(0.73, 0.27),
		Vector2(0.5, 0.5),
		Vector2(0.27, 0.73),
		Vector2(0.73, 0.73)
	],
	6:
	[
		Vector2(0.27, 0.25),
		Vector2(0.73, 0.25),
		Vector2(0.27, 0.5),
		Vector2(0.73, 0.5),
		Vector2(0.27, 0.75),
		Vector2(0.73, 0.75)
	],
}

var labeler: Callable
var mode: StringName = &""
var player_cards: Array[int] = []
var dealer_cards: Array[int] = []
## 庄家牌在结算前只亮出一张背面。
var dealer_open: bool = false
## 角色 → [五颗点数, 五个保留标志]。
var dice_rows: Dictionary = {}
## 仅留骰菜单在场时由 DiceHoldView 排出，三行共用绘制与命中的矩形。
var hold_rows: Array[Rect2] = []
var hold_buttons: Array[Button] = []
## 本局赌注；0 为还没下注（读数牌不画）。
var stake: int = 0
var _art: ArtResolver
var _face: Texture2D
var _back: Texture2D
var _background: TextureRect
var _font: Font


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiScale.listen(queue_redraw)
	_background = TextureRect.new()
	_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_background.show_behind_parent = true
	add_child(_background)
	hide()


func set_art(art: ArtResolver) -> void:
	_art = art
	_background.texture = null
	_face = HdWidgets._texture(art, "gamble.card.face")
	_back = HdWidgets._texture(art, "gamble.card.back")
	if on_table() and art != null:
		_background.texture = art.resolve(&"facility:g_table", &"shared") as Texture2D
	queue_redraw()


func set_font(font: Font) -> void:
	_font = font
	queue_redraw()


## 赌博流程发给界面的每一句（正文与确认题）都经这里；不是赌博的文本不理会。
func observe(ref: TextRef) -> void:
	if ref == null:
		return
	if STARTS.has(ref.id):
		var kind: StringName = STARTS[ref.id]
		_begin(kind)
		return
	match ref.id:
		&"ui:pub.blackjack.first":
			if mode != &"blackjack":
				_begin(&"blackjack")
			player_cards = _ints(ref.args, 0)
			dealer_cards.clear()
			dealer_open = false
			stake = 0
		&"ui:pub.blackjack.player":
			player_cards = _ints(ref.args, 0)
			_take_stake(ref.args, 2)
		&"ui:pub.blackjack.result":
			player_cards = _ints(ref.args, 0)
			dealer_cards = _ints(ref.args, 1)
			dealer_open = true
			_take_stake(ref.args, 4)
		&"ui:pub.dice.bet_prompt":
			if mode != &"dice":
				_begin(&"dice")
			stake = 0
		&"ui:pub.dice.hand":
			if mode != &"dice":
				_begin(&"dice")
			if ref.args.size() >= 3 and ref.args[0] is int:
				var role: int = ref.args[0]
				dice_rows[role] = [_ints(ref.args, 1), _ints(ref.args, 2)]
			_take_stake(ref.args, 3)
		&"ui:pub.dice.result":
			_take_stake(ref.args, 1)
		_:
			return
	queue_redraw()


func _take_stake(args: Array, at: int) -> void:
	if at < args.size() and args[at] is int:
		var value: int = args[at]
		stake = maxi(0, value)


## 桌面在场（二十一点或骰子已开局）。
func on_table() -> bool:
	return visible and mode != &""


## 桌面在牌下，触屏将再来一局与动作菜单放在同一列。
func place_card(card: Vector2, overhang: float, safe: Rect2) -> Vector2:
	if UiScale.mobile_layout:
		return place_commands(safe, card, overhang)
	var top: float = _at(Vector2(0, TABLE_BOTTOM)).y + CARD_GAP_Y * _k() + overhang
	var x: float = _at(Vector2(CENTER.x, 0)).x - card.x * 0.5
	x = clampf(x, safe.position.x, safe.end.x - card.x)
	return Vector2(x, minf(top, safe.end.y - card.y))


func place_commands(safe: Rect2, card: Vector2, overhang: float = 0) -> Vector2:
	var room := _room(safe)
	var top := maxf(room.position.y + overhang, room.get_center().y - (card.y - overhang) * 0.5)
	var left: float = safe.position.x + safe.size.x * 0.06
	if UiScale.mobile_layout and mode == &"blackjack":
		left = maxf(left, safe.position.x + safe.size.x * 0.26 - card.x * 0.5)
		top = maxf(room.position.y + overhang, room.end.y - card.y)
	return Vector2(left, top).round()


## 下注卡的位置与宽，高度由数量卡自定。
func bet_rect(safe: Rect2) -> Rect2:
	var k: float = _k()
	if UiScale.mobile_layout:
		var room := _room(safe)
		var span := clampf(BET_WIDTH * k, safe.size.x * 0.30, safe.size.x * 0.41)
		return Rect2(safe.end.x - safe.size.x * 0.06 - span, room.position.y, span, 0)
	var width: float = BET_WIDTH * k
	var left: float = safe.end.x - width - HdNumberInput.EDGE
	return Rect2(Vector2(left, BET_TOP * k), Vector2(width, 0))


## 下注用右栏，按排版后的实际纸面尺寸定位，首牌留在左栏。
func place_bet(safe: Rect2, card: Vector2) -> Vector2:
	var room := _room(safe)
	var margin: float = safe.size.x * 0.06
	var top: float = maxf(room.position.y, room.get_center().y - card.y * 0.5)
	# 短屏没有下移余量，横向让出设置齿轮，保留对白和整排操作键。
	if top < safe.position.y + PreferenceGear.bottom() + UiScale.px(8):
		margin = maxf(margin, PreferenceGear.slot_width())
	return Vector2(safe.end.x - margin - card.x, top).round()


## 扣去设施顶栏和真实对白，不能按整个屏幕的中心摆放。
func _room(safe: Rect2) -> Rect2:
	var inset := safe.size.y * 0.08
	var inner := Rect2(safe.position + Vector2.DOWN * inset, safe.size - Vector2.DOWN * 2 * inset)
	return FacilityChrome.work_area(get_parent() as FacilityView, inner)


## 读数牌在画面上的框（不画时为空）。
func plaque_rect() -> Rect2:
	if not on_table() or stake <= 0:
		return Rect2()
	var k: float = _k()
	var height: float = PLAQUE_PAD.y * 2 + PLAQUE_ROW * PLAQUE_ROWS.size()
	var width: float = PLAQUE_WIDTH * k
	for row: Array in PLAQUE_ROWS:
		var key: String = row[0]
		var field: StringName = row[1]
		var spare := plaque_spare(_text(key), _plaque_value(field), k)
		width = maxf(width, ceilf(PLAQUE_WIDTH * k - spare))
	if UiScale.mobile_layout:
		width = maxf(width, 156 * UiScale.device_factor)
		var safe := DisplayLayout.control_safe_rect(size)
		var top := maxf(_room(safe).position.y, safe.position.y + PreferenceGear.bottom() + 6 * k)
		return Rect2(safe.end.x - safe.size.x * 0.06 - width, top, width, height * k)
	var area := DisplayLayout.control_safe_rect(size)
	var left := area.end.x - PLAQUE_EDGE * k - width
	var y := maxf(_room(area).position.y, area.position.y + PreferenceGear.bottom())
	return Rect2(left, maxf(PLAQUE_TOP * k, y + 12 * k), width, height * k)


## 回到酒馆菜单或离开设施时收起桌面。
func end() -> void:
	_background.texture = null
	mode = &""
	stake = 0
	player_cards.clear()
	dealer_cards.clear()
	dealer_open = false
	dice_rows.clear()
	hold_rows.clear()
	hide()


func _begin(kind: StringName) -> void:
	end()
	mode = kind
	if _art != null:
		_background.texture = _art.resolve(&"facility:g_table", &"shared") as Texture2D
	show()
	queue_redraw()


static func _ints(args: Array, at: int) -> Array[int]:
	var result: Array[int] = []
	if at >= args.size():
		return result
	var value: Variant = args[at]
	if value is int:
		result.append(value)
	elif value is Array:
		var items: Array = value
		for item: Variant in items:
			if item is int:
				result.append(item)
	return result


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_background.size = size
		queue_redraw()


func _k() -> float:
	if UiScale.mobile_layout:
		var safe := DisplayLayout.control_safe_rect(size)
		return maxf(0.01, minf(safe.size.x / 1920, _room(safe).size.y / 580))
	return size.y / 1080.0


## 设计坐标按高度换算，横向以画面中心对齐 1920 稿的中心。
func _at(design: Vector2) -> Vector2:
	var k: float = _k()
	if UiScale.mobile_layout:
		var safe := DisplayLayout.control_safe_rect(size)
		var room := _room(safe)
		var x: float = safe.position.x + safe.size.x * (0.68 if stake > 0 else 0.28)
		var top: float = maxf(room.position.y, plaque_rect().end.y + 14 * k)
		var center := Vector2(x, (top + room.end.y) * 0.5)
		return center + (design - CENTER) * k
	return Vector2(size.x * 0.5 + (design.x - 960.0) * k, design.y * k)


func _draw() -> void:
	if mode == &"blackjack":
		_draw_blackjack()
	elif mode == &"dice":
		_draw_dice()
	_draw_plaque()


func _draw_plaque() -> void:
	var box: Rect2 = plaque_rect()
	if box.size.x <= 0.0 or _art == null:
		return
	var k: float = _k()
	draw_style_box(ParchmentSkin.panel(_art, k * 0.6), box)
	var label_font: Font = UiSkinHd.font(false)
	var value_font: Font = UiSkinHd.font(true)
	var label_size := TextFit.readable(PLAQUE_LABEL_SIZE, k)
	var value_size := TextFit.readable(PLAQUE_VALUE_SIZE, k)
	# 铜筹与文字同在角饰内侧，内外圈高光与木桌投影分开绘制。
	var center := Vector2(box.position.x + (PLAQUE_PAD.x + CHIP_RADIUS) * k, box.get_center().y)
	for ring: Array in [[CHIP_RADIUS, EDGE], [21, HOLD], [17, EDGE], [15, BACK], [10, HOLD]]:
		var radius: float = ring[0]
		var tint: Color = ring[1]
		draw_circle(center, radius * k, tint, true, -1, true)
	for index: int in PLAQUE_ROWS.size():
		var row: Array = PLAQUE_ROWS[index]
		var key: String = row[0]
		var field: StringName = row[1]
		var middle: float = box.position.y + (PLAQUE_PAD.y + PLAQUE_ROW * (index + 0.5)) * k
		var left: float = box.position.x + (PLAQUE_PAD.x + CHIP_SPACE) * k
		var right: float = box.end.x - PLAQUE_PAD.x * k
		draw_string(
			label_font,
			Vector2(left, middle + label_size * 0.35),
			_text(key),
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			label_size,
			ParchmentSkin.MUTED
		)
		var value: String = _plaque_value(field)
		var width: float = (
			value_font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, value_size).x
		)
		draw_string(
			value_font,
			Vector2(right - width, middle + value_size * 0.35),
			value,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			value_size,
			ParchmentSkin.INK
		)


## 基准宽度扣除角饰、筹码、文字和行内间隔后的余量。长译文按缺口拓宽整块牌。
static func plaque_spare(label: String, value: String, k: float) -> float:
	var label_width: float = (
		UiSkinHd
		. font(false)
		. get_string_size(
			label, HORIZONTAL_ALIGNMENT_LEFT, -1, TextFit.readable(PLAQUE_LABEL_SIZE, k)
		)
		. x
	)
	var value_width: float = (
		UiSkinHd
		. font(true)
		. get_string_size(
			value, HORIZONTAL_ALIGNMENT_LEFT, -1, TextFit.readable(PLAQUE_VALUE_SIZE, k)
		)
		. x
	)
	var inner := (PLAQUE_WIDTH - 2 * PLAQUE_PAD.x - CHIP_SPACE - 16) * k
	return inner - label_width - value_width


func _plaque_value(field: StringName) -> String:
	match field:
		&"stake":
			var ref: TextRef = DisplayFormat.purse(stake)
			return labeler.call(ref) if labeler.is_valid() else str(stake)
	return ""


func _draw_blackjack() -> void:
	var dealer: Array[int] = dealer_cards.duplicate()
	if not dealer_open:
		dealer = [-1]
	_draw_hand(dealer, CENTER.y - CARD.y - ROW_GAP * 0.5, _text("pub.table.dealer"), dealer_open)
	_draw_hand(player_cards, CENTER.y + ROW_GAP * 0.5, _text("pub.table.you"), true)


func _draw_hand(cards: Array[int], top: float, caption: String, totals: bool) -> void:
	var k: float = _k()
	var step: float = CARD.x + CARD_GAP
	if UiScale.mobile_layout and cards.size() > 1:
		# 长手牌只收紧牌距，左上角花色和点数仍然露出。
		step = minf(step, (620.0 - CARD.x) / (cards.size() - 1))
	var width: float = CARD.x + maxi(0, cards.size() - 1) * step if not cards.is_empty() else 0.0
	var left: float = CENTER.x - width * 0.5
	_caption(Vector2(left - 24.0, top + CARD.y * 0.5), caption, HORIZONTAL_ALIGNMENT_RIGHT)
	if not cards.is_empty():
		_tray(Rect2(_at(Vector2(left, top)), Vector2(width, CARD.y) * k))
	for index: int in cards.size():
		var corner: Vector2 = _at(Vector2(left + index * step, top))
		_draw_card(Rect2(corner, CARD * k), cards[index])
	if totals and not cards.is_empty():
		var total: String = _text("pub.table.total", [BlackjackRules.total(cards)])
		_caption(Vector2(left + width + 24.0, top + CARD.y * 0.5), total, HORIZONTAL_ALIGNMENT_LEFT)


func _frame(fill: Color, border: Color, radius: float, edge: float) -> StyleBoxFlat:
	var k: float = _k()
	var face: StyleBoxFlat = StyleBoxFlat.new()
	face.bg_color = fill
	face.set_corner_radius_all(roundi(radius * k))
	face.set_border_width_all(maxi(1, roundi(edge * k)))
	face.border_color = border
	face.shadow_color = Color(0, 0, 0, 0.35)
	face.shadow_size = roundi(6 * k)
	return face


## 牌盘只包牌面，题签留在外沿。骰盘按实际热区定界，防止缩放后错位。
func _tray(rect: Rect2) -> void:
	var rim := minf(9 * _k(), rect.size.y * 0.1)
	draw_style_box(_frame(Color("41261b"), HOLD, 18, 2), rect.grow(rim))
	draw_style_box(_frame(Color("154636"), Color("896136"), 14, 2), rect.grow(rim * 0.55))


func _draw_card(rect: Rect2, card: int) -> void:
	var k: float = _k()
	if card < 0:
		if _back != null:
			draw_texture_rect(_back, rect, false)
			return
		# 背面：深红底加金色内框。
		draw_style_box(_frame(BACK, EDGE, 10, 2), rect)
		var inner: StyleBoxFlat = _frame(Color.TRANSPARENT, HOLD, 6, 2)
		inner.draw_center = false
		inner.shadow_size = 0
		draw_style_box(inner, rect.grow(-10 * k))
		return
	if _face != null:
		draw_texture_rect(_face, rect, false)
	else:
		draw_style_box(_frame(PAPER, EDGE, 10, 2), rect)
	var suit: int = clampi(floori(card / 13.0), 0, 3)
	var ink: Color = RED if suit in [1, 2] else INK
	var font: Font = UiSkinHd.serif(true)
	var symbol: Font = font if font.has_char(SUITS[suit].unicode_at(0)) else _face_font()
	var small := TextFit.readable(28, k)
	for row: Array in [[RANKS[card % 13], 37.0], [SUITS[suit], 63.0]]:
		var glyph: String = row[0]
		var baseline: float = row[1]
		draw_string(
			font if glyph == RANKS[card % 13] else symbol,
			rect.position + Vector2(14, baseline) * k,
			glyph,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			small,
			ink
		)
	var big := TextFit.readable(58, k)
	draw_string(
		symbol,
		Vector2(rect.position.x, rect.get_center().y + big * 0.55),
		SUITS[suit],
		HORIZONTAL_ALIGNMENT_CENTER,
		rect.size.x,
		big,
		ink
	)


func _draw_dice() -> void:
	# 两名对手在上，玩家在下；还没掷的一行不画。
	var width: float = 5 * DIE + 4 * DIE_GAP
	var left: float = CENTER.x - width * 0.5
	for line: int in 3:
		var role: int = line
		if not dice_rows.has(role):
			continue
		var row: Array = dice_rows[role]
		var values: Array[int] = row[0]
		var flags: Array[int] = row[1]
		var top: float = CENTER.y - 1.5 * (DIE + ROW_GAP) + line * (DIE + ROW_GAP)
		var caption: String = (
			_text("pub.table.you") if role == 2 else _text("pub.table.opponent", [role + 1])
		)
		if not hold_rows.is_empty():
			_draw_hold_row(hold_rows[role], caption, values, flags, role == 2)
			continue
		_caption(Vector2(left - 24.0, top + DIE * 0.5), caption, HORIZONTAL_ALIGNMENT_RIGHT)
		_tray(Rect2(_at(Vector2(left, top)), Vector2(width, DIE) * _k()))
		for index: int in mini(values.size(), 5):
			var held: bool = index < flags.size() and flags[index] != 0
			var corner: Vector2 = _at(Vector2(left + index * (DIE + DIE_GAP), top))
			_draw_die(Rect2(corner, Vector2.ONE * DIE * _k()), values[index], held, index)


func _draw_hold_row(
	box: Rect2, caption: String, values: Array[int], flags: Array[int], player: bool
) -> void:
	_tray(box)
	var edge := box.size.y
	var step := (box.size.x - edge) / 4
	var anchor := Vector2(box.position.x - 10 * UiScale.device_factor, box.get_center().y)
	_caption_px(anchor, caption, HORIZONTAL_ALIGNMENT_RIGHT)
	for i: int in mini(values.size(), 5):
		var rect := Rect2(box.position + Vector2(i * step, 0), Vector2.ONE * edge)
		var flag := flags[i] if i < flags.size() else 0
		_draw_die(rect, values[i], flag != 0, -1)
		# 聚焦用青绿内圈，金色保留圈和勾锁最后绘制，实体按钮只负责命中。
		if player and i < hold_buttons.size():
			var button := hold_buttons[i]
			if button.has_focus() or (not UiScale.mobile_layout and button.is_hovered()):
				var focus := _frame(Color.TRANSPARENT, Color("197066"), 14, 2)
				focus.set_border_width_all(ceili(edge * 0.045))
				focus.shadow_size = 0
				draw_style_box(focus, rect.grow(-edge * 0.045))
		if player and flag != 0:
			_draw_mark(rect, flag == 2)


# 双框加角标，勾为本轮可切换，锁为上轮已保留。角标不挡最外侧的点。
func _draw_mark(rect: Rect2, locked: bool) -> void:
	var unit := rect.size.x / DIE
	var rim := _frame(Color.TRANSPARENT, Color("ffe275"), 17, 3)
	rim.set_border_width_all(ceili(4 * unit))
	rim.shadow_size = 0
	draw_style_box(rim, rect.grow(5 * unit))
	var center := rect.position + Vector2(rect.size.x - 4 * unit, 4 * unit)
	draw_circle(center, 13 * unit, Color("ffe275"), true, -1, true)
	draw_circle(center, 11 * unit, INK, true, -1, true)
	if locked:
		draw_arc(center - Vector2(0, 1) * unit, 4 * unit, PI, TAU, 12, PAPER, 2 * unit, true)
		draw_rect(Rect2(center - Vector2(6, 1) * unit, Vector2(12, 7) * unit), PAPER)
	else:
		var tick := PackedVector2Array(
			[
				center + Vector2(-6, 0) * unit,
				center + Vector2(-2, 4) * unit,
				center + Vector2(6, -5) * unit
			]
		)
		draw_polyline(tick, PAPER, 3 * unit, true)


func _draw_die(rect: Rect2, value: int, held: bool, index: int) -> void:
	var k: float = _k()
	var bevel := rect.size.x * 0.055
	draw_style_box(_frame(Color("c9974c") if held else Color("bf9b73"), EDGE, 14, 2), rect)
	var face := rect.grow(-bevel)
	face.position.y -= bevel * 0.55
	draw_style_box(_frame(PAPER, HOLD if held else Color("fffae7"), 11, 2), face)
	# 原版点数 0 在结算时转成 6，画面上同样按 6 画。
	var pips: int = 6 if value == 0 else clampi(value, 1, 6)
	var dots: Array = PIPS[pips]
	for spot: Vector2 in dots:
		draw_circle(
			face.position + spot * face.size, rect.size.x * 0.085, RED if pips == 1 else INK
		)
	if index < 0:
		return
	# 骰子下方标序号，与保留菜单的第几颗对应。
	_caption_px(
		Vector2(rect.get_center().x, rect.end.y + 22 * k),
		str(index + 1),
		HORIZONTAL_ALIGNMENT_CENTER
	)


func _caption(design: Vector2, text: String, align: HorizontalAlignment) -> void:
	_caption_px(_at(design), text, align)


func _caption_px(anchor: Vector2, text: String, align: HorizontalAlignment) -> void:
	var font: Font = _face_font()
	var font_size := TextFit.readable(31, _k())
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var x: float = anchor.x
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= width
	elif align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= width * 0.5
	var baseline: Vector2 = Vector2(x, anchor.y + font_size * 0.35)
	draw_string_outline(
		font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, roundi(6 * _k()), INK
	)
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, PAPER)


func _face_font() -> Font:
	return _font if _font != null else get_theme_default_font()


func _text(key: String, args: Array = []) -> String:
	var ref: TextRef = TextRef.ui(key, args)
	return labeler.call(ref) if labeler.is_valid() else key


## 只收敛强制下注卡，普通可取消数量输入保留原宿主。
static func dress_bet(ui: GameUi, accept: Button, art: ArtResolver) -> void:
	var side := ceilf(44 * UiScale.ui_unit())
	accept.theme_type_variation = &"HdFramedButton"
	HdWidgets.dress_action(accept, art, &"brass", ParchmentSkin.type_px(15))
	accept.custom_minimum_size = Vector2(3.1 * side, side)
	accept.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	accept.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var actions := accept.get_parent() as HBoxContainer
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	var row := ui._list.get_node_or_null("NumberRow")
	if row == null:
		return
	var editor := ui._number.get_line_edit()
	for state: StringName in [&"normal", &"focus"]:
		editor.add_theme_stylebox_override(state, ParchmentSkin.well(art))
	for index: int in [0, 2]:
		var step := row.get_child(index) as Button
		(step.get_child(0) as Control).hide()
		step.text = "−" if index == 0 else "+"
		var target := maxf(side, HdNumberInput.touch_side())
		step.custom_minimum_size = Vector2.ONE * target
		HdWidgets.dress_action(step, art, &"wood", ParchmentSkin.type_px(18))
		for pair: Array in ParchmentSkin.STATES:
			var state: StringName = pair[0]
			var plate := step.get_theme_stylebox(state) as HdSurface
			plate.inset_skin(Vector2.ONE * (target - side) * 0.5)
	HdWidgets.dress_slider(ui._list.get_node("NumberSlider") as HSlider, art)
