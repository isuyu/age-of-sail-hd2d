# 需求：REQ-M13-INPUT，航海快捷倍率不能重建舞台和主题。
extends UiWalkTest


class CountingBackend:
	extends MemorySaveBackend
	var reads: int = 0

	func read(name: String) -> PackedByteArray:
		reads += 1
		return super(name)


class CountingSea:
	extends Hd2dSeaView
	var tiers: Array[int] = []

	func set_tier(value: int) -> void:
		tiers.append(value)


func test_quick_speed_only_writes_and_updates_animation() -> void:
	if not ready_to_walk():
		return
	var backend := CountingBackend.new()
	var host := main.presentation
	host.settings = AppSettings.new(backend)
	var saved_stage := main.stage
	var saved_way := main.sea_quick._way
	var saved_tier := Hd2dStage.preferred_tier
	# 不启动区块加载，直接核对快捷键 → 设置存储 → 组合根 → 当前舞台的调用。
	var stage := Node.new()
	autofree(stage)
	var sea := CountingSea.new()
	sea.name = "View"
	stage.add_child(sea)
	main.stage = stage
	var way := Hd2dSeaWayfinding.new()
	stage.add_child(way)
	way.view = sea
	main.sea_quick._way = way
	var font := main.ui._root.theme.default_font
	var locale := main.ui.text_service.locale()
	var palette: Array[Color] = [Color.MAGENTA]
	main.text_box.palette = palette
	var theme := main.ui._root.theme
	# 未挂载海上舞台，给按钮固定布局，避免无头窗口随标题的最小尺寸变动。
	var button := host.hud.sea_speed
	button.size = Vector2(256, 72)
	button.plate = Rect2(0, 0, 256, 72)
	button.refresh(false, 1, main.ui.label)
	var box := button.get_theme_stylebox(&"normal")
	watch_signals(theme)
	for speed: int in [2, 4, 1]:
		var before := backend.reads
		main.sea_quick._set_speed(speed, false)
		button.refresh(false, speed, main.ui.label)
		assert_same(button.get_theme_stylebox(&"normal"), box)
		assert_true(button.text.contains(str(speed)))
		assert_eq(backend.reads, before, "已校验的倍率无需回读设置")
		assert_eq(sea.animation_speed, float(speed))
		assert_eq(main.combat_host.speed, float(speed))
		assert_eq(_speed(main.preferences), speed)
		assert_eq(_speed(host.preferences), speed)
		assert_eq(_speed(AppSettings.new(backend).load_settings()), speed)
	button.refresh(true, 1, main.ui.label)
	assert_same(button.get_theme_stylebox(&"normal"), box)
	assert_eq(button.get_theme_color(&"font_color"), UiSkinHd.PRIMARY_EDGE)
	button.refresh(false, 1, main.ui.label)
	assert_eq(button.get_theme_color(&"font_color"), UiSkinHd.CREAM)
	# 设置面板改倍率、文字速度也不触发画质和主题重配。
	host._save_preferences(host.preferences.merged({"anim_speed": 2, "text_speed": 4}, true))
	assert_eq(sea.animation_speed, 2.0)
	assert_eq(main.text_box.speed, 4)
	assert_true(sea.tiers.is_empty())
	assert_signal_not_emitted(theme, "changed")
	assert_same(main.ui._root.theme.default_font, font)
	assert_same(main.text_box.palette, palette)
	assert_eq(main.ui.text_service.locale(), locale)
	backend.fail_write = true
	main.sea_quick._set_speed(4, false)
	assert_eq(sea.animation_speed, 2.0, "落盘失败保留旧运行值")
	assert_eq(_speed(host.preferences), 2)
	assert_eq(_speed(AppSettings.new(backend).load_settings()), 2)
	backend.fail_write = false
	var next := host.preferences.duplicate(true)
	next["quality_tier"] = "low" if saved_tier != 0 else "high"
	next["extended_item_bag_200"] = true
	next["anim_speed"] = 4
	host._save_preferences(next)
	assert_eq(sea.tiers, [0 if saved_tier != 0 else 2], "组合修改只重配一次画质")
	assert_eq(sea.animation_speed, 4.0)
	assert_true(session.extended.item_bag_200)
	assert_same(main.text_box.palette, palette)
	assert_signal_not_emitted(theme, "changed")
	main.sea_quick._way = saved_way
	main.stage = saved_stage
	Hd2dStage.preferred_tier = saved_tier


func test_language_change_refreshes_skin_font_and_palette() -> void:
	if not ready_to_walk():
		return
	var host := main.presentation
	host.settings = AppSettings.new(MemorySaveBackend.new())
	var old := host.preferences.duplicate(true)
	var palette: Array[Color] = [Color.MAGENTA]
	main.text_box.palette = palette
	var locale: String = "zh_hant" if old["locale"] != "zh_hant" else "zh_hans"
	host._save_preferences(old.merged({"locale": locale}, true))
	assert_eq(main.ui.text_service.locale(), main.ui.text_service.package_for(locale))
	assert_eq(UiSkinHd.locale, main.ui.text_service.locale())
	assert_same(main.ui._root.theme.default_font, UiSkinHd.font())
	assert_not_same(main.text_box.palette, palette)
	assert_same(InfoWindow.palette, main.text_box.palette)
	host._save_preferences(old)


func _speed(values: Dictionary) -> int:
	var speed: int = values["anim_speed"]
	return speed
