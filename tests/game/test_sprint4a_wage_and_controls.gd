# 验收：ACC-X-DEVICE、ACC-X-PORTABLE、ACC-M02-TEXT
# 酬金页沿用港内顶栏模板，手机操作页的罗盘只占末行与说明之间的留白。
extends HdReleaseTest

var _mobile: bool
var _form: int
var _touch: Callable
var _safe_source: Callable
var _device: StringName
var _art: ArtResolver
var _text: TextService


func before_each() -> void:
	_mobile = UiScale.mobile_layout
	_form = UiScale.form_override
	_touch = UiScale.touch_probe
	_safe_source = DisplayLayout._safe_area_source
	_device = HdKeyHints.last_device
	_art = HdMenuLayout.art
	await super.before_each()
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
	HdMenuLayout.art = ArtResolver.new()
	_text = TextService.load_from("res://content/text")
	_text.set_locale(&"zh_Hans")


func after_each() -> void:
	UiScale.mobile_layout = _mobile
	UiScale.form_override = _form
	UiScale.touch_probe = _touch
	DisplayLayout.set_safe_area_source(_safe_source)
	HdKeyHints.last_device = _device
	HdMenuLayout.art = _art
	await super.after_each()


func _layout(pixels: Vector2i, density: float, mobile: bool) -> void:
	UiScale.mobile_layout = mobile
	HdKeyHints.last_device = &"touch" if mobile else &"mouse"
	var safe := Rect2i(Vector2i.ZERO, pixels)
	if pixels == Vector2i(3088, 1440):
		safe = Rect2i(100, 0, 2988, 1440)
	DisplayLayout.set_safe_area_source(func() -> Array: return [safe, pixels, mobile])
	await use_size(pixels)
	UiScale.configure(density, 100, Vector2(pixels))


func test_wage_title_with_and_without_port() -> void:
	await _layout(Vector2i(3040, 1904), 2.75, true)
	var hud := GameHud.new()
	add_child_autofree(hud)
	hud.set_skin(Theme.new(), HdMenuLayout.art)
	hud.set_phase(GameFlow.Phase.PORT)
	var host := GameUi.new()
	add_child_autofree(host)
	host.text_service = _text
	_text._packages["zh_Hans"]["ui:fixture.wage"] = {"text": "酬金设定", "controls": []}
	var person := TextRef.ui("fleet.hero")
	var spec := FleetPanelSpec.make_panel(
		&"city.sidebar.wage.person",
		[MenuOption.make(10, person)],
		FleetPanelSpec.WAGE,
		[{"name": person, "wage": 300}]
	)
	spec.title = TextRef.ui("fixture.wage")
	var ask: Callable = func() -> void: await host.choose(spec)
	for port: String in ["", "  ", "里斯本"]:
		hud.set_status(port, ["100 金币"])
		ask.call()
		await wait_process_frames(2)
		assert_true(A3Screens.of(host).fleet_wage.visible)
		var expected: String = "里斯本－酬金设定" if port == "里斯本" else "酬金设定"
		assert_eq(hud.overlay_title, expected)
		assert_eq(hud.top_bar.left_label.text, expected)
		host.submit(Choice.cancel())
		await wait_process_frames(1)
		assert_eq(hud.overlay_title, "")


func _controls() -> PreferencesPanel:
	var panel := PreferencesPanel.new()
	add_child_autofree(panel)
	panel.platform = (
		MobilePlatformServices.new() if UiScale.mobile_layout else DesktopPlatformServices.new()
	)
	panel.save_source = func() -> SessionSettings: return SessionSettings.new()
	panel.leave = {"show": true}
	panel.open(AppSettings.defaults(), _text)
	panel.fit_area(DisplayLayout.control_safe_rect(Vector2(screen)))
	await wait_process_frames(5)
	await RealInput.press(self, panel._tabs[3])
	await wait_process_frames(5)
	return panel


func test_compass_stays_below_phone_rows_without_taking_input() -> void:
	await _layout(Vector2i(3088, 1440), 3.75, true)
	var panel := await _controls()
	var scroll := panel._scroll
	var rows := panel._frame_scroll.rows()
	assert_eq(rows.size(), 2)
	assert_true(rows[0].has_focus())
	assert_true(scroll.draw.is_connected(SettingsRows._draw_compass.bind(panel)))
	var box := SettingsRows._compass_rect(panel)
	assert_true(box.has_area())
	box.position += scroll.global_position
	assert_true(scroll.get_global_rect().encloses(box))
	assert_gt(box.position.y, rows[-1].get_global_rect().end.y)
	assert_lt(box.end.y, panel._restore.global_position.y)
	for row: Control in rows:
		assert_gte(row.size.y, ceilf(48 * UiScale.device_factor))
		assert_same(panel._frame_scroll.button_at(row.get_global_rect().get_center()), row)
	assert_null(panel._frame_scroll.button_at(box.get_center()))
	var prior := panel.values.duplicate(true)
	await click(box.get_center())
	assert_eq(panel.values, prior)
	assert_true(rows[0].has_focus())
	# 点行名避开独立的分段，走整行循环切换。
	var second := rows[1].get_global_rect()
	await click(second.position + second.size * Vector2(0.2, 0.5))
	var current_steering: bool = panel.values["sea_steering"]
	var prior_steering: bool = prior["sea_steering"]
	assert_ne(current_steering, prior_steering)
	assert_true(rows[1].has_focus())
	panel._show_page(1)
	await wait_process_frames(4)
	assert_false(SettingsRows._compass_rect(panel).has_area())


func test_compass_hides_for_extra_rows_shallow_gap_or_scroll() -> void:
	await _layout(Vector2i(3088, 1440), 3.75, true)
	var panel := await _controls()
	var scroll := panel._scroll
	assert_true(SettingsRows._compass_rect(panel).has_area())
	# 保留原来两行的位置，只增加一行可见项，验证行数本身就会挡住水印。
	panel._first.show()
	assert_false(SettingsRows._compass_rect(panel).has_area())
	panel._first.hide()
	var last: Control = panel._frame_scroll.rows()[-1]
	var height := last.size.y
	last.size.y = scroll.size.y - last.position.y - 1.0
	assert_false(SettingsRows._compass_rect(panel).has_area())
	last.size.y = height
	assert_true(SettingsRows._compass_rect(panel).has_area())
	panel._column.custom_minimum_size.y = scroll.size.y * 2.0
	await wait_process_frames(5)
	assert_true(scroll.get_v_scroll_bar().visible)
	assert_false(SettingsRows._compass_rect(panel).has_area())
	scroll.scroll_vertical = 30
	assert_gt(scroll.scroll_vertical, 0)
	assert_false(SettingsRows._compass_rect(panel).has_area())


func test_desktop_keeps_three_rows_without_compass() -> void:
	await _layout(Vector2i(1920, 1080), 1.0, false)
	var panel := await _controls()
	var rows := panel._frame_scroll.rows()
	assert_false(panel._scroll.draw.is_connected(SettingsRows._draw_compass.bind(panel)))
	assert_false(SettingsRows._compass_rect(panel).has_area())
	assert_eq(rows.size(), 3)
	assert_eq(rows[0].name, &"CityDefaultRun")
	assert_eq(rows[1].name, &"SeaSteering")
	assert_eq(rows[2].name, &"InputBindings")
	assert_false(panel._column.has_node(^"Help"))
	assert_true((panel.find_child("HelpFooter", true, false) as Button).is_visible_in_tree())
	assert_true(rows[0].has_focus())
	assert_lte(rows[0].size.y, panel._scroll.size.y / 3)
