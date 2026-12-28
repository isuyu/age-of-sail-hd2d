# 甲板战术条的步法、特技与奥义，沿用手牌的两次确认和快捷出招。
class_name HdDuelDeckRound
extends Control

signal picked(item: Control, quick: bool)
signal pointed(item: Control, inside: bool)

const WOOD: Color = Color("3b2618")
const BRASS: Color = Color("b8913f")
const TEXT: Color = Color("f3e6c8")
const GOLD: Color = Color("f2c14e")
const PURPLE: Color = Color("6c2fb5")
## 对应 spec.actions 的下标；特技为 -1（另走 DeckDuelSpec.SKILL）。
var action: int = -1
var ultimate: bool = false
## 这一手不能用（背靠船舷时的后退）：灰显，能悬停看原因，点不了。
var locked: bool = false
var hovered: bool = false
var selected: bool = false
## UX-014：手中攻牌均够不着时给“上前”钮加引导金圈。
var suggest: bool = false
var _label: Label


func _init(text: String = "", points: float = 30.0) -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_label = Label.new()
	_label.text = text
	_label.set_meta(&"pt", points)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_color_override(&"font_color", HdDuelDeckBoard.DARK_INK)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	mouse_entered.connect(func() -> void: pointed.emit(self, true))
	mouse_exited.connect(func() -> void: pointed.emit(self, false))
	resized.connect(_arrange)


## 尺寸常在进场景树前设好（resized 不触发），进树时补排一次文字。
func _ready() -> void:
	_arrange()


func text() -> String:
	return _label.text


func set_state(on_hover: bool, on_select: bool) -> void:
	hovered = on_hover
	selected = on_select
	queue_redraw()


func _has_point(point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).has_point(point)


func _gui_input(event: InputEvent) -> void:
	var press: InputEventMouseButton = event as InputEventMouseButton
	if press == null or not press.pressed or press.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	picked.emit(self, press.double_click)


func _arrange() -> void:
	_label.position = Vector2.ZERO
	_label.size = size
	_label.add_theme_font_override(&"font", UiSkinHd.serif(true))
	_label.add_theme_font_size_override(
		&"font_size", mini(ParchmentSkin.type_px(16), floori(size.x * 0.28))
	)
	_label.add_theme_color_override(&"font_color", TEXT)
	queue_redraw()


## 保留 48u 触控范围，短屏牌面上下内收，外托也跟随。
static func face_inset(height: float) -> float:
	return maxf(0, (height - UiScale.ui_px(44)) * 0.5) if UiScale.mobile_layout else 0.0


func _draw() -> void:
	var active := hovered or selected or (suggest and not locked)
	var edge := GOLD if active else BRASS
	var face := HdSurface.new(Color("623919") if active else WOOD, edge, ceili(UiScale.ui_unit()))
	face.inner_line(Color(edge, 0.48), 1)
	face.inset_skin(Vector2(0, face_inset(size.y)))
	draw_style_box(face, Rect2(Vector2.ZERO, size))
	var spot: StringName = get_meta(&"spot", &"")
	if spot not in [&"back", &"forward"]:
		return
	var sign_x := 1 if spot == &"forward" else -1
	var tip := size * 0.5 + Vector2(sign_x * size.x * 0.40, 0)
	var shaft := Vector2(sign_x * size.x * 0.08, 0)
	var line := maxf(1, UiScale.ui_unit() * 1.5)
	draw_line(tip - shaft * 1.45, tip, edge, line, true)
	for direction: int in [-1, 1]:
		draw_line(
			tip,
			tip - shaft * 0.72 + Vector2(0, direction * shaft.length() * 0.72),
			edge,
			line,
			true
		)


static func art(path: String) -> Texture2D:
	return HdDuelDeckArt.png(path)
