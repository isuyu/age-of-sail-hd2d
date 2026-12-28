# FB4C 道具册：纸卡、红蜡签与黄铜页签。只排版，数据与操作由随身物视图持有。
extends RefCounted

const GOLD := Color("ffdc91")
const WAX := Color("862e22")
const WALNUT := Color("45291b")
const COPPER := Color("a87736")
const TABS: Array[String] = [
	"item.tab_all",
	"item.equipped",
	"item.tab_gear",
	"item.tab_supply",
	"item.tab_accessory",
	"item.tab_treasure",
	"item.tab_map"
]


## ItemDef.category，未知类别随航具和杂项显示，不根据名称或编号猜测。
static func category(meta: Dictionary) -> int:
	var kind: int = meta.get("category", -1)
	if ItemUseRules.equipment_group(kind) >= 0:
		return 1
	match kind:
		9:
			return 3
		10:
			return 4
		11, 13:
			return 5
		12:
			return 6
	return 2


static func plate(fill: Color, edge: Color, radius: int, border: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(border)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(0)
	return box


static func stamp(label: Label, fill: Color, k: float) -> void:
	var box := plate(fill, COPPER, ceili(15 * k), ceili(2 * k))
	box.content_margin_left = ceilf(15 * k)
	box.content_margin_right = box.content_margin_left
	box.content_margin_top = ceilf(k)
	box.content_margin_bottom = box.content_margin_top
	label.add_theme_stylebox_override(&"normal", box)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.reset_size()


static func tab(parent: Control, words: String, area: Rect2, k: float, active: bool) -> Button:
	var button := Button.new()
	button.text = words
	button.focus_mode = Control.FOCUS_NONE
	button.position = area.position
	button.size = area.size
	parent.add_child(button)
	style_tab(button, k, active)
	return button


static func style_tab(button: Button, k: float, active: bool) -> void:
	var area := button.get_rect()
	var px := mini(
		TextFit.readable(26, k), floori((area.size.x - 4) / maxi(1, button.text.length()))
	)
	button.add_theme_font_override(&"font", UiSkinHd.serif(true))
	button.add_theme_font_size_override(&"font_size", px)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		var style := plate(
			Color("d797353a") if state != &"normal" else Color.TRANSPARENT, COPPER, 0, 0
		)
		var inset := maxf(0, roundf((area.size.y - px * 1.7) * 0.5))
		style.expand_margin_top = -inset
		style.expand_margin_bottom = -inset
		button.add_theme_stylebox_override(state, style)
		var key := "font_color" if state == &"normal" else "font_%s_color" % state
		button.add_theme_color_override(key, Color("742f14") if active else WALNUT)
	if active:
		var y := floorf((area.size.y + px * 1.56) * 0.5)
		ornament(button, Vector2(area.size.x * 0.5, y), area.size.x * 0.41, k, COPPER)


static func ornament(parent: Control, center: Vector2, half: float, k: float, color: Color) -> void:
	var radius := ceilf(5 * k)
	var line := rule(parent, Rect2(center - Vector2(half, k), Vector2(half * 2, ceilf(2 * k))))
	line.color = color
	var diamond := Polygon2D.new()
	diamond.polygon = PackedVector2Array(
		[Vector2.UP * radius, Vector2.RIGHT * radius, Vector2.DOWN * radius, Vector2.LEFT * radius]
	)
	diamond.position = center
	diamond.color = color
	parent.add_child(diamond)


static func surface(parent: Control, area: Rect2, style: StyleBox) -> Panel:
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.position = area.position
	panel.size = area.size
	panel.add_theme_stylebox_override(&"panel", style)
	parent.add_child(panel)
	return panel


static func wood(art: ArtResolver) -> StyleBoxTexture:
	var style := ParchmentSkin.box(art, "step.normal")
	style.set_expand_margin_all(0)
	style.set_content_margin_all(0)
	return style


static func corners(parent: Control, art: ArtResolver, area: Rect2, extent: float) -> void:
	for key: String in ["tl", "tr", "bl", "br"]:
		var x := area.position.x if key.ends_with("l") else area.end.x - extent
		var y := area.position.y if key.begins_with("t") else area.end.y - extent
		picture(
			parent, UiSkinHd.texture(art, "panel.corner_carved." + key), Rect2(x, y, extent, extent)
		)


static func cover(parent: Control, art: ArtResolver, words: String, k: float) -> void:
	var lip := ceilf(10 * k)
	var top := ceilf(HdSubPanel.TITLE_HEIGHT * k * 0.5)
	var rect := Rect2(-lip, -top, parent.size.x + lip * 2, parent.size.y + top + lip)
	var binding := surface(parent, rect, wood(art))
	parent.move_child(binding, 0)
	var body := surface(
		parent,
		Rect2(0, top * 0.75, parent.size.x, parent.size.y - top * 0.75),
		HdPaper.panel(art, k, Vector2.ZERO)
	)
	body.self_modulate = Color(1.11, 1.12, 1.13)
	var title := HdWidgets.line(parent, words, 32, GOLD, k, true)
	title.name = "Title"
	title.add_theme_font_override(&"font", UiSkinHd.serif(true))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, -top)
	title.size = Vector2(parent.size.x, top * 1.75)
	var center := title.get_rect().get_center()
	for signum: int in [-1, 1]:
		ornament(
			parent,
			center + Vector2(signum * parent.size.x * 0.16, 0),
			parent.size.x * 0.075,
			k,
			GOLD
		)
	corners(parent, art, rect, ceilf(48 * k))


static func rule(parent: Control, area: Rect2) -> ColorRect:
	var edge := ColorRect.new()
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edge.color = Color("8b582b88")
	edge.position = area.position
	edge.size = area.size
	parent.add_child(edge)
	return edge


static func picture(parent: Control, texture: Texture2D, area: Rect2) -> TextureRect:
	var image := TextureRect.new()
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.position = area.position
	image.size = area.size
	image.texture = texture
	parent.add_child(image)
	return image


## 将标题与数量放在同一条木签内。实物单独居中；上下各留图区高度的 12%，任何姿态都不压签。
static func decorate(
	card: Button, art: ArtResolver, title: String, count: int, equipped: String, k: float
) -> void:
	var size := card.custom_minimum_size
	var inset := maxf(3, ceilf(4 * k))
	var gap := ceilf(5 * k)
	var font := maxi(ceili(19 * k), ceili(11 * UiScale.device_factor))
	# 狭窄画面给三位数留足空间，长名称在右页完整展示。
	var count_font := mini(font, floori(size.x / 7.4))
	var qty := HdWidgets.line(card, "×%d" % count, 18, GOLD, k, true)
	qty.name = "Quantity"
	qty.add_theme_font_size_override(&"font_size", count_font)
	qty.reset_size()
	var strip_height := ceilf(maxf(qty.size.y, 1.48 * font) + 3 * k)
	var strip := Rect2(inset, size.y - inset - strip_height, size.x - 2 * inset, strip_height)
	var field := Rect2(inset, inset, strip.size.x, strip.position.y - inset)
	var paper := HdPaper.panel(art, k * 0.45, Vector2.ZERO)
	paper.modulate_color = Color(1.14, 1.17, 1.21)
	var chosen := paper.duplicate() as StyleBoxTexture
	chosen.modulate_color = Color(1.26, 1.11, 0.72)
	for state: StringName in [&"normal", &"disabled"]:
		card.add_theme_stylebox_override(state, paper)
	for state: StringName in [&"focus", &"pressed", &"hover_pressed", &"hover"]:
		card.add_theme_stylebox_override(state, chosen)
	var texture := card.icon
	card.icon = null
	var air := maxf(4, ceilf(field.size.y * 0.12))
	var image := picture(card, texture, field.grow(-air))
	image.name = "ItemIcon"
	var rim := plate(Color.TRANSPARENT, Color("f0c777"), ceili(5 * k), ceili(2 * k))
	surface(card, Rect2(Vector2.ZERO, size), rim)
	var bar := surface(card, strip, plate(Color("392014"), COPPER, ceili(2 * k), ceili(k)))
	bar.name = "CaptionStrip"
	qty.position = Vector2(strip.end.x - gap - qty.size.x, strip.get_center().y - qty.size.y * 0.5)
	card.move_child(qty, -1)
	var caption := HdWidgets.line(card, title, 19, Color("fff1d0"), k, true)
	caption.name = "Caption"
	caption.add_theme_font_override(&"font", UiSkinHd.serif(true))
	var available := qty.position.x - strip.position.x - gap * 2
	var fit := floori(available / maxi(1, title.length()))
	caption.add_theme_font_size_override(&"font_size", clampi(fit, ceili(font * 0.81), font))
	caption.clip_text = true
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.position = strip.position + Vector2(gap, 0)
	caption.size = Vector2(qty.position.x - caption.position.x - gap, strip_height)
	if not equipped.is_empty():
		var edge := minf(field.size.y * 0.42, ceilf(39 * k))
		var wax := HdWidgets.line(card, equipped, 18, GOLD, k, true)
		wax.name = "EquippedLabel"
		wax.add_theme_font_size_override(&"font_size", floori(edge * 0.61))
		wax.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		wax.add_theme_stylebox_override(&"normal", plate(WAX, GOLD, ceili(edge * 0.5), ceili(k)))
		wax.position = Vector2.ONE * inset
		wax.size = Vector2.ONE * edge
		var clearance := maxf(0, wax.get_rect().end.x + inset - image.position.x)
		image.position.x += clearance
		image.size.x -= 2 * clearance
	var border := plate(Color.TRANSPARENT, Color("ffbd32"), ceili(6 * k), ceili(4 * k))
	border.draw_center = false
	border.shadow_color = Color("ffaf3680")
	border.shadow_size = ceili(4 * k)
	var glow := surface(card, Rect2(Vector2.ZERO, size), border)
	glow.name = "Highlight"
	glow.hide()
	card.focus_entered.connect(glow.show)
	card.focus_exited.connect(glow.hide)
	# 仅抬起实物，触点和标题栏保持不动。
	var y := image.position.y
	card.mouse_entered.connect(
		func() -> void: image.position.y = y - minf(air * 0.35, ItemBagView.LIFT * k)
	)
	card.mouse_exited.connect(func() -> void: image.position.y = y)
