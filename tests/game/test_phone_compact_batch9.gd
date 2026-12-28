# 验收：ACC-X-DEVICE、ACC-X-PORTABLE、ACC-M13-HELP
# S22 Ultra 实拍回归：详情卡内置返回、操作页整行翻页、退出问句全视口暗幕。
extends HdReleaseTest

const Devices = preload("res://tests/game/test_phone_compact_batch8.gd")
var _old: Array
var _safe: Rect2
var _text: TextService


func before_each() -> void:
	_old = [
		UiScale.mobile_layout,
		UiScale.form_override,
		UiScale.touch_probe,
		HdMenuLayout.art,
		HdKeyHints.last_device,
		TravelInput.touch_mode
	]
	await super.before_each()
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return true
	HdMenuLayout.art = ArtResolver.new()
	_text = TextService.load_from("res://content/text")


func after_each() -> void:
	UiScale.mobile_layout = _old[0]
	UiScale.form_override = _old[1]
	UiScale.touch_probe = _old[2]
	HdMenuLayout.art = _old[3]
	HdKeyHints.last_device = _old[4]
	TravelInput.touch_mode = _old[5]
	DisplayLayout.reset_safe_area_source()
	await super.after_each()


func _screen(config: Array) -> void:
	var width: int = config[0]
	var height: int = config[1]
	var pixels: Vector2i = Vector2i(width, height)
	var device: float = config[2]
	var inset: Rect2i = config[3]
	UiScale.mobile_layout = device > 1
	HdKeyHints.last_device = &"touch" if UiScale.mobile_layout else &"mouse"
	DisplayLayout.set_safe_area_source(func() -> Array: return [inset, pixels, true])
	await use_size(pixels)
	UiScale.configure(device, 100, Vector2(pixels))
	_safe = DisplayLayout.control_safe_rect(Vector2(pixels))
	var bottom: int = config[4]
	assert_eq(roundi(_safe.end.y), bottom)


func _hit(control: Control) -> Rect2:
	var rect: Rect2 = control.get_global_rect()
	assert_true(control.is_visible_in_tree())
	assert_true(_safe.encloses(rect), str(rect))
	assert_gte(minf(rect.size.x, rect.size.y), UiScale.target() - 0.01, str(rect))
	return rect


func test_person_and_ship_have_one_touch_back_and_keep_device_hints() -> void:
	for config: Array in Devices.PHONES + Devices.LARGE:
		await _screen(config)
		var ui: GameUi = GameUi.new()
		add_child(ui)
		ui.text_service = _text
		for id: StringName in [InfoDossierView.PERSON, InfoDossierView.SHIP]:
			var spec: InfoPanelSpec = InfoPanelSpec.new()
			spec.id = id
			spec.title = TextRef.ui("common.yes")
			spec.can_switch = true
			var ask: Callable = func() -> void: await ui.choose(spec)
			ask.call()
			await wait_process_frames(4)
			assert_true(ui.active and ui._cancel)
			var board: Control = ui.info_dossier._board
			var hints: HdKeyHints = board.get_node("KeyHints")
			var paper: Rect2 = (board.get_child(0) as Panel).get_global_rect()
			var buttons: Array[Node] = board.find_children("*", "Button", true, false)
			assert_eq(buttons.size(), 1)
			var back: Button = buttons[0] as Button
			assert_eq(back.accessibility_name, ui.label(TextRef.ui("common.back")))
			assert_true(_safe.encloses(paper))
			if UiScale.mobile_layout:
				assert_true(paper.encloses(_hit(back)))
				_touch_only(hints)
			else:
				assert_eq(str(hints.items()[-1][0]), "mouse_right")
				hints._input(InputEventKey.new())
				assert_eq(str(hints.items()[1][0]), "enter")
			if UiScale.is_compact():
				_card_margins(paper)
			hints._input(InputEventJoypadButton.new())
			await wait_process_frames(2)
			assert_true(hints.is_visible_in_tree())
			assert_eq(hints.items().size(), 3)
			assert_eq(str(hints.items()[-1][0]), "b")
			if UiScale.is_compact():
				assert_false(paper.intersects(hints.get_global_rect()))
			hints._input(InputEventScreenTouch.new())
			await wait_process_frames(2)
			if UiScale.mobile_layout:
				_touch_only(hints)
			else:
				assert_eq(hints.device, &"mouse")
			ui.submit(Choice.cancel())
			await wait_process_frames(2)
		ui.free()


func _touch_only(hints: HdKeyHints) -> void:
	assert_eq(hints.device, &"touch")
	assert_true(hints.items().is_empty())
	assert_false(hints.visible)
	assert_null(hints.find_child("Back", true, false))


func _card_margins(paper: Rect2) -> void:
	var slot: float = PreferenceGear.slot_width()
	var gear: Rect2 = Rect2(_safe.end.x - slot, _safe.position.y, slot, PreferenceGear.bottom())
	assert_false(gear.intersects(paper))
	assert_gt(paper.position.y, _safe.position.y + GameHud.TOP_BAR.end.y * UiScale.factor / 1.5)
	var margin: Vector2 = (_safe.end - paper.end) / _safe.size
	assert_gte(margin.x, 0.05)
	assert_gte(margin.y, 0.07)
	print("B9 ", screen, " 卡片右/下留白 ", margin, " 触点 ", UiScale.target())


## ACC-M13-HELP-C01
func test_touch_rows_wrap_and_page_as_complete_tasks() -> void:
	for config: Array in Devices.PHONES + Devices.LARGE:
		await _screen(config)
		var help: HdHelpPage = HdHelpPage.new()
		add_child(help)
		TravelInput.touch_mode = "both"
		help.open(_text, &"modern")
		await wait_process_frames(3)
		if UiScale.mobile_layout:
			for mode: String in ["both", "stick", "tap"]:
				TravelInput.touch_mode = mode
				help.turn_page(0)
				await wait_process_frames(2)
				_check_rows(help, mode)
		else:
			help.set_device(&"touch")
			assert_eq(help.device, &"mouse")
			assert_eq(help._clip.size.x, help._paper.size.x - 2 * UiScale.ui_px(20))
			assert_eq(help._device_tabs.size(), 3)
		if UiScale.is_compact():
			for index: int in range(1, ModernHelp.PAGES.size()):
				help.turn_page(1)
				await wait_process_frames(2)
				if help._progress.visible:
					_check_bar(help, help._body_clip)
					help._page_scroll(1)
					_check_bar(help, help._body_clip)
		help.free()


func _check_rows(help: HdHelpPage, mode: String) -> void:
	var expected: Array[String] = ["menu_body", "travel_body", "city_body", "number_body"]
	if mode != "tap":
		expected[1] = "travel_" + mode
	var row: int = 0
	for node: Node in help._keys.get_children():
		var body: Label = node as Label
		if body == null or body.autowrap_mode != TextServer.AUTOWRAP_WORD_SMART:
			continue
		assert_eq(body.text, _text.plain(TextRef.ui("help." + expected[row] + ".touch")))
		assert_lte(body.get_rect().end.x, help._clip.size.x - 27 * help._k, body.text)
		assert_eq(body.get_visible_line_count(), body.get_line_count(), body.text)
		assert_gte(body.size.y, body.get_minimum_size().y, body.text)
		help._clip.ensure_control_visible(body)
		assert_true(help._clip.get_global_rect().encloses(body.get_global_rect()), body.text)
		if help._progress.visible:
			_check_bar(help, help._clip)
		row += 1
	assert_eq(row, 4)
	if help._progress.visible:
		help._progress.value = help._progress.max_value
		var end := help._progress.value
		help._page_scroll(-1)
		assert_lt(help._progress.value, end)


func _check_bar(help: HdHelpPage, clip: Control) -> void:
	var content: Control = help._keys if clip == help._clip else help._body
	assert_eq(UiGeometry.pair_errors(content, help._progress, &"gutter"), PackedStringArray())
	assert_false(help._progress.get_global_rect().intersects(help._done.get_global_rect()))
	for tab: Button in help._tabs:
		assert_false(tab.get_global_rect().intersects(clip.get_global_rect()))


func test_quit_veil_covers_viewport_and_releases_with_prompt() -> void:
	for config: Array in Devices.PHONES + Devices.LARGE:
		UiScale.configure(1, 100, Vector2(3040, 1904))
		var prompt: QuitPrompt = QuitPrompt.new()
		add_child(prompt)
		await _screen(config)
		prompt.open(_text)
		prompt.fit_area(_safe)
		await wait_process_frames(3)
		var blocker: Control = prompt._blocker
		assert_eq(blocker.get_global_rect(), get_viewport().get_visible_rect())
		assert_eq(blocker.mouse_filter, Control.MOUSE_FILTER_STOP)
		assert_eq(blocker.top_level, prompt.top_level)
		assert_lt(blocker.get_index(), prompt.get_index())
		assert_false(_hit(prompt.yes_button()).intersects(_hit(prompt.no_button())))
		if screen.x == 3040:
			assert_eq(prompt.no_button().size.y, 121.0)
		var veil: ColorRect = blocker.get_node_or_null(^"Veil") as ColorRect
		if not UiScale.is_tablet():
			assert_not_null(veil)
			assert_eq(veil.get_global_rect(), get_viewport().get_visible_rect())
			assert_eq(veil.color, Color(0, 0, 0, 0.5))
			assert_eq(veil.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		else:
			assert_null(veil)
		await click(Vector2(8, 8), MOUSE_BUTTON_RIGHT)
		assert_false(prompt.visible)
		assert_false(blocker.is_visible_in_tree())
		prompt.open(_text)
		assert_same(prompt._blocker, blocker)
		if veil != null:
			assert_true(veil.is_visible_in_tree())
			assert_eq(blocker.get_child_count(), 1)
		prompt.free()
		await wait_process_frames(2)
		assert_false(is_instance_valid(blocker))
		assert_false(is_instance_valid(veil))
