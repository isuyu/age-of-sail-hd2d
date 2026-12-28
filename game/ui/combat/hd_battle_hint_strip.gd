# A2 海战子层第 1～4 帧（用户 11-11 选 B）：选目标时底部居中的暗棕金边提示条，
# 写操作提示，按最近一次输入的设备换说法（鼠标、键盘、手柄）；点到不能打的格时临时写原因（红字）。
class_name HdBattleHintStrip
extends PanelContainer

## 最近一次输入换了设备（舰队名单等自带提示的子层跟着换说法）。
signal device_changed(device: StringName)

const MOUSE: StringName = &"mouse"
const KEYS: StringName = &"keys"
const PAD: StringName = &"pad"
const SIZE: Vector2 = Vector2(640, 64)
const BOTTOM: float = 26.0
const TEXT: float = 28.0
const REASON_COLOR: Color = Color("efac91")

## 选目标提示的文案前缀；子层（敌船详情卡、舰队名单）换成自己的前缀，按设备取 .mouse／.keys／.pad。
const PICK: String = "battle.pick.strip"

var label: Label
var device: StringName = &"touch" if UiScale.mobile_layout else MOUSE
var prefix: String = PICK
## 动作词（“攻击”“接舷”）；空串时收起。
var verb: String = ""
var reason: String = ""
var _texts: Callable
var _slot: Rect2
var _skin_k: float = -1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	label = Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(label)
	hide()


## texts：TextRef → 字（宿主的 label）。没有切图时也照样写字（测试与缺图）。
func set_texts(texts: Callable) -> void:
	_texts = texts


func set_art(_art: ArtResolver) -> void:
	_fit_skin(UiScale.factor / 1.5)


## 两舰之间的提示条跟随舰卡倍率，重复推送同档状态时沿用已有样式。
func _fit_skin(k: float) -> void:
	if is_equal_approx(k, _skin_k):
		return
	_skin_k = k
	var frame := HdBattleSkin.report(k)
	frame.set_content_margin_all(0)
	add_theme_stylebox_override(&"panel", frame)


## 子层的固定操作提示（帧 16、17）：next_prefix 为空时回到选目标提示。
func show_prompt(next_prefix: String) -> void:
	prefix = next_prefix if not next_prefix.is_empty() else PICK
	if prefix != PICK:
		move_to_front()
	_refresh()


func show_hint(next_verb: String, next_reason: String) -> void:
	verb = next_verb
	reason = next_reason
	_refresh()


func _input(event: InputEvent) -> void:
	var next: StringName = device
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		next = PAD
	elif (
		UiScale.mobile_layout
		and (
			event is InputEventScreenTouch
			or event is InputEventScreenDrag
			or event is InputEventMouse
			or event is InputEventKey
		)
	):
		next = &"touch"
	elif event is InputEventKey:
		next = KEYS
	elif event is InputEventMouseButton or event is InputEventMouseMotion:
		next = MOUSE
	if next != device:
		device = next
		_refresh()
		device_changed.emit(device)


func fit(safe: Rect2, k: float) -> void:
	if _skin_k >= 0.0:
		_fit_skin(k)
		if _slot.size.x > 0.0:
			# 同倍率从两舰之间切回桌面时也要撤掉移动端的左右留白。
			get_theme_stylebox(&"panel").set_content_margin_all(0)
	_slot = Rect2()
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	size = SIZE * k
	position = Vector2(safe.get_center().x - size.x * 0.5, safe.end.y - (SIZE.y + BOTTOM) * k)
	label.begin_bulk_theme_override()
	label.add_theme_font_override(&"font", UiSkinHd.font(true))
	label.add_theme_font_size_override(&"font_size", ceili(TEXT * k))
	label.end_bulk_theme_override()


## 只在两条舰栏之间摆选船提示，手柄切入时按新文案重算所需行数。
func fit_between(left: float, right: float, bottom: float, k: float) -> void:
	if _skin_k >= 0.0:
		_fit_skin(k)
	_slot = Rect2(left, bottom, maxf(1, right - left), SIZE.y * k)
	label.add_theme_font_override(&"font", UiSkinHd.font(true))
	_fit_mobile()


func _fit_mobile() -> void:
	if _slot.size.x <= 0.0:
		return
	var dpi: float = UiScale.device_factor
	var px: int = ceili(maxf(12 * dpi, TEXT * _slot.size.y / SIZE.y))
	var pad: int = ceili(6 * dpi)
	var font: Font = label.get_theme_font(&"font")
	var width: float = maxf(1, _slot.size.x - 2 * pad)
	var lines: Vector2 = font.get_multiline_string_size(
		label.text, HORIZONTAL_ALIGNMENT_CENTER, width, px
	)
	# 首帧还未分到实际栏宽。短句不启用自动换行，避免旧宽度按一字一行撑高整块底板。
	label.autowrap_mode = (
		TextServer.AUTOWRAP_OFF
		if font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width
		else TextServer.AUTOWRAP_WORD_SMART
	)
	label.add_theme_font_size_override(&"font_size", px)
	var frame: StyleBox = get_theme_stylebox(&"panel")
	if has_theme_stylebox_override(&"panel"):
		frame.content_margin_left = pad
		frame.content_margin_right = pad
	size = Vector2(_slot.size.x, maxf(_slot.size.y, ceilf(lines.y) + 2 * pad))
	position = Vector2(_slot.position.x, _slot.position.y - size.y)


func _refresh() -> void:
	visible = (prefix != PICK or not verb.is_empty()) and _texts.is_valid()
	if not visible:
		return
	if not reason.is_empty() and prefix == PICK:
		label.text = reason
		label.add_theme_color_override(&"font_color", REASON_COLOR)
	else:
		label.add_theme_color_override(&"font_color", UiSkinHd.CREAM)
		label.text = _texts.call(TextRef.ui(prefix + "." + String(device), [verb]))
	_fit_mobile()
