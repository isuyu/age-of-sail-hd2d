# 验收：无（RC-260：环境设定“调低/调高”成对两行、数值重复、看不懂；用户 11-09 定方案 B 与项名）
# 游戏页不再提供航行延迟与跟船设置。背景音乐开关仍由 OptionsFlow 守卫。
extends UiWalkTest


func _panel() -> PreferencesPanel:
	return main.presentation.preferences_panel


func _row(node: String) -> Button:
	return _panel()._column.get_node_or_null(NodePath(node)) as Button


func _page(row: Button) -> int:
	var page: int = row.get_meta(&"page", -1)
	return page


func test_only_music_switch_is_exposed() -> void:
	if not ready_to_walk():
		return
	var settings: SessionSettings = main.session.ctx.state.settings
	settings.scroll_range = 3
	settings.sea_delay = 2
	main.presentation._open_preferences()
	await get_tree().process_frame
	assert_null(_row("SeaFollow"), "海上镜头已持续居中，设置面板隐藏旧镜头跟船行")
	assert_null(_row("SeaSpeed"), "设置页隐藏自动航行快慢")
	assert_eq(_panel()._frame_scroll.rows().size(), 3)
	var pack := _row("MusicPack")
	assert_not_null(pack)
	if pack != null:
		assert_eq(_page(pack), 1, "配乐风格在声音页")
	var music := _row("MusicSwitch")
	assert_not_null(music)
	if music != null:
		assert_eq(_page(music), 1, "背景音乐在声音页")
	_panel()._close()


func test_steps_write_save_through_rules() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = main.session.ctx
	ctx.state.settings.scroll_range = 3
	ctx.state.settings.sea_delay = 2
	main.presentation._open_preferences()
	await get_tree().process_frame
	var music := _row("MusicSwitch")
	assert_not_null(music)
	if music == null:
		return
	var before: bool = ctx.state.settings.enabled_option_2
	var allowed: bool = ctx.music_can_toggle.is_valid() and ctx.music_can_toggle.call()
	var toggle: Callable = music.get_meta(&"adjust")
	toggle.call(1, true)
	assert_eq(ctx.state.settings.enabled_option_2, before != allowed, "背景音乐照原版守卫切换")
	assert_eq(ctx.state.settings.sea_delay, 2)
	assert_eq(ctx.state.settings.scroll_range, 3)
	_panel()._close()


func test_options_entry_opens_game_page_and_returns_on_close() -> void:
	if not ready_to_walk():
		return
	var done: Array[Choice] = []
	var task: Callable = func() -> void: done.append(await main.interaction.open_settings())
	task.call()
	await get_tree().process_frame
	assert_true(_panel().visible, "环境设定打开设置面板")
	assert_eq(_panel().page, 0, "打开在“游戏”页")
	assert_true(done.is_empty(), "面板开着时不返回")
	_panel()._close()
	await get_tree().process_frame
	assert_eq(done.size(), 1, "关上才返回")
	if done.size() == 1:
		assert_true(done[0].cancelled)
		assert_gt(done[0].wait_units, 0, "停留时间按菜单轮询计等待")


## 用户 11-10 选一行版：每条说明在 1280 档放得下一行（实测约 22 个全角字；数字、空格算半格）。
func test_every_settings_note_fits_one_line() -> void:
	for locale: String in ["zh_hans", "zh_hant"]:
		var parsed: Variant = JSON.parse_string(
			FileAccess.get_file_as_string("res://content/text/ui/%s.json" % locale)
		)
		var document: Dictionary = parsed if parsed is Dictionary else {}
		var entries: Dictionary = document.get("entries", {})
		var checked: int = 0
		for key: String in entries:
			if not key.begins_with("ui:preferences.desc."):
				continue
			var entry: Dictionary = entries[key]
			var text: String = entry["text"]
			var width: float = 0.0
			for index: int in text.length():
				width += 0.5 if text.unicode_at(index) < 0x2000 else 1.0
			assert_true(width <= 22.0, "%s %s 超过一行：%s" % [locale, key, text])
			checked += 1
		assert_gt(checked, 10, "%s 读到了说明" % locale)
