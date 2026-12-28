# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 手机与平板列表、设置、手势帮助及情报往返。桌面保留铆扣与键鼠设置。
extends HdReleaseTest

const DEVICES: Array[Array] = [
	[3088, 1440, 3.75, 100, 1440],
	[1334, 750, 2.0, 0, 708],
	[1600, 720, 2.0, 48, 720],
	[3040, 1904, 2.75, 0, 1904],
	[2048, 1536, 2.0, 0, 1536],
	[1280, 720, 1.0, 0, 720],
]
var _old: Array
var _safe: Rect2
var _text: TextService
var _clicks: int


func before_each() -> void:
	_old = [
		UiScale.mobile_layout,
		UiScale.form_override,
		UiScale.touch_probe,
		HdMenuLayout.art,
		HdKeyHints.last_device,
		TravelInput.touch_mode,
		HdMenuLayout.bottom_align
	]
	await super.before_each()
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
	HdMenuLayout.art = ArtResolver.new()
	_text = TextService.load_from("res://content/text")


func after_each() -> void:
	UiScale.mobile_layout = _old[0]
	UiScale.form_override = _old[1]
	UiScale.touch_probe = _old[2]
	HdMenuLayout.art = _old[3]
	HdKeyHints.last_device = _old[4]
	TravelInput.touch_mode = _old[5]
	HdMenuLayout.bottom_align = _old[6]
	DisplayLayout.reset_safe_area_source()
	await super.after_each()


func _screen(config: Array) -> void:
	var width: int = config[0]
	var height: int = config[1]
	var bottom: int = config[4]
	var pixels := Vector2i(width, height)
	var left: int = config[3]
	var area := Rect2i(left, 0, pixels.x - left, bottom)
	UiScale.mobile_layout = pixels.x != 1280
	HdKeyHints.last_device = &"touch" if UiScale.mobile_layout else &"mouse"
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [area, pixels, UiScale.mobile_layout]
	)
	await use_size(pixels)
	var factor: float = config[2]
	UiScale.configure(factor, 100, Vector2(pixels))
	_safe = DisplayLayout.control_safe_rect(Vector2(pixels))


func _touch(at: Vector2, pressed: bool) -> void:
	var finger := InputEventScreenTouch.new()
	finger.position = at
	finger.pressed = pressed
	get_viewport().push_input(finger)


func _drag(at: Vector2) -> void:
	var drag := InputEventScreenDrag.new()
	drag.position = at
	get_viewport().push_input(drag)


func test_overflow_tap_and_flick() -> void:
	for config: Array in DEVICES:
		await _screen(config)
		var frame := Control.new()
		add_child(frame)
		frame.position = _safe.position + _safe.size * 0.2
		frame.size = _safe.size * 0.6
		var scroll := ScrollContainer.new()
		frame.add_child(scroll)
		scroll.size = frame.size
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override(&"separation", 0)
		scroll.add_child(column)
		var height: float = UiScale.target()
		_clicks = 0
		for index: int in 32:
			var row := Button.new()
			row.custom_minimum_size.y = height
			row.pressed.connect(func() -> void: _clicks += 1)
			column.add_child(row)
		var controller := FrameScrollController.new()
		frame.add_child(controller)
		controller.bind(scroll, column, frame, HdMenuLayout.art, Callable())
		controller.layout(UiScale.factor, height)
		await wait_process_frames(3)
		var bar := scroll.get_v_scroll_bar()
		assert_gt(bar.max_value, bar.page)
		assert_true(bar.is_visible_in_tree())
		assert_eq(controller.down.visible, not UiScale.is_tablet())
		if UiScale.is_tablet():
			for hint: FacilityScrollHint in [controller.up, controller.down]:
				assert_false(hint.is_visible_in_tree())
				assert_true(hint.disabled)
				assert_eq(hint.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		assert_between(bar.size.x / UiScale.device_factor, 6.0, 8.0)
		assert_eq(bar.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		assert_true(bar.get_theme_stylebox(&"grabber") is StyleBoxFlat)
		assert_lte(column.get_global_rect().end.x, bar.get_global_rect().position.x + 1)
		if UiScale.mobile_layout:
			var at: Vector2 = (column.get_child(2) as Button).get_global_rect().get_center()
			_touch(at, true)
			_drag(at - Vector2(0, scroll.scroll_deadzone * 0.5))
			_touch(at, false)
			assert_eq(_clicks, 1)
			assert_eq(scroll.scroll_vertical, 0)
			_touch(at, true)
			_drag(at - Vector2(0, height * 0.20))
			# 松手仍在原按钮范围内，也必须视为拖动。
			var end := at - Vector2(0, height * 0.40)
			_drag(end)
			_touch(end, false)
			var released: int = scroll.scroll_vertical
			assert_gt(released, 0)
			await wait_process_frames(5)
			assert_gt(scroll.scroll_vertical, released)
			assert_eq(_clicks, 1)
			print(
				"A1 ", screen, " 条宽/松手/滑行 ", bar.size.x, "/", released, "/", scroll.scroll_vertical
			)
			for step: int in 90:
				controller._process(1.0 / 60)
			assert_false(controller._moving)
			assert_eq(scroll.scroll_vertical % int(height), 0)
		else:
			assert_eq(scroll.vertical_scroll_mode, ScrollContainer.SCROLL_MODE_AUTO)
			assert_false(controller._moving)
		frame.free()


func test_settings_rows_and_capacity() -> void:
	for config: Array in DEVICES:
		await _screen(config)
		var panel := PreferencesPanel.new()
		add_child(panel)
		panel.platform = (
			MobilePlatformServices.new() if UiScale.mobile_layout else DesktopPlatformServices.new()
		)
		panel.leave = {"show": true}
		panel.save_source = func() -> SessionSettings: return SessionSettings.new()
		panel.open(AppSettings.defaults(), _text)
		panel.fit_area(_safe)
		panel._show_page(3)
		await wait_process_frames(5)
		for key: String in ["InputBindings", "CityDefaultRun"]:
			var item := panel.find_child(key, true, false) as Button
			assert_eq(
				is_instance_valid(item) and item.is_visible_in_tree(), not UiScale.mobile_layout
			)
		assert_eq(panel._column.has_node(^"TouchMode"), UiScale.mobile_layout)
		assert_true(panel._column.has_node(^"SeaSteering"))
		if UiScale.mobile_layout:
			assert_true(_safe.grow(1).encloses(panel.get_global_rect()))
			# 移动端操作页只有两项。补同规格行至五行，保持长页容量和溢出用例的负载。
			for index: int in 3:
				panel._entry("Extra%d" % index, "preferences.help", "help", panel._close)
			panel.fit_area(_safe)
			panel._show_page(3)
			await wait_process_frames(6)
			var list: Rect2 = panel._scroll.get_global_rect()
			var shown: int = 0
			for row: Control in panel._frame_scroll.rows():
				assert_gte(row.size.y, 44 * UiScale.device_factor)
				if list.grow(1).encloses(row.get_global_rect()) and row.modulate.a == 1:
					shown += 1
			print(
				"A1 ",
				screen,
				" 列表/行高/整行 ",
				list.size,
				"/",
				panel._frame_scroll.rows()[0].size.y,
				"/",
				shown
			)
			if screen.x == 3088:
				assert_gte(shown, 3)
			panel._entry("Overflow", "preferences.help", "help", panel._close)
			panel._show_page(3)
			await wait_process_frames(4)
			assert_true(panel._scroll.get_v_scroll_bar().is_visible_in_tree())
			if UiScale.is_compact():
				for hint: FacilityScrollHint in [panel._frame_scroll.up, panel._frame_scroll.down]:
					assert_false(hint.is_visible_in_tree())
					assert_true(hint.disabled)
					assert_eq(hint.mouse_filter, Control.MOUSE_FILTER_IGNORE)
				assert_almost_eq(panel._scroll.size.x, panel._scroll_panel.size.x, 1.0)
				assert_gte(shown, 3)
				panel._frame_scroll.turn_page(1)
				await wait_process_frames(3)
				assert_gt(panel._scroll.scroll_vertical, 0)
			panel._scroll.scroll_vertical = 100000
			await wait_process_frames(3)
			var last: Button = panel._column.get_node(^"Overflow")
			assert_eq(last.modulate.a, 1.0)
			assert_eq(last.mouse_filter, Control.MOUSE_FILTER_STOP)
		panel.free()


func test_help_touch_reading_progress() -> void:
	for config: Array in DEVICES:
		await _screen(config)
		var help := HdHelpPage.new()
		add_child(help)
		TravelInput.touch_mode = "both"
		help.open(_text, &"modern")
		await wait_process_frames(3)
		if UiScale.mobile_layout:
			assert_eq(help._done.size.x, help._done.size.y)
			if screen.x == 3088:
				assert_lte(help._units[3].y, help._clip.size.y)
			var index: int = 0
			for child: Node in help._keys.get_children():
				var body := child as Label
				if body == null or body.autowrap_mode != TextServer.AUTOWRAP_WORD_SMART:
					continue
				index += 1
				help._clip.ensure_control_visible(body)
				assert_true(
					help._clip.get_global_rect().encloses(body.get_global_rect()), body.text
				)
				assert_eq(body.get_visible_line_count(), body.get_line_count())
				assert_false(body.text.contains("双击"))
			assert_eq(index, 4)
		help.turn_page(ModernHelp.PAGES.find("licenses"))
		await wait_process_frames(3)
		assert_true(help._progress.is_visible_in_tree())
		assert_false(help._progress.get_global_rect().intersects(help._body.get_global_rect()))
		help._page_scroll(1)
		assert_gt(help._progress.value, 0.0)
		help.free()
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		_text.set_locale(locale)
		for key: String in ["travel_both", "travel_body"]:
			var line := _text.plain(TextRef.ui("help." + key + ".touch"))
			for term: String in ["双击", "雙擊", "兩下", "两次", "兩次"]:
				assert_false(line.contains(term), line)


func _choose(ui: GameUi, menu: MenuSpec, answers: Array[Choice]) -> void:
	answers.append(await ui.choose(menu))


func _open_people(ui: GameUi, menu: MenuSpec, answers: Array[Choice]) -> void:
	var root := MenuSpec.make(
		&"fleet.information", [MenuOption.make(2, TextRef.ui("choice.people"))]
	)
	_choose(ui, root, answers)
	ui.submit(Choice.answer(2))
	answers.clear()
	_choose(ui, menu, answers)
	await wait_process_frames(4)


func test_single_person_round_trip_and_card_position() -> void:
	for config: Array in DEVICES:
		await _screen(config)
		var ui := GameUi.new()
		add_child(ui)
		ui.text_service = _text
		var answers: Array[Choice] = []
		var name_ref := TextRef.ui("fleet.ship", ["若昂"])
		var roster := MenuSpec.make(InfoDossierView.PEOPLE, [MenuOption.make(17, name_ref)])
		var choice := A3Screens.of(ui).choice
		await _open_people(ui, roster, answers)
		assert_false(choice.visible)
		assert_eq(answers.size(), 1)
		if not answers.is_empty():
			assert_eq(answers[0].value, 17)
		for id: StringName in [InfoDossierView.PERSON, InfoDossierView.SHIP]:
			var detail := InfoPanelSpec.new()
			detail.id = id
			detail.title = name_ref
			_choose(ui, detail, answers)
			await wait_process_frames(3)
			var board := ui.info_dossier._board
			var paper := (board.get_child(0) as Panel).get_global_rect()
			var difference: float = absf(
				paper.position.x - _safe.position.x - (_safe.end.x - paper.end.x)
			)
			assert_true(_safe.encloses(paper))
			assert_lte(difference, 4.0)
			assert_true(ui.info_dossier._veil.is_visible_in_tree())
			print("A1 ", screen, " ", id, " 边距差 ", difference)
			await RealInput.press(self, board.get_node(^"Back") as Button)
			assert_false(ui.active)
			if id == InfoDossierView.PERSON:
				answers.clear()
				roster.initial_focus = 17
				_choose(ui, roster, answers)
				await wait_process_frames(4)
				assert_false(ui.active or choice.visible)
				assert_eq(answers.size(), 1)
				if not answers.is_empty():
					assert_true(answers[0].cancelled)
		roster.options.append(MenuOption.make(23, name_ref))
		HdMenuLayout.bottom_align = true
		await _open_people(ui, roster, answers)
		assert_true(choice.visible and ui.active)
		if UiScale.mobile_layout:
			assert_true(ui.info_dossier._choice_veil.is_visible_in_tree())
			assert_almost_eq(
				choice._panel.get_global_rect().get_center(), _safe.get_center(), Vector2.ONE * 2
			)
		ui.cancel()
		ui.free()
