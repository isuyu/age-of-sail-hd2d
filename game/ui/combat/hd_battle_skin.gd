# 海战专用。复用甲板托盘与海图纸，绘制只占用面板已有留白，不参与布局和命中。
class_name HdBattleSkin
extends StyleBox

const SEAL: Color = Color("852f20")
const FADED: Color = Color("79664e")
const WALNUT: Color = Color("301c12e6")
const BRASS: Color = Color("b38a50")
const WOOD_RATIO: float = 0.20
const CHART_RATIO: float = 0.38
## 同一条有明暗起伏的金属填充，分别压成橄榄绿、暗金、朱红。
const GLAZE: Dictionary[String, Color] = {
	"green": Color(0.53, 0.79, 0.90),
	"gold": Color(0.76, 0.76, 0.86),
	"red": Color(0.75, 0.38, 0.77),
}

var wood: HdDuelDeckNine
var chart: HdDuelDeckNine
var _k: float


static func frame(k: float, source: StyleBox = null) -> HdBattleSkin:
	var box := HdBattleSkin.new()
	box._k = k
	box.wood = HdDuelDeckArt.nine("tray", k, WOOD_RATIO)
	if box.wood != null:
		# 原托盘横向三段，竖版也要保住四角铜饰。
		box.wood.margins = [120, 60, 120, 60]
	box.chart = HdDuelDeckArt.nine("ui/duel_top/bar", k, CHART_RATIO)
	if box.chart != null:
		box.chart.margins = [56, 48, 56, 16]
	if source != null:
		for side: int in 4:
			box.set_content_margin(side, source.get_margin(side))
	return box


## 选船避让可在一次排版内多次收紧。只更新本框的绘制比例，不改留白或重取切图。
func fit_scale(k: float) -> bool:
	if is_equal_approx(_k, k):
		return false
	_k = k
	if wood != null:
		wood.scale = k * WOOD_RATIO
	if chart != null:
		chart.scale = k * CHART_RATIO
	return true


func _draw(canvas: RID, rect: Rect2) -> void:
	# 紧凑屏的边框跟着最小留白收细，绝不侵入文字区。
	var pad := minf(get_margin(SIDE_LEFT), get_margin(SIDE_RIGHT))
	pad = minf(pad, minf(get_margin(SIDE_TOP), get_margin(SIDE_BOTTOM)))
	var rim := minf(roundf(9 * _k), floorf(pad * 0.65))
	if wood != null:
		wood.draw(canvas, rect)
	else:
		RenderingServer.canvas_item_add_rect(canvas, rect, WALNUT)
	var sheet := rect.grow(-rim)
	if chart != null:
		chart.draw(canvas, sheet)
	else:
		RenderingServer.canvas_item_add_rect(canvas, sheet, Color("e6d2ae"))


## 详情卡与舰队名单沿用小面板留白，调用方可按设备调整自己的框。
static func panel(art: ArtResolver, k: float) -> PanelContainer:
	var result := PanelContainer.new()
	if art != null:
		var box := frame(k)
		var pad: Vector2 = HdWidgets.PANEL_PAD[&"s"] * k
		box.content_margin_left = pad.x
		box.content_margin_right = pad.x
		box.content_margin_top = pad.y
		box.content_margin_bottom = pad.y
		result.add_theme_stylebox_override(&"panel", box)
	else:
		result.add_theme_stylebox_override(
			&"panel", result.get_theme_stylebox(&"panel").duplicate() as StyleBox
		)
	return result


static func title(parent: Control, art: ArtResolver, text: String, k: float) -> PanelContainer:
	var bar := HdWidgets.title(parent, art, text, k, 30)
	if art != null:
		var box := plaque(art)
		var original := bar.get_theme_stylebox(&"panel")
		for side: int in 4:
			box.set_content_margin(side, original.get_margin(side))
		bar.add_theme_stylebox_override(&"panel", box)
	return bar


static func plaque(art: ArtResolver) -> StyleBoxTexture:
	var box := UiSkin.box(art, &"hd2d.battle_menu.title")
	box.modulate_color = Color("e0d6cb")
	box.set_content_margin_all(0)
	return box


static func report(k: float) -> StyleBoxFlat:
	var box := UiSkinHd.parchment_strip(k)
	box.bg_color = WALNUT
	box.border_color = BRASS
	return box


## 行底透出纸纹。焦点画左侧朱线，已设定的信号另有底线，移焦时两者仍可区分。
static func rows(
	art: ArtResolver, k: float, pad: float, chosen: bool = false
) -> Dictionary[StringName, StyleBox]:
	var styles: Dictionary[StringName, StyleBox] = {}
	if art == null:
		return styles
	var line := UiSkin.box(art, &"hd2d.parchment.quiet.normal")
	line.modulate_color = Color(0.67, 0.52, 0.42, 0.48)
	styles[&"normal"] = line
	if chosen:
		styles[&"normal"] = mark(k, true)
	styles[&"disabled"] = line
	styles[&"focus"] = mark(k)
	styles[&"hover"] = mark(k, chosen)
	var pressed := mark(k, chosen)
	pressed.bg_color = Color(ParchmentSkin.INK, 0.19)
	styles[&"pressed"] = pressed
	styles[&"hover_pressed"] = pressed
	for box: StyleBox in styles.values():
		box.set_content_margin_all(0)
		box.content_margin_left = pad
		box.content_margin_right = pad
	return styles


static func mark(k: float, chosen: bool = false) -> StyleBoxFlat:
	var box := HdSurface.new(Color(SEAL, 0.08), SEAL, 0).body
	box.bg_color = Color(SEAL, 0.08)
	box.border_color = SEAL
	fit_mark(box, k, chosen)
	box.set_content_margin_all(0)
	return box


static func fit_mark(box: StyleBoxFlat, k: float, chosen: bool = false) -> void:
	box.border_width_bottom = maxi(1, roundi((4 if chosen else 1) * k))
	box.border_width_left = 0 if chosen else maxi(2, roundi(5 * k))


static func dress(
	button: Button, styles: Dictionary[StringName, StyleBox], chosen: bool = false
) -> void:
	for part: StringName in styles:
		button.add_theme_stylebox_override(part, styles[part])
	button.add_theme_color_override(&"font_color", SEAL if chosen else ParchmentSkin.INK)
	button.add_theme_color_override(&"font_disabled_color", FADED)
	for part: StringName in [
		&"font_focus_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color"
	]:
		button.add_theme_color_override(part, SEAL)


## 命令页只给执行动作镀金。
static func action(button: Button, art: ArtResolver, primary: bool, _k: float) -> void:
	HdWidgets.dress_action(
		button, art, &"brass" if primary else &"ivory", ParchmentSkin.type_px(15)
	)


static func meter(bar: HdProgressBar, art: ArtResolver, color: String) -> void:
	# set_art 每次创建独立的九宫，只调制该条的填充，不染底槽、读数或共享贴图。
	bar.set_art(art, "gold")
	bar._fill.modulate_color = GLAZE[color]
