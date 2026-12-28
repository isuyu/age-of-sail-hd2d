# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# U1-B 旅馆滚轮。走真实视口拾取，按立绘的整张矩形留白，包含透明边。
extends HdReleaseTest

const SCREENS: Array[Array] = [
	[Vector2i(2400, 1080), 3.0, Rect2i(100, 0, 2200, 1020)],
	[Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1320)],
	[Vector2i(1280, 720), 2.25, Rect2i(0, 0, 1280, 648)],
	[Vector2i(2560, 1600), 2.5, Rect2i(0, 0, 2560, 1600)],
	[Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496)],
	[Vector2i(2184, 1968), 2.75, Rect2i(0, 0, 2184, 1968)],
	[Vector2i(1920, 1080), 1.0, Rect2i(0, 0, 1920, 1080)]
]
var _saved: Array
var _ui: GameUi
var _wheel: LodgeRestWheelView
var _answers: Array[Choice] = []


func before_each() -> void:
	_saved = [
		UiScale.touch_probe,
		UiScale.mobile_layout,
		UiScale.form_override,
		HdMenuLayout.art,
		UiSkinHd.locale
	]
	await super.before_each()
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
	HdMenuLayout.art = ArtResolver.new()
	_ui = GameUi.new()
	add_child_autofree(_ui)
	_ui.text_service = TextService.load_from("res://content/text")
	_ui.answered.connect(func(answer: Choice) -> void: _answers.append(answer))
	_answers.clear()


func after_each() -> void:
	if _ui.active:
		_ui.release_for_quit()
	DisplayLayout.reset_safe_area_source()
	UiScale.touch_probe = _saved[0]
	UiScale.mobile_layout = _saved[1]
	UiScale.form_override = _saved[2]
	HdMenuLayout.art = _saved[3]
	var previous: StringName = _saved[4]
	UiSkinHd.set_locale(previous)
	await super.after_each()


func _open(config: Array, tick: int, percent: int = 100, locale: StringName = &"zh_Hans") -> void:
	var pixels: Vector2i = config[0]
	var dpi: float = config[1]
	var safe: Rect2i = config[2]
	UiScale.mobile_layout = dpi > 1.0
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [safe, pixels, UiScale.mobile_layout]
	)
	await use_size(pixels)
	_ui.text_service.set_locale(locale)
	UiSkinHd.set_locale(locale)
	UiScale.configure(dpi, percent, Vector2(pixels))
	UiScale.announce()
	var f := _ui.facility_view
	assert_true(f.open_facility(HdMenuLayout.art, &"lodge", 0, "里斯本", "旅馆", "", 200))
	await wait_process_frames(3)
	_ui.choose(LodgeRestUntilFlow._menu(tick))
	await wait_process_frames(4)
	_wheel = A3Screens.of(_ui).choice.wheel


func _geometry() -> void:
	var paper := _wheel.get_global_rect()
	var safe := DisplayLayout.control_safe_rect(Vector2(screen))
	var unit := UiScale.device_factor if UiScale.mobile_layout else UiScale.viewport_factor
	var compact := UiScale.is_compact()
	assert_lte(paper.size.y, safe.size.y * (0.84 if compact else 0.72) + 1)
	assert_lte(paper.size.x, paper.size.y * (0.94 if compact else 0.78) + 1)
	if not compact:
		assert_lte(paper.size.y, 520 * unit + 1)
	if UiScale.user_factor == 1:
		var band := Vector2(216, 288) if compact else Vector2(320, 384)
		if not UiScale.mobile_layout:
			band = Vector2(340, 380)
		assert_between(paper.size.x / unit, band.x, band.y)
	var f := _ui.facility_view
	assert_true(safe.encloses(paper))
	assert_true(f.clerk.is_visible_in_tree())
	assert_lte(paper.end.x, f.clerk.get_global_rect().position.x)
	assert_gte(paper.position.y, f.hd_bar.get_global_rect().end.y)
	assert_eq(f.dialogue.modulate.a, 0.0)
	assert_false(_ui._panel.visible)
	assert_almost_eq(_wheel.pitch * 5, _wheel.drum.size.y, 0.001)
	assert_lt(paper.size.x, paper.size.y)
	assert_eq(_wheel.find_children("*", "Button", true, false).size(), 2)
	assert_eq(_wheel.find_children("*", "Label", true, false).size(), 3)
	assert_true(_wheel.find_children("*", "TextureRect", true, false).is_empty())
	var close := _wheel.back.get_global_rect()
	assert_eq(close.size.x, close.size.y)
	assert_gt(close.position.x, paper.get_center().x)
	assert_lte(close.end.y, _wheel.drum.get_global_rect().position.y)
	assert_almost_eq(_wheel.drum.get_global_rect().get_center().x, paper.get_center().x, 1.0)
	var well := _wheel.drum.get_theme_stylebox(&"panel") as HdSurface
	assert_almost_eq(well.body.bg_color.a, 0.28, 0.001)
	assert_eq(UiGeometry.violations(_wheel.confirm, &"single", safe), PackedStringArray())
	assert_eq(UiGeometry.violations(_wheel.back, &"square", safe), PackedStringArray())
	assert_false(_wheel.back.accessibility_name.is_empty())
	var face: Rect2 = UiGeometry.rects(_wheel.confirm).face
	assert_between(face.size.x / face.size.y, 3.19, 3.61)
	assert_almost_eq(face.get_center().x, paper.get_center().x, 1.0)
	assert_almost_eq(_wheel.preview.get_global_rect().get_center().x, paper.get_center().x, 1.0)
	if UiScale.mobile_layout:
		assert_gte(_wheel.confirm.size.y, ceilf(48 * unit))
	elif UiScale.user_factor == 1:
		assert_between(face.size.y / unit, 44.0, 46.0)
		assert_eq(_wheel.confirm.get_theme_font_size(&"font_size"), ceili(19 * unit))
	if _wheel.hour == 2:
		assert_true(_wheel.seal.visible)
		assert_eq(UiGeometry.violations(_wheel.seal, &"seal", safe), PackedStringArray())
		assert_eq(_wheel.seal.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		assert_gt(_wheel.seal.get_global_rect().position.x, paper.get_center().x)
	for pair: Array in ParchmentSkin.STATES:
		var key: StringName = pair[0]
		var frame := _wheel.confirm.get_theme_stylebox(key) as HdSurface
		assert_eq(frame.body.draw_center, key != &"focus")
		assert_true(_wheel.back.get_theme_stylebox(key) is HdSurface)
	var hits: Array[Rect2] = [_wheel.drum.get_global_rect(), _wheel.preview.get_global_rect()]
	for button: Button in [_wheel.confirm, _wheel.back]:
		var hit := button.get_global_rect()
		if UiScale.mobile_layout or UiScale.touch_probe.call():
			assert_gte(hit.size.y, ceilf(44 * UiScale.device_factor))
		assert_true(paper.encloses(hit))
		for other: Rect2 in hits:
			assert_false(hit.intersects(other), str(screen, hit, other))
		hits.append(hit)
		assert_lte(button.get_minimum_size().x, hit.size.x)
	for label: Label in _wheel.find_children("*", "Label", true, false):
		assert_true(paper.encloses(label.get_global_rect()))
		for line: String in label.text.split("\n"):
			var font := label.get_theme_font(&"font")
			var px := label.get_theme_font_size(&"font_size")
			assert_lte(
				font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x,
				TextFit.room(label) + 0.5,
				str(screen, line)
			)
		assert_lte(label.get_minimum_size().y, label.size.y)
	assert_false(TextFit.button_overflows(_wheel.confirm))


func _touch(at: Vector2, down: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.position = at
	touch.pressed = down
	get_viewport().push_input(touch)


func test_desktop_touch_window_keeps_hit_and_face_independent() -> void:
	UiScale.touch_probe = func() -> bool: return true
	await _open([Vector2i(1024, 576), 1.0, Rect2i(0, 0, 1024, 576)], 31)
	_wheel._jump(2)
	_geometry()
	assert_gte(_wheel.confirm.size.y, 48.0)
	await RealInput.press(self, _wheel.confirm)
	assert_eq(_answers[-1].value, 2)


func test_locales_and_scale_round_trip() -> void:
	var screens := SCREENS.duplicate()
	for pixels: Vector2i in [
		Vector2i(1280, 720),
		Vector2i(2048, 1536),
		Vector2i(2560, 1440),
		Vector2i(3840, 2160),
		Vector2i(1024, 576)
	]:
		var dpi := 2.25 if pixels.x == 1280 else (2.0 if pixels.x == 2048 else 1.0)
		screens.append([pixels, dpi, Rect2i(Vector2i.ZERO, pixels)])
	for config: Array in screens:
		for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
			await _open(config, 31, 100, locale)
			_wheel._jump(2)
			_geometry()
			var start := _wheel.size
			if config in [SCREENS[1], SCREENS[2], SCREENS[5], SCREENS[6]]:
				for percent: int in [80, 125, 150, 90, 100]:
					var dpi: float = config[1]
					UiScale.configure(dpi, percent, Vector2(screen))
					UiScale.announce()
					await wait_process_frames(4)
					_wheel = A3Screens.of(_ui).choice.wheel
					assert_eq(_wheel.hour, 2)
					_geometry()
				assert_eq(_wheel.size, start)
			_ui.cancel()
			_ui.facility_view.close_facility()


func test_every_screen_tap_drag_snap_and_confirm() -> void:
	await move(Vector2.ZERO)
	for config: Array in SCREENS:
		await _open(config, 71)
		assert_eq(_wheel.hour, 0)
		assert_eq(_wheel.preview.text.replace("\n", " · "), "次日 00:00 醒来 · 共 20 分钟")
		_geometry()
		var center := _wheel.drum.get_global_rect().get_center()
		var step := Vector2.DOWN * _wheel.pitch
		_touch(center + 2 * step, true)
		_touch(center + 2 * step, false)
		assert_eq(_wheel.hour, 2)
		assert_eq(_wheel.preview.text.replace("\n", " · "), "次日 02:00 醒来 · 共 2 小时 20 分钟")
		_geometry()
		_touch(center, true)
		var drag := InputEventScreenDrag.new()
		drag.position = center - 1.25 * step
		drag.relative = -1.25 * step
		get_viewport().push_input(drag)
		assert_almost_eq(_wheel._position, 3.25, 0.01)
		_touch(drag.position, false)
		assert_true(_wheel._snap != null)
		await wait_seconds(0.55)
		assert_gt(_wheel.hour, 3)
		assert_almost_eq(_wheel._position, float(_wheel.hour), 0.001)
		var settled := _wheel.hour
		var count := _answers.size()
		await RealInput.press(self, _wheel.confirm)
		assert_eq(UiGeometry.submit_errors(false, _answers.size() - count), PackedStringArray())
		assert_eq(_answers[-1].value, settled)
		assert_eq(_ui.facility_view.dialogue.modulate.a, 1.0)
		_ui.facility_view.close_facility()


func test_desktop_wheel_click_drag_and_right_click() -> void:
	await _open(SCREENS[-1], 71)
	var center := _wheel.drum.get_global_rect().get_center()
	var step := Vector2.DOWN * _wheel.pitch
	await RealInput.wheel(get_tree(), get_viewport(), center, true)
	assert_eq(_wheel.hour, 23)
	await RealInput.wheel(get_tree(), get_viewport(), center, false)
	assert_eq(_wheel.hour, 0)
	await click(center - 2 * step)
	assert_eq(_wheel.hour, 22)
	await click(center + step)
	assert_eq(_wheel.hour, 23)
	assert_eq(_wheel.preview.text.replace("\n", " · "), "次日 23:00 醒来 · 共 23 小时 20 分钟")
	for down: bool in [true, false]:
		var button := InputEventMouseButton.new()
		button.position = center if down else center + step
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = down
		get_viewport().push_input(button)
		if down:
			await move(center + step)
			assert_eq(_wheel.hour, 22)
			await wait_seconds(0.12)
	await wait_seconds(0.2)
	assert_eq(_wheel.hour, 22)
	await click(center, MOUSE_BUTTON_RIGHT)
	assert_true(_answers[-1].cancelled)


func test_close_frame_and_escape_cancel() -> void:
	await _open(SCREENS[2], 31)
	await RealInput.press(self, _wheel.back)
	assert_eq(_answers.size(), 1)
	assert_true(_answers[-1].cancelled)
	assert_eq(_ui.facility_view.dialogue.modulate.a, 1.0)
	_ui.choose(LodgeRestUntilFlow._menu(31))
	await wait_process_frames(3)
	for down: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.physical_keycode = KEY_ESCAPE
		key.pressed = down
		Input.parse_input_event(key)
		await wait_process_frames(2)
	assert_eq(_answers.size(), 2)
	assert_true(_answers[-1].cancelled)


func _pad(code: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = code
		event.pressed = down
		Input.parse_input_event(event)
		await wait_process_frames(2)


func test_controller_axis_dpad_and_buttons() -> void:
	await _open(SCREENS[0], 71)
	await _pad(JOY_BUTTON_DPAD_UP)
	assert_eq(_wheel.hour, 23)
	for value: float in [0.8, 1.0, 0.0]:
		var axis := InputEventJoypadMotion.new()
		axis.axis = JOY_AXIS_LEFT_Y
		axis.axis_value = value
		Input.parse_input_event(axis)
		await wait_process_frames(2)
	assert_eq(_wheel.hour, 0)
	await _pad(JOY_BUTTON_A)
	assert_eq(_answers[-1].value, 0)
	_ui.choose(LodgeRestUntilFlow._menu(0))
	await wait_process_frames(3)
	await _pad(JOY_BUTTON_B)
	assert_true(_answers[-1].cancelled)
