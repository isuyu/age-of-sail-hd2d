# 需求：REQ-M13-INPUT、REQ-M13-HELP   验收：ACC-M13-INPUT、ACC-M13-HELP、ACC-X-DEVICE
extends GutTest


func test_preferences_actual_joy_button_changes_once_and_opens_help_once() -> void:
	GameInputActions.register()
	var panel: PreferencesPanel = PreferencesPanel.new()
	add_child_autofree(panel)
	panel.open(AppSettings.defaults(), TextService.load_from("res://content/text"))
	var volume: Button = panel.find_child("MusicVolume", true, false) as Button
	var changes: Array[Dictionary] = []
	panel.changed.connect(func(values: Dictionary) -> void: changes.append(values))
	volume.grab_focus()
	await _press(JOY_BUTTON_A)
	assert_eq(changes.size(), 1)
	var levels: Dictionary = panel.values["volume"]
	var music: int = levels["music"]
	assert_eq(music, 90)
	var help: Button = panel.find_child("HelpFooter", true, false) as Button
	var requests: Array[int] = []
	panel.help_requested.connect(func() -> void: requests.append(1))
	help.grab_focus()
	await _press(JOY_BUTTON_A)
	assert_eq(requests.size(), 1)


func test_help_actual_joy_confirm_page_shoulders_and_cancel() -> void:
	GameInputActions.register()
	var panel: ModernHelp = ModernHelp.new()
	add_child_autofree(panel)
	panel.open(TextService.load_from("res://content/text"), &"classic")
	panel._next.grab_focus()
	await _press(JOY_BUTTON_A)
	assert_eq(panel.page, 1)
	await _press(JOY_BUTTON_RIGHT_SHOULDER)
	assert_eq(panel.page, 2)
	await _press(JOY_BUTTON_LEFT_SHOULDER)
	assert_eq(panel.page, 1)
	var closes: Array[int] = []
	panel.closed.connect(func() -> void: closes.append(1))
	panel._done.grab_focus()
	await _press(JOY_BUTTON_A)
	assert_eq(closes.size(), 1)
	assert_false(panel.visible)
	panel.open(TextService.load_from("res://content/text"), &"classic")
	await _press(JOY_BUTTON_B)
	assert_eq(closes.size(), 2)
	assert_false(panel.visible)


func _press(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var event: InputEventJoypadButton = InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame


func test_extended_rules_joy_focus_reaches_footer_and_wraps() -> void:
	GameInputActions.register()
	var panel := PreferencesPanel.new()
	add_child_autofree(panel)
	panel.open(AppSettings.defaults(), TextService.load_from("res://content/text"))
	await _press(JOY_BUTTON_LEFT_SHOULDER)
	assert_eq(PreferencesPanel.PAGES[panel.page], "extended")
	var first: Button = panel._column.get_node(^"ExtendedShipyardRare")
	var second: Button = panel._column.get_node(^"ExtendedOfficerSkills")
	assert_true(first.has_focus())
	await _press(JOY_BUTTON_A)
	var shipyard_rare: bool = panel.values["extended_shipyard_rare"]
	assert_true(shipyard_rare)
	await _press(JOY_BUTTON_DPAD_DOWN)
	assert_true(second.has_focus())
	await _press(JOY_BUTTON_A)
	var officer_skills: bool = panel.values["extended_officer_skills"]
	assert_true(officer_skills)
	await _press(JOY_BUTTON_DPAD_DOWN)
	var third: Button = panel._column.get_node(^"ExtendedItemBag200")
	assert_true(third.has_focus())
	await _press(JOY_BUTTON_A)
	var bag_200: bool = panel.values["extended_item_bag_200"]
	assert_true(bag_200)
	await _press(JOY_BUTTON_DPAD_DOWN)
	assert_true(panel._restore.has_focus())
	await _press(JOY_BUTTON_DPAD_DOWN)
	assert_true(first.has_focus())


func test_screen_survey_joy_navigation_and_adjustment() -> void:
	GameInputActions.register()
	var panel := PreferencesPanel.new()
	add_child_autofree(panel)
	panel.open(AppSettings.defaults(), TextService.load_from("res://content/text"))
	panel.fit_area(get_viewport().get_visible_rect())
	panel._show_page(2)
	await get_tree().process_frame
	var shake: Button = panel._column.get_node(^"StormShake")
	var fog: Button = panel._column.get_node(^"SeaSurveyFog")
	var grid: Button = panel._column.get_node(^"SeaChartGrid")
	shake.grab_focus()
	watch_signals(panel)
	await _press(JOY_BUTTON_DPAD_DOWN)
	assert_true(fog.has_focus())
	await _press(JOY_BUTTON_DPAD_LEFT)
	assert_eq(fog.text, "海上迷雾：关")
	await _press(JOY_BUTTON_DPAD_DOWN)
	assert_true(grid.has_focus())
	await _press(JOY_BUTTON_A)
	assert_eq(grid.text, "海图网格：开")
	assert_signal_emit_count(panel, "changed", 2)
	await _press(JOY_BUTTON_DPAD_DOWN)
	assert_true(panel._restore.has_focus())
