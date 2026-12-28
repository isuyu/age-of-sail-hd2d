# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 酒馆和独立水手分配页都按真实控件检查，比例回刷、数盘与确认经视口输入。
extends HdReleaseTest

var _touch: Callable
var _mobile: bool
var _form: int
var _device: StringName
var _art: ArtResolver
var _host: GameUi
var _view: CrewAssignView
var _answers: Array[Choice] = []


func before_each() -> void:
	_touch = UiScale.touch_probe
	_mobile = UiScale.mobile_layout
	_form = UiScale.form_override
	_art = HdMenuLayout.art
	_device = HdKeyHints.last_device
	await super.before_each()
	UiScale.touch_probe = func() -> bool: return true
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	HdKeyHints.last_device = &"touch"
	HdMenuLayout.art = ArtResolver.new()
	_host = GameUi.new()
	add_child_autofree(_host)
	_host.text_service = TextService.load_from("res://content/text")
	_view = _host.crew_assign
	_answers.clear()


func after_each() -> void:
	if _host.active:
		_host.release_for_quit()
	DisplayLayout.reset_safe_area_source()
	HdMenuLayout.art = _art
	HdKeyHints.last_device = _device
	UiScale.touch_probe = _touch
	UiScale.mobile_layout = _mobile
	UiScale.form_override = _form
	await super.after_each()


func _spec() -> CrewAssignSpec:
	var spec: CrewAssignSpec = CrewAssignSpec.make_assign(TextRef.ui("fleet.ship", ["圣玛丽亚孔塞桑号"]))
	spec.captain = TextRef.ui("fleet.ship", ["船长：若昂・法雷尔"])
	spec.ship_type = 10
	spec.ship_type_name = TextRef.ui("fleet.ship", ["西班牙大帆船"])
	spec.ship_uid = 18
	spec.capacity = 500
	spec.required = 45
	spec.current = 20
	spec.pool = 260
	spec.maximum = 280
	spec.ratios.assign([50, 25, 25])
	return spec


func _open(spec: CrewAssignSpec) -> void:
	var select: Callable = func() -> void:
		var answer: Choice = await _host.choose(spec)
		_answers.append(answer)
	select.call()
	await wait_process_frames(3)
	assert_true(_view.visible)


func _screen(pixels: Vector2i, device: float, inset: Rect2i) -> void:
	DisplayLayout.set_safe_area_source(func() -> Array: return [inset, pixels, true])
	await use_size(pixels)
	for percent: int in [80, 100, 150]:
		UiScale.configure(device, percent, Vector2(pixels))
		var room: Rect2 = DisplayLayout.control_safe_rect(Vector2(pixels))
		for pub: bool in [false, true]:
			if pub:
				assert_true(
					_host.facility_view.open_facility(
						HdMenuLayout.art, &"pub", 0, "里斯本", "酒馆", "1522", 1000
					)
				)
			await _open(_spec())
			_geometry(room, pub, 10)
			await RealInput.press(self, _view._mobile._entry)
			_geometry(room, pub, 12)
			await RealInput.press(self, _view.stack.top().close_button)
			assert_eq(_view.stack.depth(), 1)
			_host.cancel()
			await wait_process_frames(1)
			if pub:
				_host.facility_view.close_facility()


func _geometry(safe: Rect2, pub: bool, controls: int) -> void:
	var card := _view.stack.top()
	var panel := card.get_global_rect()
	var tag: String = "%s %s%% 酒馆=%s %s" % [screen, UiScale.user_factor * 100, pub, card.name]
	assert_true(safe.encloses(panel), "%s %s %s" % [tag, safe, panel])
	var room := _view.stack._area(card)
	assert_almost_eq(panel.get_center().x, room.get_center().x, 1.0)
	assert_true(room.grow(1).encloses(panel), "%s %s %s" % [tag, room, panel])
	assert_false(_view._hints.visible)
	if pub:
		assert_eq(_host.facility_view.dialogue.modulate.a, 0.0)
	if is_equal_approx(UiScale.user_factor, 1.0):
		assert_false(card.scroll.get_v_scroll_bar().visible, tag)
		assert_true(card.subtitle.visible)
	var hits: Array[Rect2] = []
	var labels: Array[Rect2] = []
	for node: Node in card.find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree():
			continue
		var rect := control.get_global_rect()
		var note := "%s %s %s" % [tag, control.name, rect]
		if node is Label:
			var label := node as Label
			assert_false(TextFit.overflows(label), "%s %s" % [note, label.text])
			assert_gte(
				label.get_theme_font_size(&"font_size"), ceili(12 * UiScale.device_factor), note
			)
			assert_true(panel.encloses(rect), note)
			for other: Rect2 in labels:
				assert_false(rect.grow(-1).intersects(other), "%s 与 %s" % [note, other])
			labels.append(rect)
		if not (node is Button or node is SpinBox or node is HSlider):
			continue
		assert_true(panel.encloses(rect), note)
		assert_gte(minf(rect.size.x, rect.size.y), 44 * UiScale.device_factor, note)
		for hit: Rect2 in hits:
			assert_false(rect.intersects(hit), "%s 与 %s" % [note, hit])
		hits.append(rect)
	assert_eq(hits.size(), controls)
	var primary := card.initial_focus
	var face: Rect2 = UiGeometry.rects(primary).face
	var ratio := face.size.x / face.size.y
	assert_between(ratio, 2.8, 3.6, tag)


func test_tablet_spacing() -> void:
	await _screen(Vector2i(2160, 1584), 269.0 / 160, Rect2i(0, 0, 2160, 1584))
	await _screen(Vector2i(2560, 1600), 2.5, Rect2i(0, 0, 2560, 1600))
	await _screen(Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496))
	await _screen(Vector2i(2160, 1440), 2.0, Rect2i(54, 0, 2106, 1392))
	await _screen(Vector2i(2360, 1640), 2.0, Rect2i(0, 0, 2360, 1600))
	await _screen(Vector2i(3040, 1904), 2.75, Rect2i(0, 0, 3040, 1904))


func test_phone_spacing() -> void:
	await _screen(Vector2i(1280, 720), 2.25, Rect2i(0, 0, 1280, 648))
	await _screen(Vector2i(2400, 1080), 3.0, Rect2i(0, 0, 2400, 984))
	await _screen(Vector2i(2556, 1179), 3.0, Rect2i(177, 0, 2202, 1116))
	await _screen(Vector2i(2868, 1320), 3.0, Rect2i(186, 0, 2496, 1257))
	await _screen(Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1320))


func _pad_key(pad: Window, caption: String) -> void:
	for node: Node in pad.find_children("*", "Button", true, false):
		var key: Button = node as Button
		if key.text == caption:
			assert_false(key.disabled, caption)
			await click(Vector2(pad.position) + key.get_global_rect().get_center())
			return
	fail_test("找不到数字键盘按钮 " + caption)


func test_touch_ratio_slider_reopen_and_accept() -> void:
	await use_size(Vector2i(2400, 1080))
	UiScale.configure(3.0, 100, Vector2(screen))
	var spec: CrewAssignSpec = _spec()
	await _open(spec)
	await RealInput.press(self, _view._mobile._steps[2])
	assert_eq(_view.total(), 21)
	await RealInput.press(self, _view._mobile._steps[1])
	assert_eq(_view.total(), 20)
	var track: Rect2 = _view._mobile._gauge.get_global_rect()
	await click(track.get_center())
	assert_almost_eq(float(_view.total()), 250.0, 1.0)
	await click(track.position + track.size * Vector2(0.95, 0.5))
	assert_eq(_view.total(), spec.maximum)
	assert_true(_view._mobile._steps[2].disabled)
	await click_control(_view._people)
	await wait_process_frames(2)
	var pad: Window = get_tree().get_first_node_in_group(&"touch_number_pad") as Window
	assert_not_null(pad)
	if pad == null:
		return
	await _pad_key(pad, "8")
	await _pad_key(pad, "3")
	await _pad_key(pad, _host.label(TextRef.ui("common.confirm")))
	await wait_process_frames(2)
	assert_eq(_view.total(), 83)
	await RealInput.press(self, _view._mobile._entry)
	for i: int in CrewAssignSpec.ROWS:
		for direction: int in [-1, 1]:
			var key := _view._mobile._plus[i] if direction > 0 else _view._mobile._minus[i]
			await RealInput.press(self, key)
			assert_false(_answers.is_empty())
			if _answers.is_empty():
				return
			assert_eq(_answers[-1].value, CrewAssignSpec.ratio_answer(i, direction))
			await _open(spec)
			assert_eq(_view.total(), 83)
			assert_eq(_view.selected_row(), i + 1)
	for i: int in CrewAssignSpec.ROWS:
		var slider: HSlider = _view._mobile.sliders[i]
		var rect: Rect2 = slider.get_global_rect()
		await click(rect.position + rect.size * Vector2(0.72, 0.5))
		assert_false(_host.active)
		if _host.active:
			return
		var change: Array[int] = CrewAssignSpec.ratio_set_of(_answers[-1].value)
		assert_eq(change.size(), 2)
		if change.size() == 2:
			assert_eq(change[0], i)
			assert_gt(change[1], 60)
			spec.ratios = CrewRules.preview_set_ratio(spec.ratios, i, change[1])
		await _open(spec)
		assert_eq(_view.total(), 83)
	await RealInput.press(self, _view.stack.top().initial_focus as Button)
	await RealInput.press(self, _view._confirm)
	assert_eq(_answers[-1].value, 83)


func test_touch_number_pad_controller_and_cancel() -> void:
	await use_size(Vector2i(2048, 1536))
	UiScale.configure(2, 100, Vector2(screen))
	await _open(_spec())
	await RealInput.press(self, _view._mobile._steps[3])
	assert_eq(_view.total(), 30)
	await RealInput.press(self, _view._mobile._steps[0])
	assert_eq(_view.total(), 20)
	await RealInput.press(self, _view._mobile._steps[4])
	assert_eq(_view.total(), 280)
	await click_control(_view._people)
	await wait_process_frames(2)
	var pad: Window = get_tree().get_first_node_in_group(&"touch_number_pad") as Window
	assert_not_null(pad)
	if is_instance_valid(pad):
		pad.hide()
		await wait_process_frames(2)
	assert_true(_host.active)
	await RealInput.press(self, _view.stack.top().close_button)
	assert_true(_answers[-1].cancelled)


func test_controller_keyboard_touch_handoff() -> void:
	await use_size(Vector2i(1280, 720))
	UiScale.configure(2.25, 100, Vector2(screen))
	await _open(_spec())
	for direction: JoyButton in [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_UP]:
		for down: bool in [true, false]:
			var button: InputEventJoypadButton = InputEventJoypadButton.new()
			button.button_index = direction
			button.pressed = down
			get_viewport().push_input(button)
			await wait_process_frames(1)
		assert_eq(_view.selected_row(), 1 if direction == JOY_BUTTON_DPAD_DOWN else 0)
		assert_eq(_view.stack.depth(), 2 if direction == JOY_BUTTON_DPAD_DOWN else 1)
	for code: Key in [KEY_8, KEY_3]:
		for down: bool in [true, false]:
			var key: InputEventKey = InputEventKey.new()
			key.keycode = code
			key.unicode = code if down else 0
			key.pressed = down
			get_viewport().push_input(key)
			await wait_process_frames(1)
	assert_eq(_view.total(), 83)
	assert_false(_view._hints.visible)
	await RealInput.press(self, _view._mobile._steps[2])
	assert_eq(_view.total(), 84)
	await RealInput.press(self, _view._confirm)
	assert_eq(_answers[-1].value, 84)
