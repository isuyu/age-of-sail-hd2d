# 验收：无（RC-121：情报 → 航海图点了没反应；原版 MENU26 第 7 项，docs/research/sea-chart-window.md）
# 航海图窗口接管 SeaChartSpec：方向键移 2×2 光标（左右回绕、上下 0..43 回绕），确认回答所选单元，
# 鼠标单击选格、拖动平移（RC-181），右键 / 返回 / 取消键退出；细图任意键回全图。经典与 HD 皮肤都接管。
extends HdReleaseTest

var host: GameUi
var view: SeaChartView
var original_size: Vector2i
var art: ArtResolver
var _mobile: bool
var _probe: Callable


func before_each() -> void:
	await super.before_each()
	_mobile = UiScale.mobile_layout
	_probe = UiScale.touch_probe
	GameInputActions.register()
	original_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	view = host.sea_chart


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	get_window().size = original_size
	HdMenuLayout.art = art
	UiScale.mobile_layout = _mobile
	UiScale.touch_probe = _probe
	await get_tree().process_frame
	await super.after_each()


func _spec(cell: Vector2i, detail: bool = false) -> SeaChartSpec:
	var spec: SeaChartSpec = SeaChartSpec.new()
	spec.id = SeaChartSpec.DETAIL if detail else SeaChartSpec.SELECT
	spec.title = TextRef.ui("common.back")
	spec.cell = cell
	spec.detail = detail
	spec.fleet_position = Vector2i(cell * SeaChartRules.CELL)
	spec.charted.resize(SeaChartRules.ROWS * SeaChartRules.STRIDE)
	spec.charted.fill(true)
	if detail:
		spec.quadrants.assign([true, false, true, true])
	spec.ports.append(spec.fleet_position + Vector2i(10, 10))
	var tiles: PackedByteArray = PackedByteArray()
	tiles.resize(2160 * 1080)
	spec.map = WorldMapDef.new(2160, 1080, tiles)
	return spec


func _open(spec: SeaChartSpec, sink: Array[Choice]) -> void:
	var task: Callable = func() -> void:
		var choice: Choice = await host.choose(spec)
		sink.append(choice)
	task.call()


func _press(action: StringName) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	host._unhandled_input(event)


func test_takes_over_and_keys_move_cursor_with_wrap() -> void:
	var answer: Array[Choice] = []
	_open(_spec(Vector2i(89, 0)), answer)
	await wait_process_frames(2)
	assert_true(view.visible, "航海图窗口接管")
	assert_false(host._panel.visible)
	assert_eq(view.cursor, Vector2i(89, 0))
	_press(&"app_right")
	assert_eq(view.cursor, Vector2i(0, 0), "右缘 89 → 0")
	_press(&"app_up")
	assert_eq(view.cursor, Vector2i(0, SeaChartRules.LAST_ROW), "0 行往上到 43 行")
	_press(&"app_down")
	assert_eq(view.cursor, Vector2i(0, 0), "43 行往下回 0 行")
	_press(&"app_left")
	_press(&"app_confirm")
	await wait_process_frames(1)
	assert_eq(answer.size(), 1)
	assert_false(answer[0].cancelled)
	assert_eq(answer[0].value, SeaChartRules.cell_value(Vector2i(89, 0)))


func test_cancel_key_and_back_button_exit() -> void:
	var answer: Array[Choice] = []
	_open(_spec(Vector2i(10, 10)), answer)
	await wait_process_frames(2)
	_press(&"app_cancel")
	await wait_process_frames(1)
	assert_true(answer[0].cancelled, "取消键退出")
	var again: Array[Choice] = []
	_open(_spec(Vector2i(10, 10)), again)
	await wait_process_frames(2)
	await RealInput.press(self, view._back)
	await wait_process_frames(1)
	assert_true(again[0].cancelled, "返回按钮退出")


## RC-181（DEC-MODERNIZE）：左键单击选格（按下、松开在同一处）；拖动改为平移地图，不选格。
func test_mouse_click_selects_and_drag_pans() -> void:
	var answer: Array[Choice] = []
	_open(_spec(Vector2i(10, 10)), answer)
	await wait_process_frames(2)
	var size: Vector2 = view._overlay.size
	assert_gt(size.x, 0.0)
	var unit: Vector2 = Vector2(size.x / 90.0, size.y / 45.0)
	var center: Vector2 = view.camera.center
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(20, 20) * unit
	view._map_input(press)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = press.position + unit * 3.0
	motion.relative = unit * 3.0
	view._map_input(motion)
	var release: InputEventMouseButton = press.duplicate()
	release.pressed = false
	release.position = motion.position
	view._map_input(release)
	await wait_process_frames(1)
	assert_true(answer.is_empty(), "拖动不选格")
	assert_ne(view.camera.center, center, "拖动平移了地图")
	view.camera.zoom = 1.0
	view.camera.center = Vector2(0.5, 0.5)
	# 指针落在显示列 41、行 21 的格线交点：2×2 以指针为中心，左上是显示列 40、行 20（测绘列 10）。
	press.position = Vector2(41, 21) * unit
	view._map_input(press)
	release.position = press.position
	view._map_input(release)
	await wait_process_frames(1)
	assert_eq(view.cursor, Vector2i(10, 20), "单击光标跳到指针处")
	assert_eq(answer[0].value, SeaChartRules.cell_value(Vector2i(10, 20)), "单击选中")


func test_mouse_release_outside_rows_is_ignored_and_right_click_exits() -> void:
	var answer: Array[Choice] = []
	_open(_spec(Vector2i(10, 10)), answer)
	await wait_process_frames(2)
	var size: Vector2 = view._overlay.size
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(size.x * 0.5, size.y - 1.0)
	view._map_input(press)
	var release: InputEventMouseButton = press.duplicate()
	release.pressed = false
	view._map_input(release)
	await wait_process_frames(1)
	assert_true(answer.is_empty(), "松开在第 44 行，这次点击作废")
	var right: InputEventMouseButton = InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	view._map_input(right)
	await wait_process_frames(1)
	assert_true(answer[0].cancelled, "右键退出")


func test_detail_any_key_or_click_returns() -> void:
	var answer: Array[Choice] = []
	_open(_spec(Vector2i(10, 10), true), answer)
	await wait_process_frames(2)
	assert_true(view.is_detail())
	var region: Vector4 = view.region()
	assert_almost_eq(region.x, 10.0 / 90.0, 1e-6)
	assert_almost_eq(region.z, 2.0 / 90.0, 1e-6, "细图是 2×2 测绘格")
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_Q
	key.pressed = true
	host._unhandled_input(key)
	await wait_process_frames(1)
	assert_eq(answer.size(), 1)
	assert_false(answer[0].cancelled)
	var again: Array[Choice] = []
	_open(_spec(Vector2i(10, 10), true), again)
	await wait_process_frames(2)
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	view._map_input(click)
	await wait_process_frames(1)
	assert_eq(again.size(), 1, "点击回全图")


func test_world_point_applies_display_shift() -> void:
	var answer: Array[Choice] = []
	_open(_spec(Vector2i(10, 10)), answer)
	await wait_process_frames(2)
	var size: Vector2 = view._overlay.size
	assert_almost_eq(view.world_point(Vector2(1440, 0)).x, 0.0, 1e-3, "世界 X 1440（美洲）在最左")
	assert_almost_eq(view.world_point(Vector2(0, 540)).x, size.x / 3.0, 1e-3)
	assert_almost_eq(view.world_point(Vector2(0, 540)).y, size.y * 0.5, 1e-3)
	assert_eq(SeaChartView.display_column(60), 0)


# RC-420：按下“返回”与松开之间来了界面倍率通知（倍率也变了），这次点击照样交回取消。
func test_rc420_back_click_survives_scale_announce() -> void:
	var answer: Array[Choice] = []
	_open(_spec(Vector2i(10, 10)), answer)
	await wait_process_frames(2)
	await ScaleClick.press_through_announce(self, view._back, 125)
	await wait_process_frames(1)
	assert_eq(answer.size(), 1, "按着时来的倍率通知不吞点击")
	if not answer.is_empty():
		assert_true(answer[0].cancelled)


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


func _open_mobile(detail: bool, replies: Array[Choice]) -> Vector2:
	UiScale.mobile_layout = true
	UiScale.touch_probe = func() -> bool: return true
	UiScale.configure(2.25, 150, Vector2(1280, 720))
	_open(_spec(Vector2i(12, 8), detail), replies)
	await wait_process_frames(3)
	return view._overlay.get_global_rect().get_center()


func test_chart_detail_waits_for_clean_release() -> void:
	var replies: Array[Choice] = []
	var p := await _open_mobile(true, replies)
	_finger(0, p, true)
	_mouse_echo(p, true)
	assert_true(replies.is_empty(), "按下和模拟鼠标不能关细图")
	_drag(0, p + Vector2(64, 0))
	_drag(0, p)
	_finger(0, p, false)
	_mouse_echo(p, false)
	assert_true(replies.is_empty(), "拖回起点仍是拖动")
	_finger(2, p, true)
	_finger(5, p, true)
	_finger(2, p, false)
	_finger(5, p, false)
	_finger(3, p, true)
	_finger(3, p, false, true)
	assert_true(replies.is_empty(), "细图双指或取消不关页")
	_finger(0, p, true)
	assert_true(replies.is_empty())
	_finger(0, p + Vector2(2, 1), false)
	assert_eq(replies.size(), 1)
	if replies.size() == 1:
		assert_eq(replies[0].value, 0)


func test_chart_release_distance_and_pinch_tail() -> void:
	var replies: Array[Choice] = []
	var p := await _open_mobile(false, replies)
	view.camera.zoom = 2.0
	view.camera.center = Vector2(0.5, 0.5)
	var step := Vector2(60, 0)
	for first: int in [0, 1]:
		_finger(0, p - step, true)
		_finger(1, p + step, true)
		_drag(1, p + 2 * step)
		_finger(first, p - step if first == 0 else p + 2 * step, false)
		var old := view.camera.center
		var end := p if first == 1 else p + step
		_drag(1 - first, end)
		assert_ne(view.camera.center, old, "抬起一指仍可继续平移")
		_finger(1 - first, end, false)
		_mouse_echo(end, true)
		_mouse_echo(end, false)
		assert_true(replies.is_empty())
	_finger(4, p, true)
	_finger(4, p + step, false)
	assert_true(replies.is_empty(), "缺少拖动帧仍按抬手位移拒绝误选")
	var cell := view.cell_at(p - view._overlay.global_position)
	_finger(0, p, true)
	_finger(0, p, false)
	assert_eq(replies.size(), 1)
	if replies.size() == 1:
		assert_eq(replies[0].value, SeaChartRules.cell_value(cell))


func test_chart_second_finger_over_controls() -> void:
	var replies: Array[Choice] = []
	var p := await _open_mobile(false, replies)
	var back := view._back.get_global_rect()
	var area := (view._under.get_node("MapFrame") as Control).get_global_rect()
	assert_gte(back.size.y, 48.0 * UiScale.device_factor - 0.01)
	assert_gte(back.size.x, 2.2 * back.size.y - 0.01)
	var paper := (view._under.get_node("Paper") as Control).get_global_rect()
	assert_true(paper.encloses(back))
	assert_eq(UiGeometry.violations(view._back, &"secondary", paper), PackedStringArray())
	assert_gt(back.position.y, area.end.y + 8.0)
	assert_almost_eq(
		view._zoom_buttons[0].global_position.x + back.end.x, area.get_center().x * 2, 0.1
	)
	for tool: Button in view._zoom_buttons:
		assert_eq(UiGeometry.violations(tool, &"square", paper), PackedStringArray())
	var zoom := view.camera.zoom
	for button: Button in [view._zoom_buttons[0], view._back]:
		var at := button.get_global_rect().get_center()
		_finger(0, p, true)
		_finger(1, at, true)
		_mouse_echo(at, true)
		_finger(1, at, false)
		_mouse_echo(at, false)
		assert_eq(view.camera.zoom, zoom)
		_finger(0, p, false)
		assert_true(replies.is_empty(), "另一指落在控件上也不能误选格")
	_finger(0, p, true)
	view.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_finger(0, p, false)
	assert_true(replies.is_empty())
	_finger(0, p, true)
	_finger(0, p, false)
	assert_eq(replies.size(), 1)


func test_tablet_zoom_row_after_live_scale_drop() -> void:
	var window := Vector2i(2360, 1640)
	get_window().size = window
	UiScale.mobile_layout = true
	UiScale.touch_probe = func() -> bool: return true
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [Rect2i(0, 0, 2360, 1600), window, true]
	)
	UiScale.configure(2.0, 150, Vector2(window))
	var replies: Array[Choice] = []
	_open(_spec(Vector2i(12, 8)), replies)
	await wait_process_frames(3)
	for percent: int in [80, 125, 150, 80]:
		UiScale.configure(2.0, percent, Vector2(window))
		UiScale.announce()
		await wait_process_frames(3)
		var back := view._back.get_global_rect()
		for button: Button in view._zoom_buttons:
			var rect := button.get_global_rect()
			assert_almost_eq(rect.position.y, back.position.y, 0.01)
			assert_almost_eq(rect.end.y, back.end.y, 0.01)
			assert_almost_eq(rect.size.x, rect.size.y, 0.01)
		assert_gte(back.size.y, 96.0 - 0.01)
		assert_gte(back.size.x, 2.2 * back.size.y - 0.01)
	DisplayLayout.reset_safe_area_source()


func test_known_port_beyond_chart_edge_uses_inset_pin_without_revealing_land() -> void:
	var spec := _spec(Vector2i(5, 14))
	var world := WorldState.new()
	world.charted_cells.resize(SeaChartRules.ROWS * SeaChartRules.STRIDE)
	world.charted_cells.fill(false)
	ChartRules.initialize(world)
	spec.charted = world.charted_cells.duplicate()
	var east := Vector2i(418, 344)
	spec.ports.append(east)
	var answers: Array[Choice] = []
	_open(spec, answers)
	await wait_process_frames(3)
	for zoom: float in [1.0, 1.25]:
		view.zoom_by(zoom)
		var edge := view.world_point(Vector2(17 * SeaChartRules.CELL, 345))
		var pin := SeaChartLabels.port_point(view, east)
		assert_lte(pin.x + 6 * maxf(1, view._scale * 1.5), edge.x - 1)
		assert_almost_eq(pin.y, edge.y, 0.1)
		assert_eq(
			SeaChartLabels.port_point(view, Vector2i(120, 358)), view.world_point(Vector2(121, 359))
		)
		assert_true(SeaChartRules.viewable(world, view.cell_at(pin)))
	assert_eq(spec.charted, world.charted_cells)
	host.cancel()
