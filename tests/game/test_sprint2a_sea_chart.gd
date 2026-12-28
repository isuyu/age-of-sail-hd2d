# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# Sprint 2A：海图只读速查、输入隔离、卷轴布局与测绘刻度。点击和手势均经真实视口。
extends HdReleaseTest

const DEVICES: Array[Array] = [
	[Vector2i(2532, 1170), 3.0, Rect2i(141, 0, 2250, 1110), true],
	[Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1440), true],
	[Vector2i(3040, 1904), 2.75, Rect2i(0, 0, 3040, 1904), true],
	[Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1536), true],
	[Vector2i(1920, 1080), 1.0, Rect2i(0, 0, 1920, 1080), false],
]

var _host: GameUi
var _view: SeaChartView
var _spec: SeaChartSpec
var _answers: Array[Choice] = []
var _mobile: bool
var _probe: Callable
var _art: ArtResolver
var _safe_source: Callable
var _form: int
var _last_device: StringName


func before_each() -> void:
	_mobile = UiScale.mobile_layout
	_probe = UiScale.touch_probe
	_art = HdMenuLayout.art
	_safe_source = DisplayLayout._safe_area_source
	_form = UiScale.form_override
	_last_device = HdKeyHints.last_device
	await super.before_each()
	UiScale.mobile_layout = true
	UiScale.touch_probe = func() -> bool: return true
	UiScale.configure(2.25, 150, Vector2(screen))
	HdMenuLayout.art = ArtResolver.new()
	_host = GameUi.new()
	add_child_autofree(_host)
	_host.text_service = TextService.load_from("res://content/text")
	_view = _host.sea_chart
	_answers.clear()
	_spec = SeaChartSpec.new()
	_spec.id = SeaChartSpec.SELECT
	_spec.title = TextRef.ui("common.back")
	_spec.cell = Vector2i(12, 22)
	_spec.fleet_position = _spec.cell * SeaChartRules.CELL
	_spec.charted.resize(SeaChartRules.ROWS * SeaChartRules.STRIDE)
	_spec.charted.fill(true)
	_spec.ports.assign([Vector2i(391, 545), Vector2i(2158, 540), Vector2i(0, 540)])
	# 第四个名字没有下发位置，不能变成列表项。后两个有位置的港改成同名。
	_spec.port_names.assign(
		[
			TextRef.ui("common.back"),
			TextRef.ui("common.back"),
			TextRef.ui("common.back"),
			TextRef.ui("world.command.search")
		]
	)
	_spec.port_custom.assign(["", "Blue Bay", "Blue Bay", "未知港"])
	_spec.port_emblems.assign([&"flag.portugal", &"flag.spain", &"status.port"])
	var bytes := PackedByteArray()
	bytes.resize(2160 * 1080)
	_spec.map = WorldMapDef.new(2160, 1080, bytes)


func after_each() -> void:
	if _host.active:
		_host.release_for_quit()
	UiScale.mobile_layout = _mobile
	UiScale.touch_probe = _probe
	HdMenuLayout.art = _art
	DisplayLayout.set_safe_area_source(_safe_source)
	UiScale.form_override = _form
	HdKeyHints.last_device = _last_device
	await super.after_each()


func _open() -> void:
	var ask: Callable = func() -> void: _answers.append(await _host.choose(_spec))
	ask.call()
	await wait_process_frames(3)


func _finger(id: int, point: Vector2, down: bool, canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = down
	event.canceled = canceled
	get_viewport().push_input(event, true)


func _drag(id: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = id
	event.position = point
	get_viewport().push_input(event, true)


func _tap(control: Control) -> void:
	var point := control.get_global_rect().get_center()
	_finger(0, point, true)
	_finger(0, point, false)
	await wait_process_frames(2)


func _row(index: int) -> Button:
	return _view._drawer.rows.get_child(index) as Button


func _reveal(index: int) -> void:
	_view._drawer.scroll.ensure_control_visible(_row(index))
	await wait_process_frames(2)
	assert_true(
		_view._drawer.scroll.get_global_rect().has_point(_row(index).get_global_rect().get_center())
	)


func _action(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	get_viewport().push_input(event, true)


func _type_query(query: String) -> void:
	for letter: String in query:
		for down: bool in [true, false]:
			var key := InputEventKey.new()
			key.keycode = letter.to_upper().unicode_at(0) as Key
			key.physical_keycode = key.keycode
			key.unicode = letter.unicode_at(0) if down else 0
			key.pressed = down
			get_viewport().push_input(key, true)
		await wait_process_frames(1)


func test_only_supplied_ports_and_filter_by_current_name() -> void:
	await _open()
	var drawer := _view._drawer
	assert_eq(drawer.entry.text, "港口速查")
	await RealInput.press(self, drawer.entry)
	assert_true(drawer.mask.is_visible_in_tree())
	assert_eq(drawer.rows.get_child_count(), 3)
	assert_eq(_row(0).text, _host.label(_spec.port_names[0]))
	assert_true(_row(1).text.contains("Blue Bay"))
	assert_true(_row(2).text.contains("Blue Bay"))
	assert_ne(_row(1).text, _row(2).text)
	await click_control(drawer.edit)
	assert_true(drawer.edit.has_focus())
	await _type_query("Ue b")
	assert_eq(drawer.edit.text, "Ue b")
	assert_false(_row(0).visible)
	assert_true(_row(1).visible)
	assert_true(_row(2).visible)
	await _reveal(2)
	await RealInput.press(self, _row(2))
	assert_eq(drawer.highlighted, 2, "隐藏第一行后仍按原索引定位")
	assert_false(_view.is_detail())
	assert_true(_answers.is_empty())


func test_empty_projection_never_lists_names_without_coordinates() -> void:
	_spec.ports.clear()
	_host.text_service.set_locale(&"zh_Hant")
	await _open()
	await _tap(_view._drawer.entry)
	assert_true(_view._drawer.mask.visible)
	assert_eq(_view._drawer.rows.get_child_count(), 0)
	assert_true(_view._drawer._empty.is_visible_in_tree())
	assert_eq(_view._drawer._empty.text, "無相符港口")
	await _tap(_view._drawer.back)
	assert_true(_answers.is_empty())


func test_lookup_across_89_and_0_pans_only_until_next_map_tap() -> void:
	await _open()
	var drawer := _view._drawer
	_view.camera.zoom = 4.0
	var cursor := _view.cursor
	for i: int in [1, 2]:
		await _tap(drawer.entry)
		await _reveal(i)
		await _tap(_row(i))
		assert_false(drawer.mask.visible)
		assert_eq(drawer.highlighted, i)
		assert_eq(_view.camera.zoom, 4.0)
		assert_eq(_view.cursor, cursor)
		assert_false(_view.is_detail())
		assert_true(_answers.is_empty())
		var point := _view.world_point(Vector2(_spec.ports[i]) + Vector2.ONE)
		assert_lt(point.distance_to(_view._overlay.size * 0.5), 0.01)
		var other := _view.world_point(Vector2(_spec.ports[3 - i]) + Vector2.ONE)
		assert_lt(absf(other.x - point.x), _view._overlay.size.x * 0.01)
	var cell := _view.cell_at(_view._overlay.size * 0.5)
	await _tap(_view._overlay)
	assert_eq(_answers.size(), 1)
	if not _answers.is_empty():
		assert_eq(_answers[0].value, SeaChartRules.cell_value(cell))


func test_drawer_scroll_scrim_and_input_do_not_reach_chart() -> void:
	_spec.port_custom.resize(_spec.ports.size())
	for i: int in 20:
		_spec.ports.append(Vector2i(i, 368))
		_spec.port_custom.append("Port%d" % i)
	await _open()
	_view.camera.zoom = 3.0
	_view.camera.center = Vector2(0.3, 0.5)
	var before := _view.region()
	var drawer := _view._drawer
	await _tap(drawer.entry)
	assert_eq(drawer.mask.mouse_filter, Control.MOUSE_FILTER_STOP)
	var point := drawer.scroll.get_global_rect().get_center()
	_finger(0, point, true)
	_drag(0, point - Vector2(0, 130))
	_finger(0, point - Vector2(0, 130), false)
	assert_gt(drawer.scroll.scroll_vertical, 0)
	assert_eq(drawer.highlighted, -1)
	var map := _view._overlay.get_global_rect()
	var outside := map.position + map.size * Vector2(0.93, 0.5)
	assert_false(drawer._paper.get_global_rect().has_point(outside))
	_finger(0, outside, true)
	_drag(0, outside - Vector2(70, 10))
	_finger(0, outside, false)
	await click(outside)
	await RealInput.wheel(get_tree(), get_viewport(), outside, true)
	await click_control(drawer.edit)
	_action(&"app_confirm")
	_action(&"app_page_down")
	assert_true(drawer.mask.visible)
	await _tap(drawer.back)
	assert_false(drawer.mask.visible)
	assert_eq(_view.region(), before)
	assert_true(_answers.is_empty())
	assert_true(_view.visible)


func test_multitouch_cancel_and_tail_when_collapsing() -> void:
	await _open()
	var drawer := _view._drawer
	await _tap(drawer.entry)
	await _reveal(1)
	var at := _row(1).get_global_rect().get_center()
	_finger(0, at, true)
	_finger(0, at, false, true)
	assert_eq(drawer.highlighted, -1)
	_finger(1, at, true)
	_finger(2, at, true)
	_finger(2, at, false)
	_action(&"app_cancel")
	assert_false(drawer.mask.visible)
	assert_true(_view._touch.blocked)
	var map := _view._overlay.get_global_rect().get_center()
	_finger(3, map, true)
	_finger(1, map, false)
	_finger(3, map, false)
	assert_true(_answers.is_empty(), "抽屉收起不能清除仍按着的触点")
	_finger(4, map, true)
	_finger(4, map, false, true)
	assert_true(_answers.is_empty())
	await _tap(_view._overlay)
	assert_eq(_answers.size(), 1)


func test_mobile_controls_outside_frame_after_scale_changes() -> void:
	await _open()
	var drawer := _view._drawer
	for density: float in [2.25, 1.0]:
		UiScale.configure(density, 100, Vector2(screen))
		UiScale.announce()
		await wait_process_frames(3)
		var frame := (_view._under.get_node("MapFrame") as Control).get_global_rect()
		var entry := drawer.entry.get_global_rect()
		var legend := drawer.legend.get_global_rect()
		assert_true(drawer.legend.is_visible_in_tree())
		assert_false(entry.intersects(legend))
		for area: Rect2 in [entry, legend]:
			assert_gt(area.position.y, frame.end.y)
			assert_false(area.intersects(_view._back.get_global_rect()))
			assert_false(area.intersects(_view._zoom_buttons[-1].get_global_rect()))
			assert_true(get_viewport().get_visible_rect().encloses(area))
		await _tap(drawer.entry)
		for button: Button in [drawer.entry, drawer.back, _row(0)]:
			assert_gte(button.size.y, 48 * density - 0.01)
			assert_gte(button.size.x, 2.2 * button.size.y - 0.01)
			assert_gte(button.get_theme_font_size(&"font_size"), ceili(12 * density))
		await _tap(drawer.back)


func test_detail_scale_tracks_two_chart_cells_and_wrapped_quadrants() -> void:
	_spec.id = SeaChartSpec.DETAIL
	_spec.detail = true
	_spec.cell = Vector2i(89, 22)
	_spec.quadrants.assign([true, false, false, true])
	await _open()
	assert_false(_view._drawer.entry.is_visible_in_tree())
	var ruler := _view._under.get_node("ChartRuler") as Control
	assert_almost_eq(ruler.size.x, _view._overlay.size.x, 0.01)
	assert_false(ruler.get_global_rect().intersects(_view._back.get_global_rect()))
	var words: Array[String] = []
	for tick: Label in ruler.get_children():
		words.append(tick.text)
		assert_false(tick.text.contains("海里"))
	assert_eq(words, ["0", "1", "2 格"])
	var quadrants: Vector4 = _view._material.get_shader_parameter(&"quadrants")
	assert_eq(quadrants, Vector4(1, 0, 0, 1))
	var point := _view.world_point(Vector2(0, 540))
	assert_almost_eq(point.x, _view._overlay.size.x * 0.5, 0.01)


func test_desktop_keeps_original_zoom_tag_and_map_controls() -> void:
	UiScale.mobile_layout = false
	UiScale.touch_probe = func() -> bool: return false
	UiScale.configure(1.0, 100, Vector2(screen))
	await _open()
	var drawer := _view._drawer
	assert_true(drawer.entry.is_visible_in_tree())
	assert_true(drawer.legend.is_visible_in_tree())
	for pixels: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		await use_size(pixels)
		for percent: int in [100, 150]:
			var previous := UiScale.factor
			UiScale.configure(1, percent, Vector2(pixels))
			UiScale.rescale_controls(_host._root, UiScale.factor / previous)
			UiScale.announce()
			await wait_process_frames(3)
			var frame := (_view._under.get_node("MapFrame") as Control).get_global_rect()
			var strip := drawer.entry.get_global_rect().merge(drawer.legend.get_global_rect())
			assert_gt(strip.position.y, frame.end.y)
			assert_lt(strip.end.x, _view._back.global_position.x)
			assert_lt(strip.end.y, _view._hints.global_position.y)
			assert_false(strip.intersects(_view._zoom_tag.get_global_rect()))
			assert_lt(drawer.edit.get_rect().end.y, drawer.scroll.position.y)
			assert_lt(drawer.back.get_rect().end.y, drawer.scroll.position.y)
	await RealInput.press(self, drawer.entry)
	assert_true(drawer.edit.has_focus())
	await _type_query("blue")
	assert_eq(drawer.edit.text, "blue")
	assert_false(_row(0).visible)
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	get_viewport().push_input(enter, true)
	enter.pressed = false
	get_viewport().push_input(enter, true)
	assert_eq(drawer.highlighted, 1)
	assert_false(drawer.mask.visible)
	await RealInput.press(self, drawer.entry)
	await click(_view._overlay.get_global_rect().end - Vector2.ONE * 20)
	assert_false(drawer.mask.visible)
	assert_true(_answers.is_empty())
	assert_true(_view._zoom_tag.is_visible_in_tree())
	var area := _view._overlay.get_global_rect()
	for button: Button in _view._zoom_buttons:
		assert_true(area.encloses(button.get_global_rect()))
	assert_false(area.intersects(_view._back.get_global_rect()))
	_view.cursor = Vector2i(89, 8)
	_action(&"app_right")
	assert_eq(_view.cursor, Vector2i(0, 8))
	await click(area.get_center())
	assert_eq(_answers.size(), 1)


func _device(config: Array) -> Rect2:
	var pixels: Vector2i = config[0]
	var density: float = config[1]
	var safe: Rect2i = config[2]
	var mobile: bool = config[3]
	UiScale.mobile_layout = mobile
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return mobile
	HdKeyHints.last_device = &"touch" if mobile else &"mouse"
	DisplayLayout.set_safe_area_source(func() -> Array: return [safe, pixels, mobile])
	await use_size(pixels)
	UiScale.configure(density, 100, Vector2(pixels))
	UiScale.announce()
	await wait_process_frames(3)
	return DisplayLayout.control_safe_rect(Vector2(pixels))


func test_lookup_stays_inside_map_with_flags_and_scroll_progress() -> void:
	for i: int in 30:
		_spec.ports.append(Vector2i(i, 420))
	await _open()
	var drawer := _view._drawer
	for config: Array in DEVICES:
		var safe := await _device(config)
		assert_false(_view._under.has_node("ChartRuler"))
		if UiScale.mobile_layout:
			await _tap(drawer.entry)
		else:
			assert_true(_view._zoom_tag.is_visible_in_tree())
			await RealInput.press(self, drawer.entry)
		assert_true(drawer.mask.is_visible_in_tree())
		var frame := (_view._under.get_node("MapFrame") as Control).get_global_rect()
		var area := _view._overlay.get_global_rect()
		var paper := drawer._paper.get_global_rect()
		assert_true(safe.encloses(paper))
		assert_true(area.encloses(paper))
		assert_gt(paper.position.y, frame.position.y)
		assert_lt(paper.end.y, frame.end.y)
		assert_almost_eq(paper.position.y, area.position.y, 0.01)
		assert_almost_eq(paper.end.y, area.end.y, 0.01)
		assert_false(paper.intersects(drawer.legend.get_global_rect()))
		assert_true(paper.encloses(drawer.scroll.get_global_rect()))
		assert_false(drawer.edit.get_global_rect().intersects(drawer.back.get_global_rect()))
		assert_true(drawer.edit.clear_button_enabled)
		for i: int in 3:
			assert_eq(_row(i).alignment, HORIZONTAL_ALIGNMENT_LEFT)
			assert_not_null(_row(i).icon)
		assert_ne(_row(0).icon, _row(1).icon)
		var bar := drawer.scroll.get_v_scroll_bar()
		assert_true(bar.is_visible_in_tree())
		assert_gt(bar.max_value, bar.page)
		assert_lte(bar.size.x, ceilf(8 * UiScale.device_factor))
		var thumb := bar.get_theme_stylebox(&"grabber") as StyleBoxFlat
		assert_not_null(thumb)
		if thumb != null:
			assert_gt(thumb.bg_color.r, thumb.bg_color.b)
		if UiScale.mobile_layout:
			await _tap(drawer.back)
		else:
			await RealInput.wheel(get_tree(), get_viewport(), paper.get_center(), false)
			assert_gt(drawer.scroll.scroll_vertical, 0)
			await RealInput.press(self, drawer.back)
		assert_true(_answers.is_empty())


func test_detail_has_one_true_scale_on_phone_tablet_and_desktop() -> void:
	_spec.id = SeaChartSpec.DETAIL
	_spec.detail = true
	_spec.quadrants.assign([true, true, true, true])
	await _open()
	for config: Array in DEVICES:
		var safe := await _device(config)
		var under := _view._under
		var frame := (under.get_node("MapFrame") as Control).get_global_rect()
		var ruler := under.get_node("ChartRuler") as Control
		assert_eq(under.find_children("ChartRuler*", "Control", false, false).size(), 1)
		# 只余两侧的罗盘与鲸。多出的空花饰标尺即使改名也会被发现。
		assert_eq(under.find_children("*", "TextureRect", false, false).size(), 2)
		assert_false(_view._drawer.is_visible_in_tree())
		assert_true(safe.encloses(ruler.get_global_rect()))
		assert_gt(ruler.get_global_rect().position.y, frame.end.y)
		assert_false(ruler.get_global_rect().intersects(_view._back.get_global_rect()))
		var words: Array[String] = []
		for tick: Label in ruler.get_children():
			var bounds := tick.get_global_rect()
			assert_true(safe.encloses(bounds))
			assert_false(bounds.intersects(_view._back.get_global_rect()))
			var distance := bounds.get_center().x - ruler.get_global_rect().position.x
			assert_almost_eq(distance, _view._overlay.size.x * words.size() * 0.5, 0.01)
			words.append(tick.text)
		assert_eq(words, ["0", "1", "2 格"])
