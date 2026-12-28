# 验收：ACC-M13-HELP、ACC-X-DEVICE、ACC-X-PORTABLE
# 回放 S22 实拍的纸边落点，并在各档逐页检查真实按钮中心和关闭信号。
extends HdReleaseTest

const DEVICES: Array[Array] = [
	[Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1440)],
	[Vector2i(2400, 1080), 3.0, Rect2i(0, 0, 2400, 1080)],
	[Vector2i(1334, 750), 2.0, Rect2i(0, 0, 1334, 708)],
	[Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1536)],
	[Vector2i(1920, 1080), 2.0, Rect2i(0, 0, 1920, 1080)],
]
const S22_TAP := Vector2(2480, 1060)

var _saved: Array
var _text: TextService


func before_each() -> void:
	_saved = [
		UiScale.mobile_layout, UiScale.form_override, UiScale.touch_probe, HdKeyHints.last_device
	]
	await super.before_each()
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
	_text = TextService.load_from("res://content/text")


func after_each() -> void:
	UiScale.mobile_layout = _saved[0]
	UiScale.form_override = _saved[1]
	UiScale.touch_probe = _saved[2]
	HdKeyHints.last_device = _saved[3]
	DisplayLayout.reset_safe_area_source()
	await super.after_each()


func _device(config: Array, mobile: bool = true) -> void:
	var pixels: Vector2i = config[0]
	var density: float = config[1]
	var area: Rect2i = config[2]
	UiScale.mobile_layout = mobile
	HdKeyHints.last_device = &"touch" if mobile else &"mouse"
	DisplayLayout.set_safe_area_source(func() -> Array: return [area, pixels, mobile])
	await use_size(pixels)
	UiScale.configure(density if mobile else 1.0, 100, Vector2(pixels))


## 只注入一对触摸事件，模拟左键由引擎生成，等松手完成后再换页或释放面板。
func _tap(at: Vector2) -> void:
	for down: bool in [true, false]:
		var finger := InputEventScreenTouch.new()
		finger.index = 0
		finger.position = at
		finger.pressed = down
		Input.parse_input_event(finger)
		await wait_process_frames(2)


## ACC-M13-HELP-C01
func test_touch_back_center_on_every_page() -> void:
	for config: Array in DEVICES:
		await _device(config)
		var help := HdHelpPage.new()
		add_child(help)
		watch_signals(help)
		for index: int in ModernHelp.PAGES.size():
			var context := "%s %s" % [screen, ModernHelp.PAGES[index]]
			help.open(_text, &"modern")
			await wait_process_frames(3)
			if index > 0:
				var tab := help._tabs[index]
				var tab_center := tab.get_global_rect().get_center()
				assert_same(await hovered(tab_center), tab, context)
				await _tap(tab_center)
			assert_eq(help.page, index, context)
			var back := help.get_node(^"Canvas/CloseHelp") as Button
			var center := back.get_global_rect().get_center()
			assert_true(back.is_visible_in_tree() and not back.disabled, context)
			assert_same(await hovered(center), back, context)
			await _tap(center)
			assert_signal_emit_count(help, "closed", index + 1, context)
			assert_false(help.is_visible_in_tree(), context)
		clear_signal_watcher()
		help.queue_free()
		await get_tree().process_frame


## ACC-M13-HELP-C01
func test_s22_tap_below_button_stops_at_paper_edge() -> void:
	await _device(DEVICES[0])
	var help := HdHelpPage.new()
	add_child_autofree(help)
	help.open(_text, &"modern")
	await wait_process_frames(3)
	watch_signals(help)
	var paper := (help.get_node(^"Canvas/Paper") as Control).get_global_rect()
	var button := help._done.get_global_rect()
	assert_true(paper.has_point(S22_TAP))
	assert_gt(S22_TAP.y, button.end.y)
	var outside := Vector2(S22_TAP.x, paper.end.y + 1)
	var beside := Vector2(button.position.x - 1, S22_TAP.y)
	for miss: Vector2 in [outside, beside]:
		assert_ne(await hovered(miss), help._done)
		await _tap(miss)
		assert_true(help.visible)
		assert_signal_emit_count(help, "closed", 0)
	assert_ne(await hovered(S22_TAP), help._done)
	await _tap(S22_TAP)
	assert_true(help.visible)
	await _tap(button.get_center())
	assert_signal_emit_count(help, "closed", 1)
	assert_false(help.visible)
	# 即使同一次操作又请求关闭，已隐藏的面板也不能再发取消声或关闭信号。
	help._close()
	assert_signal_emit_count(help, "ui_sound", 1)
	assert_signal_emitted_with_parameters(help, "ui_sound", [&"cancel"])
	assert_signal_emit_count(help, "closed", 1)


## ACC-M13-HELP-C01
func test_desktop_back_keeps_original_bounds() -> void:
	await _device(DEVICES[-1], false)
	var help := HdHelpPage.new()
	add_child_autofree(help)
	help.open(_text, &"modern")
	await wait_process_frames(3)
	watch_signals(help)
	var button := help._done.get_global_rect()
	await click(Vector2(button.get_center().x, button.end.y + 1))
	assert_true(help.visible)
	await RealInput.press(self, help._done)
	assert_signal_emit_count(help, "closed", 1)
	assert_false(help.visible)


func test_major_card_hint_follows_device_and_locale() -> void:
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		_text.set_locale(locale)
		var original := _text.plain(TextRef.ui("notice.major.continue"))
		UiScale.mobile_layout = true
		var touch := _text.plain(MajorCards.continue_hint(&"touch"))
		assert_eq(touch, "轻点继续" if locale == &"zh_Hans" else "輕點繼續")
		assert_eq(_text.plain(MajorCards.continue_hint(&"controller")), original)
		UiScale.mobile_layout = false
		for device: StringName in [&"mouse", &"keyboard", &"controller", &"touch"]:
			assert_eq(_text.plain(MajorCards.continue_hint(device)), original)
