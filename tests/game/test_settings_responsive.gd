# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# U1-C：七档真实像素、简繁文案与触控热区。切换局内和标题场景不改变游戏页或外框。
extends HdReleaseTest

const DEVICES: Array[Array] = [
	[2400, 1080, 3.0],
	[3088, 1440, 3.75],
	[1280, 720, 2.25],
	[2560, 1600, 2.5],
	[2048, 1536, 2.0],
	[2184, 1968, 2.75],
	[1920, 1080, 1.0]
]
var _saved: Array
var _text: TextService


func before_each() -> void:
	_saved = [
		UiScale.mobile_layout,
		UiScale.touch_probe,
		UiScale.form_override,
		HdKeyHints.last_device,
		UiSkinHd.locale,
		DisplayLayout._safe_area_source
	]
	await super.before_each()
	_text = TextService.load_from("res://content/text")
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
	UiScale.form_override = -1


func after_each() -> void:
	UiScale.mobile_layout = _saved[0]
	UiScale.touch_probe = _saved[1]
	UiScale.form_override = _saved[2]
	HdKeyHints.last_device = _saved[3]
	var locale: StringName = _saved[4]
	UiSkinHd.set_locale(locale)
	var source: Callable = _saved[5]
	DisplayLayout.set_safe_area_source(source)
	await super.after_each()


func _open(
	spec: Array, locale: StringName, percent: int = 100, inset: Rect2i = Rect2i()
) -> PreferencesPanel:
	var width: int = spec[0]
	var height: int = spec[1]
	var dpi: float = spec[2]
	var pixels := Vector2i(width, height)
	UiScale.mobile_layout = dpi > 1.0
	HdKeyHints.last_device = &"touch" if UiScale.mobile_layout else &"keyboard"
	DisplayLayout.set_safe_area_source(
		func() -> Array:
			return [
				inset if inset.has_area() else Rect2i(Vector2i.ZERO, pixels),
				pixels,
				UiScale.mobile_layout
			]
	)
	await use_size(pixels)
	UiScale.configure(dpi, percent, Vector2(pixels))
	_text.set_locale(locale)
	UiSkinHd.set_locale(locale)
	var panel := PreferencesPanel.new()
	panel.platform = (
		MobilePlatformServices.new() if UiScale.mobile_layout else DesktopPlatformServices.new()
	)
	panel.theme = Theme.new()
	panel.theme.default_font = UiSkinHd.font()
	panel.theme.default_font_size = UiScale.font_size(24)
	UiSkin.apply(panel.theme, ArtResolver.new())
	add_child(panel)
	panel.open(AppSettings.defaults(), _text)
	panel.fit_area(DisplayLayout.control_safe_rect(Vector2(pixels)))
	await wait_process_frames(6)
	return panel


func _check_row(row: Control, hit: float) -> void:
	var area := row.get_global_rect().grow(1)
	var title: Label = row.get_node(^"SettingsRow/Name")
	var detail: Label = row.get_node(^"SettingsRow/Description")
	var value: Control = row.get_node(^"SettingsRow/Value")
	var tag := str(screen, " ", row.name)
	assert_false(TextFit.overflows(title), tag)
	assert_true(area.encloses(title.get_global_rect()), tag)
	assert_true(area.encloses(detail.get_global_rect()), tag)
	assert_lte(title.get_global_rect().end.y, detail.global_position.y, tag)
	if value.get_parent().get_meta(&"stacked", false):
		assert_lte(detail.get_global_rect().end.y, value.global_position.y, tag)
	else:
		assert_lte(detail.get_global_rect().end.x, value.global_position.x, tag)
		assert_lte(row.size.y, 84 * UiScale.ui_unit() * maxf(1, UiScale.user_factor) + 1, tag)
	assert_true(area.encloses(value.get_global_rect()), tag)
	var last := value.global_position.x
	for part: Button in value.find_children("*", "Button", false, false):
		assert_false(TextFit.button_overflows(part), tag + part.text)
		assert_gte(minf(part.size.x, part.size.y), hit - 0.5, tag)
		assert_gte(part.global_position.x, last - 0.5, tag)
		assert_true(area.encloses(part.get_global_rect()), tag)
		last = part.get_global_rect().end.x


func test_seven_viewports_both_locales_and_all_pages() -> void:
	for spec: Array in DEVICES:
		for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
			var panel := await _open(spec, locale)
			var safe := DisplayLayout.control_safe_rect(Vector2(screen))
			var frame := panel.get_global_rect()
			assert_true(safe.encloses(frame), str(screen, frame))
			var expected := Vector2(1200, 738)
			if UiScale.is_compact():
				expected = (
					safe.size
					* Vector2(0.87, 0.875 if safe.size.y / UiScale.device_factor <= 300 else 0.855)
				)
			elif UiScale.mobile_layout:
				expected = (safe.size * Vector2(0.81, 0.8)).min(
					Vector2(860, 512) * UiScale.device_factor
				)
			assert_almost_eq(frame.size, expected, Vector2.ONE, str(screen))
			if UiScale.mobile_layout:
				assert_false(panel._hints.is_visible_in_tree())
			else:
				assert_almost_eq(panel._hints.global_position.y - frame.end.y, 27.0, 1.0)
			assert_null(panel.find_child("ReturnTitle", true, false))
			assert_eq(panel._frame_scroll.rows().size(), 3)
			assert_false(panel._column.has_node(^"SeaSpeed"))
			panel.leave = {"show": true}
			panel.save_source = func() -> SessionSettings: return SessionSettings.new()
			panel.open(AppSettings.defaults(), _text)
			await wait_process_frames(4)
			var hit := 44.0 * UiScale.ui_unit()
			for page: int in 5:
				await RealInput.press(self, panel._tabs[page])
				await wait_process_frames(4)
				assert_eq(panel.page, page)
				assert_eq(panel.get_global_rect(), frame)
				var body := panel._scroll.get_global_rect()
				var hits: Array[Rect2] = [body]
				var buttons: Array = (
					panel._tabs
					+ [
						panel._back,
						panel._restore,
						panel.find_child("HelpFooter", true, false),
						panel.find_child("ReturnTitle", true, false)
					]
				)
				if not UiScale.mobile_layout:
					buttons.append(panel.find_child("QuitGame", true, false))
				for button: Button in buttons:
					var role := (
						&"tab"
						if panel._tabs.has(button)
						else (&"square" if button == panel._back else &"footer")
					)
					var errors := UiGeometry.violations(button, role, safe)
					assert_true(errors.is_empty(), str(screen, button.name, errors))
					var rect := button.get_global_rect()
					assert_true(frame.encloses(rect), str(screen, button.name))
					assert_gte(minf(rect.size.x, rect.size.y), hit - 0.5)
					for prior: Rect2 in hits:
						assert_false(rect.intersects(prior))
					hits.append(rect)
				var rows := panel._frame_scroll.rows()
				assert_eq(panel._scroll.scroll_vertical, 0)
				assert_true(body.grow(1).encloses(rows[0].get_global_rect()))
				var bar := panel._scroll.get_v_scroll_bar()
				if bar.visible:
					assert_true(UiGeometry.pair_errors(rows[0], bar, &"gutter").is_empty())
				if page == 1:
					assert_has(rows, panel._column.get_node(^"MusicPack"))
					assert_true(
						panel._column.get_node(^"MusicVolume/SettingsRow/Value/Track") is HSlider
					)
				if page == 0:
					assert_eq(rows.size(), 3)
					assert_false(panel._column.has_node(^"SeaSpeed"))
				for row: Control in rows:
					_check_row(row, hit)
					if UiScale.is_compact():
						assert_between(
							row.size.y,
							UiScale.ui_unit() * 56 - 1,
							UiScale.ui_unit() * 64 + 1,
							str(screen, row.name)
						)
					else:
						assert_almost_eq(
							row.size.y, UiScale.ui_unit() * 72, 1.0, str(screen, row.name)
						)
				panel._scroll.scroll_vertical = 100000
				await wait_process_frames(3)
				assert_true(body.grow(1).encloses(rows[-1].get_global_rect()))
				assert_eq(rows[-1].modulate.a, 1.0)
			await RealInput.press(self, panel.back_button())
			assert_false(panel.visible)
			panel.free()


func test_short_phone_large_type_and_permitted_quit() -> void:
	var inset := Rect2i(0, 0, 1280, 648)
	var panel := await _open(DEVICES[2], &"zh_Hant", 150, inset)
	# 模拟额外获准退出游戏的触屏平台，验证四个按钮仍能同时显示。
	panel.platform = DesktopPlatformServices.new()
	panel.leave = {"show": true}
	panel.save_source = func() -> SessionSettings: return SessionSettings.new()
	panel.open(AppSettings.defaults(), _text)
	await wait_process_frames(5)
	var frame := panel.get_global_rect()
	assert_almost_eq(frame.size, Vector2(1114, 567), Vector2.ONE)
	for action: String in ["Restore", "HelpFooter", "ReturnTitle", "QuitGame"]:
		var button := panel.find_child(action, true, false) as Button
		assert_true(UiGeometry.violations(button, &"footer", frame).is_empty(), action)
		assert_false(TextFit.button_overflows(button))
	for index: int in 5:
		panel._show_page(index)
		await wait_process_frames(4)
		assert_eq(frame, panel.get_global_rect())
		assert_true(UiGeometry.violations(panel._tabs[index], &"tab", frame).is_empty())
		for row: Control in panel._frame_scroll.rows():
			_check_row(row, 99.0)
			panel._frame_scroll.reveal(row)
			await wait_process_frames(3)
			assert_true(
				panel._scroll.get_global_rect().grow(1).encloses(row.get_global_rect()),
				str(row.name, row.size)
			)
			assert_eq(row.modulate.a, 1.0, str(row.name))
	panel.free()


func test_drag_volume_and_tab_navigation() -> void:
	var panel := await _open(DEVICES[2], &"zh_Hans")
	var event := InputEventKey.new()
	event.keycode = KEY_TAB
	event.pressed = true
	get_viewport().push_input(event)
	await wait_process_frames(4)
	assert_eq(panel.page, 1)
	var value: Control = panel._column.get_node(^"MusicVolume/SettingsRow/Value")
	var hit: Control = value.get_node(^"Hit")
	var start := hit.global_position + hit.size * Vector2(0.2, 0.5)
	await RealInput.move(get_tree(), get_viewport(), start)
	var press := InputEventMouseButton.new()
	press.position = start
	press.button_index = MOUSE_BUTTON_LEFT
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.pressed = true
	get_viewport().push_input(press)
	await wait_process_frames(1)
	var drag := InputEventMouseMotion.new()
	drag.position = start + Vector2(hit.size.x * 0.5, 0)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(drag)
	await wait_process_frames(1)
	var amount: Label = value.get_node(^"Amount")
	assert_eq(amount.text, "70%")
	press.position = drag.position
	press.pressed = false
	press.button_mask = 0
	get_viewport().push_input(press)
	event.shift_pressed = true
	get_viewport().push_input(event)
	await wait_process_frames(2)
	assert_eq(panel.page, 0)
	panel.free()


func test_screen_survey_rows_follow_focus_and_fit_both_locales() -> void:
	var devices := [
		DEVICES[6], [1280, 720, 1.0], DEVICES[3], [2160, 1584, 2.625], DEVICES[0], DEVICES[2]
	]
	for spec: Array in devices:
		for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
			for percent: int in [100, 125, 150]:
				var panel := await _open(spec, locale, percent)
				panel.leave = {"show": true}
				panel.open(AppSettings.defaults(), _text)
				var safe := DisplayLayout.control_safe_rect(Vector2(screen))
				if not UiScale.mobile_layout:
					panel.fit_area(
						Rect2(
							safe.position + UiScale.size(16, 60), safe.size - UiScale.size(32, 76)
						)
					)
				panel._show_page(2)
				await wait_process_frames(5)
				var frame := panel.get_global_rect()
				var body := panel._scroll.get_global_rect()
				assert_true(safe.encloses(frame), str(spec, percent, frame))
				assert_false(body.intersects(panel._restore.get_global_rect()))
				assert_false(body.intersects(panel._back.get_global_rect()))
				var rows := panel._frame_scroll.rows()
				assert_eq(rows[-2].name, &"SeaSurveyFog")
				assert_eq(rows[-1].name, &"SeaChartGrid")
				for row: Control in rows:
					_check_row(row, SettingsRows.hit())
				rows[-3].grab_focus()
				for index: int in [-2, -1]:
					panel._step_rows(1)
					await wait_process_frames(3)
					var row := rows[index] as Button
					assert_true(row.has_focus())
					assert_true(body.grow(1).encloses(row.get_global_rect()), str(spec, percent))
					assert_eq(row.modulate.a, 1.0)
					var selected: int = row.get_meta(&"selected")
					assert_eq(selected, 1 if index == -2 else 0)
				panel.free()
