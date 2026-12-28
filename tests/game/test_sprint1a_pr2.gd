# 验收：ACC-X-DEVICE、ACC-X-PORTABLE、ACC-X-SAVE-RECOVER
# 标题、模态和存档页共用真实协调器与输入路径。内存库只替换存档摘要，不碰玩家存档。
extends HdReleaseTest


class Slots:
	extends SaveStore
	var filled: Array[int] = []

	func list_menu_status() -> Array[SaveSlotStatus]:
		var rows: Array[SaveSlotStatus] = []
		for index: int in 8:
			var status := SaveSlotStatus.new()
			status.slot = "slot_%02d" % (index + 1)
			if index in filled:
				status.exists = true
				status.valid = true
				status.info = SaveSlotInfo.new()
				status.info.slot = status.slot
				status.info.date = GameDate.new()
				status.info.hero_id = 0
			rows.append(status)
		return rows


var _old: Array
var _ui: GameUi
var _owner: GameUiCoordinator
var _slots: Slots
var _map: MapPanel
var _safe: Rect2


func before_each() -> void:
	_old = [
		UiScale.touch_probe,
		UiScale.mobile_layout,
		UiScale.form_override,
		HdMenuLayout.art,
		HdMenuLayout.anchor,
		HdMenuLayout.bottom_align,
		HdMenuLayout.hide_back,
		HdMenuLayout.grow_up,
		HdMenuLayout.row_height,
		HdKeyHints.last_device,
		HdSaveLayout.load_only,
		TravelInput.touch_mode
	]
	await super.before_each()


func after_each() -> void:
	_ui.release_for_quit()
	_owner.text_box.release_for_quit()
	_owner.free()
	_ui.free()
	UiScale.touch_probe = _old[0]
	UiScale.mobile_layout = _old[1]
	UiScale.form_override = _old[2]
	HdMenuLayout.art = _old[3]
	HdMenuLayout.anchor = _old[4]
	HdMenuLayout.bottom_align = _old[5]
	HdMenuLayout.hide_back = _old[6]
	HdMenuLayout.grow_up = _old[7]
	HdMenuLayout.row_height = _old[8]
	HdKeyHints.last_device = _old[9]
	HdSaveLayout.load_only = _old[10]
	TravelInput.touch_mode = _old[11]
	DisplayLayout.reset_safe_area_source()
	await super.after_each()


func test_large_phone() -> void:
	await _exercise(Vector2i(3088, 1440), 3.75, 100)


func test_small_phone() -> void:
	await _exercise(Vector2i(1334, 750), 2.0)


func test_tablet() -> void:
	await _exercise(Vector2i(3040, 1904), 2.75)


func test_desktop() -> void:
	await _exercise(Vector2i(1280, 720), 1.0)


func _exercise(pixels: Vector2i, density: float, left: int = 0) -> void:
	UiScale.mobile_layout = density > 1.0
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
	var area := Rect2i(left, 0, pixels.x - left, pixels.y)
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [area, pixels, UiScale.mobile_layout]
	)
	await use_size(pixels)
	HdMenuLayout.art = ArtResolver.new()
	HdKeyHints.last_device = &"touch" if UiScale.mobile_layout else &"mouse"
	_ui = GameUi.new()
	var box := GameTextBox.new()
	_owner = GameUiCoordinator.new()
	add_child(_ui)
	add_child_autofree(box)
	add_child(_owner)
	_owner.platform = DesktopPlatformServices.new()
	var store := AppSettings.new(MemorySaveBackend.new())
	_owner.configure(_ui, box, store, store.load_settings(), "res://content", HdMenuLayout.art)
	_owner.loading.hide()
	_owner.attach_gallery(StoryGallery.new())
	_slots = Slots.new(MemorySaveBackend.new())
	var session := GameSession.new(null, null, EventBus.new())
	session.save_store = _slots
	_owner.attach_session(session)
	_map = MapPanel.new()
	_map.time_scale = 0.0
	_map.art = HdMenuLayout.art
	add_child_autofree(_map)
	_owner.map_open = _map.is_open
	UiScale.configure(density, 100, Vector2(pixels))
	_safe = DisplayLayout.control_safe_rect(Vector2(pixels))
	_owner.attach_view(null, GameFlow.Phase.TITLE)
	if UiScale.is_tablet():
		await _tablet_title_focus()
	await _title_and_prompts()
	await _heroes()
	await _load_and_save()
	await _dossier_and_map()


func _show(spec: MenuSpec) -> void:
	_ui.choose(spec)
	await wait_process_frames(5)


func _title() -> MenuSpec:
	var menu := MenuSpec.make(TitleMenu.MENU)
	menu.cancellable = false
	for key: String in ["title.load", "title.new", "title.options", "title.quit"]:
		if key != "title.quit" or not UiScale.mobile_layout:
			menu.options.append(MenuOption.make(menu.options.size(), TextRef.ui(key)))
	return menu


func _gear(shown: bool) -> void:
	assert_eq(_owner.preference_button.is_visible_in_tree(), shown, str(screen, _ui.menu_id))
	if not shown:
		assert_null(_ui.title_extra)
		assert_false(_owner.preference_gear.tip.visible)


func _pill(button: Button) -> void:
	var rect := button.get_global_rect()
	assert_true(_safe.grow(1).encloses(rect), str(button.text, rect))
	assert_gte(rect.size.y, UiScale.target(), button.text)
	assert_gte(rect.size.x + 0.01, rect.size.y * 2.2, button.text)
	assert_true(button.get_theme_stylebox(&"normal") is StyleBoxTexture)


## 平板外接键盘、手柄时，带退出项的竖排菜单也应沿画面行序移动。
func _tablet_title_focus() -> void:
	var menu := _title()
	menu.options.append(MenuOption.make(TitleMenu.QUIT, TextRef.ui("title.quit")))
	await _show(menu)
	var quit := _ui._buttons[TitleMenu.QUIT]
	assert_lt(_ui._gallery_button.get_index(), quit.get_index())
	assert_true(_ui._buttons[TitleMenu.NEW_GAME].has_focus())
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_DOWN
		key.pressed = pressed
		get_viewport().push_input(key, true)
	await wait_process_frames(1)
	assert_true(_ui._gallery_button.has_focus(), "键盘从新游戏移到回想")
	for pressed: bool in [true, false]:
		var pad := InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_DPAD_DOWN
		pad.pressed = pressed
		get_viewport().push_input(pad, true)
	await wait_process_frames(1)
	assert_true(quit.has_focus(), "手柄从回想移到结束")
	_ui.submit(Choice.answer(TitleMenu.NEW_GAME))


func _title_and_prompts() -> void:
	await _show(_title())
	_gear(true)
	var mobile := UiScale.mobile_layout
	var resume := _ui._buttons[0]
	var start := _ui._buttons[1]
	assert_true(resume.disabled)
	assert_false(_ui._buttons[2].visible)
	assert_false(_ui._settings_button.visible)
	assert_true(start.has_focus())
	assert_eq(start.get_theme_color(&"font_color"), ParchmentSkin.INK)
	assert_eq(_ui._gallery_button.get_theme_color(&"font_color"), ParchmentSkin.WOOD_TEXT)
	assert_eq(resume.focus_mode, Control.FOCUS_NONE)
	if mobile:
		for button: Button in [resume, start, _ui._gallery_button]:
			_pill(button)
			assert_true(_ui._scroll.get_global_rect().grow(1).encloses(button.get_global_rect()))
		assert_gte(_ui._panel.global_position.y, _owner.title_screen.dialog_zone().position.y)
		await click(resume.get_global_rect().get_center())
		assert_true(_ui.active)
	else:
		assert_same(resume.get_parent(), _ui._list)
		assert_eq(resume.alignment, HORIZONTAL_ALIGNMENT_CENTER)
	assert_true(await click_control(_owner.preference_button))
	assert_true(_owner.preferences_panel.visible)
	var settings_shade: ColorRect = _owner.preferences_panel._shade
	assert_true(settings_shade.is_visible_in_tree())
	_gear(false)
	_owner._open_help()
	var help_shade: ColorRect = _owner.help_panel.get_node(^"Canvas/Shade") as ColorRect
	assert_false(settings_shade.is_visible_in_tree(), "打开帮助时设置遮罩应退出绘制")
	assert_true(help_shade.is_visible_in_tree())
	_gear(false)
	_owner.handle_back()
	assert_false(help_shade.is_visible_in_tree())
	assert_true(settings_shade.is_visible_in_tree(), "返回设置时恢复设置遮罩")
	_gear(false)
	_owner.handle_back()
	assert_false(settings_shade.is_visible_in_tree())
	assert_false(help_shade.is_visible_in_tree())
	_gear(true)
	_owner._open_gallery()
	_gear(false)
	_owner.handle_back()
	_gear(true)
	_owner._open_quit_prompt()
	await wait_process_frames(4)
	_gear(false)
	var prompt := _owner.quit_prompt
	assert_true(prompt.no_button().has_focus())
	assert_eq(prompt._blocker.get_global_rect(), get_viewport().get_visible_rect())
	var base := prompt.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_eq(base.bg_color, Color("e8d8b6"))
	assert_eq(base.bg_color.a, 1.0)
	assert_not_null(prompt._paper)
	assert_not_null(prompt._seal)
	assert_eq(prompt._title.get_theme_color(&"font_color"), ParchmentSkin.INK)
	assert_eq(prompt.no_button().get_theme_color(&"font_color"), ParchmentSkin.INK)
	assert_eq(prompt.yes_button().get_theme_color(&"font_color"), ParchmentSkin.WOOD_TEXT)
	if mobile:
		_pill(prompt.no_button())
		_pill(prompt.yes_button())
	assert_true(await click_control(prompt.no_button()))
	_gear(true)
	_ui.submit(Choice.answer(1))
	_owner.preference_button.hide()
	_slots.filled = [5, 7]
	await _show(_title())
	assert_true(_ui._buttons[2].is_visible_in_tree())
	assert_false(_ui._buttons[2].disabled)
	assert_true(_ui._buttons[0].has_focus())
	assert_eq(_ui._buttons[0].get_theme_color(&"font_color"), ParchmentSkin.INK)
	assert_eq(_ui._buttons[1].get_theme_color(&"font_color"), ParchmentSkin.WOOD_TEXT)
	if mobile:
		_pill(_ui._buttons[2])
	_owner.preference_button.show()
	await wait_process_frames(3)
	assert_false(_ui._buttons[2].visible)
	_ui.submit(Choice.answer(0))


func _heroes() -> void:
	var profile := HeroProfile.new()
	profile.id = 0
	profile.key = "joao"
	profile.first_name = "若昂"
	profile.last_name = "法雷尔"
	profile.full_name = profile.first_name + profile.last_name
	profile.short_name = profile.first_name
	_ui.hero_select.profiles_from = func() -> Array[HeroProfile]: return [profile]
	await _show(MenuSpec.make(HeroSelectView.MENU, [MenuOption.make(0, TextRef.ui("hero.0"))]))
	assert_true(_ui.hero_select.visible)
	_gear(false)
	_ui.submit(Choice.answer(0))
	_ui.confirm(TextRef.ui("new_game.hero_confirm"))
	await wait_process_frames(2)
	assert_true(_ui.hero_select.is_confirming())
	_gear(false)
	_ui.cancel()
	await wait_process_frames(2)
	_gear(true)


func _load_and_save() -> void:
	_slots.filled.clear()
	await _show(SaveEntryFlow.build_menu(_owner.session, true))
	_gear(false)
	var list := _ui._slot_list
	assert_true(_ui._facility_back.has_focus())
	for row: Button in list._all_buttons:
		assert_true(row.disabled)
		assert_eq(row.focus_mode, Control.FOCUS_NONE)
		assert_false(row.get_theme_stylebox(&"focus") is StyleBoxTexture)
	await click(list._all_buttons[0].get_global_rect().get_center())
	assert_true(_ui.active)
	list.refresh_ui_scale()
	await wait_process_frames(3)
	assert_true(list._all_buttons[0].disabled)
	assert_true(await click_control(_ui._facility_back))
	_gear(true)
	_slots.filled = [5, 7]
	await _show(SaveEntryFlow.build_menu(_owner.session, true))
	_gear(false)
	list = _ui._slot_list
	assert_true(list._all_buttons[5].has_focus())
	assert_true(
		list._row_scroll.get_global_rect().grow(1).encloses(list._all_buttons[5].get_global_rect())
	)
	list.refresh_ui_scale()
	await wait_process_frames(3)
	assert_true(list._all_buttons[5].has_focus())
	_ui.cancel()
	_gear(true)
	_owner.attach_view(null, GameFlow.Phase.SEA)
	_slots.filled.clear()
	await _show(SaveEntryFlow.build_menu(_owner.session, false))
	_gear(false)
	var empty := _ui._slot_list._all_buttons[0]
	assert_true(empty.has_focus() and not empty.disabled)
	assert_true(await click_control(empty))
	assert_false(_ui.active)
	_gear(true)


func _dossier_and_map() -> void:
	_owner.attach_view(null, GameFlow.Phase.PORT)
	var person := InfoPanelSpec.new()
	person.id = InfoDossierView.PERSON
	person.title = TextRef.ui("common.yes")
	await _show(person)
	assert_true(_ui.info_dossier.visible)
	_gear(false)
	_owner._open_quit_prompt()
	_owner.handle_back()
	_gear(false)
	_ui.cancel()
	_gear(true)
	if UiScale.mobile_layout:
		await _show(MenuSpec.make(InfoDossierView.PEOPLE, [MenuOption.make(1, person.title)]))
		_gear(false)
		_ui.cancel()
		_gear(true)
	_map.open_treasure(1, 1)
	await wait_process_frames(2)
	_gear(false)
	_owner.attach_view(null, GameFlow.Phase.SEA)
	_gear(false)
	_map.close()
	await wait_process_frames(2)
	_gear(true)
