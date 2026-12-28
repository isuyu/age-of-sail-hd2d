# 验收：无（RC-279，RCW-0160：设置页用鼠标点动画速度的 ◁，倍率反而升高）
# 分段直接设置目标档，热区边缘也不会触发行循环。音量滑轨独占整行高度。
extends GutTest

var _window_size: Vector2i
var _panel: PreferencesPanel


func before_each() -> void:
	_window_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	# 实机已注册滚轮、确认等动作；推真实鼠标事件前同样注册，免得查动作时报引擎错误。
	GameInputActions.ensure()
	var document: Dictionary = AppSettings.defaults()
	document["anim_speed"] = 2
	document["text_speed"] = 2
	_panel = PreferencesPanel.new()
	add_child_autofree(_panel)
	_panel.platform = DesktopPlatformServices.new()
	_panel.open(document, TextService.load_from("res://content/text"))
	_panel.fit_area(Rect2(Vector2.ZERO, Vector2(1280, 720)))
	await wait_process_frames(3)


func after_each() -> void:
	get_window().size = _window_size
	UiScale.configure(1.0, 100)
	await wait_process_frames(2)


func test_segments_select_directly_and_reselect_is_idempotent() -> void:
	for key: String in ["anim_speed", "text_speed"]:
		var row := _row(key)
		for index: int in [0, 3, 1, 1, 2]:
			var option := _option(row, "Option%d" % index)
			await _click(option.get_global_rect().get_center())
			var expected: int = [0, 1, 2, 4][index]
			assert_eq(_speed(key), expected)


func test_click_beside_the_glyph_still_counts_as_the_segment() -> void:
	var row := _row("anim_speed")
	var rect := _option(row, "Option1").get_global_rect()
	await _click(Vector2(rect.position.x + 2, rect.get_center().y))
	assert_eq(_speed("anim_speed"), 1)
	await _click(Vector2(rect.end.x + 2, rect.get_center().y))
	assert_eq(_speed("anim_speed"), 2)


## 音量条也自己接鼠标：点在条的三成处就是 30，不被整行“按下＝下一档”接走。
func test_volume_track_takes_the_click() -> void:
	_panel._show_page(1, false)
	await wait_process_frames(2)
	var row: Button = _panel.find_child("MusicVolume", true, false) as Button
	var track: Control = row.get_node(^"SettingsRow/Value/Track") as Control
	var rect: Rect2 = track.get_global_rect()
	await _click(Vector2(rect.position.x + rect.size.x * 0.3, rect.get_center().y))
	var volume: Dictionary = _panel.values["volume"]
	var music: int = volume["music"]
	assert_eq(music, 30)


func test_each_segment_has_a_wide_hit_area() -> void:
	for page: int in PreferencesPanel.PAGES.size():
		_panel._show_page(page, false)
		await wait_process_frames(3)
		for row: Control in _panel._frame_scroll.rows():
			var value := row.get_node(^"SettingsRow/Value")
			for part: Button in value.find_children("*", "Button", false, false):
				assert_gte(part.size.x, 44.0, str(row.name, part.name))
				assert_eq(part.mouse_filter, Control.MOUSE_FILTER_STOP)


## RC-298（RCW-0172）：点在音量条附近、却不在几像素高的条身上，以前落到整行“下一档并回绕”
## （80→90→100→0→10）。整行高都按横向位置定值：点三成是 30，点八成是 80。
func test_volume_click_off_the_thin_bar_sets_by_position() -> void:
	_panel._show_page(1, false)
	await wait_process_frames(2)
	for node: String in ["MusicVolume", "SfxVolume"]:
		var row: Button = _panel.find_child(node, true, false) as Button
		var track: Control = row.get_node(^"SettingsRow/Value/Track") as Control
		var bar: Rect2 = track.get_global_rect()
		var top: float = row.get_global_rect().position.y + 4.0
		assert_true(top < bar.position.y - 2.0, "%s 点在条身上方" % node)
		for share: float in [0.3, 0.8, 0.3]:
			await _click(Vector2(bar.position.x + bar.size.x * share, top))
			assert_eq(_volume(node), roundi(share * 10) * 10, "%s 点 %s 成" % [node, share * 10])


## RC-299（RCW-0173）：面板重开（重建选项区）后再问“恢复默认吗？”，是、否都要关掉问句，
## 问句外的点击不改下层，右键、回车也能关；“是”只恢复本页。
func test_restore_prompt_is_modal_after_rebuild() -> void:
	var document: Dictionary = AppSettings.defaults()
	var volume: Dictionary = document["volume"]
	volume["sfx"] = 50
	_panel.open(document, TextService.load_from("res://content/text"))
	_panel.fit_area(Rect2(Vector2.ZERO, Vector2(1280, 720)))
	_panel._show_page(1, false)
	await wait_process_frames(3)
	var prompt: QuitPrompt = _panel._restore_prompt
	var row: Button = _panel.find_child("SfxVolume", true, false) as Button
	# 居中的问句可能盖住整行中心，改点音效滑轨右端，穿透时会把 50 改为 90。
	var track := row.get_node(^"SettingsRow/Value/Track") as Control
	var bar := track.get_global_rect()
	var outside := Vector2(bar.position.x + bar.size.x * 0.9, bar.get_center().y)
	# 否：关问句，不改。
	await _ask()
	assert_false(prompt.get_global_rect().has_point(outside), "取的点在问句外")
	await _click(prompt.no_button().get_global_rect().get_center())
	assert_false(prompt.visible, "点“否”关问句")
	assert_eq(_volume("SfxVolume"), 50, "点“否”不改")
	# 问句外左键不穿透，右键关问句。
	await _ask()
	await _click(outside)
	assert_true(prompt.visible, "问句外左键不关问句")
	assert_eq(_volume("SfxVolume"), 50, "问句外左键不改下层")
	await _click(outside, MOUSE_BUTTON_RIGHT)
	assert_false(prompt.visible, "问句外右键关问句")
	# 鼠标停在下层行上按回车：焦点仍在问句的“否”。
	await _ask()
	var enter: InputEventKey = InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.physical_keycode = KEY_ENTER
	enter.pressed = true
	Input.parse_input_event(enter)
	await wait_process_frames(2)
	enter = enter.duplicate() as InputEventKey
	enter.pressed = false
	Input.parse_input_event(enter)
	await wait_process_frames(2)
	assert_false(prompt.visible, "回车关问句")
	assert_eq(_volume("SfxVolume"), 50, "回车落在“否”，不改")
	# 是：恢复本页默认并关问句。
	await _ask()
	await _click(prompt.yes_button().get_global_rect().get_center())
	assert_false(prompt.visible, "点“是”关问句")
	var fresh: Dictionary = AppSettings.defaults()["volume"]
	var sfx: int = fresh["sfx"]
	assert_ne(sfx, 50, "默认音效不是 50，恢复看得出来")
	assert_eq(_volume("SfxVolume"), sfx, "点“是”恢复默认")
	await _click(outside)
	assert_eq(_volume("SfxVolume"), 90, "问句关闭后同一点可调音量")


## #1305 复验：只用触屏点问句的“是”“否”。设置页的问句是 top_level，协调器的退出问句不是；
## 两种挂法下挡板都不能盖住按钮。
func test_touch_answers_both_prompt_kinds() -> void:
	# 本文件的设置面板全屏开着；GUT 界面也可能截获触点。被测小窗放到第 100 层单独测。
	_panel.hide()
	for top: bool in [true, false]:
		var layer: CanvasLayer = CanvasLayer.new()
		layer.layer = 100
		add_child_autofree(layer)
		var root: Control = Control.new()
		root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(root)
		var prompt: QuitPrompt = QuitPrompt.new()
		prompt.top_level = top
		root.add_child(prompt)
		var answers: Array[bool] = []
		prompt.answered.connect(func(yes: bool) -> void: answers.append(yes))
		var text: TextService = TextService.load_from("res://content/text")
		for button: String in ["no", "yes"]:
			prompt.open(text)
			prompt.fit_area(Rect2(Vector2.ZERO, Vector2(1280, 720)))
			await wait_process_frames(3)
			var target: Button = prompt.no_button() if button == "no" else prompt.yes_button()
			await _touch(target.get_global_rect().get_center())
			assert_false(prompt.visible, "top_level=%s 触屏点%s关问句" % [top, button])
		assert_eq(answers, [false, true] as Array[bool], "top_level=%s 先否后是" % top)


func _touch(at: Vector2) -> void:
	for down: bool in [true, false]:
		var touch: InputEventScreenTouch = InputEventScreenTouch.new()
		touch.index = 0
		touch.position = at
		touch.pressed = down
		Input.parse_input_event(touch)
		await wait_process_frames(2)


func _ask() -> void:
	_panel._ask_restore()
	await wait_process_frames(3)


func _volume(node: String) -> int:
	var volume: Dictionary = _panel.values["volume"]
	var value: int = volume["music" if node == "MusicVolume" else "sfx"]
	return value


func _row(key: String) -> Button:
	var node: String = "AnimSpeed" if key == "anim_speed" else "TextSpeed"
	return _panel.find_child(node, true, false) as Button


func _speed(key: String) -> int:
	var value: int = _panel.values[key]
	return value


func _option(row: Button, side: String) -> Button:
	return row.get_node(NodePath("SettingsRow/Value/" + side)) as Button


func _click(at: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	get_viewport().push_input(motion)
	await wait_process_frames(1)
	for down: bool in [true, false]:
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = button
		click.pressed = down
		click.position = at
		click.global_position = at
		get_viewport().push_input(click)
		await wait_process_frames(1)
