## 观察态底部返回入口，同时管理左右舰栏的淡入淡出。
class_name HdBattleInspectBar
extends Button

var host: HdBattleHud
var _fade: Tween


func fit(device: StringName) -> void:
	if not is_inside_tree() or not host.inspecting:
		return
	var back := (
		host.label(TextRef.ui("common.back")) + host.label(TextRef.ui("chart.legend.flagship"))
	)
	if UiScale.mobile_layout:
		text = back
	elif device == &"pad":
		text = (
			host.label(TextRef.ui("hud.hint.stick"))
			+ "  "
			+ host.label(TextRef.ui("hud.hint.move"))
			+ "     Ⓑ  "
			+ back
		)
	else:
		text = (
			host.label(TextRef.ui("hud.hint.left_click"))
			+ "  "
			+ host.label(TextRef.ui("battle.hud.action.information"))
			+ "      "
			+ host.label(TextRef.ui("preferences.hint.right_click"))
			+ " / Esc  "
			+ back
		)
	var k := host._k()
	var safe := DisplayLayout.control_safe_rect(get_viewport().get_visible_rect().size)
	focus_mode = Control.FOCUS_ALL if UiScale.mobile_layout else Control.FOCUS_NONE
	if UiScale.mobile_layout and host.art != null:
		HdWidgets.dress_action(self, host.art, &"wood", ParchmentSkin.type_px(15))
		HdWidgets.popup_actions([self], safe.size.x * 0.5, 0)
		size = custom_minimum_size
	else:
		_fit_strip(k)
	position = Vector2(safe.get_center().x - size.x / 2, safe.end.y - size.y - 24 * k).round()


func _fit_strip(k: float) -> void:
	custom_minimum_size = Vector2.ZERO
	var px := ceili(maxf(26 * k, 14 * UiScale.device_factor))
	var wood := HdBattleSkin.WALNUT
	for part: StringName in [&"normal", &"pressed", &"hover", &"hover_pressed"]:
		var fill := wood
		if part == &"hover":
			fill = wood.lightened(0.1)
		elif part != &"normal":
			fill = wood.darkened(0.25)
		var surface := HdSurface.new(fill, HdBattleSkin.BRASS, maxi(1, roundi(2 * k)))
		surface.inner_line(Color("f3ce802e"))
		add_theme_stylebox_override(part, surface)
		add_theme_color_override(
			&"font_color" if part == &"normal" else StringName("font_%s_color" % part),
			UiSkinHd.CREAM if part == &"normal" else HdBattleMinimap.GOLD
		)
	add_theme_font_override(&"font", UiSkinHd.font(true))
	add_theme_font_size_override(&"font_size", px)
	size = Vector2(get_minimum_size().x + 2 * px, maxf(60 * k, UiScale.target()))


func transition(value: bool) -> void:
	if host.inspecting == value:
		return
	host.inspecting = value
	visible = value
	fit(host.hint_strip.device)
	if _fade != null:
		_fade.kill()
	_fade = create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	for panel: Control in [host.command_panel, host.own_panel, host.enemy_panel]:
		panel.mouse_behavior_recursive = (
			Control.MOUSE_BEHAVIOR_DISABLED if value else Control.MOUSE_BEHAVIOR_INHERITED
		)
		_fade.tween_property(panel, "modulate:a", 0.0 if value else 1.0, 0.15)
	if value:
		_fade.chain().tween_callback(host._orders_changed)
	elif host.state != null:
		host.command_panel.visible = host.state.menu != null
		host.own_panel.visible = host.state.own != null
		host._sync_enemy_panel()
		host._orders_changed()
		host._focus_first()
