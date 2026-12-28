# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 酒馆用真实留骰循环刷新标志，检查一次抬手只作答一次以及桌面骰面直点。
extends HdReleaseTest

var _saved: Array
var _host: GameUi
var _table: GambleTable
var _view: DiceHoldView
var _answers: Array[Choice] = []
var _flags: Array[int] = []
var _ctx: FlowContext


func before_each() -> void:
	_saved = [
		UiScale.touch_probe,
		UiScale.mobile_layout,
		UiScale.form_override,
		HdMenuLayout.art,
		HdKeyHints.last_device
	]
	await super.before_each()
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return true
	HdKeyHints.last_device = &"touch"
	HdMenuLayout.art = ArtResolver.new()
	_host = GameUi.new()
	add_child_autofree(_host)
	_host.text_service = TextService.load_from("res://content/text")
	_host.reference_resolver = ModernUiRefs.resolve.bind(null, null)
	_host.answered.connect(func(answer: Choice) -> void: _answers.append(answer))
	_answers.clear()
	var skin := Theme.new()
	skin.default_font = FontResolver.new().resolve(_host.text_service.locale())
	_host._root.theme = skin
	_host._list.sort_children.connect(HdMenuLayout.settle.bind(_host))
	var state := GameState.new()
	state.rng = RngSet.new()
	state.rng.main = GameRng.create_main(0)
	_ctx = FlowContext.new(state, null, GameInteraction.new(_host, null), EventBus.new(), null)
	_table = _host.facility_view.gamble
	_view = A3Screens.of(_host).dice_hold
	_table.labeler = _host.label


func after_each() -> void:
	if _host.active:
		_host.cancel()
	DisplayLayout.reset_safe_area_source()
	UiScale.touch_probe = _saved[0]
	UiScale.mobile_layout = _saved[1]
	UiScale.form_override = _saved[2]
	HdMenuLayout.art = _saved[3]
	HdKeyHints.last_device = _saved[4]
	await super.after_each()


func _open() -> void:
	var facility := _host.facility_view
	assert_true(facility.open_facility(HdMenuLayout.art, &"pub", 0, "里斯本", "酒馆", "1522", 1000))
	_table.observe(TextRef.ui("pub.dice.bet_prompt", [0]))
	for role: int in 3:
		_table.observe(TextRef.ui("pub.dice.hand", [role, [0, 1, 3, 3, 5], [2, 0, 0, 0, 0], 500]))
	_flags = [2, 0, 0, 0, 0]
	DiceHandFlow.hold(_ctx, _flags)
	await wait_process_frames(4)


func _finger(at: Vector2, down: bool, canceled: bool = false, id: int = 0) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = at
	event.pressed = down
	event.canceled = canceled
	get_viewport().push_input(event, true)


func _echo(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.device = InputEvent.DEVICE_ID_EMULATION
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.pressed = down
	get_viewport().push_input(event, true)


func test_touch_toggle_locked_drag_cancel_and_reroll() -> void:
	UiScale.configure(2.25, 150, Vector2(screen))
	await _open()
	assert_false(_host._panel.visible)
	assert_true(_host._buttons.is_empty())
	assert_true(_view.buttons[0].disabled)
	var point := _view.buttons[2].get_global_rect().get_center()
	await move(point)
	for idle: Vector2 in [
		_view.buttons[0].get_global_rect().get_center(),
		_table.hold_rows[0].get_center(),
		Vector2(5, 5)
	]:
		_finger(idle, true)
		_finger(idle, false)
	_finger(point, true)
	_finger(point, false, true)
	_finger(point, true)
	var drag := InputEventScreenDrag.new()
	drag.position = _view.buttons[3].get_global_rect().get_center()
	get_viewport().push_input(drag, true)
	_finger(point, false)
	_finger(point, true)
	_finger(point, true, false, 1)
	_finger(point, false, false, 1)
	_finger(point, false)
	assert_true(_answers.is_empty())
	for i: int in 2:
		_echo(point, true)
		_finger(point, true)
		assert_eq(_answers.size(), i)
		_finger(point, false)
		_echo(point, false)
		await wait_process_frames(2)
		assert_eq(_answers.size(), i + 1)
		assert_eq(_answers[-1].value, 2)
		assert_eq(_flags[2], 1 - i)
		var displayed: Array[int] = _table.dice_rows[2][1]
		assert_eq(displayed, _flags)
		assert_true(_view.visible)
		assert_null(_host.facility_view.get_node_or_null(HdNumberGhost.NAME))
	await RealInput.press(self, _view.buttons[4])
	await RealInput.press(self, _view.buttons[5])
	assert_eq(_answers.size(), 4)
	assert_eq(_answers[-1].value, 5)
	assert_false(_answers[-1].cancelled)
	assert_eq(_flags, [2, 0, 0, 0, 2] as Array[int])
	assert_false(_host.active)
	assert_false(_view.visible)
	assert_true(_table.hold_rows.is_empty())


func _action(key: StringName) -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = key
		event.pressed = down
		Input.parse_input_event(event)
		await wait_process_frames(2)


func test_navigation_skips_locked_dice_and_back_keeps_pending_flags() -> void:
	await _open()
	await _action(&"app_right")
	await _action(&"app_confirm")
	assert_eq(_answers.size(), 1)
	assert_eq(_answers[0].value, 2)
	assert_eq(_flags[2], 1)
	await RealInput.press(self, _view.buttons[6])
	assert_eq(_answers.size(), 2)
	assert_true(_answers[-1].cancelled)
	assert_eq(_flags, [2, 0, 2, 0, 0] as Array[int])
	assert_false(_view.visible)


func test_desktop_clicks_dice_and_cancels() -> void:
	UiScale.mobile_layout = false
	UiScale.touch_probe = func() -> bool: return false
	get_viewport().push_input(InputEventKey.new(), true)
	await _open()
	assert_true(_view.visible)
	assert_true(_host._buttons.is_empty())
	assert_true(_view.buttons[0].disabled)
	assert_true(_view.buttons[1].has_focus())
	assert_eq(_table.hold_buttons[1], _view.buttons[1])
	for state: StringName in [&"focus", &"hover", &"hover_pressed"]:
		assert_true(_view.buttons[1].get_theme_stylebox(state) is StyleBoxEmpty)
	assert_gt(_view.buttons[5].position.y, _table.hold_rows[2].end.y)
	assert_eq(_view.buttons[5].position.y, _view.buttons[6].position.y)
	await RealInput.press(self, _view.buttons[1])
	assert_eq(_flags[1], 1)
	await _action(&"app_right")
	await _action(&"app_confirm")
	assert_eq(_flags[2], 1)
	await _action(&"app_cancel")
	assert_eq(_answers.size(), 3)
	assert_true(_answers[-1].cancelled)


func _check(pixels: Vector2i, device: float, safe: Rect2i) -> void:
	DisplayLayout.set_safe_area_source(func() -> Array: return [safe, pixels, true])
	await use_size(pixels)
	UiScale.configure(device, 100, Vector2(pixels))
	await _open()
	for percent: int in [80, 100, 125, 150]:
		UiScale.configure(device, percent, Vector2(pixels))
		_host._layout()
		UiScale.announce()
		await wait_process_frames(3)
		var area := DisplayLayout.control_safe_rect(Vector2(pixels))
		var pad := area.size * 0.055
		var limit := Rect2(area.position + pad, area.size - pad * 2)
		var hits: Array[Rect2] = [_table.plaque_rect()]
		assert_true(limit.encloses(hits[0]))
		assert_eq(_view.buttons.size(), 7)
		assert_false(_host.facility_view.key_hints._needs_touch_back())
		var roll := _view.buttons[5].get_global_rect()
		var back := _view.buttons[6].get_global_rect()
		var player := _table.hold_rows[2]
		if UiScale.is_tablet():
			assert_gt(roll.position.y, player.end.y)
			assert_eq(roll.position.y, back.position.y)
		else:
			assert_lt(back.end.y, player.position.y)
			assert_gt(roll.position.x, player.end.x)
			assert_almost_eq(roll.get_center().y, player.get_center().y, 1.0)
		for button: Button in _view.buttons:
			var rect := button.get_global_rect()
			assert_true(button.is_visible_in_tree())
			assert_true(limit.encloses(rect), str(limit, rect))
			assert_gte(minf(rect.size.x, rect.size.y), ceilf(48 * device))
			if button.text.is_empty():
				assert_true(_table.hold_rows[2].encloses(rect))
				for state: StringName in [&"focus", &"hover", &"hover_pressed"]:
					assert_true(button.get_theme_stylebox(state) is StyleBoxEmpty)
			else:
				assert_gte(rect.size.x, rect.size.y * 2.2)
				var role := &"primary" if button == _view.buttons[5] else &"secondary"
				assert_eq(UiGeometry.violations(button, role, area), PackedStringArray())
			for previous: Rect2 in hits:
				assert_false(rect.intersects(previous))
			hits.append(rect)
		for row: Rect2 in _table.hold_rows:
			assert_true(limit.encloses(row))
			assert_false(row.intersects(_table.plaque_rect()))
	_host.cancel()
	_host.facility_view.close_facility()


func test_mobile_targets_and_safe_space() -> void:
	await _check(Vector2i(3040, 1904), 2.75, Rect2i(0, 0, 3040, 1904))
	await _check(Vector2i(2360, 1640), 2.0, Rect2i(0, 0, 2360, 1600))
	await _check(Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496))
	await _check(Vector2i(2160, 1440), 2.0, Rect2i(54, 0, 2106, 1392))
	await _check(Vector2i(1280, 720), 2.25, Rect2i(0, 0, 1280, 648))
	await _check(Vector2i(2400, 1080), 3.0, Rect2i(0, 0, 2400, 984))
	await _check(Vector2i(2556, 1179), 3.0, Rect2i(177, 0, 2202, 1116))
	await _check(Vector2i(2868, 1320), 3.0, Rect2i(186, 0, 2496, 1257))
	await _check(Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1320))
