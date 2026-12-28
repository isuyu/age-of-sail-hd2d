# 系统页面（回想、存读档、设置）的纸面行与操作提示。输入、应答仍由各页面负责。
extends RefCounted


static func row(button: Button, art: ArtResolver, k: float, lead: float = 0.0) -> void:
	var clear: StyleBoxEmpty = StyleBoxEmpty.new()
	clear.content_margin_left = lead * k
	var hover: StyleBoxTexture = HdPaper.row(art, "list.row.hover", k, lead)
	var focus: StyleBoxTexture = HdPaper.row(art, "list.row.selected", k, lead)
	button.add_theme_stylebox_override(&"normal", clear)
	button.add_theme_stylebox_override(&"disabled", clear)
	button.add_theme_stylebox_override(&"hover", hover)
	for state: StringName in [&"focus", &"pressed", &"hover_pressed"]:
		button.add_theme_stylebox_override(state, focus)
	for color: StringName in [
		&"font_color",
		&"font_hover_color",
		&"font_pressed_color",
		&"font_hover_pressed_color",
		&"font_focus_color"
	]:
		button.add_theme_color_override(color, ParchmentSkin.INK)
	button.add_theme_color_override(&"font_disabled_color", ParchmentSkin.MUTED)


## 触屏文字按钮按 48dp 接受点击，按文案和目标宽高比画外框。
static func touch_action(button: Button, design: Vector2, ratio: float) -> void:
	var height: float = ceilf(maxf(design.y, 48 * UiScale.device_factor))
	var hit: Vector2 = UiScale.pill_minimum(height, 2.2, design.x)
	button.custom_minimum_size = hit
	inset_skin(button, height, hit.x / ratio)


## 手机纸面保留完整热区，只把各状态的九宫格向内收。文字仍按热区中心排版。
static func inset_skin(button: Button, height: float, drawn: float = 0.0) -> void:
	var inset: float = (
		floorf(height * 0.17) if drawn <= 0 else maxf(0, roundf((height - drawn) / 2))
	)
	for pair: Array in ParchmentSkin.STATES:
		var state: StringName = pair[0]
		if not button.has_theme_stylebox_override(state):
			continue
		var box := button.get_theme_stylebox(state) as StyleBoxTexture
		if box != null:
			box.expand_margin_top = -inset
			box.expand_margin_bottom = -inset


## 短标题缩窄，长标题按实际字宽给木框留出两侧余量。
static func compact_action(button: Button, height: float) -> void:
	var width: float = maxf(1.55 * height, button.get_minimum_size().x + 0.36 * height)
	# 设置底栏的返回标题按实际字宽留出两侧各 16 点的木框。
	if button.name == &"ReturnTitle":
		var font := button.get_theme_font(&"font")
		var px := button.get_theme_font_size(&"font_size")
		var text_width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		width = TextFit.width(text_width, ceilf(16 * UiScale.device_factor), width)
	button.custom_minimum_size = Vector2(ceilf(width), height)
	inset_skin(button, height)


static func title(label: Label, art: ArtResolver, k: float) -> void:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	label.custom_minimum_size = Vector2(440, 80) * k
	label.add_theme_stylebox_override(&"normal", HdPaper.scroll(art, k, 68))
	ParchmentSkin.text(label, ParchmentSkin.INK, TextFit.font_size(38, k), true)


## 操作条独立于面板的缩放、滚动与容器排版，随页面一同隐藏或释放。
static func hints(
	parent: Control, art: ArtResolver, text: TextService, action: String, settings: bool = false
) -> HdKeyHints:
	if UiScale.mobile_layout and parent is PanelContainer:
		MenuPress.watch_page(parent)
	var bar: HdKeyHints = HdKeyHints.new()
	bar.name = "HintBar"
	bar.top_level = true
	bar.follows_input = true
	bar.steady = true
	bar.drawn_caps = true
	bar.min_width = 0.0
	bar.set_art(art)
	parent.add_child(bar)
	update_hints(bar, text, action, settings)
	return bar


## 重新绑定按键后立即刷新。无可选项的列表只提示返回。
static func update_hints(
	bar: HdKeyHints, text: TextService, action: String, settings: bool = false
) -> void:
	var label: Callable = func(key: String) -> String:
		return text.plain(TextRef.ui(key)) if text != null else key
	var back: String = label.call("common.back")
	var select: String = label.call("hud.hint.select")
	var mouse: Array = [["mouse_right", "", back]]
	if not action.is_empty():
		mouse.push_front(["mouse_left", "", action])
	var sets: Dictionary = {&"mouse": mouse}
	for kind: String in ["keyboard", "gamepad"]:
		var items: Array = []
		if settings:
			var turn: String = label.call("preferences.hint.page")
			items.append(
				(
					["", "Q / E", turn]
					if kind == "keyboard"
					else _pair(&"app_page_up", &"app_page_down", kind, text, turn)
				)
			)
		if not action.is_empty():
			items.append(_pair(&"app_up", &"app_down", kind, text, select))
		if settings:
			items.append(_pair(&"app_left", &"app_right", kind, text, action))
		elif not action.is_empty():
			items.append(_cap(&"app_confirm", kind, text, action))
		items.append(_cap(&"app_cancel", kind, text, back))
		sets[&"keyboard" if kind == "keyboard" else &"controller"] = items
	bar.show_hints(sets)


static func _pair(
	first: StringName, second: StringName, kind: String, text: TextService, words: String
) -> Array:
	var left: Array = _cap(first, kind, text, "")
	var right: Array = _cap(second, kind, text, words)
	right.append_array([left[0], left[1]])
	return right


static func _cap(action: StringName, kind: String, text: TextService, words: String) -> Array:
	var caps: Array[PackedStringArray] = []
	if InputMap.has_action(action):
		caps = GameInputBindings.binding_caps(action, kind, text)
	if caps.is_empty():
		return ["", text.plain(TextRef.ui("modern.unassigned")) if text != null else "–", words]
	return [caps[0][0], caps[0][1], words]
