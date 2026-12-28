# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
extends HdReleaseTest

const STATES: Array[StringName] = [
	&"normal", &"hover", &"pressed", &"focus", &"disabled", &"hover_pressed"
]
const SAFE := Rect2(0, 0, 1280, 720)
var _art: ArtResolver
var _mobile: bool
var _probe: Callable


func before_each() -> void:
	_mobile = UiScale.mobile_layout
	_probe = UiScale.touch_probe
	UiScale.mobile_layout = true
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
	await super.before_each()
	_art = ArtResolver.new()


func after_each() -> void:
	UiScale.mobile_layout = _mobile
	UiScale.touch_probe = _probe
	await super.after_each()


func _button(w: float, h: float, role: StringName = &"ivory") -> Button:
	var b := Button.new()
	add_child_autofree(b)
	b.text = "成交"
	HdWidgets.dress_action(b, _art, role, ParchmentSkin.type_px(16))
	b.position = Vector2(24, 24)
	b.size = Vector2(w, h)
	return b


func _contrast(a: Color, b: Color) -> float:
	var light := a.srgb_to_linear().get_luminance()
	var dark := b.srgb_to_linear().get_luminance()
	return (maxf(light, dark) + 0.05) / (minf(light, dark) + 0.05)


func test_state_layers_and_contrast() -> void:
	var paper := ParchmentSkin.panel(_art, 1)
	assert_not_null(paper.texture)
	assert_eq(paper.axis_stretch_horizontal, StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT)
	assert_not_null(ParchmentSkin.rule(_art).texture)
	for role: StringName in [&"brass", &"ivory", &"wood", &"danger", &"row"]:
		var b := _button(140, 44, role if role != &"row" else &"ivory")
		if role == &"row":
			HdWidgets.dress_row(b, _art, true)
		for state: StringName in STATES:
			var style := b.get_theme_stylebox(state)
			assert_true(b.has_theme_stylebox_override(state), str(role, state))
			if state == &"focus":
				var ring := style as HdSurface
				assert_false(ring.body.draw_center)
				assert_false(ring.inner.draw_center)
				assert_gte(_contrast(ring.body.border_color, ring.inner.border_color), 7.0)
				assert_eq(ring.body.border_width_top + ring.inner.border_width_top, 2)
				continue
			var surface := style as HdSurface
			assert_true(surface.body.draw_center)
			if role == &"row":
				assert_eq(surface.marker, 3)
				assert_lt(surface.body.bg_color.a, 0.4)
				assert_eq(b.modulate, Color.WHITE)
				continue
			var key := "font_color" if state == &"normal" else "font_%s_color" % state
			var ink := b.get_theme_color(key)
			assert_eq(ink, b.get_theme_color("icon_%s_color" % state))
			assert_gte(_contrast(ink, surface.body.bg_color), 7.0 if role == &"danger" else 4.5)
			if role == &"danger":
				assert_eq(ink, Color("fff5d9"))
			if role == &"ivory":
				assert_eq(surface.body.bg_color.a, 1.0)
				assert_not_null(surface.grain.texture)
			if role == &"brass":
				assert_not_null(surface.grain.texture)
				assert_true(surface.baked_edge)
			else:
				assert_not_null(surface.inner)
		b.hide()
	assert_eq(ParchmentSkin.well(_art).marker, 0)


func test_roles_and_action_groups() -> void:
	var b := _button(140, 44)
	for spec: Array in [
		[&"single", 158, 48],
		[&"primary", 140, 44],
		[&"secondary", 132, 44],
		[&"compact", 104, 44],
		[&"footer", 96, 44],
		[&"tool", 80, 44],
		[&"tight_tool", 56, 44],
		[&"back", 84, 44],
		[&"tab", 100, 44],
		[&"row", 360, 44],
		[&"detail", 360, 64],
		[&"settings", 360, 72],
		[&"compact_settings", 360, 60],
		[&"short_settings", 360, 52]
	]:
		var role: StringName = spec[0]
		var w: int = spec[1]
		var h: int = spec[2]
		b.size = Vector2(w, h)
		var plate := b.get_theme_stylebox(&"normal") as HdSurface
		plate.inset_skin(Vector2(0, 6) if role == &"back" else Vector2.ZERO)
		assert_eq(UiGeometry.violations(b, role, SAFE), PackedStringArray(), str(role))
	var other := _button(140, 44, &"brass")
	other.position.x = 200
	b.size = Vector2(132, 44)
	assert_eq(UiGeometry.pair_errors(b, other, &"group"), PackedStringArray())
	var areas := UiGeometry.rects(other)
	var face: Rect2 = areas.face
	var hit: Rect2 = areas.hit
	var draw: Rect2 = areas.draw
	assert_eq(face, hit)
	assert_ne(draw, face)
	var width := ParchmentSkin.action_width(b, 44, Vector2(2.2, 3.0))
	assert_eq(width, 132)
	other.size.y = 48
	assert_has(UiGeometry.pair_errors(b, other, &"group"), "unequal_height")
	other.position.x = 40
	assert_has(UiGeometry.pair_errors(b, other, &"group"), "hit_overlap")
	b.text = "确认返回标题并退出游戏"
	assert_gt(ParchmentSkin.action_width(b, 44, Vector2(2.2, 3.0)), 132)


func test_desktop_action_created_at_eighty_percent() -> void:
	UiScale.mobile_layout = false
	for v: float in [1.0, 1.5]:
		var viewport := Vector2(1280, 720) * v
		UiScale.configure(1, 80, viewport)
		var b := _button(220, 64)
		for percent: int in [100, 150, 80]:
			var old := UiScale.factor
			UiScale.configure(1, percent, viewport)
			UiScale.rescale_controls(b, UiScale.factor / old)
			assert_eq(
				b.get_theme_font_size(&"font_size"), maxi(16, ceili(16 * v * percent / 100.0))
			)


func test_scale_round_trip_and_close() -> void:
	for setup: Array in [
		[2.25, 1280, 720],
		[3.0, 2400, 1080],
		[3.75, 3088, 1440],
		[2.5, 2560, 1600],
		[2.0, 2048, 1536],
		[2.75, 2184, 1968],
		[1.0, 1920, 1080]
	]:
		var d: float = setup[0]
		var width: int = setup[1]
		var height: int = setup[2]
		var viewport := Vector2(width, height)
		UiScale.mobile_layout = d > 1
		var unit := d if d > 1 else 1.5
		UiScale.configure(d, 100, viewport)
		var b := _button(300, 120, &"danger")
		var close := Button.new()
		add_child_autofree(close)
		close.text = "关闭"
		HdWidgets.dress_close(close, _art)
		close.position = Vector2(32, 32)
		var start := close.custom_minimum_size
		for percent: int in [100, 150, 80, 100, 90, 125, 100]:
			var old := UiScale.factor
			UiScale.configure(d, percent, viewport)
			UiScale.rescale_controls(b, UiScale.factor / old)
			UiScale.rescale_controls(close, UiScale.factor / old)
			assert_eq(UiScale.ui_unit(), unit)
			assert_eq(UiScale.ui_px(7), roundi(7 * unit))
			assert_eq(
				b.get_theme_font_size(&"font_size"),
				ceili(maxf(16 * unit * percent / 100.0, 12 * d))
			)
			close.size = close.custom_minimum_size
			var areas := UiGeometry.rects(close)
			var face: Rect2 = areas.face
			assert_eq(face.size.x, face.size.y)
			assert_almost_eq(face.size.x, 40 * unit, 1.0)
			assert_eq(close.draw.get_connections().size(), 1)
		assert_eq(close.custom_minimum_size, start)
		assert_eq(close.accessibility_name, "关闭")
		assert_eq(UiGeometry.violations(close, &"square", SAFE), PackedStringArray())
		close.hide()
		b.hide()


func test_slider_bar_seals_and_strips() -> void:
	UiScale.configure(2.25)
	var rail := HSlider.new()
	add_child_autofree(rail)
	rail.value = 70
	HdWidgets.dress_slider(rail, _art)
	assert_eq(rail.value, 70.0)
	assert_eq(rail.custom_minimum_size.y, 99.0)
	assert_eq(rail.get_theme_icon("grabber").get_width(), 45)
	rail.size = Vector2(360, 99)
	var track: Rect2 = UiGeometry.rects(rail).face
	assert_eq(track.size.y, 14.0)
	var handle: Rect2 = UiGeometry.rects(rail).draw
	assert_eq(handle.size.y, 45.0)
	for part: StringName in [&"slider", &"grabber_area", &"grabber_area_highlight"]:
		assert_not_null((rail.get_theme_stylebox(part) as StyleBoxTexture).texture)
	var scroll := ScrollContainer.new()
	add_child_autofree(scroll)
	scroll.size = Vector2(300, 400)
	var vbar := scroll.get_v_scroll_bar()
	FrameScrollController.dress_bar(vbar, _art)
	var child := Control.new()
	child.custom_minimum_size.y = 900
	scroll.add_child(child)
	await wait_process_frames(3)
	assert_true(vbar.visible)
	assert_eq(vbar.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(vbar.focus_mode, Control.FOCUS_NONE)
	assert_eq(vbar.size.x, 16.0)
	assert_gte(scroll.scroll_deadzone, 14)
	var row := _button(200, 99)
	row.position.x = vbar.global_position.x - 216
	assert_eq(UiGeometry.pair_errors(row, vbar, &"gutter"), PackedStringArray())
	row.position.x += 16
	assert_has(UiGeometry.pair_errors(row, vbar, &"gutter"), "gutter")
	for tone: StringName in [&"crimson", &"night"]:
		var seal := Label.new()
		add_child_autofree(seal)
		seal.text = "特产" if tone == &"crimson" else "已持有"
		HdWidgets.dress_seal(seal, _art, tone)
		seal.size = Vector2(108 if tone == &"crimson" else 135, 49)
		var role := &"seal" if tone == &"crimson" else &"long_seal"
		assert_eq(UiGeometry.violations(seal, role, SAFE), PackedStringArray())
		var style := seal.get_theme_stylebox(&"normal") as HdSurface
		assert_gte(_contrast(seal.get_theme_color(&"font_color"), style.body.bg_color), 4.5)
	for toast: bool in [true, false]:
		var strip := Panel.new()
		add_child_autofree(strip)
		if toast:
			HdWidgets.dress_toast(strip, _art)
		else:
			HdWidgets.dress_key_strip(strip, _art)
		var surface := strip.get_theme_stylebox(&"panel") as HdSurface
		if toast:
			assert_not_null(surface.inner)
		else:
			assert_null(surface.grain)
			assert_null(surface.inner)
			assert_eq(surface.top, Color.TRANSPARENT)
			assert_eq(surface.bottom, Color.TRANSPARENT)
			assert_between(surface.body.bg_color.a, 0.4, 0.7)
			assert_eq(surface.body.border_width_top, 1)
			var key := HdKeycap.make(_art, "", "Esc", 40)
			strip.add_child(key)
			assert_eq(key.label(), "Esc")
			assert_eq(key.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		assert_eq(strip.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	UiScale.mobile_layout = false
	UiScale.configure(1)
	FrameScrollController.dress_bar(vbar, _art)
	assert_eq(vbar.mouse_filter, Control.MOUSE_FILTER_STOP)
	assert_eq(vbar.custom_minimum_size.x, 14.0)
	await wait_process_frames(2)
	var desk: Rect2 = UiGeometry.rects(vbar).face
	assert_eq(desk.size.x, 10.0)
	row.position.x = vbar.global_position.x - row.size.x - 8
	assert_eq(UiGeometry.pair_errors(row, vbar, &"gutter"), PackedStringArray())
	assert_eq(vbar.get_theme_stylebox(&"grabber").get_minimum_size().y, 24.0)


func test_header_and_decision_limits() -> void:
	# 直接登记设计样本的 px 结果，不共享计算路径。
	UiScale.configure(2.25)
	assert_eq(UiScale.decision_height(700, 648), 594)
	assert_eq(UiScale.decision_height(549, 648), 549)
	assert_eq(UiScale.decision_height(700, 200), 164)
	UiScale.configure(3.0)
	assert_eq(UiScale.decision_height(1200, 984), 792)
	UiScale.configure(2.0)
	assert_eq(UiScale.decision_height(1300, 1536), 840)
	UiScale.mobile_layout = false
	UiScale.configure(1, 100, Vector2(1920, 1080))
	assert_eq(UiScale.decision_height(900, 1080), 626)
	UiScale.configure(1, 150, Vector2(1920, 1080))
	assert_eq(UiScale.decision_height(900, 1080), 626)
	UiScale.configure(1)
	var header := Control.new()
	add_child_autofree(header)
	header.size = Vector2(396, 52)
	header.clip_contents = true
	var title := Label.new()
	header.add_child(title)
	title.text = "里斯本交易所"
	ParchmentSkin.text(title, ParchmentSkin.HEADING, ParchmentSkin.type_px(20), true)
	title.size = Vector2(244, 44)
	var close := Button.new()
	header.add_child(close)
	close.text = "关闭"
	HdWidgets.dress_close(close, _art)
	close.position = Vector2(348, 0)
	close.size = close.custom_minimum_size
	assert_eq(UiGeometry.violations(close, &"square", SAFE), PackedStringArray())
	assert_eq(UiGeometry.overlap(title.get_global_rect(), close.get_global_rect()), 0.0)
	var rule := Panel.new()
	header.add_child(rule)
	rule.add_theme_stylebox_override(&"panel", ParchmentSkin.rule(_art))
	rule.position.y = 48
	rule.size = Vector2(396, 4)
	assert_eq(UiGeometry.overlap(rule.get_global_rect(), close.get_global_rect()), 0.0)
	close.position.x += 10
	assert_has(UiGeometry.violations(close, &"square", SAFE), "clipped")


func test_bad_geometry_must_fail() -> void:
	var b := _button(211.2, 44)
	assert_has(UiGeometry.violations(b, &"primary", SAFE), "face_ratio")
	b.size = Vector2(120, 43)
	assert_has(UiGeometry.violations(b, &"primary", SAFE), "hit_small")
	b.size = Vector2(460, 154.5)
	assert_has(UiGeometry.violations(b, &"settings", SAFE), "face_height")
	b.size = Vector2(140, 44)
	b.add_theme_stylebox_override(&"normal", ParchmentSkin.box(_art, "quiet.normal"))
	assert_has(UiGeometry.violations(b, &"secondary", SAFE), "hollow")
	UiScale.configure(2.25)
	var bad := _button(99, 99, &"wood")
	var plate := bad.get_theme_stylebox(&"normal") as HdSurface
	plate.inset_skin(Vector2(0, 12))
	assert_has(UiGeometry.violations(bad, &"square", SAFE), "face_ratio")
	plate.body.set_corner_radius_all(36)
	assert_has(UiGeometry.violations(bad, &"square", SAFE), "round_plate")
	var toast := Panel.new()
	add_child_autofree(toast)
	HdWidgets.dress_toast(toast, _art)
	toast.size = Vector2(220, 60)
	assert_eq(toast.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	var name_label := Label.new()
	add_child_autofree(name_label)
	name_label.text = "葡萄酒"
	name_label.size = Vector2(160, 44)
	assert_has(UiGeometry.pair_errors(toast, name_label, &"receipt"), "occluded")
	toast.position.y = 210
	assert_eq(UiGeometry.pair_errors(toast, name_label, &"receipt"), PackedStringArray())
	assert_has(UiGeometry.submit_errors(true, 1), "disabled_submit")
	assert_has(UiGeometry.submit_errors(false, 2), "double_submit")


func test_disabled_does_not_submit() -> void:
	var b := _button(140, 44, &"danger")
	var submissions: Array[int] = []
	b.pressed.connect(func() -> void: submissions.append(1))
	b.disabled = true
	await wait_process_frames(2)
	await click_control(b)
	assert_eq(submissions.size(), 0)
	b.disabled = false
	await click_control(b)
	assert_eq(submissions.size(), 1)


func test_popup_faces_keep_mobile_hit_and_role_limits() -> void:
	UiScale.mobile_layout = true
	for percent: int in [100, 150]:
		UiScale.configure(3.75, percent, Vector2(3088, 1440))
		var safe := Vector2(2988, 1320)
		assert_eq(UiScale.popup_limit(HdOverlayCard.Role.OVERVIEW, safe, safe), Vector2(2250, 945))
		assert_eq(
			UiScale.popup_limit(HdOverlayCard.Role.DECISION, safe, Vector2(1550, 810)),
			Vector2(1550, 810)
		)
		var action := _button(100, 50)
		action.text = "完成"
		HdWidgets.dress_action(action, _art, &"brass", ParchmentSkin.type_px(16))
		HdWidgets.popup_actions([action], 1000, 15)
		assert_gte(action.custom_minimum_size.y, 180.0)
		for pair: Array in ParchmentSkin.STATES:
			var key: StringName = pair[0]
			var surface := action.get_theme_stylebox(key) as HdSurface
			var face := surface.face_rect(Rect2(Vector2.ZERO, action.custom_minimum_size))
			assert_between(face.size.x / face.size.y, 2.8, 3.6)
			assert_almost_eq(face.size.y, 142.5, 1.0)
		HdWidgets.dress_close(action, _art, true)
		assert_gte(action.custom_minimum_size.y, 165.0)
		var plate := action.get_theme_stylebox(&"normal") as HdSurface
		assert_eq(
			plate.face_rect(Rect2(Vector2.ZERO, action.custom_minimum_size)).size, Vector2(135, 135)
		)
