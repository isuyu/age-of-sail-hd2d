# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT、ACC-X-DEVICE
# 真实控件、物理安全区、对白与输入分发。读数由道具生产流程另测。
extends HdReleaseTest

const DEVICES := [
	[Vector2i(2532, 1170), 3., 100],
	[Vector2i(1918, 822), 2.625, 100],
	[Vector2i(2160, 1584), 2.625, 100],
	[Vector2i(1920, 1080), 1., 100],
	[Vector2i(1920, 1080), 1., 150]
]

var _touch: Callable
var _mobile: bool
var _art: ArtResolver
var _text: TextService


func before_each() -> void:
	_touch = UiScale.touch_probe
	_mobile = UiScale.mobile_layout
	_art = HdMenuLayout.art
	await super.before_each()
	HdMenuLayout.art = ArtResolver.new()
	_text = TextService.load_from("res://content/text")


func after_each() -> void:
	DisplayLayout.reset_safe_area_source()
	UiScale.touch_probe = _touch
	UiScale.mobile_layout = _mobile
	HdMenuLayout.art = _art
	await super.after_each()


func _hud() -> GameHud:
	var hud := GameHud.new()
	add_child(hud)
	hud.set_skin(Theme.new(), HdMenuLayout.art)
	hud.set_goal(_text.plain, null)
	hud.set_phase(GameFlow.Phase.SEA)
	hud.set_device(&"touch" if UiScale.mobile_layout else &"keyboard")
	hud.show_fleet(null, "圣克鲁斯号 等10艘", [Vector2i(1000, 1200), Vector2i(110, 1200)], ["耐久", "水手"])
	var v := VoyageControl.new()
	v.wind_direction = 7
	v.wind_speed = 6
	v.current_direction = 3
	v.current_speed = 2
	hud.fleet_bar.set_readings(v, 7, 30, _text.plain)
	hud.fleet_bar.set_tags([["暴风雨", true, &"paper_alert", "status.wind"], ["停船", false]])
	hud.fleet_bar.set_health("舰队健康 39%", 39)
	hud.set_sea_status(
		["1522/12/24 16:00", "1 金块 2,560 金币", "食物 185", "淡水 160", "资材 0", "海上 2 天"],
		SeaGauges.weather(v, 30, _text.plain, 7),
		[4]
	)
	hud.fleet_bar.set_coordinates("南纬 86 度 · 西经 180 度")
	return hud


func test_instrument_matrix() -> void:
	for spec: Array in DEVICES:
		var pixels: Vector2i = spec[0]
		var device: float = spec[1]
		var percent: int = spec[2]
		var inset := Rect2i(141, 0, 2250, 1110) if device == 3 else Rect2i(Vector2i.ZERO, pixels)
		UiScale.mobile_layout = device > 1
		UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
		DisplayLayout.set_safe_area_source(
			func() -> Array: return [inset, pixels, UiScale.mobile_layout]
		)
		await use_size(pixels)
		UiScale.configure(device, percent, Vector2(pixels))
		var safe := DisplayLayout.control_safe_rect(Vector2(pixels))
		var hud := _hud()
		await wait_process_frames(3)
		var b := hud.fleet_bar
		var chart := b.chart_button
		var icon := chart.get_theme_constant(&"icon_max_width")
		var tag := str([pixels, percent])
		assert_between(icon / chart.size.x, .50, .70, tag)
		assert_gte(chart.size.x / device, 48., tag)
		assert_false(chart.get_global_rect().intersects(b.toggle_button.get_global_rect()), tag)
		assert_between((safe.end.y - b.get_global_rect().end.y) / device, 8., 12., tag)
		assert_between((b.global_position.x - safe.position.x) / device, 8., 12., tag)
		assert_eq(hud.sea_speed.plate.size.y, hud.top_bar.size.y, tag)
		assert_false(hud.top_bar.get_global_rect().intersects(hud.sea_speed.get_global_rect()), tag)
		if UiScale.is_compact():
			assert_between(hud.top_bar.size.y / device, 30., 32., tag)
		var top := hud.top_bar
		assert_lte(
			top.needed_width(top.left_label.get_theme_font_size(&"font_size")), top.size.x + .5, tag
		)
		for row: int in 2:
			var meter := b.bars[row]
			assert_between(
				meter.size.y / device if UiScale.mobile_layout else meter.size.y / b._unit,
				7.,
				8.,
				tag
			)
			assert_false(
				meter.value_label.get_global_rect().intersects(b.captions[row].get_global_rect()),
				tag
			)
			assert_false(
				meter.value_label.get_global_rect().intersects(meter.get_global_rect()), tag
			)
		for opened: bool in [false, true]:
			b.set_collapsed(not opened)
			await wait_seconds(.22)
			var rect := b.get_global_rect()
			var plate := b.coordinates.get_global_rect()
			assert_has(hud.occupied_rects(), plate)
			assert_false(rect.intersects(plate), tag)
			assert_true(safe.encloses(plate) and safe.encloses(rect), tag)
			if UiScale.is_compact():
				assert_lt(plate.end.y, rect.position.y, tag)
			else:
				assert_gt(plate.position.x, rect.end.x, tag)
			for label: Label in b.find_children("*", "Label", true, false):
				if label.is_visible_in_tree() and not label.text.is_empty():
					assert_gte(
						label.get_theme_font_size(&"font_size") / device, 13., tag + label.text
					)
					assert_eq(label.scale, Vector2.ONE)
					assert_true(
						(plate if label == b.coordinates else rect).encloses(
							label.get_global_rect()
						),
						tag + label.text
					)
					var font := label.get_theme_font(&"font")
					var px := label.get_theme_font_size(&"font_size")
					var span := font.get_multiline_string_size(
						label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px
					)
					assert_lte(span.x, TextFit.room(label) + .5, tag + label.text)
					assert_lte(span.y, label.size.y + .5, tag + label.text)
			await _dialogue(rect, plate, tag)
		await _overflow(hud, tag)
		hud.sea_menu.quiet = true
		assert_false(b.coordinates.visible)
		hud.sea_menu.quiet = false
		assert_true(b.coordinates.visible)
		hud.set_sea_pick(&"voyage.scout")
		await wait_process_frames(2)
		assert_false(
			hud.key_hints.get_global_rect().intersects(b.coordinates.get_global_rect()), tag
		)
		assert_false(hud.key_hints.get_global_rect().intersects(b.get_global_rect()), tag)
		hud.set_sea_pick(&"")
		b.close_details()
		await wait_seconds(.22)
		_controls(hud, safe, device, tag)
		hud.free()


func _overflow(hud: GameHud, tag: String) -> void:
	var bar := hud.fleet_bar
	var top := hud.top_bar
	bar.set_tags([["暴风雨", true, &"paper_alert", "status.wind"], ["委任：圣多明各", false]])
	hud.set_sea_status(
		[
			"1522/12/31 23:59",
			"9,999 金块 9,999 金币",
			"食物 1,800",
			"淡水 1,800",
			"资材 8",
			"弹药 99",
			"海上 250 天",
			"健康 39"
		],
		bar.weather_label.text,
		[4, 5, 7],
		[],
		"暴风雨"
	)
	await wait_process_frames(2)
	var px := top.left_label.get_theme_font_size(&"font_size")
	assert_lte(top.needed_width(px), top.size.x + .5, tag)
	assert_false(
		bar.tags.get_global_rect().intersects(bar._extra.get_global_rect()),
		tag + str([bar.tags.get_global_rect(), bar._extra.get_global_rect()])
	)
	assert_true(bar.get_global_rect().encloses(bar._extra.get_global_rect()), tag + " 溢出条越界")
	assert_false(bar.tags.get_global_rect().intersects(bar.weather_label.get_global_rect()), tag)
	var visible := ""
	for field: Label in top.right_labels:
		if field.visible:
			visible += field.text
	for item: String in ["海上 250 天", "资材 8", "弹药 99", "健康 39"]:
		assert_true(item in visible or item in bar._extra.text, tag + item)
	print(
		"W1 ",
		tag,
		" 仪表 ",
		bar.get_global_rect(),
		" 测量 ",
		bar.coordinates.get_global_rect(),
		" 读数 ",
		bar.speed_label.get_theme_font_size(&"font_size"),
		" 顶栏 ",
		top.get_global_rect(),
		" 超额 ",
		bar._extra.text
	)


func _dialogue(rect: Rect2, plate: Rect2, tag: String) -> void:
	var box := GameTextBox.new()
	box.at_sea = func() -> bool: return true
	add_child(box)
	var page := FormattedText.new()
	page.text = "船长，前方发现陆地。"
	box.append(page)
	await wait_process_frames(2)
	assert_false(box.panel_rect().intersects(rect), tag + str(box.panel_rect()))
	assert_false(box.panel_rect().intersects(plate), tag + str(box.panel_rect()))
	assert_lte(box.panel_rect().end.x, float(screen.x) + 1., tag)
	box.free()


func _controls(hud: GameHud, safe: Rect2, device: float, tag: String) -> void:
	var helm := TravelInput.TouchHelm.new()
	add_child(helm)
	helm.begin(safe.get_center(), true)
	helm.steer(safe.get_center() + Vector2(100, 60))
	assert_between(helm.DIAMETER * helm.scale.x / device, 112., 120.)
	assert_almost_eq(helm._base.modulate.a, .68, .001)
	helm.release()
	helm.free()
	var ring := HdQuickRing.new()
	add_child(ring)
	var entries := [["侦察", ""], ["追踪拦截", "", &"intercept"], ["战斗", "距离太远"]]
	var blocks := hud.occupied_rects()
	for point: Vector2 in [safe.get_center(), safe.position, safe.end]:
		SeaQuickLink.open_ring(ring, 42, point, entries, HdMenuLayout.art, safe, blocks)
		var rects: Array[Rect2] = []
		for button: TextureButton in ring.buttons:
			assert_gte(button.size.x / device, 48., tag)
			rects.append(button.get_global_rect())
		for label: Label in ring.find_children("*", "Label", true, false):
			assert_gte(label.get_theme_font_size(&"font_size") / device, 13., tag)
			var panel := label.get_parent() as PanelContainer
			rects.append(Rect2(panel.global_position, panel.get_combined_minimum_size()))
		for i: int in rects.size():
			assert_true(safe.grow(1).encloses(rects[i]), tag)
			for other: Rect2 in blocks + rects.slice(i + 1):
				assert_false(rects[i].intersects(other), tag + str([point, rects[i], other]))
		ring.close()
	ring.free()


func test_tab_and_focus() -> void:
	var hud := _hud()
	var key := InputEventKey.new()
	key.keycode = KEY_TAB
	key.pressed = true
	for collapsed: bool in [false, true]:
		get_viewport().push_input(key)
		await wait_process_frames(2)
		assert_eq(hud.fleet_bar.collapsed, collapsed)
	hud.city_menu.busy = func() -> bool: return true
	get_viewport().push_input(key)
	assert_true(hud.fleet_bar.collapsed)
	hud.city_menu.busy = Callable()
	var edit := LineEdit.new()
	add_child_autofree(edit)
	edit.grab_focus()
	get_viewport().push_input(key)
	assert_true(hud.fleet_bar.collapsed)
	hud.free()


func test_contrast() -> void:
	var wood := HdFleetBar.Trim.WOOD
	assert_gt(_contrast(HdFleetBar.IVORY, wood), 12.)
	assert_gt(_contrast(SeaGauges.OPPOSING, wood), 6.)
	assert_gt(_contrast(SeaGauges.HELPING, wood), 6.)
	assert_gt(_contrast(HdFleetBar.LOW, HdFleetBar.SLOT), 6.)
	assert_gt(_contrast(HdFleetBar.WATER, HdFleetBar.SLOT), 6.)
	assert_gt(_contrast(HdFleetBar.CREW, HdFleetBar.SLOT), 9.)
	assert_gt(_contrast(HdTopBar.ALERT_INK, HdTopBar.ALERT_BG), 4.5)


func _contrast(light: Color, dark: Color) -> float:
	return (
		(light.srgb_to_linear().get_luminance() + .05)
		/ (dark.srgb_to_linear().get_luminance() + .05)
	)
