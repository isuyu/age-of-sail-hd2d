# 验收：无（RC-281：点击分段后不动鼠标，下一帧即重绘选中态）
extends GutTest

var _window_size: Vector2i
var _panel: PreferencesPanel


func before_each() -> void:
	_window_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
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


func test_value_text_updates_next_frame_without_mouse_motion() -> void:
	for key: String in ["anim_speed", "text_speed"]:
		var row: Button = _row(key)
		for side: String in ["Option1", "Option2"]:
			var shown := row.get_node(NodePath("SettingsRow/Value/" + side)) as Button
			var before := shown.get_theme_color(&"font_color")
			var drawn: Array[int] = [0]
			var count: Callable = func() -> void: drawn[0] += 1
			shown.draw.connect(count)
			var arrow: Control = row.get_node(NodePath("SettingsRow/Value/" + side)) as Control
			await _press_release(arrow.get_global_rect().get_center())
			# 松开后不再推任何鼠标事件，只等一帧。
			await wait_process_frames(1)
			var tag: String = "%s %s" % [key, side]
			assert_ne(shown.get_theme_color(&"font_color"), before, "%s：选中态已变" % tag)
			assert_true(shown.text.contains(str(_value(key))), "%s：显示的是新值 %s" % [tag, shown.text])
			assert_gt(drawn[0], 0, "%s：值框在下一帧重画，不等鼠标再动" % tag)
			shown.draw.disconnect(count)


func _row(key: String) -> Button:
	var node: String = "AnimSpeed" if key == "anim_speed" else "TextSpeed"
	return _panel.find_child(node, true, false) as Button


func _value(key: String) -> int:
	var value: int = _panel.values[key]
	return value


## 只推按下、松开两个事件（先移到位置再按，同实机点之前鼠标已停在那里）。
func _press_release(at: Vector2) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	get_viewport().push_input(motion)
	await get_tree().process_frame
	for pressed: bool in [true, false]:
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = at
		click.global_position = at
		get_viewport().push_input(click)
		await get_tree().process_frame


func test_screen_resize_keeps_one_visible_caption_and_value_per_row() -> void:
	_panel._show_page(2)
	for size: Vector2i in [
		Vector2i(1280, 800),
		Vector2i(1920, 1080),
		Vector2i(1920, 1200),
		Vector2i(1280, 800),
		Vector2i(1280, 720)
	]:
		var old := UiScale.factor
		get_window().size = size
		UiScale.configure(1, 100, Vector2(size))
		UiScale.rescale_controls(_panel, UiScale.factor / old)
		_panel.fit_area(Rect2(Vector2.ZERO, Vector2(size)))
		_panel.sync_window({"mode": "windowed", "size": [size.x, size.y]})
		await wait_process_frames(3)
		for key: String in ["WindowMode", "WindowSize", "UiScalePercent", "QualityTier"]:
			var rows := _panel.find_children(key, "Button", true, false)
			assert_eq(rows.size(), 1, key)
			var button := rows[0] as Button
			assert_eq(button.get_child_count(), 1, key)
			var row := button.get_node(^"SettingsRow")
			assert_eq(row.get_child_count(), 3, key)
			for caption: String in ["Name", "Description"]:
				assert_eq(row.find_children(caption, "Label", false, false).size(), 1, key)
			for state: String in [
				"", "hover_", "focus_", "pressed_", "hover_pressed_", "disabled_"
			]:
				assert_eq(button.get_theme_color("font_" + state + "color").a, 0.0, key)
