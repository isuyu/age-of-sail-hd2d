# 验收：ACC-X-DEVICE、ACC-X-PORTABLE、ACC-X-SAVE-RECOVER、ACC-M13-HELP、ACC-M13-PRESENT
# S22 Ultra 实拍回归：共用确认面板、自动档首屏、帮助页纸宽、滚动提示与剧情跳过。
extends HdReleaseTest

var _saved: Array
var _ui: GameUi
var _owner: GameUiCoordinator
var _text: TextService
var _answers: Array[Choice] = []


func before_each() -> void:
	_saved = [
		UiScale.mobile_layout,
		UiScale.form_override,
		UiScale.touch_probe,
		HdMenuLayout.art,
		HdMenuLayout.anchor,
		HdMenuLayout.bottom_align,
		HdMenuLayout.hide_back,
		HdMenuLayout.grow_up,
		HdMenuLayout.row_height,
		HdKeyHints.last_device,
		HdSaveLayout.load_only,
		TravelInput.touch_mode,
		SaveSlotList._last_pick.duplicate(),
		HdConfirmLayout.keep_clear,
		HdMenuLayout.title_span,
	]
	await super.before_each()
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
	HdMenuLayout.art = ArtResolver.new()
	HdMenuLayout.anchor = Rect2()
	HdMenuLayout.bottom_align = false
	HdConfirmLayout.keep_clear = Callable()
	SaveSlotList._last_pick.clear()
	_answers.clear()
	_text = TextService.load_from("res://content/text")


func after_each() -> void:
	if is_instance_valid(_ui):
		_ui.release_for_quit()
	if is_instance_valid(_owner):
		_owner.text_box.release_for_quit()
		_owner.free()
	if is_instance_valid(_ui):
		_ui.free()
	UiScale.mobile_layout = _saved[0]
	UiScale.form_override = _saved[1]
	UiScale.touch_probe = _saved[2]
	HdMenuLayout.art = _saved[3]
	HdMenuLayout.anchor = _saved[4]
	HdMenuLayout.bottom_align = _saved[5]
	HdMenuLayout.hide_back = _saved[6]
	HdMenuLayout.grow_up = _saved[7]
	HdMenuLayout.row_height = _saved[8]
	HdKeyHints.last_device = _saved[9]
	HdSaveLayout.load_only = _saved[10]
	TravelInput.touch_mode = _saved[11]
	SaveSlotList._last_pick = _saved[12]
	HdConfirmLayout.keep_clear = _saved[13]
	HdMenuLayout.title_span = _saved[14]
	DisplayLayout.reset_safe_area_source()
	await super.after_each()


func _setup(mobile: bool = true) -> void:
	var pixels := Vector2i(3088, 1440) if mobile else Vector2i(1920, 1080)
	var area := Rect2i(100, 0, 2988, 1440) if mobile else Rect2i(Vector2i.ZERO, pixels)
	UiScale.mobile_layout = mobile
	HdKeyHints.last_device = &"touch" if mobile else &"mouse"
	DisplayLayout.set_safe_area_source(func() -> Array: return [area, pixels, mobile])
	await use_size(pixels)
	UiScale.configure(3.75 if mobile else 1.0, 100, Vector2(pixels))
	_ui = GameUi.new()
	add_child(_ui)
	_ui.text_service = _text
	_ui.answered.connect(func(choice: Choice) -> void: _answers.append(choice))


func _ask() -> void:
	_ui.confirm(TextRef.ui("save.load_confirm"))
	await wait_process_frames(5)


## ACC-M13-PRESENT
func test_story_skip_clears_gear_and_wins_over_advance_hotspot() -> void:
	await _setup()
	var hud := GameHud.new()
	add_child(hud)
	var button := Button.new()
	_ui._root.add_child(button)
	var gear := PreferenceGear.new(button, HdMenuLayout.art, _ui._root)
	hud.gear = func() -> Control: return button
	var overlay := StoryOverlay.new()
	overlay.time_scale = 0
	add_child(overlay)
	overlay.set_skip_label(_ui.label(TextRef.ui("story.skip")))
	var requests: Array[StringName] = []
	overlay.skip_requested.connect(func() -> void: requests.append(&"skip"))
	overlay.advance_requested.connect(func() -> void: requests.append(&"advance"))
	for config: Array in [
		[Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1440)],
		[Vector2i(2400, 1080), 3.0, Rect2i(0, 0, 2400, 1080)],
		[Vector2i(1334, 750), 2.0, Rect2i(0, 0, 1334, 708)],
	]:
		var pixels: Vector2i = config[0]
		var density: float = config[1]
		var area: Rect2i = config[2]
		DisplayLayout.set_safe_area_source(func() -> Array: return [area, pixels, true])
		await use_size(pixels)
		UiScale.configure(density, 100, Vector2(pixels))
		var safe := DisplayLayout.safe_rect(Vector2(pixels))
		gear.apply(true, _ui.label(TextRef.ui("preferences.open")))
		gear.layout(safe, null, null, null)
		overlay.begin_event("fixture:mansion", StoryPresenterBase.TIER_A, true)
		overlay.set_waiting(true)
		await wait_process_frames(2)
		_check_story_skip(overlay, button, safe)
		button.hide()
		assert_almost_eq(overlay._skip.get_global_rect().end.x, safe.end.x - UiScale.px(16), 1.0)
		button.show()
		_check_story_skip(overlay, button, safe)
		requests.clear()
		await RealInput.press(self, overlay._skip)
		assert_eq(requests, [&"skip"], "跳过只触发一次，不推进对白")
		overlay.end_event()
	overlay.free()
	hud.free()


func _check_story_skip(overlay: StoryOverlay, gear: Button, safe: Rect2) -> void:
	var skip := overlay._skip
	var rect := skip.get_global_rect()
	var slot := Rect2(
		safe.end.x - PreferenceGear.slot_width(),
		safe.position.y,
		PreferenceGear.slot_width(),
		PreferenceGear.bottom()
	)
	assert_true(skip.is_visible_in_tree())
	assert_true(safe.encloses(rect))
	assert_gt(skip.get_index(), overlay._hotspot.get_index())
	assert_eq(skip.focus_mode, Control.FOCUS_NONE)
	assert_gte(rect.size.y, 44 * UiScale.device_factor)
	assert_gte(rect.size.x + 0.01, rect.size.y * 2.2)
	assert_gte(skip.get_theme_font_size(&"font_size"), ceili(14 * UiScale.device_factor))
	assert_eq(skip.get_theme_color(&"font_color"), UiSkinHd.CREAM)
	var style := skip.get_theme_stylebox(&"normal") as StyleBoxTexture
	assert_not_null(style)
	if style != null:
		assert_eq(rect.size.y + style.expand_margin_bottom, ceilf(22 * UiScale.device_factor))
	assert_false(rect.intersects(slot))
	assert_lt(rect.end.x, slot.position.x)
	assert_false(rect.intersects(gear.get_global_rect()))
	assert_almost_eq(rect.get_center().y, gear.get_global_rect().get_center().y, 1.0)


## ACC-M13-PRESENT
func test_desktop_story_skip_tracks_gear_without_extra_hit_area() -> void:
	await _setup(false)
	var overlay := StoryOverlay.new()
	overlay.time_scale = 0
	add_child_autofree(overlay)
	overlay.set_skip_label(_ui.label(TextRef.ui("story.skip")))
	overlay.begin_event("fixture:mansion", StoryPresenterBase.TIER_A, true)
	var rect := overlay._skip.get_global_rect()
	assert_eq(rect.end.x, screen.x - UiScale.px(16))
	assert_eq(rect.position.y, UiScale.px(8))
	assert_eq(overlay._skip.focus_mode, Control.FOCUS_NONE)
	assert_eq(overlay._skip.theme_type_variation, &"HdFramedButton")
	var hud := GameHud.new()
	add_child_autofree(hud)
	var gear := Button.new()
	_ui._root.add_child(gear)
	gear.position = Vector2(1800, 24)
	gear.size = Vector2(64, 64)
	hud.gear = func() -> Control: return gear
	overlay._layout()
	for height: float in [64.0, 84.0]:
		gear.size.y = height
		rect = overlay._skip.get_global_rect()
		assert_eq(rect.position.y, gear.position.y)
		assert_eq(rect.size.y, height)
		assert_lt(rect.end.x, gear.position.x)
	gear.hide()
	assert_eq(overlay._skip.get_global_rect().end.x, screen.x - UiScale.px(16))
	overlay.end_event()


func test_confirm_gear_follows_current_phase_and_other_covers() -> void:
	await _setup()
	var box := GameTextBox.new()
	add_child_autofree(box)
	_owner = GameUiCoordinator.new()
	add_child(_owner)
	_owner.platform = DesktopPlatformServices.new()
	var settings := AppSettings.new(MemorySaveBackend.new())
	_owner.configure(
		_ui, box, settings, settings.load_settings(), "res://content", HdMenuLayout.art
	)
	_owner.loading.hide()
	UiScale.configure(3.75, 100, Vector2(screen))
	_owner.attach_view(null, GameFlow.Phase.TITLE)
	assert_true(_owner.preference_button.visible)
	await _ask()
	assert_eq(_ui._kind, &"confirm")
	assert_false(_owner.preference_button.visible)
	assert_null(_ui.title_extra)
	_owner.attach_view(null, GameFlow.Phase.SEA)
	assert_false(_owner.preference_button.visible)
	_owner.help_panel.show()
	_ui.cancel()
	assert_false(_owner.preference_button.visible, "仍有帮助页覆盖")
	_owner.help_panel.hide()
	assert_true(_owner.preference_button.visible)
	assert_same(_ui.title_extra, _owner.preference_button)
	assert_true(_answers[-1].cancelled)
	await _ask()
	_owner.preference_gear.battle = true
	_ui.cancel()
	assert_true(_owner.preference_button.visible)
	assert_null(_ui.title_extra, "已进入海战，齿轮不参与方向键导航")


## GameUi 开始新菜单时会先清理旧样式，直接验证纸面保存和还原的是装饰当下的覆盖。
func test_mobile_paper_restores_previous_panel_override() -> void:
	await _setup()
	var dim := HdConfirmLayout.MobilePaper.new()
	dim.attach(_ui)
	var original := StyleBoxFlat.new()
	_ui._panel.add_theme_stylebox_override(&"panel", original)
	dim.dress(UiScale.factor / 1.5)
	assert_same(dim.previous, original)
	assert_same(_ui._panel.get_theme_stylebox(&"panel"), dim.base)
	dim.clear()
	assert_false(dim.visible)
	assert_null(dim.previous)
	assert_same(_ui._panel.get_theme_stylebox(&"panel"), original)


func test_paper_focus_and_reused_menu() -> void:
	await _setup()
	await _ask()
	var dim := _ui._root.get_node(^"ConfirmDim") as HdConfirmLayout.MobilePaper
	assert_true(dim.is_visible_in_tree())
	assert_eq(dim.get_global_rect(), get_viewport().get_visible_rect())
	assert_eq(dim.color.a, 0.5)
	assert_eq(dim.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_lt(dim.get_index(), _ui._panel.get_index())
	assert_not_null(dim.paper.texture)
	assert_not_null(dim.seal)
	var base := _ui._panel.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_eq(base.bg_color, Color("e8d8b6"))
	assert_eq(base.bg_color.a, 1.0)
	assert_eq(_ui._title.get_theme_color(&"font_color"), ParchmentSkin.INK)
	assert_eq(_ui._title.get_line_count(), 1, "读档问句不留孤行")
	var rule := _ui._menu_column.get_node(^"HdConfirmRule").get_child(0) as ColorRect
	assert_eq(rule.color, ParchmentSkin.LINE)
	var yes := _ui._buttons[0]
	var no := _ui._buttons[1]
	assert_true(no.has_focus())
	assert_eq(no.get_theme_color(&"font_color"), ParchmentSkin.INK)
	assert_eq(yes.get_theme_color(&"font_color"), ParchmentSkin.WOOD_TEXT)
	for button: Button in _ui._buttons:
		assert_true(button.get_theme_stylebox(&"normal") is StyleBoxTexture)
		assert_gte(button.size.y, 44 * UiScale.device_factor)
		assert_gte(button.size.x + 0.01, button.size.y * 2.2)
		assert_true(_ui._panel.get_global_rect().encloses(button.get_global_rect()))
	yes.grab_focus()
	assert_eq(yes.get_theme_color(&"font_color"), ParchmentSkin.INK)
	assert_eq(no.get_theme_color(&"font_color"), ParchmentSkin.WOOD_TEXT)
	await RealInput.press(self, yes)
	assert_eq(_answers[-1].value, 1)
	assert_false(dim.visible)
	assert_false(_ui._panel.has_theme_stylebox_override(&"panel"))
	await _ask()
	await RealInput.press(self, _ui._buttons[1])
	assert_eq(_answers[-1].value, 0)
	assert_false(_ui._panel.has_theme_stylebox_override(&"panel"))
	_ui.choose(MenuSpec.make(&"fixture.menu", [MenuOption.make(9, TextRef.ui("common.yes"))]))
	await wait_process_frames(4)
	assert_false(dim.visible)
	assert_false(_ui._panel.has_theme_stylebox_override(&"panel"))
	assert_false(_ui._menu_column.has_node(^"HdConfirmButtons"))
	assert_false(_ui._menu_column.has_node(^"HdConfirmRule"))
	await RealInput.press(self, _ui._buttons[0])
	assert_eq(_answers[-1].value, 9)


## 选项值故意不同于行号，末尾的自动档和中间的手动档都须答回原值。
func _slots(filled: Array[int], saving: bool = false) -> SaveMenuSpec:
	var menu := SaveMenuSpec.new()
	menu.saving = saving
	menu.id = &"app.save" if saving else &"app.load"
	menu.title = TextRef.ui("menu." + String(menu.id))
	menu.cancellable = true
	for index: int in 11:
		var status := SaveSlotStatus.new()
		status.slot = "auto_1" if index == 10 else "slot_%02d" % (index + 1)
		var summaries: Array[SaveSlotInfo] = []
		if index in filled:
			status.valid = true
			status.exists = true
			status.info = SaveSlotInfo.new()
			status.info.slot = status.slot
			status.info.date = GameDate.new()
			status.info.hero_id = 0
			summaries.append(status.info)
		var label := SaveEntryFlow.slot_label(null, status.slot, summaries, index + 1)
		menu.slots.append(status)
		menu.options.append(MenuOption.make(100 + index, label))
	return menu


func _show_slots(menu: SaveMenuSpec) -> SaveSlotList:
	_ui.choose(menu)
	await wait_process_frames(6)
	return _ui._slot_list


func _check_top(list: SaveSlotList, index: int) -> void:
	var row := list._all_buttons[index]
	var bounds := list._row_scroll.get_global_rect()
	assert_true(row.has_focus() and list._whole_row_visible(row))
	assert_almost_eq(row.global_position.y, bounds.position.y, 1.0)
	assert_eq(row.get_index(), index)
	assert_same(list._rows.get_child(index), row)


func _check_bar_only(up: FacilityScrollHint, down: FacilityScrollHint) -> void:
	for hint: FacilityScrollHint in [up, down]:
		assert_false(hint._slot.is_visible_in_tree() or hint._clasp.is_visible_in_tree())
		assert_eq(hint.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		assert_true(hint.disabled)


func test_last_auto_slot_at_top_and_save_still_allows_empty_rows() -> void:
	await _setup()
	var spec := _slots([10])
	var list := await _show_slots(spec)
	_check_top(list, 10)
	assert_eq(list.rows_per_page, 1)
	assert_false(list._row_scroll.get_v_scroll_bar().is_visible_in_tree())
	_check_bar_only(list._frame_scroll.up, list._frame_scroll.down)
	assert_eq(spec.slots[10].slot, "auto_1")
	assert_true(await click_control(list._all_buttons[10]))
	assert_eq(_answers[-1].value, 110)
	list = await _show_slots(_slots([], true))
	assert_eq(list._all_buttons.size(), 11)
	assert_gt(list.rows_per_page, 1)
	_check_bar_only(list._frame_scroll.up, list._frame_scroll.down)
	assert_false(list._all_buttons[0].disabled)
	assert_true(await click_control(list._all_buttons[0]))
	assert_eq(_answers[-1].value, 100)


func test_first_load_aligns_once_and_cancel_restores_later_slot() -> void:
	await _setup()
	var spec := _slots([5, 7, 10])
	var list := await _show_slots(spec)
	_check_top(list, 5)
	list._all_buttons[10].grab_focus()
	await wait_process_frames(3)
	assert_true(await click_control(list._all_buttons[10]))
	assert_eq(_answers[-1].value, 110)
	await _ask()
	_ui.cancel()
	list = await _show_slots(spec)
	assert_true(list._all_buttons[10].has_focus())
	assert_true(list._whole_row_visible(list._all_buttons[10]))
	list._all_buttons[7].grab_focus()
	await wait_process_frames(3)
	assert_true(await click_control(list._all_buttons[7]))
	assert_eq(_answers[-1].value, 107)


## ACC-M13-HELP-C01
func test_mobile_help_uses_paper_width_and_swipes_without_rivets() -> void:
	await _setup()
	var help := HdHelpPage.new()
	add_child_autofree(help)
	help.open(_text, &"modern")
	for tab: String in ["controls", "save", "licenses"]:
		help.turn_page(ModernHelp.PAGES.find(tab) - help.page)
		await wait_process_frames(3)
		var paper := (help._canvas.get_node(^"Paper") as Panel).get_global_rect()
		var clip := help._clip if tab == "controls" else help._body_clip
		var view := clip.get_global_rect()
		assert_eq(view.size.x, paper.size.x - 2 * UiScale.ui_px(20))
		assert_almost_eq(view.get_center().x, paper.get_center().x, 1.0)
		assert_false(view.intersects(help._done.get_global_rect()))
		var above := help._tabs[0].get_global_rect().end.y
		assert_eq(view.position.y - above, float(UiScale.ui_px(10)))
		assert_eq(help._progress.visible, help._progress.max_value > help._progress.page)
		if tab == "licenses":
			assert_true(help._progress.visible)
			_swipe(view.get_center())
			await wait_process_frames(2)
			assert_gt(help._progress.value, 0.0)
		if help._progress.visible:
			var bar := help._progress.get_global_rect()
			assert_true(paper.encloses(bar))
			assert_lte(paper.end.x - bar.end.x, paper.size.x * 0.05)
			assert_false(
				bar.intersects((help._keys if tab == "controls" else help._body).get_global_rect())
			)
			assert_false(bar.intersects(help._done.get_global_rect()))
			assert_eq(help._progress.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func _swipe(at: Vector2) -> void:
	var finger := InputEventScreenTouch.new()
	finger.pressed = true
	finger.position = at
	get_viewport().push_input(finger)
	var drag := InputEventScreenDrag.new()
	drag.position = at - Vector2(0, 48 * UiScale.device_factor)
	get_viewport().push_input(drag)
	finger.pressed = false
	finger.position = drag.position
	get_viewport().push_input(finger)


## ACC-M13-HELP-C01
func test_tablet_reading_progress_keeps_scrollbar() -> void:
	await _setup()
	var pixels := Vector2i(2160, 1620)
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [Rect2i(Vector2i.ZERO, pixels), pixels, true]
	)
	await use_size(pixels)
	UiScale.configure(2.0, 100, Vector2(pixels))
	assert_true(UiScale.is_tablet())
	var help := HdHelpPage.new()
	add_child_autofree(help)
	help.open(_text, &"modern")
	help.turn_page(ModernHelp.PAGES.find("licenses"))
	await wait_process_frames(4)
	assert_true(help._progress.is_visible_in_tree())
	assert_false(help._body_clip.has_node(^"Rivets"))
	help._page_scroll(1)
	assert_gt(help._progress.value, 0.0)
	assert_true(help._progress.visible)


## ACC-M13-HELP-C01
func test_desktop_paper_confirm_and_progress_with_scrollbar() -> void:
	await _setup(false)
	await _ask()
	assert_true((_ui._root.get_node(^"ConfirmDim") as ColorRect).is_visible_in_tree())
	assert_eq(_ui._panel.size.x, HdConfirmLayout.WIDTH)
	assert_eq(_ui._title.get_theme_color(&"font_color"), ParchmentSkin.INK)
	assert_eq(_ui._buttons[1].get_theme_color(&"font_color"), ParchmentSkin.INK)
	_ui._buttons[0].grab_focus()
	assert_eq(_ui._buttons[0].get_theme_color(&"font_color"), ParchmentSkin.INK)
	assert_eq(_ui._buttons[1].get_theme_color(&"font_color"), ParchmentSkin.WOOD_TEXT)
	_ui.cancel()
	var list := await _show_slots(_slots([0, 3, 5, 7, 10]))
	_check_bar_only(list._frame_scroll.up, list._frame_scroll.down)
	assert_true(list._row_scroll.get_v_scroll_bar().is_visible_in_tree())
	assert_eq(list._row_scroll.vertical_scroll_mode, ScrollContainer.SCROLL_MODE_AUTO)
	_ui.cancel()
	var help := HdHelpPage.new()
	add_child_autofree(help)
	help.open(_text, &"modern")
	help.turn_page(ModernHelp.PAGES.find("licenses"))
	await wait_process_frames(4)
	assert_true(help._progress.is_visible_in_tree())
	assert_eq(help._progress.mouse_filter, Control.MOUSE_FILTER_STOP)
	assert_eq(UiGeometry.pair_errors(help._body, help._progress, &"gutter"), PackedStringArray())
	assert_false(help._body_clip.has_node(^"Rivets"))
	help._page_scroll(1)
	assert_gt(help._progress.value, 0.0)
	assert_gt(help._progress.value, 0.0)
