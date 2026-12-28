# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 手机系统页、行情与平板只留细条，真实列表仍可拖动、跳首末、点选末行。桌面保留翻页按钮。
extends HdReleaseTest

var _saved: Array
var _text: TextService
var _answers: Array[Choice] = []


func before_each() -> void:
	_saved = [
		UiScale.mobile_layout,
		UiScale.form_override,
		UiScale.touch_probe,
		HdMenuLayout.art,
		HdKeyHints.last_device,
		DisplayLayout._safe_area_source
	]
	await super.before_each()
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
	HdMenuLayout.art = ArtResolver.new()
	_text = TextService.load_from("res://content/text")
	_answers.clear()


func after_each() -> void:
	UiScale.mobile_layout = _saved[0]
	UiScale.form_override = _saved[1]
	UiScale.touch_probe = _saved[2]
	HdMenuLayout.art = _saved[3]
	HdKeyHints.last_device = _saved[4]
	var source: Callable = _saved[5]
	DisplayLayout.set_safe_area_source(source)
	await super.after_each()


func _screen(pixels: Vector2i, dpi: float, percent: int, mobile: bool = true) -> void:
	UiScale.mobile_layout = mobile
	HdKeyHints.last_device = &"touch" if mobile else &"mouse"
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [Rect2i(Vector2i.ZERO, pixels), pixels, mobile]
	)
	await use_size(pixels)
	UiScale.configure(dpi, percent, Vector2(pixels))
	assert_eq(UiScale.is_tablet(), mobile)


func _bar(scroll: ScrollContainer, settings: bool = false) -> void:
	var bar := scroll.get_v_scroll_bar()
	assert_eq(scroll.vertical_scroll_mode, ScrollContainer.SCROLL_MODE_AUTO)
	assert_true(bar.is_visible_in_tree(), str(scroll.name))
	assert_gt(bar.max_value, bar.page)
	assert_eq(bar.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(bar.focus_mode, Control.FOCUS_NONE)
	assert_between(bar.size.x / UiScale.device_factor, 6.0, 8.0)
	var grip := bar.get_theme_stylebox(&"grabber")
	assert_true(grip is StyleBoxTexture if settings else grip is StyleBoxFlat)
	assert_gte(scroll.scroll_deadzone, ceili(6 * UiScale.device_factor))


func _no_hints(controller: FrameScrollController) -> void:
	for hint: FacilityScrollHint in [controller.up, controller.down]:
		assert_false(hint.visible)
		assert_false(hint._slot.visible or hint._clasp.visible)
		assert_true(hint.disabled)
		assert_eq(hint.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func _drag_release(scroll: ScrollContainer) -> void:
	var start := scroll.global_position + scroll.size * Vector2(0.20, 0.75)
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = start
	get_viewport().push_input(touch)
	var drag := InputEventScreenDrag.new()
	drag.position = start - Vector2(0, scroll.size.y * 0.5)
	drag.relative = drag.position - start
	get_viewport().push_input(drag)
	var release := InputEventScreenTouch.new()
	release.pressed = false
	release.position = drag.position
	get_viewport().push_input(release)


func _flick(scroll: ScrollContainer) -> void:
	_drag_release(scroll)
	await wait_process_frames(3)
	assert_gt(scroll.scroll_vertical, 0)


func test_tablet_sound_page_switches_without_stale_hits() -> void:
	await _screen(Vector2i(3040, 1904), 2.75, 100)
	var panel := PreferencesPanel.new()
	add_child_autofree(panel)
	panel.platform = MobilePlatformServices.new()
	panel.save_source = func() -> SessionSettings: return SessionSettings.new()
	panel.open(AppSettings.defaults(), _text)
	panel.fit_area(DisplayLayout.control_safe_rect(Vector2(screen)))
	panel._show_page(1)
	await wait_process_frames(6)
	var volume: Control = panel._column.get_node(^"MusicVolume/SettingsRow/Value")
	assert_eq(volume.get_parent_control().size.x - volume.get_rect().end.x, SettingsRows.unit(12))
	var controller := panel._frame_scroll
	var scroll := panel._scroll
	_bar(scroll, true)
	_no_hints(controller)
	assert_almost_eq(scroll.size.x, panel._scroll_panel.size.x, 1.0)
	var before := panel.values.duplicate(true)
	await _flick(scroll)
	assert_eq(panel.values, before)
	var last: Button = panel._column.get_node(^"OriginalSfx")
	assert_eq(last.modulate.a, 1.0)
	assert_same(controller.button_at(last.get_global_rect().get_center()), last)
	await RealInput.press(self, panel._tabs[3])
	assert_eq(panel.page, 3)
	await wait_process_frames(4)
	var bar := scroll.get_v_scroll_bar()
	var rows := controller.rows()
	var info := (
		"操作页 %d 行，视口 %s，列 %s，范围 %s，页高 %s"
		% [rows.size(), scroll.size, panel._column.size, bar.max_value, bar.page]
	)
	# 操作页可只在底栏提供帮助；列表中若另建入口，也须能命中。
	var expected: Array[Control] = [
		panel._column.get_node(^"TouchMode") as Button,
		panel._column.get_node(^"SeaSteering") as Button,
	]
	var help := panel._column.get_node_or_null(^"Help") as Button
	if help != null:
		expected.append(help)
	assert_eq(rows, expected, info)
	var footer := panel._body.find_child("HelpFooter", true, false) as Button
	assert_true(is_instance_valid(footer) and footer.is_visible_in_tree(), info)
	assert_false(bar.visible, info)
	assert_lte(bar.max_value, bar.page, info)
	assert_eq(scroll.scroll_vertical, 0, info)
	assert_eq(panel._column.size.x, scroll.size.x - UiScale.ui_px(ParchmentSkin.GUTTER), info)
	for row: Control in rows:
		var detail := str(info, " ", row.name, " ", row.get_rect())
		assert_true(scroll.get_global_rect().encloses(row.get_global_rect()), detail)
		assert_eq(row.modulate.a, 1.0, detail)
		assert_same(controller.button_at(row.get_global_rect().get_center()), row, detail)
	_no_hints(controller)
	await RealInput.press(self, panel._tabs[1])
	await wait_process_frames(4)
	_bar(scroll, true)
	_no_hints(controller)
	assert_eq(scroll.scroll_vertical, 0)
	await RealInput.press(self, panel._back)
	assert_false(panel.visible)


func test_tablet_gallery_flick_and_fixed_back() -> void:
	await _screen(Vector2i(2048, 1536), 2.0, 150)
	var gallery := StoryGallery.new()
	add_child_autofree(gallery)
	gallery.open(_text)
	await wait_process_frames(6)
	_bar(gallery._scroll)
	_no_hints(gallery._frame_scroll)
	var back := gallery.back_button.get_global_rect()
	assert_lt(gallery._scroll.get_global_rect().end.y, back.position.y)
	await _gallery_jump(gallery)
	_no_hints(gallery._frame_scroll)
	assert_eq(gallery.back_button.get_global_rect(), back)
	await RealInput.press(self, gallery.back_button)
	assert_false(gallery.visible)


func test_tablet_table_reclaims_bands_and_keeps_jump_keys() -> void:
	await _screen(Vector2i(2048, 1536), 2.0, 100)
	var spec := TableMenuSpec.new()
	spec.columns = [TextRef.ui("ledger.goods")]
	for i: int in 24:
		spec.options.append(MenuOption.make(i, TextRef.ui("ledger.goods")))
	var panel := ListPanel.new()
	add_child_autofree(panel)
	panel.build(spec, _text.plain)
	panel.fit_area(Vector2(800, 600))
	await wait_process_frames(5)
	_bar(panel._row_scroll)
	_no_hints(panel._frame_scroll)
	assert_false(panel._top_mechanism_gap.visible)
	assert_false(panel._bottom_mechanism_gap.visible)
	assert_gte(panel.rows_per_page, 5)
	for key: Key in [KEY_END, KEY_HOME]:
		for pressed: bool in [true, false]:
			var event := InputEventKey.new()
			event.keycode = key
			event.physical_keycode = key
			event.pressed = pressed
			get_viewport().push_input(event)
		await wait_process_frames(4)
		assert_eq(panel.page, panel.page_count() - 1 if key == KEY_END else 0)
		assert_true(panel.buttons[0].has_focus())
		_no_hints(panel._frame_scroll)


func _market() -> GameUi:
	var ui := GameUi.new()
	add_child_autofree(ui)
	ui.text_service = _text
	ui.answered.connect(func(answer: Choice) -> void: _answers.append(answer))
	var options: Array[MenuOption] = []
	for category: int in 10:
		options.append(MenuOption.make(category, MarketRateFlow.category_name(category)))
	var lines: Array[Dictionary] = []
	for index: int in MarketRateFlow.SCREEN_ROWS * MarketRateFlow.COLUMNS:
		lines.append(
			{"name": TextRef.ui("ledger.goods"), "goods_id": index, "asking": 1234, "paying": 999}
		)
	ui.choose(MarketRateFlow._ledger(options, 0, lines, TextRef.ui("ledger.market")))
	await wait_process_frames(6)
	return ui


func test_tablet_market_category_and_quotes_scroll_independently() -> void:
	await _screen(Vector2i(3040, 1904), 2.75, 150)
	var ui := await _market()
	var view := A3Screens.of(ui).ledger
	var left := view._list
	var right := view._reading
	for scroll: ScrollContainer in [left, right]:
		_bar(scroll, true)
		assert_false(scroll.has_node(^"Rivets"))
		assert_lt(view.back_button().get_global_rect().end.y, scroll.global_position.y)
		var edge := scroll.get_v_scroll_bar().global_position.x
		for node: Node in scroll.find_children("*", "Label", true, false):
			var label := node as Label
			assert_lte(label.get_global_rect().end.x, edge + 1.0, label.text)
		await RealInput.wheel(
			get_tree(), get_viewport(), scroll.get_global_rect().get_center(), false
		)
		assert_gt(scroll.scroll_vertical, 0)
		if scroll == left:
			assert_eq(right.scroll_vertical, 0)
	assert_true(_answers.is_empty())
	left.scroll_vertical = 100000
	await wait_process_frames(3)
	var last := view.rows()[-1]
	assert_true(left.get_global_rect().grow(1).encloses(last.get_global_rect()))
	assert_gte(last.size.y, ceilf(48 * UiScale.device_factor))
	await RealInput.press(self, last)
	assert_eq(_answers.size(), 1)
	if not _answers.is_empty():
		assert_eq(_answers[0].value, 9)


func test_desktop_market_bar_and_wheel() -> void:
	await _screen(Vector2i(1920, 1080), 1.0, 100, false)
	var ui := await _market()
	var view := A3Screens.of(ui).ledger
	var scroll := view._list
	assert_eq(scroll.vertical_scroll_mode, ScrollContainer.SCROLL_MODE_AUTO)
	assert_true(scroll.get_v_scroll_bar().is_visible_in_tree())
	assert_eq(scroll.get_v_scroll_bar().mouse_filter, Control.MOUSE_FILTER_STOP)
	await RealInput.wheel(get_tree(), get_viewport(), scroll.get_global_rect().get_center(), false)
	assert_gt(scroll.scroll_vertical, 0)
	assert_true(_answers.is_empty())
	await RealInput.press(self, view.back_button())
	assert_eq(_answers.size(), 1)
	if not _answers.is_empty():
		assert_true(_answers[0].cancelled)


## 全锁列表没有可聚焦的行。松手当帧按 End，再按 Home，惯性不得改写新位置。
func _gallery_jump(gallery: StoryGallery) -> void:
	gallery.back_button.grab_focus()
	var scroll := gallery._scroll
	_drag_release(scroll)
	assert_gt(scroll.scroll_vertical, 0)
	assert_true(gallery._frame_scroll._moving)
	for key: Key in [KEY_END, KEY_HOME]:
		for pressed: bool in [true, false]:
			var event := InputEventKey.new()
			event.keycode = key
			event.physical_keycode = key
			event.pressed = pressed
			get_viewport().push_input(event)
		await wait_process_frames(4)
		var bar := scroll.get_v_scroll_bar()
		assert_false(gallery._frame_scroll._moving)
		assert_eq(scroll.scroll_vertical, roundi(bar.max_value - bar.page) if key == KEY_END else 0)
		assert_true(gallery.back_button.has_focus())


func _phone(percent: int) -> Rect2:
	UiScale.mobile_layout = true
	HdKeyHints.last_device = &"touch"
	var size_px := Vector2i(1280, 720)
	var area := Rect2i(0, 0, 1280, 648)
	DisplayLayout.set_safe_area_source(func() -> Array: return [area, size_px, true])
	await use_size(size_px)
	UiScale.configure(2.25, percent, Vector2(size_px))
	assert_true(UiScale.is_compact())
	assert_eq(DisplayLayout.control_safe_rect(Vector2(size_px)), Rect2(area))
	return Rect2(area)


func _compact_button(button: Button, safe: Rect2, minimum: float) -> void:
	assert_true(button.is_visible_in_tree())
	assert_true(safe.encloses(button.get_global_rect()))
	assert_gte(button.size.y, minimum)
	assert_between(button.size.x, 1.50 * minimum, 1.70 * minimum)
	assert_false(TextFit.button_overflows(button))
	var box := button.get_theme_stylebox(&"normal") as StyleBoxTexture
	var drawn := button.size.y + box.expand_margin_top + box.expand_margin_bottom
	assert_between(drawn, minimum * 0.64, minimum * 0.70)


func _whole(scroll: ScrollContainer, column: Control, minimum: float) -> int:
	var count: int = 0
	var bottom: float = scroll.global_position.y - 1
	for row: Button in column.get_children():
		if not row.visible or not scroll.get_global_rect().grow(1).encloses(row.get_global_rect()):
			continue
		assert_eq(row.modulate.a, 1.0, str(row.name))
		assert_gte(row.size.y, minimum)
		assert_gte(row.global_position.y, bottom)
		bottom = row.get_global_rect().end.y
		count += 1
	return count


func test_phone_shipyard_scrolls_to_last_offer_without_rivets() -> void:
	await _phone(100)
	var ui := GameUi.new()
	add_child_autofree(ui)
	ui.text_service = _text
	var options: Array[MenuOption] = []
	for i: int in range(1, 11):
		options.append(MenuOption.make(i, TextRef.ui("shipyard.figurehead", [i])))
	ui.choose(ShipyardRemodelFlow._figurehead_list(options, 1))
	await wait_process_frames(5)
	var pick := A3Screens.of(ui).pick_list
	assert_false(pick._scroll.has_node(^"Rivets"))
	_bar(pick._scroll, true)
	_no_hints(pick._frame_scroll)
	assert_gt(_whole(pick._scroll, pick._list, 108), 0)
	await _flick(pick._scroll)
	assert_true(ui.active)
	pick._focus_row(9)
	await wait_process_frames(4)
	assert_true(pick._scroll.get_global_rect().grow(1).encloses(pick.rows()[-1].get_global_rect()))
	ui.cancel()
	ui.choose(PickListSpec.make_pick(&"shipyard.repair.ship", options))
	await wait_process_frames(5)
	_bar(pick._scroll, true)
	assert_false(pick._scroll.has_node(^"Rivets"))
	ui.cancel()
	var guns := MenuSpec.make(&"fleet.cannon")
	guns.context["ship_uid"] = 12
	for i: int in 7:
		var option := MenuOption.make(i, TextRef.ui("common.yes"))
		option.cells = EquipFlow.stats_cells(FleetShip.new(), i + 1)
		guns.options.append(option)
	ui.choose(guns)
	await wait_process_frames(5)
	var view := A3Screens.of(ui).choice
	var scroll := view._scroll.scroll
	_bar(scroll, true)
	_no_hints(view._scroll)
	assert_gt(_whole(scroll, view._scroll.column, 108), 0)
	await _flick(scroll)
	assert_true(ui.active)
	view.rows()[-1].grab_focus()
	await wait_process_frames(4)
	assert_true(scroll.get_global_rect().grow(1).encloses(view.rows()[-1].get_global_rect()))
	ui.cancel()


func test_tablet_scaled_cannon_bar_stays_inside_safe_area() -> void:
	await _screen(Vector2i(3040, 1904), 2.75, 150)
	var ui := GameUi.new()
	add_child_autofree(ui)
	ui.text_service = _text
	var guns := MenuSpec.make(&"fleet.cannon")
	guns.context["ship_uid"] = 12
	for i: int in 7:
		guns.options.append(MenuOption.make(i, TextRef.ui("common.yes")))
	ui.choose(guns)
	await wait_process_frames(5)
	var view := A3Screens.of(ui).choice
	var scroll := view._scroll.scroll
	_bar(scroll, true)
	assert_true(get_viewport().get_visible_rect().encloses(view._panel.get_global_rect()))
	assert_true(
		get_viewport().get_visible_rect().encloses(scroll.get_v_scroll_bar().get_global_rect())
	)
	await _flick(scroll)
	ui.cancel()


func test_phone_sound_rows_and_controls_help() -> void:
	for percent: int in [100, 150]:
		var safe := await _phone(percent)
		var panel := PreferencesPanel.new()
		add_child(panel)
		panel.platform = MobilePlatformServices.new()
		panel.leave = {"show": true}
		panel.save_source = func() -> SessionSettings: return SessionSettings.new()
		panel.open(AppSettings.defaults(), _text)
		panel.fit_area(safe)
		await RealInput.press(self, panel._tabs[1])
		await wait_process_frames(5)
		assert_eq(panel.page, 1)
		assert_true(safe.encloses(panel.get_global_rect()))
		assert_between(panel.size.x / safe.size.x, 0.84, 0.88)
		assert_between(panel.size.y / safe.size.y, 0.84, 0.88)
		assert_eq(panel._back.size, Vector2.ONE * 99)
		var scroll := panel._scroll
		_bar(scroll, true)
		_no_hints(panel._frame_scroll)
		assert_almost_eq(scroll.size.x, panel._scroll_panel.size.x, 1.0)
		assert_gte(_whole(scroll, panel._column, 99), 2 if percent == 100 else 1)
		var hits: Array[Rect2] = [scroll.get_global_rect(), panel._subtitle.get_global_rect()]
		var leave := panel._body.find_child("ReturnTitle", true, false) as Button
		for button: Button in panel._tabs + [panel._restore, leave, panel._back]:
			var rect := button.get_global_rect()
			assert_true(panel.get_global_rect().encloses(rect))
			assert_false(TextFit.button_overflows(button), button.text)
			assert_gte(minf(rect.size.x, rect.size.y), 99.0)
			for prior: Rect2 in hits:
				assert_false(prior.intersects(rect), str(button.name))
			hits.append(rect)
		var before := panel.values.duplicate(true)
		await _flick(scroll)
		assert_eq(panel.values, before)
		await RealInput.press(self, panel._tabs[3])
		await wait_process_frames(4)
		assert_eq(panel.page, 3)
		if percent == 100:
			assert_eq(_whole(scroll, panel._column, 99), 2)
			assert_false(scroll.get_v_scroll_bar().visible)
		else:
			# 放大说明折行后，每项都必须能单独、完整地滚入可点范围。
			for row: Control in panel._frame_scroll.rows():
				panel._frame_scroll.reveal(row)
				await wait_process_frames(3)
				assert_true(scroll.get_global_rect().grow(1).encloses(row.get_global_rect()))
				assert_eq(row.modulate.a, 1.0)
		var help := panel._body.find_child("HelpFooter", true, false) as Button
		assert_gte(help.size.y, 99.0)
		for rect: Rect2 in hits:
			assert_false(help.get_global_rect().intersects(rect))
		watch_signals(panel)
		await RealInput.press(self, help, Vector2(0.5, 0.08))
		assert_signal_emit_count(panel, "help_requested", 1)
		clear_signal_watcher()
		panel.free()


## 标题画面打开的声音页没有存档开关。三位数音量不能压到滑条，切页保留原纸面。
func test_phone_settings_area_and_long_labels() -> void:
	for percent: int in [100, 150]:
		var safe := await _phone(percent)
		var panel := PreferencesPanel.new()
		add_child(panel)
		panel.platform = MobilePlatformServices.new()
		var settings: Dictionary = AppSettings.defaults()
		settings["volume"]["music"] = 100
		panel.open(settings, _text)
		panel.fit_area(safe)
		panel._show_page(1)
		await wait_process_frames(5)
		var frame := panel.get_global_rect()
		assert_between(frame.size.x / safe.size.x, 0.84, 0.88)
		assert_almost_eq(frame.get_center(), safe.get_center(), Vector2.ONE)
		assert_gte(_whole(panel._scroll, panel._column, 99), 2 if percent == 100 else 1)
		var value: Control = panel._column.get_node(^"MusicVolume/SettingsRow/Value")
		assert_true(value.get_parent_control().get_global_rect().encloses(value.get_global_rect()))
		var hit: Control = value.get_node(^"Hit")
		var amount: Label = value.get_node(^"Amount")
		assert_eq(amount.text, "100%")
		assert_gte(hit.size.y, 99.0)
		assert_gte(hit.size.x, 198.0)
		var font := amount.get_theme_font(&"font")
		var digits := font.get_string_size(
			amount.text, HORIZONTAL_ALIGNMENT_LEFT, -1, amount.get_theme_font_size(&"font_size")
		)
		assert_lte(hit.get_global_rect().end.x + digits.x + 4, amount.get_global_rect().end.x)
		for index: int in PreferencesPanel.PAGES.size():
			panel._show_page(index)
			await wait_process_frames(4)
			assert_eq(panel.get_global_rect(), frame)
			for row: Button in panel._frame_scroll.rows():
				var label: Label = row.get_node(^"SettingsRow/Name")
				assert_false(TextFit.overflows(label), label.text)
				row.grab_focus()
				var desc: Label = row.get_node(^"SettingsRow/Description")
				assert_true(row.get_global_rect().encloses(desc.get_global_rect()), desc.text)
				var steps: Control = row.get_node(^"SettingsRow/Value")
				if steps.has_node(^"Previous"):
					var prev: Control = steps.get_node(^"Previous")
					var next: Control = steps.get_node(^"Next")
					assert_gte(prev.size.x, 99.0)
					assert_gte(next.size.x, 99.0)
					assert_false(prev.get_global_rect().intersects(next.get_global_rect()))
		panel.free()


func test_phone_gallery_three_rows_and_jump_during_flick() -> void:
	for percent: int in [100, 150]:
		var safe := await _phone(percent)
		var gallery := StoryGallery.new()
		add_child(gallery)
		gallery.open(_text)
		await wait_process_frames(6)
		_bar(gallery._scroll)
		_no_hints(gallery._frame_scroll)
		assert_gte(_whole(gallery._scroll, gallery._column, 108), 3)
		for button: Button in [gallery.back_button, gallery._replay_button]:
			_compact_button(button, safe, 108)
			assert_false(gallery._scroll.get_global_rect().intersects(button.get_global_rect()))
		assert_lt(
			gallery._caption.get_global_rect().end.x, gallery._replay_button.global_position.x
		)
		await _gallery_jump(gallery)
		await RealInput.press(self, gallery.back_button, Vector2(0.5, 0.92))
		assert_false(gallery.visible)
		gallery.free()


func test_phone_market_shows_three_categories_and_seven_prices() -> void:
	for percent: int in [100, 150]:
		var safe := await _phone(percent)
		var ui := await _market()
		var view := A3Screens.of(ui).ledger
		var left := view._list
		var right := view._reading
		assert_eq(UiGeometry.violations(view.back_button(), &"square", safe), PackedStringArray())
		assert_false(left.get_global_rect().intersects(right.get_global_rect()))
		assert_false(view._note.get_global_rect().intersects(view.back_button().get_global_rect()))
		for scroll: ScrollContainer in [left, right]:
			_bar(scroll, true)
			assert_false(scroll.has_node(^"Rivets"))
			assert_lt(view._note.get_global_rect().end.y, scroll.global_position.y)
			var column := (
				scroll.find_children("*", "VBoxContainer", false, false)[0] as VBoxContainer
			)
			assert_gte(_whole(scroll, column, 108 if scroll == left else 99), 3)
			for node: Node in column.find_children("*", "Label", true, false):
				var label := node as Label
				assert_lte(
					label.get_global_rect().end.x, scroll.get_v_scroll_bar().global_position.x + 1
				)
			await RealInput.wheel(
				get_tree(), get_viewport(), scroll.get_global_rect().get_center(), false
			)
			assert_gt(scroll.scroll_vertical, 0)
			if scroll == left:
				assert_eq(right.scroll_vertical, 0)
		assert_true(_answers.is_empty())
		await RealInput.press(self, view.back_button(), Vector2(0.5, 0.08))
		assert_eq(_answers.size(), 1)
		if not _answers.is_empty():
			assert_true(_answers[0].cancelled)
		_answers.clear()
		ui.queue_free()
		await wait_process_frames(2)
