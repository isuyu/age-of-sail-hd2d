# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 手机和平板共用的对白预排、名单暗幕与触屏面板，桌面按原 HD 规格核对。
extends HdReleaseTest

const Small = preload("res://tests/game/test_small_phone_batch12.gd")
const Slots = preload("res://tests/game/test_phone_compact_batch7.gd")
const S22: Array = ["S22", 3088, 1440, 3.75, 100, 1440]
const PAD: Array = ["Pad", 2160, 1620, 2.0, 0, 1620]
const PAD32: Array = ["Pad32", 2160, 1440, 2.0, 0, 1440]
const DESKTOP: Array = ["PC", 1280, 720, 1.0, 0, 720]
const SHORT: String = "若昂先生，你如果有什么困难就去酒馆吧。"
const LONG: String = "第一行\n二\n三\n四\n五\n六\n七\n八\n九\n十\n十一\n十二\n十三\n十四\n十五\n十六\n十七\n十八\n十九\n二十"

var _old: Array
var _text: TextService
var _safe: Rect2
var _device: float


func before_each() -> void:
	_old = [
		UiScale.touch_probe,
		UiScale.mobile_layout,
		UiScale.form_override,
		HdMenuLayout.art,
		HdKeyHints.last_device,
		UiSkinHd.locale,
		HdMenuLayout.bottom_align,
		HdMenuLayout.anchor
	]
	await super.before_each()
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
	HdMenuLayout.art = ArtResolver.new()
	HdMenuLayout.bottom_align = false
	HdMenuLayout.anchor = Rect2()
	_text = TextService.load_from("res://content/text")


func after_each() -> void:
	UiScale.touch_probe = _old[0]
	UiScale.mobile_layout = _old[1]
	UiScale.form_override = _old[2]
	HdMenuLayout.art = _old[3]
	HdKeyHints.last_device = _old[4]
	var locale: StringName = _old[5]
	UiSkinHd.set_locale(locale)
	HdMenuLayout.bottom_align = _old[6]
	HdMenuLayout.anchor = _old[7]
	DisplayLayout.reset_safe_area_source()
	await super.after_each()


func _devices() -> Array:
	return [S22, PAD, PAD32] + Small.DEVICES.slice(0, 7) + [Small.DEVICES[8]]


func _screen(config: Array) -> void:
	var width: int = config[1]
	var height: int = config[2]
	var left: int = config[4]
	var bottom: int = config[5]
	_device = config[3]
	var pixels := Vector2i(width, height)
	var area := Rect2i(left, 0, width - left, bottom)
	UiScale.mobile_layout = config[0] != "PC"
	HdKeyHints.last_device = &"touch" if UiScale.mobile_layout else &"mouse"
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [area, pixels, UiScale.mobile_layout]
	)
	await use_size(pixels)
	UiScale.configure(_device, 100, Vector2(screen))
	_safe = DisplayLayout.control_safe_rect(Vector2(screen))


func _skin(locale: StringName = &"zh_Hans") -> Theme:
	UiSkinHd.set_locale(locale)
	var skin := Theme.new()
	skin.default_font = FontResolver.new().resolve(locale)
	UiSkin.apply(skin, HdMenuLayout.art)
	return skin


func _box() -> GameTextBox:
	var box := GameTextBox.new()
	add_child(box)
	box.set_process(false)
	box._panel.theme = _skin()
	box.portrait.resolver = HdMenuLayout.art
	box.set_continue_art(HdMenuLayout.art)
	return box


func _message(line: String) -> FormattedText:
	var message := FormattedText.new()
	message.text = line
	return message


func _check_text(box: GameTextBox, whole: bool = true) -> void:
	var panel: Rect2 = box.panel_rect()
	var body: Rect2 = box._body.get_global_rect()
	var arrow: Rect2 = box._continue.get_global_rect()
	var tag: String = str(screen, " ", UiScale.user_factor, " ", panel, body, arrow)
	assert_true(_safe.grow_side(SIDE_BOTTOM, screen.y - _safe.end.y).grow(1).encloses(panel), tag)
	assert_almost_eq(panel.end.y, float(screen.y), 1.0, tag)
	assert_lte(body.end.y, _safe.end.y + 1.0, tag)
	assert_lte(arrow.end.y, _safe.end.y, tag)
	assert_true(panel.grow(1).encloses(body) and panel.encloses(arrow), tag)
	assert_lte(body.end.x, arrow.position.x, tag)
	assert_false(box._body.get_v_scroll_bar().visible, tag)
	assert_false(box._body.scroll_active, tag)
	assert_ne(box._advance_row.get_parent(), box._body_column)
	if whole:
		assert_gte(body.size.y + 0.5, float(box._body.get_content_height()), tag)
	var plate: Label = box.get_node(^"HdSpeaker")
	if plate.visible:
		assert_lte(plate.get_global_rect().end.y, body.position.y, tag)


func _type(box: GameTextBox, line: String, whole: bool = true) -> void:
	box._start(_message(line))
	var start: Rect2 = box.panel_rect()
	assert_eq(box.rendered, "")
	assert_eq(box._advance_row.modulate.a, 0.0)
	box.tick(0.05)
	await wait_process_frames(2)
	assert_eq(box.panel_rect(), start)
	box.tick(30.0)
	await wait_process_frames(2)
	assert_eq(box.panel_rect(), start)
	assert_eq(box._advance_row.modulate.a, 1.0)
	_check_text(box, whole)


func test_classic_and_paging() -> void:
	for config: Array in _devices():
		await _screen(config)
		var box := _box()
		box.set_speaker("工匠", null)
		var heights: Array[float] = []
		for index: int in 3:
			await _type(box, SHORT + "\n下一行".repeat(index))
			heights.append(box.panel_rect().size.y)
			assert_eq(box._page_rows, index + 1)
			assert_lte(box._body.size.y - box._body.get_content_height(), 4.0)
		assert_lt(heights[0], heights[1])
		assert_lt(heights[1], heights[2])
		var inset := screen.y - _safe.end.y
		assert_lte(heights[0] - inset, screen.y * 0.18)
		assert_lte(heights[1] - inset, screen.y * 0.25)
		print("B15 ", screen, " 对白 ", heights)
		box.append(_message("\n追加一句。"))
		var appended := box.panel_rect()
		assert_gt(appended.size.y, heights[2])
		box.tick(5.0)
		await wait_process_frames(2)
		assert_eq(box.panel_rect(), appended)
		_check_text(box)
		await _type(box, LONG + "\n" + LONG, false)
		assert_gte(box._page_rows, GameTextBox.MIN_PAGE_ROWS)
		assert_lte(box.panel_rect().size.y - inset, screen.y * GameTextBox.MAX_GROW_SHARE + 1)
		await RealInput.click(get_tree(), get_viewport(), box._body.get_global_rect().get_center())
		assert_eq(box._page_top, box._page_rows)
		assert_true(box.active)
		var action := InputEventAction.new()
		action.action = &"app_confirm"
		action.pressed = true
		Input.parse_input_event(action)
		await wait_process_frames(3)
		assert_eq(box._page_top, box._page_rows * 2)
		action.pressed = false
		Input.parse_input_event(action)
		for turn: int in 16:
			if not box.active:
				break
			assert_almost_eq(
				box._body.get_v_scroll_bar().value,
				float(box._body.get_line_offset(box._page_top)),
				1.0
			)
			box.advance()
			await wait_process_frames(2)
		assert_false(box.active)
		box.free()


func test_hot_scale_and_story() -> void:
	for config: Array in _devices():
		await _screen(config)
		var box := _box()
		var overlay := StoryOverlay.new()
		add_child(overlay)
		overlay.configure(HdMenuLayout.art, box)
		overlay.time_scale = 0
		overlay.begin_event("batch15", StoryPresenterBase.TIER_B, false)
		overlay.select_window(1, [1] as Array[int])
		overlay.show_portrait(1, 0)
		box.set_layout(&"classic")
		box.set_speaker("工匠", null)
		var hud := Rect2(0, screen.y * 0.6, screen.x * 0.2, screen.y * 0.4)
		box.reserved_rects = func() -> Array[Rect2]: return [hud]
		for layout: StringName in [&"classic", &"story_left"]:
			box.set_layout(layout)
			await _type(box, SHORT)
			assert_lte(_safe.end.y - box.panel_rect().position.y, screen.y * 0.18)
			if layout == &"classic":
				assert_gte(box.panel_rect().position.x, hud.end.x)
			else:
				assert_true(overlay._solo.visible)
				assert_gte(overlay._solo.get_global_rect().end.y, box.panel_rect().position.y)
				assert_almost_eq(
					overlay._cast.get_global_rect().end.y,
					box.panel_rect().position.y + screen.y * StoryStandFit.CLIP_OVERLAP,
					1.0
				)
				var style := box.panel_style() as HdPanelStyle
				assert_eq(style.fill.a, 1.0)
			for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
				var line: String = SHORT if locale == &"zh_Hans" else "若昂先生，你如果有什麼困難就去酒館吧。"
				box._start(_message(line.repeat(3)))
				box.tick(0.1)
				for percent: int in [80, 100, 125, 150, 100]:
					UiScale.configure(_device, percent, Vector2(screen))
					box._panel.theme = _skin(locale)
					UiScale.announce()
					var start := box.panel_rect()
					box.tick(10.0)
					await wait_process_frames(3)
					assert_eq(box.panel_rect(), start)
					assert_eq(box.rendered, line.repeat(3))
					_check_text(box)
		box.set_speaker("工匠", PlaceholderTexture2D.new())
		await _type(box, SHORT)
		var ring: Control = box.portrait.get_node(^"Frame")
		assert_true(box.panel_rect().grow(1).encloses(ring.get_global_rect()))
		box.set_layout(&"classic")
		var scale: float = DialogPortraits.medal_scale(Vector2(screen))
		box.left_clear = DialogMedallion.TEXT_LEFT * scale
		await _type(box, SHORT)
		assert_gte(box.panel_rect().size.y, DialogMedallion.CANVAS.end.y * scale)
		assert_gte(box._body.global_position.x + 1, box.panel_rect().position.x + box.left_clear)
		overlay.free()
		box.free()


func test_standalone_dialogue_yields_menu_buttons() -> void:
	for config: Array in [S22, PAD32, DESKTOP]:
		await _screen(config)
		var box := _box()
		var host := GameUi.new()
		var coordinator := GameUiCoordinator.new()
		add_child(host)
		add_child(coordinator)
		coordinator.platform = DesktopPlatformServices.new()
		var store := AppSettings.new(MemorySaveBackend.new())
		coordinator.configure(
			host, box, store, store.load_settings(), "res://content", HdMenuLayout.art
		)
		UiScale.configure(_device, 100, Vector2(screen))
		var hud := coordinator.hud
		box.at_sea = hud.is_sea
		for phase: int in [GameFlow.Phase.PORT, GameFlow.Phase.SEA]:
			coordinator.attach_view(null, phase)
			var button := hud.sea_menu.button if hud.is_sea() else hud.city_menu.button
			assert_true(button.is_visible_in_tree())
			box._start(_message(SHORT))
			assert_eq(button.visible, not UiScale.mobile_layout)
			box.tick(5)
			await wait_process_frames(2)
			assert_eq(button.visible, not UiScale.mobile_layout)
			assert_almost_eq(box.panel_rect().end.y, float(screen.y), 1.0)
			assert_lte(box._body.get_global_rect().end.y, _safe.end.y + 1.0)
			assert_lte(box._continue.get_global_rect().end.y, _safe.end.y)
			box._panel.hide()
			assert_true(button.visible)
			box._panel.show()
			assert_eq(button.visible, not UiScale.mobile_layout)
			box.advance()
			assert_false(box.active)
			assert_true(button.is_visible_in_tree())
		if UiScale.mobile_layout:
			box._start(_message(SHORT))
			hud.sea_menu.quiet = true
			box.dismiss()
			assert_false(hud.sea_menu.button.visible)
			hud.sea_menu.quiet = false
			await wait_process_frames(1)
			assert_true(hud.sea_menu.button.visible)
			box._start(_message(SHORT))
			hud.set_phase(GameFlow.Phase.PORT)
			box._start(_message("下一页"))
			assert_false(hud.city_menu.button.visible)
			box.dismiss()
			assert_true(hud.city_menu.button.visible)
			assert_false(hud.sea_menu.button.visible)
			box.presentation_area = Rect2(150, 400, 1200, 300)
			box._start(_message(SHORT))
			assert_true(hud.city_menu.button.visible)
			box.dismiss()
		coordinator.free()
		host.free()
		box.free()


func test_desktop_original_geometry() -> void:
	await _screen(DESKTOP)
	var box := _box()
	box.set_speaker("工匠", null)
	for index: int in 3:
		box._start(_message(SHORT + "\n下一行".repeat(index)))
		box.tick(5.0)
		await wait_process_frames(2)
		assert_eq(box._advance_row.get_parent(), box._body_column)
		assert_almost_eq(
			box.panel_rect().size,
			Vector2(1248, 203.833 if index == 2 else 173.833),
			Vector2.ONE * 0.1
		)
		assert_almost_eq(box.panel_rect().end, Vector2(1264, 720), Vector2.ONE * 0.1)
	box.free()


func _touch(panel: MapPanel, point: Vector2, down: bool) -> void:
	var tap := InputEventScreenTouch.new()
	tap.position = point
	tap.pressed = down
	panel._input(tap)


func test_map_aligned_and_release_only() -> void:
	for config: Array in _devices():
		await _screen(config)
		var panel := MapPanel.new()
		panel.art = HdMenuLayout.art
		panel.title = "海港地图"
		panel.footer = "轻点右上角或地图外关闭"
		panel.time_scale = 0
		add_child(panel)
		var city := CityMapDef.new()
		city.width = 4
		city.height = 4
		for badge: bool in [true, false]:
			panel.open_city(city, null, Vector2i.ZERO, [])
			panel._accept_at = 0
			assert_almost_eq(panel._dim.color.a, 0.72, 0.001)
			if UiScale.is_tablet():
				var k: float = UiScale.factor / 1.5
				assert_gte(
					panel._title.position.y + 1, _safe.position.y + (MapPanel.TOP_CLEAR + 12) * k
				)
			var paper := panel._frame.get_global_rect()
			var map := panel._map.get_global_rect()
			assert_almost_eq(map.position.x - paper.position.x, paper.end.x - map.end.x, 2.0)
			var hot := panel._close_button.get_global_rect()
			var side := ceilf(48 * _device)
			var hit := Rect2(hot.position.x, hot.get_center().y - side * 0.5, side, side)
			var gear := Rect2(
				_safe.end.x - PreferenceGear.slot_width(),
				_safe.position.y,
				PreferenceGear.slot_width(),
				PreferenceGear.bottom()
			)
			assert_true(_safe.encloses(hit))
			assert_false(gear.intersects(hit) or map.intersects(hit))
			assert_gte(hit.position.y, GameHud.TOP_BAR.end.y * UiScale.factor / 1.5)
			for corner: Vector2 in [hit.position, hit.end - Vector2.ONE * 0.1]:
				assert_eq(panel._hit_zone(corner), 1, str(screen, " ", corner))
			var point: Vector2 = hit.get_center() if badge else _safe.position + Vector2.ONE
			_touch(panel, point, true)
			assert_true(panel.is_open())
			var drag := InputEventScreenDrag.new()
			drag.position = map.get_center()
			panel._input(drag)
			_touch(panel, point, false)
			assert_true(panel.is_open())
			_touch(panel, point, true)
			assert_true(panel.is_open())
			_touch(panel, point, false)
			assert_false(panel.is_open())
		panel.free()


func _pill(button: Button) -> void:
	var rect := button.get_global_rect()
	assert_true(button.is_visible_in_tree() and _safe.grow(0.1).encloses(rect), str(screen, rect))
	assert_gte(rect.size.y + 0.01, UiScale.target())
	assert_gte(rect.size.x + 0.01, 2.2 * rect.size.y)


func _open(ui: GameUi, menu: MenuSpec) -> void:
	var task: Callable = func() -> void: await ui.choose(menu)
	task.call()
	await wait_process_frames(5)


func _people(ui: GameUi) -> void:
	var name_ref := TextRef.ui("fleet.ship", ["若昂·法雷尔"])
	var menu := MenuSpec.make(&"fleet.information.people", [MenuOption.make(1, name_ref)])
	await _open(ui, menu)
	var view := A3Screens.of(ui).choice
	var area := Rect2(Vector2.ZERO, Vector2(screen))
	var veil: ColorRect = view.get_node(^"DossierVeil")
	assert_true(veil.is_visible_in_tree() and veil.color.a > 0.85)
	assert_true(veil.get_global_rect().encloses(area))
	assert_lt(veil.get_index(), view._panel.get_index())
	_pill(view.back_button())
	assert_false(view._hints._needs_touch_back())
	await RealInput.press(self, view.back_button())
	assert_false(ui.active or veil.is_visible_in_tree())
	var person := InfoPanelSpec.new()
	person.id = InfoDossierView.PERSON
	person.title = name_ref
	await _open(ui, person)
	var card := ui.info_dossier
	assert_true(card._veil.is_visible_in_tree())
	assert_true(card._veil.get_global_rect().grow(1).encloses(area))
	var back: Button = card._board.get_node(^"Back")
	_pill(back)
	assert_false((card._board.get_node(^"KeyHints") as HdKeyHints)._needs_touch_back())
	await RealInput.press(self, back)
	assert_false(ui.active or card._veil.is_visible_in_tree())


func _save(ui: GameUi, count: int) -> void:
	var fixture := Slots.new()
	var menu: SaveMenuSpec = fixture._slots(false)
	fixture.free()
	menu.options.resize(count)
	menu.slots.resize(count)
	await _open(ui, menu)
	var list := ui._slot_list
	var back := ui._facility_back
	_pill(back)
	var gap: float = back.global_position.y - list._row_scroll.get_global_rect().end.y
	assert_between(gap, 0.0, UiScale.px(16), str(screen, " ", gap))
	assert_lte(ui._panel.get_global_rect().end.y - back.get_global_rect().end.y, UiScale.px(16))
	if count == 2:
		assert_eq(list.rows_per_page, 2)
	else:
		assert_gte(list.rows_per_page, 3)
		if UiScale.is_compact():
			var scroll := list._row_scroll
			var bar := scroll.get_v_scroll_bar()
			assert_eq(scroll.vertical_scroll_mode, ScrollContainer.SCROLL_MODE_AUTO)
			assert_true(bar.is_visible_in_tree())
			assert_gt(bar.max_value, bar.page)
			assert_between(bar.size.x / _device, 6.0, 8.0)
			assert_almost_eq(
				scroll.get_global_rect().end.x, list._frame.get_global_rect().end.x, 1.0
			)
			for hint: Button in [list._previous, list._next]:
				assert_true(hint.disabled)
				assert_eq(hint.mouse_filter, Control.MOUSE_FILTER_IGNORE)
			# 让页号跟随滚动位置，避免键盘焦点锁定在首行。
			list._all_buttons[0].release_focus()
			var next_row := list._all_buttons[list.rows_per_page]
			scroll.scroll_vertical = roundi(next_row.position.y)
			await wait_process_frames(3)
			assert_true(list._whole_row_visible(next_row))
		else:
			for hint: Button in [list._previous, list._next]:
				var rect := hint.get_global_rect()
				assert_true(hint.is_visible_in_tree())
				assert_gte(minf(rect.size.x, rect.size.y), UiScale.target())
				assert_false(rect.intersects(list._row_scroll.get_global_rect()))
			await RealInput.click_control(get_tree(), list._next)
		assert_eq(list.page, 1)
		list.turn_page(list.page_count())
		await wait_process_frames(3)
	var last: Button = list._all_buttons[-1]
	assert_true(list._row_scroll.get_global_rect().grow(1).encloses(last.get_global_rect()))
	assert_gte(last.get_global_rect().size.y, UiScale.target())
	assert_eq(last.modulate.a, 1.0)
	assert_eq(list._frame_scroll.button_at(last.get_global_rect().get_center()), last)
	ui.submit(Choice.cancel())
	await wait_process_frames(2)


func test_dossier_and_save() -> void:
	for config: Array in _devices():
		await _screen(config)
		var ui := GameUi.new()
		add_child(ui)
		ui.text_service = _text
		ui._root.theme = _skin()
		ui._list.sort_children.connect(HdMenuLayout.settle.bind(ui))
		await _people(ui)
		HdKeyHints.last_device = &"touch"
		await _save(ui, 2)
		await _save(ui, 8)
		ui.release_for_quit()
		ui.free()


func test_settings_bottom_and_pages() -> void:
	for config: Array in _devices():
		await _screen(config)
		var panel := PreferencesPanel.new()
		panel.theme = _skin()
		add_child(panel)
		panel.platform = MobilePlatformServices.new()
		panel.open(AppSettings.defaults(), _text)
		panel.fit_area(_safe)
		await wait_process_frames(5)
		var frame := panel.get_global_rect()
		var footer := panel.back_button().get_global_rect()
		var last: Button = panel._column.get_node(^"AnimSpeed")
		assert_eq(panel._scroll.scroll_vertical, 0)
		assert_lte(last.size.y, 84.0 * _device + 1, str(screen, last.size))
		for index: int in PreferencesPanel.PAGES.size():
			panel._show_page(index)
			await wait_process_frames(5)
			var back := panel.back_button()
			assert_true(back.is_visible_in_tree() and _safe.encloses(back.get_global_rect()))
			assert_gte(back.size.y, UiScale.target())
			assert_eq(back.size.x, back.size.y)
			assert_false(panel._scroll.get_global_rect().intersects(footer))
			assert_eq(panel.get_global_rect(), frame)
			assert_eq(panel.back_button().get_global_rect(), footer)
			panel._scroll.scroll_vertical = 100000
			await wait_process_frames(3)
			for row: Button in panel._column.get_children():
				if row.visible:
					last = row
			assert_eq(last.modulate.a, 1.0)
			assert_eq(last.mouse_filter, Control.MOUSE_FILTER_STOP)
			assert_true(panel._scroll.get_global_rect().grow(1).encloses(last.get_global_rect()))
			assert_eq(panel._frame_scroll.button_at(last.get_global_rect().get_center()), last)
		panel.free()


func test_extended_rules_touch_targets_and_footer() -> void:
	for config: Array in [
		S22, PAD, ["PadHD", 3040, 1904, 2.75, 0, 1904], Small.DEVICES[0], Small.DEVICES[8]
	]:
		await _screen(config)
		var panel := PreferencesPanel.new()
		panel.theme = _skin()
		add_child(panel)
		panel.platform = MobilePlatformServices.new()
		panel.open(AppSettings.defaults(), _text)
		panel.fit_area(_safe)
		await wait_process_frames(4)
		var tab := panel._tabs[PreferencesPanel.PAGES.find("extended")]
		assert_gte(tab.size.y, ceilf(44 * _device))
		assert_false(TextFit.button_overflows(tab))
		await RealInput.press(self, tab)
		await wait_process_frames(4)
		for key: String in ["ExtendedShipyardRare", "ExtendedOfficerSkills", "ExtendedItemBag200"]:
			var row := panel.find_child(key, true, false) as Button
			assert_true(row.is_visible_in_tree())
			assert_gte(row.size.y, ceilf(48 * _device))
			assert_lte(row.size.y, 84.0 * _device + 1)
			panel._frame_scroll.reveal(row)
			await wait_process_frames(3)
			assert_true(panel._scroll.get_global_rect().grow(1).encloses(row.get_global_rect()))
			assert_false(row.get_global_rect().intersects(panel._back.get_global_rect()))
			await RealInput.press(self, row, Vector2(0.2, 0.5))
			assert_true(
				row.get_global_rect().encloses(
					(row.get_node(^"SettingsRow/Description") as Label).get_global_rect()
				)
			)
		var shipyard_rare: bool = panel.values["extended_shipyard_rare"]
		assert_true(shipyard_rare)
		var officer_skills: bool = panel.values["extended_officer_skills"]
		assert_true(officer_skills)
		var expanded: bool = panel.values["extended_item_bag_200"]
		assert_true(expanded)
		panel.free()
