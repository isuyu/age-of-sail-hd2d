# 海上战术静止与动画速度共用的黄铜包边胡桃木钮。暂停符号直接绘制，避免依赖平台符号字库。
extends Button

const STORM_GOLD := Color("ffbf54")
const SKINS: Dictionary[String, String] = {
	"normal": "normal",
	"hover": "focus",
	"pressed": "pressed",
	"hover_pressed": "pressed",
	"disabled": "disabled"
}

var plate := Rect2()
var held: bool = false
var _style_key: Array = []
var _speed: float = -1.0
var _storm: bool = false


func _init() -> void:
	name = "SeaSpeed"
	clip_text = true
	focus_mode = Control.FOCUS_NONE
	hide()


## 可见木牌与顶栏等高，触控补边只向左、下扩展，留出右侧齿轮的独立热区。
func fit(safe: Rect2, k: float, bar: Control) -> float:
	var target := ceilf(maxf(48.0 * UiScale.device_factor, UiScale.target(48)))
	var height := bar.size.y
	var width := ceilf(3 * _font_size(height) + height * 0.82)
	var gap := ceilf(10.0 * k)
	var right := safe.end.x - (bar.position.x - safe.position.x) - PreferenceGear.hit_side()
	size = Vector2(maxf(target, width), maxf(target, height))
	position = Vector2(right - gap - size.x, bar.position.y)
	plate = Rect2(size.x - width, 0, width, height)
	return position.x - gap - bar.position.x


func _font_size(height: float) -> int:
	return mini(UiScale.font_size(15), maxi(1, floori(height * 0.48)))


func refresh(paused: bool, speed: float, label: Callable, storm_slowed: bool = false) -> void:
	var style: Array = [UiSkinHd.locale, size, plate, UiScale.factor]
	var restyle := style != _style_key
	var storm := storm_slowed and not paused
	if not restyle and paused == held and speed == _speed and storm == _storm:
		return
	var recolor := restyle or paused != held or storm != _storm
	_storm = storm
	_speed = speed
	held = paused
	if held:
		text = label.call(TextRef.ui("sea.speed.paused"))
	elif speed <= 0.0:
		text = label.call(TextRef.ui("sea.speed.instant"))
	elif is_equal_approx(speed, roundf(speed)):
		text = label.call(TextRef.ui("sea.speed.rate", [roundi(speed)]))
	else:
		text = "%s×" % String.num(speed, 2)
	accessibility_name = text
	if restyle:
		_style_key = style
		tooltip_text = label.call(TextRef.ui("sea.speed.tip"))
		_apply_style()
	if recolor:
		var ink := UiSkinHd.PRIMARY_EDGE if held else UiSkinHd.CREAM
		for state: String in SKINS:
			add_theme_color_override(
				"font_color" if state == "normal" else "font_" + state + "_color",
				STORM_GOLD if _storm else ink
			)
	queue_redraw()


func _apply_style() -> void:
	add_theme_font_override(&"font", UiSkinHd.font(true))
	var px := _font_size(plate.size.y)
	add_theme_font_size_override(&"font_size", px)
	var art := HdMenuLayout.art if HdMenuLayout.art != null else ArtResolver.new()
	for state: String in SKINS:
		# 复用齿轮的胡桃木雕花与铜线，独立缩进，不能改写共享皮肤。
		var box := UiSkin.box(art, StringName("hd2d.button." + SKINS[state]))
		box.expand_margin_left = -plate.position.x
		box.expand_margin_bottom = plate.size.y - size.y
		box.content_margin_left = plate.position.x + plate.size.y * 0.42
		box.content_margin_right = 0
		box.content_margin_top = 0
		box.content_margin_bottom = size.y - plate.size.y
		add_theme_stylebox_override(state, box)


func _draw() -> void:
	if not plate.has_area():
		return
	var unit := plate.size.y / 48.0
	var span := get_theme_font(&"font").get_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size(plate.size.y)
	)
	var mid := plate.get_center() - Vector2(span.x * 0.5 + 3.0 * unit, 0)
	var gold: Color = STORM_GOLD if _storm else UiSkinHd.PRIMARY_EDGE
	var rim := Color(gold, 0.72 if held or _storm else 0.42)
	draw_rect(plate.grow(-3.5 * unit), rim, false, 1.0)
	if held:
		for x: float in [-5.5, 1.5]:
			draw_rect(Rect2(mid + Vector2(x, -7) * unit, Vector2(4, 14) * unit), gold)
	else:
		draw_colored_polygon(
			PackedVector2Array(
				[
					mid + Vector2(-4, -7) * unit,
					mid + Vector2(6, 0) * unit,
					mid + Vector2(-4, 7) * unit
				]
			),
			gold
		)
