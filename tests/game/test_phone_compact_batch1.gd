# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 手机底座：设备档位、手势安全区、设置与舰队布局、翻页触控。
extends HdReleaseTest

const GIB: int = 1024 * 1024 * 1024


## 在翻页器之后收到的事件。用于核对触摸与模拟鼠标松开是否被拦截。
class InputRecorder:
	extends Node
	var events: Array[InputEvent] = []

	func _input(event: InputEvent) -> void:
		events.append(event)


var _saved_touch: Callable
var _saved_mobile: bool
var _saved_form: int


func before_each() -> void:
	_saved_touch = UiScale.touch_probe
	_saved_mobile = UiScale.mobile_layout
	_saved_form = UiScale.form_override
	await super.before_each()


func after_each() -> void:
	UiScale.touch_probe = _saved_touch
	UiScale.mobile_layout = _saved_mobile
	UiScale.form_override = _saved_form
	DisplayLayout.reset_safe_area_source()
	await super.after_each()


func test_meminfo_total_and_tier_fallback() -> void:
	var text: String = "MemFree: 111 kB\nMemTotal:\t 12582912 kB\nBuffers: 32 kB"
	assert_eq(MobilePlatformServices.parse_meminfo_total_bytes(text), 12 * GIB)
	assert_eq(
		MobilePlatformServices.parse_meminfo_total_bytes("MemTotal: 9007199254740991 kB\r\n"),
		9223372036854774784
	)
	for invalid: String in [
		"   ",
		"MemFree: 512 kB",
		"MemTotal: 0 kB",
		"MemTotal: -10 kB",
		"MemTotal: 12 MB",
		"MemTotal: abc kB",
		"MemTotal: 45kB",
		"MemTotal: 9007199254740992 kB",
		"MemTotal: 92233720368547758080 kB",
	]:
		assert_eq(MobilePlatformServices.parse_meminfo_total_bytes(invalid), -1, invalid)
	var mobile: MobilePlatformServices = MobilePlatformServices.new()
	mobile.memory_info = func() -> Dictionary: return {"physical": -1}
	mobile.meminfo_reader = func() -> String: return text
	mobile.adapter_name = func() -> String: return "Adreno (TM) 730"
	mobile.rendering_method = func() -> String: return "mobile"
	assert_eq(mobile.device_tier(), 2)
	mobile.memory_info = func() -> Dictionary: return {"physical": 4 * GIB}
	assert_eq(mobile.device_tier(), 1, "系统物理内存有效时优先采用")
	mobile.memory_info = func() -> Dictionary: return {"physical": 0}
	mobile.meminfo_reader = func() -> String: return ""
	assert_eq(mobile.device_tier(), 0)


func test_control_safe_rect_respects_existing_insets() -> void:
	var view: Vector2 = Vector2(3088, 1440)
	var safe: Rect2 = Rect2(100, 0, 2988, 1440)
	assert_eq(DisplayLayout.control_safe_rect_from(view, safe, 3.75, true, false), safe)
	assert_eq(DisplayLayout.control_safe_rect_from(view, safe, 3.75, false, true), safe)
	var android: Rect2 = DisplayLayout.control_safe_rect_from(view, safe, 3.75, true, true)
	assert_eq(android, Rect2(100, 0, 2988, 1320))
	var top: Rect2 = Rect2(100, 50, 2988, 1390)
	assert_eq(
		DisplayLayout.control_safe_rect_from(view, top, 3.75, true, true),
		Rect2(100, 50, 2988, 1270)
	)
	assert_eq(DisplayLayout.control_safe_rect_from(view, android, 3.75, true, true), android)
	var ios: Rect2 = Rect2(177, 0, 2202, 1116)
	assert_eq(DisplayLayout.control_safe_rect_from(Vector2(2556, 1179), ios, 3.0, true, true), ios)
	assert_eq(DisplayLayout.control_safe_rect_from(view, safe, 100.0, true, true), safe)
	for bad_view: Vector2 in [
		Vector2(-1, 1440), Vector2(3088, 0), Vector2(NAN, 1440), Vector2(3088, INF)
	]:
		assert_eq(DisplayLayout.control_safe_rect_from(bad_view, safe, 3.75, true, true), safe)
	for factor: float in [NAN, INF]:
		assert_eq(DisplayLayout.control_safe_rect_from(view, safe, factor, true, true), safe)
	var negative: Rect2 = Rect2(200, 0, -100, 1440)
	assert_eq(DisplayLayout.control_safe_rect_from(view, negative, 3.75, true, true), negative)
	var invalid: Rect2 = Rect2(NAN, 0, 2988, 1440)
	var kept: Rect2 = DisplayLayout.control_safe_rect_from(view, invalid, 3.75, true, true)
	assert_true(is_nan(kept.position.x))
	assert_eq(kept.size, invalid.size)
	invalid = Rect2(0, 0, INF, 1440)
	assert_eq(DisplayLayout.control_safe_rect_from(view, invalid, 3.75, true, true), invalid)


func _phone(pixels: Vector2i, device: float, safe: Rect2i) -> void:
	UiScale.touch_probe = func() -> bool: return true
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	DisplayLayout.set_safe_area_source(func() -> Array: return [safe, pixels, true])
	await use_size(pixels)
	UiScale.configure(device, 100, Vector2(pixels))
	assert_true(UiScale.is_compact())


func _tablet(percent: int) -> void:
	UiScale.touch_probe = func() -> bool: return true
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	await use_size(Vector2i(2048, 1536))
	UiScale.configure(2.0, percent, Vector2(2048, 1536))
	assert_true(UiScale.is_tablet())


func _check_footer(panel: PreferencesPanel, room: Rect2) -> void:
	var line: Control = panel.find_child("LeaveRow", true, false) as Control
	var boxes: Array[Rect2] = []
	for child: Node in line.get_children():
		if child is Button:
			var box: Rect2 = (child as Button).get_global_rect()
			assert_true(room.encloses(box), str(child.name, box, room))
			for previous: Rect2 in boxes:
				assert_false(box.intersects(previous))
			boxes.append(box)
	assert_eq(boxes.size(), 3)


func _mobile_panel(room: Rect2) -> PreferencesPanel:
	var panel: PreferencesPanel = PreferencesPanel.new()
	add_child_autofree(panel)
	panel.platform = MobilePlatformServices.new()
	panel.leave = {"show": true}
	panel.fit_area(Rect2(room.position + UiScale.size(16, 60), room.size - UiScale.size(32, 76)))
	panel.open(AppSettings.defaults(), TextService.load_from("res://content/text"))
	return panel


func test_large_phone_preferences_apply_compact_margins_immediately() -> void:
	await _phone(Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1440))
	var view: Vector2 = Vector2(3088, 1440)
	UiScale.configure(3.75, 125, view)
	var room: Rect2 = DisplayLayout.control_safe_rect(view)
	var panel: PreferencesPanel = _mobile_panel(DisplayLayout.safe_rect(view))
	for rebuild: bool in [false, true]:
		if rebuild:
			panel._build()
		assert_not_null(panel._body.find_child("Header", true, false).get_node_or_null(^"Title"))
		assert_eq(panel._tabs[0].custom_minimum_size.y, UiScale.target())
		assert_true(panel._tabs[0].get_parent() is VBoxContainer)
		await wait_process_frames(5)
		assert_true(room.encloses(panel.get_global_rect()))
		_check_footer(panel, room)
		assert_gte(panel._first.size.y, UiScale.target(38))


func test_tablet_controls_show_touch_rows_at_normal_and_small_scale() -> void:
	for percent: int in [100, 80]:
		await _tablet(percent)
		var room: Rect2 = Rect2(0, 0, 2048, 1536)
		var panel: PreferencesPanel = _mobile_panel(room)
		panel._show_page(3)
		await wait_process_frames(6)
		_check_footer(panel, room)
		assert_almost_eq(panel.get_global_rect().get_center(), room.get_center(), Vector2.ONE)
		var visible_rows: int = 0
		for row: Button in panel._column.get_children():
			if not row.visible:
				continue
			visible_rows += 1
			assert_gte(row.custom_minimum_size.y, UiScale.target(38))
			assert_true(
				panel._scroll.get_global_rect().encloses(row.get_global_rect()),
				str(row.name, row.get_global_rect(), panel._scroll.get_global_rect())
			)
			assert_gt(row.modulate.a, 0.0)
		assert_eq(visible_rows, 2)
		for key: String in ["TouchMode", "SeaSteering"]:
			var item := panel._column.get_node_or_null(key) as Button
			assert_true(item != null and item.is_visible_in_tree(), key)
		for key: String in ["InputBindings", "CityDefaultRun"]:
			var item := panel._column.get_node_or_null(key) as Button
			assert_true(item == null or not item.is_visible_in_tree(), key)
		assert_false(panel._column.has_node(^"Help"))
		var help := panel.find_child("HelpFooter", true, false) as Button
		assert_true(help.is_visible_in_tree())
		assert_false(help.disabled)
		watch_signals(panel)
		await RealInput.press(self, help)
		assert_signal_emit_count(panel, "help_requested", 1)
		panel.hide()


func test_phone_preferences_keep_tabs_footer_and_multiple_rows_visible() -> void:
	var text: TextService = TextService.load_from("res://content/text")
	for pixels: Vector2i in [Vector2i(3088, 1440), Vector2i(2556, 1179)]:
		if pixels.x == 3088:
			await _phone(pixels, 3.75, Rect2i(100, 0, 2988, 1440))
		else:
			await _phone(pixels, 3.0, Rect2i(177, 0, 2202, 1116))
		var panel: PreferencesPanel = PreferencesPanel.new()
		add_child_autofree(panel)
		panel.platform = MobilePlatformServices.new()
		panel.leave = {"show": true}
		panel.save_source = func() -> SessionSettings: return SessionSettings.new()
		panel.open(AppSettings.defaults(), text)
		var safe: Rect2 = DisplayLayout.safe_rect(Vector2(pixels))
		panel.fit_area(
			Rect2(safe.position + UiScale.size(16, 60), safe.size - UiScale.size(32, 76))
		)
		assert_null(panel.find_child("QuitGame", true, false))
		assert_not_null(panel.find_child("ReturnTitle", true, false))
		var room: Rect2 = DisplayLayout.control_safe_rect(Vector2(pixels))
		for index: int in PreferencesPanel.PAGES.size():
			panel._show_page(index)
			await wait_process_frames(5)
			assert_true(
				room.encloses(panel.get_global_rect()), str(pixels, panel.get_global_rect())
			)
			assert_true(room.encloses(panel._tabs[index].get_global_rect()))
			assert_true(room.encloses(panel.back_button().get_global_rect()))
			var shown_rows: int = 0
			for row: Button in panel._column.get_children():
				if row.visible and panel._scroll.get_global_rect().encloses(row.get_global_rect()):
					assert_gte(row.size.y, UiScale.target())
					shown_rows += 1
			if PreferencesPanel.PAGES[index] == "controls":
				assert_eq(shown_rows, 2, "操作页仅保留触屏操控和海上转向")
			elif PreferencesPanel.PAGES[index] == "extended":
				assert_eq(shown_rows, 3, "三项扩展规则必须都能完整看见")
			else:
				assert_gte(shown_rows, 3, str(pixels, " 页 ", index, " 滚动区 ", panel._scroll.size))
			if PreferencesPanel.PAGES[index] == "sound":
				var pack := panel._column.get_node(^"MusicPack") as Button
				panel._frame_scroll.reveal(pack)
				await wait_process_frames(3)
				assert_true(
					panel._scroll.get_global_rect().grow(1).encloses(pack.get_global_rect())
				)
				assert_same(
					panel._frame_scroll.button_at(pack.get_global_rect().get_center()), pack
				)
		panel.hide()


func test_fleet_shell_centers_in_wide_safe_area() -> void:
	for pixels: Vector2i in [Vector2i(2400, 1080), Vector2i(3088, 1440)]:
		var safe: Rect2i = Rect2i(100, 0, pixels.x - 100, pixels.y)
		await _phone(pixels, 3.75, safe)
		var shell: FleetPanelShell = FleetPanelShell.new()
		add_child_autofree(shell)
		shell.build(ArtResolver.new(), "舰队", UiScale.factor / 1.5)
		var panel: Rect2 = shell._panel.get_global_rect()
		assert_almost_eq(panel.get_center().x, Rect2(safe).get_center().x, 0.5)
		assert_true(Rect2(safe).encloses(panel))


func test_desktop_keeps_quit_and_fleet_offset() -> void:
	UiScale.mobile_layout = false
	UiScale.form_override = -1
	await use_size(Vector2i(1920, 1080))
	var panel: PreferencesPanel = PreferencesPanel.new()
	add_child_autofree(panel)
	panel.leave = {"show": true}
	panel.open(AppSettings.defaults(), TextService.load_from("res://content/text"))
	assert_not_null(panel.find_child("QuitGame", true, false), "未注入平台时保留退出")
	panel.platform = DesktopPlatformServices.new()
	panel.open(AppSettings.defaults(), panel.text_service)
	assert_not_null(panel.find_child("QuitGame", true, false))
	var shell: FleetPanelShell = FleetPanelShell.new()
	add_child_autofree(shell)
	shell.build(ArtResolver.new(), "舰队", 1.0)
	assert_eq(shell._panel.position, FleetPanelShell.PANEL.position)


func test_large_fleet_shell_stays_inside_tablet_and_phone_control_area() -> void:
	await _tablet(125)
	var shell: FleetPanelShell = FleetPanelShell.new()
	add_child_autofree(shell)
	shell.build(ArtResolver.new(), "舰队", UiScale.factor / 1.5)
	assert_true(Rect2(0, 0, 2048, 1536).encloses(shell._panel.get_global_rect()))
	await _phone(Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1440))
	var view: Vector2 = Vector2(3088, 1440)
	var room: Rect2 = DisplayLayout.control_safe_rect(view)
	for percent: int in [125, 150]:
		UiScale.configure(3.75, percent, view)
		shell.build(ArtResolver.new(), "舰队", UiScale.factor / 1.5)
		await wait_process_frames(2)
		assert_true(room.grow(0.01).encloses(shell._panel.get_global_rect()))
		assert_true(room.encloses(shell._done.get_global_rect()))
		assert_almost_eq(shell._panel.get_global_rect().get_center().x, room.get_center().x, 0.5)


func test_phone_fleet_bar_clears_gestures_and_fits_touch_buttons() -> void:
	await _phone(Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1440))
	var bar: HdFleetBar = HdFleetBar.new()
	add_child_autofree(bar)
	bar.set_art(ArtResolver.new())
	var view: Vector2 = Vector2(3088, 1440)
	for safe: Rect2 in [DisplayLayout.safe_rect(view), DisplayLayout.control_safe_rect(view)]:
		bar.place_in(safe, UiScale.factor / 1.5)
		for folded: bool in [true, false]:
			bar.set_collapsed(folded)
			assert_eq(bar.get_global_rect().end.y, 1282.0)
			for button: Button in [bar.chart_button, bar.toggle_button]:
				assert_gte(minf(button.size.x, button.size.y), UiScale.target())
				assert_true(bar.get_global_rect().encloses(button.get_global_rect()))
			assert_false(bar.chart_button.get_rect().intersects(bar.toggle_button.get_rect()))
	# 同一控件切换到已有底部避让的 iOS 安全区，不再额外上移。
	await _phone(Vector2i(2556, 1179), 3.0, Rect2i(177, 0, 2202, 1116))
	bar.place_in(DisplayLayout.safe_rect(Vector2(2556, 1179)), UiScale.factor / 1.5)
	bar.set_collapsed(true)
	assert_eq(bar.get_global_rect().end.y, 1086.0)
	assert_eq(bar.chart_button.size, Vector2(150, 150))
	var detached: HdFleetBar = autofree(HdFleetBar.new())
	detached.place_in(DisplayLayout.control_safe_rect(Vector2(2556, 1179)), UiScale.factor / 1.5)
	assert_eq(detached.get_rect().end.y, 1086.0)


func test_desktop_touch_keeps_fleet_bar_size_across_layout_switches() -> void:
	UiScale.touch_probe = func() -> bool: return true
	UiScale.form_override = -1
	var bar: HdFleetBar = HdFleetBar.new()
	add_child_autofree(bar)
	for window: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		await use_size(window)
		var k: float = UiScale.factor / 1.5
		# 桌面触屏仍按当前桌面字号排版，来回切换后恢复原始几何。
		var expected := Vector2(569, 98) if window.y == 1080 else Vector2(370, 64)
		UiScale.mobile_layout = true
		bar.fit(k)
		UiScale.mobile_layout = false
		bar.fit(k)
		assert_eq(bar.size, expected)
		assert_eq(bar.chart_button.size.x, bar.chart_button.size.y)
		assert_gt(bar.toggle_button.size.x, bar.chart_button.size.x)
		for button: Button in [bar.chart_button, bar.toggle_button]:
			assert_gte(button.size.y, 48.)
			assert_true(bar.get_global_rect().encloses(button.get_global_rect()))


func test_tablet_fleet_bar_preserves_readings_and_contains_buttons() -> void:
	var bar: HdFleetBar = HdFleetBar.new()
	add_child_autofree(bar)
	bar.set_art(ArtResolver.new())
	for percent: int in [100, 80]:
		await _tablet(percent)
		var k: float = UiScale.factor / 1.5
		for folded: bool in [true, false]:
			bar.set_collapsed(folded)
			UiScale.touch_probe = func() -> bool: return false
			bar.fit(k)
			var original: float = bar.chart_button.position.x
			UiScale.touch_probe = func() -> bool: return true
			bar.place_in(Rect2(0, 0, 2048, 1536), k)
			assert_almost_eq(bar.chart_button.position.x, original, 0.5)
			for button: Button in [bar.toggle_button, bar.chart_button]:
				assert_gte(button.position.y, 0.0)
				assert_gte(minf(button.size.x, button.size.y), UiScale.target())
				assert_true(bar.get_global_rect().encloses(button.get_global_rect()))


func _pager() -> RivetPager:
	await _phone(Vector2i(2400, 1080), 3.75, Rect2i(0, 0, 2400, 1080))
	var target: Control = Control.new()
	add_child_autofree(target)
	target.position = Vector2(200, 200)
	target.size = Vector2(800, 600)
	var pager: RivetPager = RivetPager.make(ArtResolver.new(), 1.0)
	target.add_child(pager)
	pager.place(Vector2(400, 0), Vector2(400, 600))
	pager.set_units([Vector2(0, 50), Vector2(50, 100), Vector2(100, 150)], 50)
	pager.bind_swipe(target)
	watch_signals(pager)
	return pager


func _touch(at: Vector2, pressed: bool, canceled: bool = false) -> void:
	var event: InputEventScreenTouch = InputEventScreenTouch.new()
	event.position = at
	event.pressed = pressed
	event.canceled = canceled
	get_viewport().push_input(event, true)


func _drag(at: Vector2) -> void:
	var event: InputEventScreenDrag = InputEventScreenDrag.new()
	event.position = at
	get_viewport().push_input(event, true)


func _mouse(at: Vector2, pressed: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.device = InputEvent.DEVICE_ID_EMULATION
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	get_viewport().push_input(event, true)


func test_swipe_cancellation_gate_and_focus_loss() -> void:
	var pager: RivetPager = await _pager()
	var start: Vector2 = Vector2(500, 500)
	var end: Vector2 = Vector2(500, 320)
	_touch(start, true)
	_touch(start, false, true)
	_drag(end)
	assert_eq(pager.first, 0)
	assert_true(pager._touches.is_empty())
	_touch(Vector2(100, 500), true)
	_drag(end)
	_touch(end, false)
	assert_eq(pager.first, 0)
	pager.swipe_gate = func() -> bool: return false
	_touch(start, true)
	pager.swipe_gate = Callable()
	_drag(end)
	_touch(end, false)
	assert_eq(pager.first, 0)
	_touch(start, true)
	pager.swipe_gate = func() -> bool: return false
	_drag(end)
	_touch(end, false)
	assert_signal_not_emitted(pager, "turned")
	pager.swipe_gate = Callable()
	for what: int in [
		Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT, Node.NOTIFICATION_APPLICATION_FOCUS_OUT
	]:
		_touch(start, true)
		pager.notification(what)
		_drag(end)
		assert_eq(pager.first, 0)
		assert_true(pager._touches.is_empty())
	_touch(start, true)
	_drag(end)
	assert_eq(pager.first, 1)
	pager.hide()
	assert_eq(pager._swiped_touch, -1)
	assert_true(pager._touches.is_empty())
	assert_false(pager._eat_mouse_release)


func test_swipe_consumes_drag_and_both_releases_even_at_page_limits() -> void:
	var recorder: InputRecorder = InputRecorder.new()
	add_child_autofree(recorder)
	var pager: RivetPager = await _pager()
	var row: Button = Button.new()
	pager.get_parent_control().add_child(row)
	row.size = Vector2(800, 600)
	watch_signals(row)
	var start: Vector2 = Vector2(500, 500)
	for at: int in [0, 2, 1]:
		pager.go(at)
		var end: Vector2 = start + Vector2(0, 160 if at == 0 else -160)
		_touch(start, true)
		_mouse(start, true)
		assert_true(row.has_focus())
		recorder.events.clear()
		_drag(end)
		_drag(end)
		_touch(end, false)
		_mouse(end, false)
		assert_true(recorder.events.is_empty(), "拖动和两种释放均已消费")
		assert_false(row.has_focus())
		assert_false(row.is_pressed())
		assert_signal_not_emitted(row, "pressed")
		if at != 1:
			assert_signal_not_emitted(pager, "turned")
			assert_eq(pager.first, at)
	assert_signal_emit_count(pager, "turned", 1)
	# 下一次轻点不能被残留的拖拽状态吞掉。
	_touch(start, true)
	_mouse(start, true)
	_touch(start, false)
	_mouse(start, false)
	assert_signal_emit_count(row, "pressed", 1)


func test_inward_touch_rivet_keeps_clear_of_tabs_above() -> void:
	var pager: RivetPager = await _pager()
	var upper: Vector2 = Vector2(400, 100)
	pager.inward = true
	pager.place(upper, Vector2(400, 600))
	pager.go(1)
	var half: float = FacilityScrollHint.SLOT_SIZE.y * 0.75
	assert_gte(pager.up.position.y, upper.y - half)
	assert_gte(pager.up.size.y, UiScale.target())
	assert_eq(pager.up.position + pager.up._slot.get_rect().get_center(), upper)


func test_rivets_trim_outside_hot_area_without_covering_last_row() -> void:
	var pager: RivetPager = await _pager()
	var target: Control = pager.get_parent_control()
	target.position = Vector2(200, 40)
	target.scale = Vector2(1.25, 1.25)
	pager.place(Vector2(400, 0), Vector2(400, 712))
	var half: float = FacilityScrollHint.SLOT_SIZE.y * 0.75
	assert_lte(pager.up.get_rect().end.y, half + 0.5)
	assert_gte(pager.down.position.y, 712 - half - 0.5)
	assert_lt(pager.down.size.y, UiScale.target())
	assert_lte(pager.down.get_global_rect().end.y, 960.7)
	assert_almost_eq(pager.down._slot.get_global_rect().get_center().y, 930.0, 0.5)
	assert_eq(RivetPager.swipe_direction(Vector2(NAN, -180), 3.75), 0)
	assert_eq(RivetPager.swipe_direction(Vector2(0, INF), 3.75), 0)
	assert_eq(RivetPager.swipe_direction(Vector2(0, -180), NAN), 0)
	assert_eq(RivetPager.swipe_direction(Vector2(0, -180), INF), 0)
	# 视口 x=1100 在变换后的目标内，在未缩放的局部矩形外。
	_touch(Vector2(1100, 500), true)
	_drag(Vector2(1100, 320))
	_touch(Vector2(1100, 320), false)
	assert_eq(pager.first, 1)


func test_rivets_keep_art_center_and_swipe_once_per_finger() -> void:
	var pager: RivetPager = await _pager()
	for hint: FacilityScrollHint in [pager.up, pager.down]:
		assert_gte(hint.size.y, UiScale.target())
		var center: Vector2 = hint._slot.get_global_rect().get_center()
		assert_eq(center, Vector2(600, 200 if hint == pager.up else 800))
	assert_eq(RivetPager.swipe_direction(Vector2(0, -135), 3.75), 0)
	assert_eq(RivetPager.swipe_direction(Vector2(200, -145), 3.75), 0)
	var press: InputEventScreenTouch = InputEventScreenTouch.new()
	press.pressed = true
	press.position = Vector2(500, 500)
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.position = Vector2(500, 350)
	get_viewport().push_input(press, true)
	get_viewport().push_input(drag, true)
	get_viewport().push_input(drag, true)
	assert_eq(pager.first, 1)
	assert_signal_emit_count(pager, "turned", 1)
	press.pressed = false
	get_viewport().push_input(press, true)
	press.pressed = true
	drag.position = Vector2(500, 650)
	get_viewport().push_input(press, true)
	get_viewport().push_input(drag, true)
	assert_eq(pager.first, 0)
	assert_signal_emit_count(pager, "turned", 2)
	press.pressed = false
	get_viewport().push_input(press, true)
	# 第二指加入时取消整次滑动。之后解绑，列表不再响应新的触摸。
	drag.position = Vector2(500, 350)
	for pressed: bool in [true, false]:
		for index: int in [0, 1]:
			press.index = index
			press.pressed = pressed
			get_viewport().push_input(press, true)
		if pressed:
			get_viewport().push_input(drag, true)
	pager.bind_swipe(null)
	press.index = 0
	press.pressed = true
	get_viewport().push_input(press, true)
	get_viewport().push_input(drag, true)
	press.pressed = false
	get_viewport().push_input(press, true)
	assert_eq(pager.first, 0)
	assert_signal_emit_count(pager, "turned", 2)
