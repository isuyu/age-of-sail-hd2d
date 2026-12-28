# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 队形变更整行滑动与双栏复核，覆盖平板、刘海与手势区。
extends HdReleaseTest

var _saved: Array
var _host: GameUi
var _safe: Rect2
var _answers: Array[Choice] = []


func before_each() -> void:
	_saved = [UiScale.touch_probe, UiScale.mobile_layout, UiScale.form_override, HdMenuLayout.art]
	await super.before_each()
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return true
	HdMenuLayout.art = ArtResolver.new()
	_host = GameUi.new()
	add_child_autofree(_host)
	_host.text_service = TextService.load_from("res://content/text")
	# 源码检出没有发行包的 MESSAGE.DAT 文本表，保留真实消息 ID 供面板接管。
	_host.reference_resolver = func(ref: TextRef) -> TextRef:
		if ref.id == FormationFlow.message(219).id:
			return TextRef.ui("fleet.ship", ["可以吗？"])
		if ref.id == FormationFlow.message(218).id:
			return TextRef.ui("fleet.ship", ["选哪条船为９号舰？"])
		return ModernUiRefs.resolve(ref, null, null)
	_host.answered.connect(func(answer: Choice) -> void: _answers.append(answer))
	_answers.clear()
	var skin := Theme.new()
	skin.default_font = FontResolver.new().resolve(_host.text_service.locale())
	_host._root.theme = skin
	_host._list.sort_children.connect(HdMenuLayout.settle.bind(_host))


func after_each() -> void:
	if _host.active:
		_host.release_for_quit()
	DisplayLayout.reset_safe_area_source()
	UiScale.touch_probe = _saved[0]
	UiScale.mobile_layout = _saved[1]
	UiScale.form_override = _saved[2]
	HdMenuLayout.art = _saved[3]
	await super.after_each()


func _screen(pixels: Vector2i, device: float, safe: Rect2i, percent: int) -> void:
	DisplayLayout.set_safe_area_source(func() -> Array: return [safe, pixels, true])
	await use_size(pixels)
	UiScale.configure(device, percent, Vector2(pixels))
	UiScale.announce()
	await wait_process_frames(2)
	_safe = DisplayLayout.control_safe_rect(Vector2(pixels))


func _bounds(group: Rect2) -> void:
	assert_true(_safe.grow(1).encloses(group), str(_safe, " ", group))
	assert_lte(group.size.x, _safe.size.x * 0.92 + 1)
	assert_almost_eq(group.get_center(), _safe.get_center(), Vector2.ONE)


func _hit(node: Control) -> Rect2:
	var rect: Rect2 = node.get_global_rect()
	assert_true(node.is_visible_in_tree(), str(node.name))
	assert_gte(
		minf(rect.size.x, rect.size.y), ceilf(48 * UiScale.device_factor) - 0.1, str(node.name)
	)
	assert_true(_safe.grow(1).encloses(rect))
	return rect


func _panel(placed: int) -> FleetPanelSpec:
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	for slot: int in range(placed, 10):
		var name: TextRef = TextRef.ui("fleet.ship", ["远洋巡航旗舰%d" % slot])
		options.append(MenuOption.make(slot, name))
		rows.append({"ship_type": 1, "name": name})
	var spec: FleetPanelSpec = FleetPanelSpec.make_panel(
		&"city.sidebar.formation.ship", options, FleetPanelSpec.FORMATION, rows
	)
	for slot: int in placed:
		spec.lineup.append({"ship_type": 1, "name": TextRef.ui("fleet.ship", ["远洋巡航旗舰%d" % slot])})
	spec.places = 10
	spec.title = FormationFlow.message(218, [placed + 1])
	return spec


func _board() -> FleetFormationBoard:
	return A3Screens.of(_host).fleet_formation


func _finger(index: int, point: Vector2, down: bool, canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = down
	event.canceled = canceled
	get_viewport().push_input(event, true)


func _drag(index: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	get_viewport().push_input(event, true)


func _mouse_echo(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.device = InputEvent.DEVICE_ID_EMULATION
	event.pressed = down
	get_viewport().push_input(event, true)


func _open(placed: int) -> FleetFormationBoard:
	await _screen(Vector2i(3040, 1904), 2.75, Rect2i(0, 0, 3040, 1904), 100)
	_host.choose(_panel(placed))
	await wait_process_frames(4)
	return _board()


func test_swipe_and_echo_do_not_answer_then_tap_last_ship() -> void:
	var board := await _open(0)
	var left := board._waiting.get_global_rect()
	var point := left.get_center()
	_mouse_echo(point, true)
	_finger(2, point, true)
	_drag(2, point - Vector2(0, 2000))
	_finger(2, point - Vector2(0, 2000), false)
	_mouse_echo(point, false)
	await wait_process_frames(2)
	assert_true(_answers.is_empty())
	assert_true(left.encloses(board.cards()[9].get_global_rect()))
	assert_almost_eq(
		board._arrow.get_global_rect().get_center().y,
		board.cards()[board._focus].get_global_rect().get_center().y,
		1.0
	)
	var last := board.cards()[9].get_global_rect().get_center()
	_finger(3, last, true)
	_finger(3, last, false, true)
	_finger(4, last, true)
	_drag(4, last + Vector2(0, 64))
	_drag(4, last)
	_finger(4, last, false)
	assert_true(_answers.is_empty())
	_finger(5, last, true)
	_finger(5, last, false)
	await wait_process_frames(2)
	assert_eq(_answers.size(), 1)
	assert_eq(_answers[0].value, 9)


func test_first_back_and_late_undo() -> void:
	var board := await _open(0)
	assert_eq(board.undo_button().text, _host.label(TextRef.ui("common.back")))
	await RealInput.press(self, board.undo_button())
	assert_true(_answers[-1].cancelled)
	assert_false(board.visible)
	board = await _open(9)
	assert_true(
		board._lineup_scroll.get_global_rect().encloses(board.slots()[-1].get_global_rect())
	)
	assert_eq(board.undo_button().text, _host.label(TextRef.ui("fleet.formation.undo")))
	await RealInput.press(self, board.undo_button())
	assert_true(_answers[-1].cancelled)
	assert_true(board.visible)
	assert_eq(_answers.size(), 2)


func _pair(a: Button, b: Button) -> void:
	var left := _hit(a)
	var right := _hit(b)
	for button: Button in [a, b]:
		var face: Rect2 = UiGeometry.rects(button).face
		assert_between(face.size.x / face.size.y, 2.8, 3.6)
		assert_true(button.get_global_rect().encloses(face))
	assert_eq(left.position.y, right.position.y)
	assert_eq(left.end.y, right.end.y)
	assert_lt(left.end.x, right.position.x)


func _check(pixels: Vector2i, device: float, safe: Rect2i) -> void:
	await _screen(pixels, device, safe, 100)
	_host.choose(_panel(8))
	await wait_process_frames(3)
	var board := _board()
	for scale: int in [150, 80, 125, 100]:
		await _screen(pixels, device, safe, scale)
		_bounds(board._panel.get_global_rect())
		_pair(board.undo_button(), board.done_button())
		var slot := board.slots()[8].get_global_rect()
		if UiScale.is_compact():
			var strip := board._panel.find_child("Progress", true, false) as Control
			assert_true(
				strip.get_global_rect().grow(1).encloses(slot), str(strip.get_global_rect(), slot)
			)
			assert_null(board.find_child("LineupScroll", true, false))
			var ship := board.cards()[0].find_child("Ship", true, false) as TextureRect
			assert_true(board.cards()[0].get_global_rect().encloses(ship.get_global_rect()))
			assert_not_null(ship.texture)
		else:
			assert_true(board._lineup_scroll.get_global_rect().encloses(slot))
		_hit(board.cards()[0])
		assert_lte(slot.end.y, board.done_button().get_global_rect().position.y)
	var paper := board._panel.get_global_rect()
	await RealInput.press(self, board.done_button())
	await wait_process_frames(3)
	assert_eq(board._panel.get_global_rect(), paper)
	assert_lte(
		board._waiting.get_global_rect().end.y, board.done_button().get_global_rect().position.y
	)
	for scale: int in [150, 80, 125, 100]:
		await _screen(pixels, device, safe, scale)
		await wait_process_frames(3)
		var card := board.stack.top()
		assert_true(board.asking())
		_pair(card.footer_bar.get_child(0) as Button, card.initial_focus as Button)
		_bounds(card.get_global_rect())
		assert_eq(card.content_root.get_child(0).get_child_count(), 10)
		assert_eq(board._panel.mouse_behavior_recursive, Control.MOUSE_BEHAVIOR_DISABLED)
		assert_true(_host.active)
	await RealInput.press(self, board.stack.top().footer_bar.get_child(0) as Button)
	assert_eq(board.stack.depth(), 1)
	assert_eq(board.spec().lineup.size(), 8)
	assert_true(_host.active)
	_host.cancel()


func test_touch_spacing_and_review() -> void:
	await _check(Vector2i(2560, 1600), 2.5, Rect2i(0, 0, 2560, 1600))
	await _check(Vector2i(3040, 1904), 2.75, Rect2i(0, 0, 3040, 1904))
	await _check(Vector2i(2360, 1640), 2.0, Rect2i(0, 0, 2360, 1600))
	await _check(Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496))
	await _check(Vector2i(2160, 1440), 2.0, Rect2i(54, 0, 2106, 1392))
	await _check(Vector2i(1280, 720), 2.25, Rect2i(0, 0, 1280, 648))
	await _check(Vector2i(2400, 1080), 3.0, Rect2i(0, 0, 2400, 984))
	await _check(Vector2i(2556, 1179), 3.0, Rect2i(177, 0, 2202, 1116))
	await _check(Vector2i(2868, 1320), 3.0, Rect2i(186, 0, 2496, 1257))
	await _check(Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1320))
