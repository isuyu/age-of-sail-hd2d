# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 手机短设置页、港内铜锚子菜单与调试包 FPS 入口，兼查平板和桌面。
extends HdReleaseTest

const DEVICES: Array[Array] = [
	[Vector2i(2532, 1170), 3.0, Rect2i(141, 0, 2250, 1110), true],
	[Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1440), true],
	[Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1536), true],
	[Vector2i(1920, 1080), 1.0, Rect2i(0, 0, 1920, 1080), false],
]

var _saved: Array
var _text: TextService


func before_each() -> void:
	_saved = [
		UiScale.mobile_layout,
		UiScale.form_override,
		UiScale.touch_probe,
		DisplayLayout._safe_area_source,
		HdKeyHints.last_device,
		HdMenuLayout.art,
		HdMenuLayout.anchor,
		HdMenuLayout.bottom_align,
		HdMenuLayout.hide_back,
		HdMenuLayout.row_height,
		HdMenuLayout.port_title,
		HdMenuLayout.grow_up
	]
	await super.before_each()
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
	HdMenuLayout.art = ArtResolver.new()
	_text = TextService.load_from("res://content/text")


func after_each() -> void:
	UiScale.mobile_layout = _saved[0]
	UiScale.form_override = _saved[1]
	UiScale.touch_probe = _saved[2]
	var source: Callable = _saved[3]
	DisplayLayout.set_safe_area_source(source)
	HdKeyHints.last_device = _saved[4]
	HdMenuLayout.art = _saved[5]
	HdMenuLayout.anchor = _saved[6]
	HdMenuLayout.bottom_align = _saved[7]
	HdMenuLayout.hide_back = _saved[8]
	HdMenuLayout.row_height = _saved[9]
	HdMenuLayout.port_title = _saved[10]
	HdMenuLayout.grow_up = _saved[11]
	await super.after_each()


func _device(config: Array) -> void:
	var pixels: Vector2i = config[0]
	var density: float = config[1]
	var safe: Rect2i = config[2]
	var mobile: bool = config[3]
	UiScale.mobile_layout = mobile
	HdKeyHints.last_device = &"touch" if mobile else &"mouse"
	DisplayLayout.set_safe_area_source(func() -> Array: return [safe, pixels, mobile])
	await use_size(pixels)
	UiScale.configure(density, 100, Vector2(pixels))
	assert_eq(UiScale.is_compact(), pixels.x in [2532, 3088])


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		await wait_process_frames(2)


func test_controls_keep_row_targets_and_reset_scroll() -> void:
	for config: Array in DEVICES:
		await _device(config)
		var panel := PreferencesPanel.new()
		add_child(panel)
		panel.platform = (
			MobilePlatformServices.new() if UiScale.mobile_layout else DesktopPlatformServices.new()
		)
		panel.save_source = func() -> SessionSettings: return SessionSettings.new()
		panel.leave = {"show": true}
		panel.open(AppSettings.defaults(), _text)
		panel.fit_area(DisplayLayout.control_safe_rect(Vector2(screen)))
		panel._show_page(1)
		await wait_process_frames(6)
		var scroll := panel._scroll
		var frame := panel.get_global_rect()
		assert_true((panel._column.get_node(^"MusicPack") as Button).is_visible_in_tree())
		if UiScale.is_compact():
			assert_true(scroll.get_v_scroll_bar().is_visible_in_tree())
			panel._frame_scroll.turn_page(1)
			await wait_process_frames(3)
			assert_gt(scroll.scroll_vertical, 0)
		await RealInput.press(self, panel._tabs[3])
		await wait_process_frames(4)
		assert_eq(panel.page, 3)
		assert_eq(panel.get_global_rect(), frame)
		assert_eq(scroll.scroll_vertical, 0)
		var rows := panel._frame_scroll.rows()
		assert_eq(rows.size(), 2 if UiScale.mobile_layout else 3)
		assert_true(rows[0].has_focus())
		if UiScale.mobile_layout:
			assert_false(scroll.get_v_scroll_bar().visible)
			assert_eq(rows[0].name, &"TouchMode")
			assert_eq(rows[1].name, &"SeaSteering")
			for row: Control in rows:
				var rect := row.get_global_rect()
				assert_true(scroll.get_global_rect().grow(1).encloses(rect))
				assert_same(panel._frame_scroll.button_at(rect.get_center()), row)
			var tail := rows[-1].get_global_rect().end.y
			var area := scroll.get_global_rect()
			assert_almost_eq(rows[0].global_position.y, area.position.y, 1.0)
			if UiScale.is_compact():
				for row: Control in rows:
					assert_gte(row.size.y, ceilf(44 * UiScale.device_factor))
				assert_gte(area.end.y - tail, 0.0)
			else:
				assert_gt(area.end.y - tail, rows[0].size.y * 0.5)
				assert_true(SettingsRows._compass_rect(panel).has_area())
		else:
			assert_eq(rows[0].name, &"CityDefaultRun")
			assert_eq(rows[-1].name, &"InputBindings")
			assert_true(
				(panel.find_child("HelpFooter", true, false) as Button).is_visible_in_tree()
			)
			assert_lte(rows[0].size.y, panel._scroll.size.y / 3)
		await _key(KEY_DOWN)
		assert_true(rows[1].has_focus())
		await _key(KEY_PAGEDOWN)
		assert_eq(PreferencesPanel.PAGES[panel.page], "extended")
		var rules := panel._frame_scroll.rows()
		assert_eq(rules.size(), 3)
		assert_eq(rules[0].name, &"ExtendedShipyardRare")
		assert_true(rules[0].has_focus())
		assert_eq(scroll.scroll_vertical, 0)
		await _key(KEY_PAGEDOWN)
		assert_eq(panel.page, 0)
		assert_true(panel._first.has_focus())
		assert_eq(scroll.scroll_vertical, 0)
		panel.free()


func _open_menu(ui: GameUi, count: int) -> void:
	var spec := MenuSpec.make(&"fleet.information")
	spec.title = TextRef.ui("sea.information")
	for index: int in count:
		spec.options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	var open: Callable = func() -> void: await ui.choose(spec)
	open.call()
	await wait_process_frames(6)
	assert_true(ui._scroll.get_v_scroll_bar().max_value > ui._scroll.get_v_scroll_bar().page)


func _swipe(scroll: ScrollContainer) -> void:
	var touch := InputEventScreenTouch.new()
	touch.position = scroll.global_position + scroll.size * Vector2(0.4, 0.75)
	touch.pressed = true
	get_viewport().push_input(touch)
	var drag := InputEventScreenDrag.new()
	drag.relative = Vector2(0, -scroll.size.y * 0.5)
	drag.position = touch.position + drag.relative
	get_viewport().push_input(drag)
	var release := InputEventScreenTouch.new()
	release.position = drag.position
	release.pressed = false
	get_viewport().push_input(release)


func _check_phone_menu(ui: GameUi) -> void:
	var scroll := ui._scroll
	var bar := scroll.get_v_scroll_bar()
	assert_eq(bar.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_true(ui._buttons[0].has_focus())
	# 模拟长列表已经排好而自动细条尚未出现的间隙，不能同时丢掉两种提示。
	bar.hide()
	ui._frame_scroll.refresh()
	assert_true(ui._rivet_down._clasp.is_visible_in_tree())
	assert_false(ui._rivet_down.disabled)
	bar.show()
	await wait_process_frames(2)
	assert_false(ui._rivet_down.is_visible_in_tree())
	await _key(KEY_PAGEDOWN)
	assert_gt(scroll.scroll_vertical, 0)
	var focus := get_viewport().gui_get_focus_owner()
	assert_true(focus in ui._buttons and focus != ui._buttons[0])
	if focus != null:
		assert_true(scroll.get_global_rect().grow(1).encloses(focus.get_global_rect()))
	await _key(KEY_PAGEUP)
	assert_eq(scroll.scroll_vertical, 0)
	assert_true(ui._buttons[0].has_focus())
	_swipe(scroll)
	assert_gt(scroll.scroll_vertical, 0)
	assert_true(ui.active)
	await _key(KEY_END)
	assert_almost_eq(bar.value + bar.page, bar.max_value, 1.0)
	assert_eq(ui._buttons[-1].modulate.a, 1.0)
	await _key(KEY_HOME)
	assert_eq(scroll.scroll_vertical, 0)
	assert_true(ui._buttons[0].has_focus())
	for hint: FacilityScrollHint in [ui._rivet_up, ui._rivet_down]:
		assert_false(hint.is_visible_in_tree())
		assert_false(hint._slot.visible or hint._clasp.visible)
		assert_true(hint.disabled)
		assert_eq(hint.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_port_info_scroll_and_reused_menu_host() -> void:
	for config: Array in DEVICES:
		await _device(config)
		HdMenuLayout.anchor = Rect2(1200, 128, 360, 800)
		HdMenuLayout.bottom_align = true
		HdMenuLayout.hide_back = false
		HdMenuLayout.grow_up = false
		HdMenuLayout.row_height = 60.0
		HdMenuLayout.port_title = "情报"
		var ui := GameUi.new()
		add_child(ui)
		ui.text_service = _text
		var skin := Theme.new()
		skin.default_font = FontResolver.new().resolve(_text.locale())
		UiSkin.apply(skin, HdMenuLayout.art)
		ui._root.theme = skin
		ui._list.sort_children.connect(HdMenuLayout.settle.bind(ui))
		# 手机按实拍九项，桌面和平板补到十八项以确保溢出。
		await _open_menu(ui, 9 if UiScale.is_compact() else 18)
		assert_true(ui._scroll.get_v_scroll_bar().is_visible_in_tree())
		assert_eq(ui._rivet_down.is_visible_in_tree(), not UiScale.mobile_layout)
		if UiScale.is_compact():
			await _check_phone_menu(ui)
		ui.submit(Choice.cancel())
		await wait_process_frames(2)
		if UiScale.is_compact():
			# 去掉铜锚布局后，同一个宿主、同一菜单 ID 的普通长列表仍应有铆扣。
			HdMenuLayout.anchor = Rect2()
			HdMenuLayout.bottom_align = false
			await _open_menu(ui, 24)
			assert_true(ui._scroll.get_v_scroll_bar().is_visible_in_tree())
			assert_true(ui._rivet_down._clasp.is_visible_in_tree())
			assert_false(ui._rivet_down.disabled)
			assert_eq(ui._rivet_down.mouse_filter, Control.MOUSE_FILTER_STOP)
			ui.submit(Choice.cancel())
		ui.free()


func test_fps_overlay_only_created_on_mobile_debug_builds() -> void:
	for config: Array in DEVICES:
		await _device(config)
		var platform: PlatformServices = (
			MobilePlatformServices.new() if UiScale.mobile_layout else DesktopPlatformServices.new()
		)
		assert_null(DiagTools._mobile_overlay(platform, false, UiScale.mobile_layout))
		var overlay := DiagTools._mobile_overlay(platform, true, UiScale.mobile_layout)
		if not UiScale.mobile_layout:
			assert_null(overlay)
			continue
		assert_not_null(overlay)
		if overlay == null:
			continue
		add_child(overlay)
		assert_true(overlay._toggle.is_visible_in_tree())
		assert_eq(overlay._toggle.text, "FPS")
		assert_false(overlay._stats.visible)
		assert_false(overlay.is_processing())
		overlay.free()
