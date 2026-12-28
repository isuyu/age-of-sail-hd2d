# 验收：无（主导 2026-10-26 定：44pt 物理触控下限只在有触屏时加；桌面鼠标、手柄按设计稿尺寸）
# 有触屏（手机、触屏笔记本）照旧夹到 44pt 物理尺寸；无触屏只按界面倍率换算，高倍屏上按钮不再被撑高。
extends GutTest

var probe: Callable
var mobile: bool
var form_override: int
var safe_source: Callable
var original_size: Vector2i
var scale_state: Array[float] = []
var art: ArtResolver


func before_each() -> void:
	probe = UiScale.touch_probe
	mobile = UiScale.mobile_layout
	form_override = UiScale.form_override
	safe_source = DisplayLayout._safe_area_source
	original_size = get_window().size
	art = HdMenuLayout.art
	scale_state = [
		UiScale.factor,
		UiScale.device_factor,
		UiScale.viewport_factor,
		UiScale.user_factor,
		UiScale._previous_device_factor,
		UiScale._safe_short
	]


func after_each() -> void:
	UiScale.touch_probe = probe
	UiScale.mobile_layout = mobile
	UiScale.form_override = form_override
	DisplayLayout.set_safe_area_source(safe_source)
	get_window().size = original_size
	HdMenuLayout.art = art
	await get_tree().process_frame
	UiScale.factor = scale_state[0]
	UiScale.device_factor = scale_state[1]
	UiScale.viewport_factor = scale_state[2]
	UiScale.user_factor = scale_state[3]
	UiScale._previous_device_factor = scale_state[4]
	UiScale._safe_short = scale_state[5]


func test_target_keeps_physical_minimum_with_touchscreen() -> void:
	_touch(true)
	UiScale.configure(2.0, 100, Vector2(1920, 1080))
	assert_eq(UiScale.factor, 1.5)
	assert_eq(UiScale.target(), 88.0, "Retina 触屏：44pt × 设备倍率 2")
	assert_eq(UiScale.target(32.0), 88.0, "小于 44pt 的设计值也夹到物理下限")
	UiScale.configure(3.0, 100, Vector2(1280, 720))
	assert_eq(UiScale.target(), 132.0, "手机 3 倍屏")


func test_target_follows_design_without_touchscreen() -> void:
	_touch(false)
	UiScale.configure(2.0, 100, Vector2(1920, 1080))
	assert_eq(UiScale.target(), 66.0, "无触屏只按界面倍率：44 × 1.5")
	assert_eq(UiScale.target(32.0), 48.0, "设计值小于 44pt 时不再夹到物理尺寸")
	UiScale.configure(1.0, 125, Vector2(1280, 720))
	assert_eq(UiScale.target(), 55.0, "偏好缩放仍生效")


func test_rescaled_buttons_follow_touch_probe() -> void:
	var button: Button = Button.new()
	add_child_autofree(button)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	UiScale.control_minimum(button, Vector2(120, 32))
	_touch(false)
	UiScale.configure(2.0, 100, Vector2(1920, 1080))
	UiScale.rescale_controls(button, 1.5)
	assert_eq(button.custom_minimum_size, Vector2(180, 66), "无触屏：只夹到 44 × 界面倍率")
	_touch(true)
	UiScale.rescale_controls(button, 1.0)
	assert_eq(button.custom_minimum_size, Vector2(180, 88), "有触屏：高度夹到 44pt 物理尺寸")


## A4 志-1 B 日志本：按钮按设计稿尺寸（1920 档“返回”64、翻页钮 48）。
## Retina 无触屏时不被撑到 88；有触屏时按 44pt 物理下限（设备倍率 2 即 88）。
func test_voyage_log_buttons_match_design_on_retina_desktop() -> void:
	HdMenuLayout.art = ArtResolver.new()
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	get_window().size = Vector2i(1920, 1080)
	for touch: bool in [false, true]:
		_touch(touch)
		UiScale.configure(2.0, 100, Vector2(1920, 1080))
		var spec: VoyageLogSpec = VoyageLogSpec.new()
		spec.id = VoyageLogView.MENU
		spec.title = TextRef.ui("log.entry")
		var answers: Array[Choice] = []
		var task: Callable = func() -> void: answers.append(await host.choose(spec))
		task.call()
		await wait_process_frames(2)
		var view: VoyageLogView = host.voyage_log
		view._relayout()
		await wait_process_frames(1)
		# A4 日志本：“返回”按设计高 64、书页下角翻页钮 48；有触屏时都补到 44pt 物理下限。
		var sizes: Dictionary = {view._back: 64.0, view._previous: 48.0, view._next: 48.0}
		for button: Button in sizes:
			var expected: float = 88.0 if touch else sizes[button]
			assert_almost_eq(button.size.y, expected, 1.0, "触屏 %s：按钮高" % touch)
		host.cancel()
		await wait_process_frames(1)


func _touch(available: bool) -> void:
	UiScale.touch_probe = func() -> bool: return available


func test_tablet_uses_safe_short_side_without_user_zoom() -> void:
	_touch(true)
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	var pixels: Vector2i = Vector2i(2300, 1080)
	var safe: Array = [Rect2i(0, 0, 2300, 1040), pixels, true]
	DisplayLayout.set_safe_area_source(func() -> Array: return safe)
	for percent: int in [80, 100, 150]:
		UiScale.configure(2.0, percent, Vector2(pixels))
		assert_true(UiScale.is_tablet())
		assert_eq(UiScale.menu_height(56.0), 88.0)
	safe[0] = Rect2i(0, 0, 2300, 1038)
	UiScale.configure(2.0, 100, Vector2(pixels))
	assert_true(UiScale.is_compact())
	DisplayLayout.reset_safe_area_source()
	UiScale.configure(2.0, 100, Vector2(1038, 2300))
	assert_true(UiScale.is_compact())
	UiScale.mobile_layout = false
	assert_eq(UiScale.form(), UiScale.Form.DESKTOP)
	UiScale.form_override = UiScale.Form.TABLET
	assert_true(UiScale.is_tablet())


func test_tablet_menu_rows_share_touch_floor_and_do_not_overlap() -> void:
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	UiScale.configure(2.75, 100, Vector2(3040, 1904))
	var parent: Node = Node.new()
	add_child_autofree(parent)
	var menu: SeaMenu = SeaMenu.new(parent)
	var safe: Rect2 = Rect2(0, 0, 3040, 1904)
	var k := UiScale.factor / 1.5
	var first := menu.row_rect(0, safe, k)
	var right := menu.row_rect(1, safe, k)
	var next := menu.row_rect(2, safe, k)
	# 平板海上命令用 48dp 两列，首次排版前就能按安全区测量。
	assert_eq(first.size.y, 132.0)
	assert_eq(right.size, first.size)
	assert_eq(next.size, first.size)
	assert_eq(right.position.y, first.position.y)
	assert_gt(right.position.x, first.end.x)
	assert_eq(next.position.x, first.position.x)
	assert_gt(next.position.y, first.end.y)
	assert_true(safe.encloses(first.merge(right).merge(next)))
	menu.layout(safe, k, "菜单", false)
	assert_eq(menu.row_rect(0, safe, k), first)
	assert_lt(menu.row_rect(5, safe, k).end.y, menu.button.position.y)


func test_mobile_controls_page_cycles_modes_and_restores_both() -> void:
	get_window().size = Vector2i(3040, 1904)
	await wait_process_frames(2)
	UiScale.mobile_layout = true
	UiScale.configure(2.75, 100, Vector2(3040, 1904))
	HdMenuLayout.art = ArtResolver.new()
	var panel: PreferencesPanel = PreferencesPanel.new()
	add_child_autofree(panel)
	panel.platform = MobilePlatformServices.new()
	panel.open(AppSettings.defaults(), TextService.load_from("res://content/text"))
	panel.fit_area(Rect2(0, 0, 3040, 1904))
	panel._show_page(3)
	await wait_process_frames(3)
	var row: Button = panel.find_child("TouchMode", true, false) as Button
	assert_not_null(row)
	if row == null:
		return
	assert_true(row.is_visible_in_tree())
	assert_true(row.text.contains("点按与摇杆"))
	for expected: String in ["tap", "stick", "both", "tap"]:
		await RealInput.press(self, row, Vector2(0.3, 0.5))
		assert_eq(str(panel.values["touch_mode"]), expected)
	panel._restore_answered(true)
	assert_eq(str(panel.values["touch_mode"]), "both")


func test_mobile_water_scroll_keeps_actions_and_short_table_fits_rows() -> void:
	get_window().size = Vector2i(1920, 1080)
	await wait_process_frames(2)
	UiScale.mobile_layout = true
	UiScale.configure(1.5, 100, Vector2(1920, 1080))
	HdMenuLayout.art = ArtResolver.new()
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	var view: SeaLandingView = host.sea_landing
	var options: Array[MenuOption] = []
	for uid: int in [2000, 2001]:
		options.append(MenuOption.make(uid, TextRef.ui("world.ship", [uid])))
	assert_true(view.present(MenuSpec.make(&"world.water.ship", options)))
	await wait_process_frames(4)
	var table: SeaWaterTable = view.water
	assert_false(view.panel.visible)
	assert_false(view.title.visible)
	assert_true(table.is_visible_in_tree())
	var body: Control = table._scroll.get_child(0) as Control
	assert_almost_eq(table._scroll.size.y, body.get_combined_minimum_size().y, 1.0)
	var entries: Array[Dictionary] = []
	for i: int in 20:
		entries.append({"uid": i, "name": "测试船", "water": 8, "space": 32})
	table.build(HdMenuLayout.art, 1.0, entries, {})
	await wait_process_frames(4)
	assert_gt(table._scroll.get_v_scroll_bar().max_value, table._scroll.size.y)
	var safe: Rect2 = DisplayLayout.control_safe_rect(get_viewport().get_visible_rect().size)
	assert_true(safe.encloses(table.get_global_rect()))
	var foot: Rect2 = table.confirm_button.get_global_rect()
	assert_true(safe.encloses(foot))
	table._scroll.scroll_vertical = 10000
	await wait_process_frames(2)
	assert_eq(table.confirm_button.get_global_rect(), foot)
