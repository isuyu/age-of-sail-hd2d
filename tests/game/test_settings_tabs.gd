# 验收：无（设置画面第二轮版式，ui-hd2d.md §6.13.1，用户 2026-10-27 选 A）
# 五个分页签、每页只显示本页的行、左右键调值、Q/E 翻页、恢复默认只恢复当前页、说明内嵌各行。
extends HdReleaseTest


## 动作表平时由 main 注册；单独跑本文件时没有别的用例先注册，这里自己来。
func before_each() -> void:
	await super.before_each()
	GameInputActions.register()


func _open() -> PreferencesPanel:
	var panel: PreferencesPanel = PreferencesPanel.new()
	panel.platform = DesktopPlatformServices.new()
	add_child_autofree(panel)
	panel.open(AppSettings.defaults(), TextService.load_from("res://content/text"))
	panel.fit_area(Rect2(Vector2.ZERO, Vector2(1280, 720)))
	return panel


func _visible_rows(panel: PreferencesPanel) -> Array[String]:
	var names: Array[String] = []
	for child: Node in panel._column.get_children():
		if child is Button and (child as Button).visible:
			names.append(str((child as Button).get_meta(&"note")))
	return names


func _key(panel: PreferencesPanel, code: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	panel._unhandled_input(event)


func test_five_tabs_and_pages_hold_their_rows() -> void:
	var panel: PreferencesPanel = _open()
	assert_eq(panel._tabs.size(), 5)
	assert_eq(panel._tabs[0].text, "游戏")
	assert_eq(
		_visible_rows(panel),
		["preferences.desc.locale", "preferences.desc.text_speed", "preferences.desc.anim_speed"]
	)
	_key(panel, KEY_E)
	assert_eq(panel.page, 1, "E 翻到下一页")
	assert_eq(
		_visible_rows(panel),
		[
			"preferences.desc.music_volume",
			"preferences.desc.sfx_volume",
			"preferences.desc.music_pack",
			"preferences.desc.original_sfx"
		]
	)
	_key(panel, KEY_Q)
	_key(panel, KEY_Q)
	assert_eq(panel.page, 4, "Q 从第一页往回翻到扩展规则页")
	assert_eq(panel._tabs[4].text, "扩展规则")
	assert_eq(
		_visible_rows(panel),
		[
			"preferences.desc.extended_shipyard_rare",
			"preferences.desc.extended_officer_skills",
			"preferences.desc.extended_item_bag_200"
		]
	)
	_key(panel, KEY_Q)
	assert_eq(panel.page, 3)
	assert_eq(
		_visible_rows(panel),
		[
			"preferences.desc.city_default_run",
			"preferences.desc.sea_steering",
			"preferences.desc.bindings"
		]
	)
	var help := panel.find_child("HelpFooter", true, false) as Button
	assert_true(help != null and help.is_visible_in_tree() and not help.disabled)
	assert_null(panel.find_child("Help", true, false), "操作页只保留底栏帮助")
	await RealInput.press(self, panel._tabs[2])
	assert_eq(panel.page, 2, "点页签直接切换")
	assert_true(_visible_rows(panel).has("preferences.desc.quality_tier"))


func test_left_right_adjust_and_volume_stops_at_ends() -> void:
	var panel: PreferencesPanel = _open()
	var speed: Button = panel._column.get_child(1) as Button
	speed.grab_focus()
	var note: String = panel._label("preferences.desc.text_speed")
	var desc: Label = speed.get_node(^"SettingsRow/Description")
	assert_true(note.ends_with(desc.text) and not desc.text.is_empty())
	assert_false(note.is_empty() or note.begins_with("preferences."), "说明取自文案包")
	var right: Callable = speed.get_meta(&"adjust")
	right.call(1, false)
	var faster: int = panel.values["text_speed"]
	assert_eq(faster, 2)
	right.call(-1, false)
	right.call(-1, false)
	var instant: int = panel.values["text_speed"]
	assert_eq(instant, 0)
	var music: Button = panel.find_child("MusicVolume", true, false) as Button
	var adjust: Callable = music.get_meta(&"adjust")
	for step: int in 5:
		adjust.call(1, false)
	var loudest: int = panel.values["volume"]["music"]
	assert_eq(loudest, 100, "音量到 100 停住，不绕回 0")
	await RealInput.press(self, panel._tabs[1])
	var row: Rect2 = music.get_global_rect()
	var label_side: Vector2 = row.position + Vector2(30.0, row.size.y / 2.0)
	await RealInput.click(get_tree(), get_viewport(), label_side)
	var wrapped: int = panel.values["volume"]["music"]
	assert_eq(wrapped, 0, "按下整行仍循环，回车也能调到每一档")
	adjust.call(-1, false)
	adjust.call(1, false)
	for step: int in 10:
		adjust.call(1, false)
	var fill: Control = music.get_node(^"SettingsRow/Value/Track/Fill")
	assert_almost_eq(fill.anchor_right, 1.0, 0.001, "进度条随值")


func test_restore_defaults_only_current_page() -> void:
	var panel: PreferencesPanel = _open()
	panel.values["text_speed"] = 4
	panel.values["volume"]["music"] = 30
	panel._show_page(1)
	var row: Button = panel.find_child("MusicPack", true, false) as Button
	assert_eq(row.text, "配乐风格：交响重编")
	var adjust: Callable = row.get_meta(&"adjust")
	adjust.call(1, false)
	assert_eq(row.text, "配乐风格：霓虹回路 Remix")
	assert_eq(str(panel.values["music_pack"]), "neon_remix")
	panel._restore_answered(true)
	assert_eq(str(panel.values["music_pack"]), "remaster")
	var music: int = panel.values["volume"]["music"]
	var speed: int = panel.values["text_speed"]
	assert_eq(music, 80, "声音页恢复默认")
	assert_eq(speed, 4, "别的页不动")
	assert_eq(panel.page, 1, "恢复后停在当前页")


func test_window_size_is_grayed_not_hidden_in_fullscreen() -> void:
	var panel: PreferencesPanel = PreferencesPanel.new()
	panel.platform = DesktopPlatformServices.new()
	add_child_autofree(panel)
	var document: Dictionary = AppSettings.defaults()
	document["window"]["mode"] = "fullscreen"
	panel.open(document, TextService.load_from("res://content/text"))
	var size_row: Button = panel.find_child("WindowSize", true, false) as Button
	if not panel.platform.supports_window_settings():
		assert_null(size_row)
		return
	assert_not_null(size_row, "全屏时窗口尺寸仍在")
	assert_true(size_row.disabled, "全屏时灰显")


func test_selected_rows_and_tabs_use_paper_with_device_hints() -> void:
	var panel: PreferencesPanel = _open()
	var row: Button = panel._column.get_child(0) as Button
	var focus: StyleBox = row.get_theme_stylebox(&"focus")
	assert_true(focus is HdSurface)
	var selected := panel._tabs[0].get_theme_stylebox(&"normal") as HdSurface
	assert_true(selected != null and selected.baked_edge)
	assert_eq(panel._subtitle.get_theme_color(&"font_color"), ParchmentSkin.NOTE)
	var hints: HdKeyHints = panel._hints
	hints.set_device(&"keyboard")
	assert_eq(str(hints.items()[0][1]), "Q / E")
	hints.set_device(&"controller")
	assert_eq(str(hints.items()[0][0]), "rb")
	hints.set_device(&"mouse")
	await wait_process_frames(3)
	assert_eq(str(hints.items()[0][0]), "mouse_left")
	assert_false(panel.get_global_rect().intersects(hints.get_global_rect()))


## RCW-0264：放大后长页的细条和内容不能挡住页签或页脚，滚轮能双向滚动。
func test_tabs_center_clickable_at_150_scale_when_list_overflows() -> void:
	var saved_size: Vector2i = get_window().size
	for win: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		get_window().size = win
		await wait_process_frames(2)
		var view_size: Vector2 = get_viewport().get_visible_rect().size
		UiScale.configure(1.0, 150, view_size)
		var panel: PreferencesPanel = PreferencesPanel.new()
		panel.platform = DesktopPlatformServices.new()
		add_child_autofree(panel)
		var doc: Dictionary = AppSettings.defaults()
		doc["ui_scale_percent"] = 150
		panel.open(doc, TextService.load_from("res://content/text"))
		var safe: Rect2 = DisplayLayout.safe_rect(view_size)
		panel.fit_area(
			Rect2(safe.position + UiScale.size(16, 60), safe.size - UiScale.size(32, 76))
		)
		await wait_process_frames(4)
		panel._show_page(2)
		await wait_process_frames(4)
		var bar := panel._scroll.get_v_scroll_bar()
		assert_true(bar.visible)
		assert_false(panel._frame_scroll.up.visible or panel._frame_scroll.down.visible)
		for control: Button in panel._tabs + [panel._restore, panel._back]:
			assert_false(bar.get_global_rect().intersects(control.get_global_rect()))
		for target: int in [0, 4, 3, 2, 1]:
			var center: Vector2 = panel._tabs[target].get_global_rect().get_center()
			await RealInput.click(get_tree(), get_viewport(), center)
			await wait_process_frames(2)
			assert_eq(panel.page, target, "%s 150%% 单击页签 %d 中央应立即切页" % [win, target])
		await RealInput.click(
			get_tree(), get_viewport(), panel._tabs[2].get_global_rect().get_center()
		)
		await wait_process_frames(3)
		assert_eq(panel.page, 2)
		var at := panel._scroll.get_global_rect().get_center()
		await RealInput.wheel(get_tree(), get_viewport(), at, false)
		assert_gt(panel._scroll.scroll_vertical, 0)
		await RealInput.wheel(get_tree(), get_viewport(), at, true)
		assert_eq(panel._scroll.scroll_vertical, 0)
		panel.queue_free()
		await wait_process_frames(2)
	get_window().size = saved_size
	UiScale.configure(1.0, 100, Vector2(saved_size))


func test_steering_changes_on_controls_page_and_restores_classic() -> void:
	var panel: PreferencesPanel = _open()
	panel._show_page(3)
	await wait_process_frames(2)
	var row: Button = panel.find_child("SeaSteering", true, false) as Button
	assert_not_null(row)
	if row == null:
		return
	assert_string_contains(row.text, "经典八向")
	await RealInput.press(self, row.get_node(^"SettingsRow/Value/Option1") as Button)
	assert_string_contains(row.text, "自由转舵")
	var enabled: bool = panel.values["sea_steering"]
	assert_true(enabled)
	panel._restore_answered(true)
	enabled = panel.values["sea_steering"]
	assert_false(enabled)


func test_extended_rules_toggle_independently_and_reset_together() -> void:
	var panel := _open()
	var store := AppSettings.new(MemorySaveBackend.new())
	panel.changed.connect(
		func(values: Dictionary) -> void: assert_eq(store.save_settings(values), OK)
	)
	panel.values["storm_shake"] = true
	await RealInput.press(self, panel._tabs[4])
	var shipyard: Button = panel._column.get_node(^"ExtendedShipyardRare")
	var officers: Button = panel._column.get_node(^"ExtendedOfficerSkills")
	assert_true(shipyard.has_focus())
	await RealInput.press(self, shipyard, Vector2(0.2, 0.5))
	var saved_shipyard_rare: bool = store.load_settings()["extended_shipyard_rare"]
	assert_true(saved_shipyard_rare)
	var officer_skills: bool = store.load_settings()["extended_officer_skills"]
	assert_false(officer_skills)
	_key(panel, KEY_DOWN)
	assert_true(officers.has_focus())
	_key(panel, KEY_RIGHT)
	var saved_officer_skills: bool = store.load_settings()["extended_officer_skills"]
	assert_true(saved_officer_skills)
	_key(panel, KEY_DOWN)
	var bag: Button = panel._column.get_node(^"ExtendedItemBag200")
	assert_true(bag.has_focus())
	_key(panel, KEY_RIGHT)
	var saved_bag: bool = store.load_settings()["extended_item_bag_200"]
	assert_true(saved_bag)
	panel._restore_answered(true)
	var restored := store.load_settings()
	var reset_shipyard_rare: bool = restored["extended_shipyard_rare"]
	assert_false(reset_shipyard_rare)
	var reset_officer_skills: bool = restored["extended_officer_skills"]
	assert_false(reset_officer_skills)
	var reset_bag: bool = restored["extended_item_bag_200"]
	assert_false(reset_bag)
	var reset_storm_shake: bool = restored["storm_shake"]
	assert_true(reset_storm_shake)
