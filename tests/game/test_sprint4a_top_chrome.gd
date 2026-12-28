# 验收：ACC-X-DEVICE、ACC-X-PORTABLE、ACC-M13-PRESENT
# Sprint 4A：按正式皮肤分开量可见框和触点，同时覆盖安全区、换人、开菜单和简繁底栏。
extends HdReleaseTest

const DEVICES: Dictionary[Vector2i, float] = {
	Vector2i(2532, 1170): 3.0,
	Vector2i(3088, 1440): 3.75,
	Vector2i(3040, 1904): 2.75,
	Vector2i(2048, 1536): 2.0,
	Vector2i(1280, 720): 2.25,
	Vector2i(1920, 1080): 1.0,
}
var _saved: Array
var _text: TextService
var _art: ArtResolver


func before_each() -> void:
	_saved = [
		UiScale.mobile_layout,
		UiScale.form_override,
		UiScale.touch_probe,
		DisplayLayout._safe_area_source,
		HdMenuLayout.art,
		HdMenuLayout.port_title,
		HdKeyHints.last_device,
		UiSkinHd.locale,
	]
	await super.before_each()
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
	_text = TextService.load_from("res://content/text")
	_art = ArtResolver.new()
	HdMenuLayout.art = _art


func after_each() -> void:
	UiScale.mobile_layout = _saved[0]
	UiScale.form_override = _saved[1]
	UiScale.touch_probe = _saved[2]
	var source: Callable = _saved[3]
	DisplayLayout.set_safe_area_source(source)
	HdMenuLayout.art = _saved[4]
	HdMenuLayout.port_title = _saved[5]
	HdKeyHints.last_device = _saved[6]
	var locale: StringName = _saved[7]
	UiSkinHd.set_locale(locale)
	await super.after_each()


func _device(pixels: Vector2i) -> Rect2:
	var density: float = DEVICES[pixels]
	UiScale.mobile_layout = density > 1.0
	HdKeyHints.last_device = &"touch" if UiScale.mobile_layout else &"mouse"
	var area := Rect2i(Vector2i.ZERO, pixels)
	match pixels.x:
		2532:
			area = Rect2i(141, 0, 2250, 1107)
		3088:
			area = Rect2i(100, 0, 2988, 1440)
		1280:
			area = Rect2i(0, 0, 1280, 648)
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [area, pixels, UiScale.mobile_layout]
	)
	await use_size(pixels)
	UiScale.configure(density, 100, Vector2(pixels))
	return DisplayLayout.safe_rect(Vector2(pixels))


func _frame(button: Button, state: StringName) -> Rect2:
	var box := button.get_theme_stylebox(state) as StyleBoxTexture
	assert_not_null(box, str(screen, state))
	var hit := button.get_global_rect()
	if box == null:
		return hit
	return hit.grow_individual(
		box.expand_margin_left,
		box.expand_margin_top,
		box.expand_margin_right,
		box.expand_margin_bottom
	)


func _check_pair(skip: Button, gear: Button, safe: Rect2) -> void:
	for button: Button in [skip, gear]:
		var hit := button.get_global_rect()
		assert_true(safe.encloses(hit), str(screen, hit))
		if UiScale.mobile_layout:
			assert_gte(minf(hit.size.x, hit.size.y), 48 * UiScale.device_factor)
	assert_false(gear.get_global_rect().intersects(skip.get_global_rect()))
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var plate := _frame(skip, state)
		var wheel := _frame(gear, state)
		assert_eq(plate.position.y, wheel.position.y, str(screen, state))
		assert_eq(plate.size.y, wheel.size.y, str(screen, state))
		assert_lt(plate.end.x, wheel.position.x)
		assert_lte(plate.size.x, ceilf(plate.size.y * 2.2))
		var wood := skip.get_theme_stylebox(state) as StyleBoxTexture
		var other := gear.get_theme_stylebox(state) as StyleBoxTexture
		if wood != null and other != null:
			assert_same(wood.texture, other.texture)
			assert_ne(wood, other, "跳过不得改动齿轮的九宫格边距")
			var content := skip.get_global_rect().grow_individual(
				-wood.content_margin_left,
				-wood.content_margin_top,
				-wood.content_margin_right,
				-wood.content_margin_bottom
			)
			assert_eq(content.get_center(), plate.get_center())
	assert_false(TextFit.button_overflows(skip))


## ACC-M13-PRESENT
func test_skip_matches_gear_and_reclaims_hidden_slot() -> void:
	for pixels: Vector2i in DEVICES:
		var safe := await _device(pixels)
		var hud := GameHud.new()
		add_child(hud)
		var host := Control.new()
		host.theme = Theme.new()
		UiSkin.apply(host.theme, _art)
		add_child(host)
		var button := Button.new()
		button.theme_type_variation = &"HdFramedButton"
		host.add_child(button)
		var gear := PreferenceGear.new(button, _art, host)
		hud.gear = func() -> Control: return button
		gear.apply(true, "显示偏好")
		gear.layout(safe, null, null, null)
		var overlay := StoryOverlay.new()
		overlay.time_scale = 0
		add_child(overlay)
		overlay.set_skip_label(_text.plain(TextRef.ui("story.skip")))
		overlay.begin_event("fixture:mansion", StoryPresenterBase.TIER_A, true)
		await wait_process_frames(2)
		var skip := overlay._skip
		_check_pair(skip, button, safe)
		var frame := _frame(skip, &"normal")
		button.hide()
		assert_eq(_frame(skip, &"normal").end.x, safe.end.x - UiScale.px(16))
		button.show()
		assert_eq(_frame(skip, &"normal"), frame)
		if UiScale.mobile_layout:
			hud.set_phase(GameFlow.Phase.PORT)
			gear.layout(safe, null, hud, null)
			await wait_process_frames(2)
			_check_pair(skip, button, safe)
		else:
			assert_eq(skip.get_global_rect(), frame, "桌面可见框就是命中范围")
		overlay.end_event()
		overlay.free()
		host.free()
		hud.free()


func test_map_badge_keeps_place_without_catching_menu_taps() -> void:
	for pixels: Vector2i in DEVICES:
		var safe := await _device(pixels)
		var hud := GameHud.new()
		add_child(hud)
		hud.set_skin(Theme.new(), _art)
		hud.set_labels(["情报", "人事", "舰队", "指令", "随身物", "系统"], true, "菜单")
		hud.set_phase(GameFlow.Phase.PORT)
		hud.set_status(
			"里斯本", ["1522年5月17日 08:00", "0 金币"], {}, ["flag.portugal", "status.date", "status.gold"]
		)
		await wait_process_frames(2)
		var top := hud.top_bar
		var badge := top._map_badge
		var frame := badge.get_global_rect()
		var hit := top.port_map_button.get_global_rect()
		assert_true(badge.is_visible_in_tree())
		assert_eq(badge.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		assert_gt(top._map_frame.border_width_left, 0)
		assert_true(safe.encloses(hit))
		assert_gte(minf(hit.size.x, hit.size.y), 48 * UiScale.device_factor)
		assert_true(hit.encloses(frame))
		assert_gt(frame.size.y, UiScale.px(HdTopBar.ICON))
		assert_almost_eq(frame.get_center().y, top.get_global_rect().get_center().y, 0.5)
		assert_false(frame.intersects(top.left_label.get_global_rect()))
		var commands: Array[StringName] = []
		hud.sidebar_requested.connect(func(id: StringName) -> void: commands.append(id))
		await RealInput.press(self, top.port_map_button)
		assert_eq(commands, [&"harbor_map"] as Array[StringName])
		hud.set_menu_open(true)
		await wait_process_frames(2)
		assert_false(top.port_map_button.is_visible_in_tree())
		assert_true(badge.is_visible_in_tree())
		assert_eq(badge.get_global_rect(), frame)
		assert_between(badge.modulate.a, 0.4, 0.8)
		await click(frame.get_center())
		assert_eq(commands, [&"harbor_map"] as Array[StringName])
		hud.set_menu_open(false)
		await wait_process_frames(2)
		assert_true(top.port_map_button.is_visible_in_tree())
		assert_eq(badge.modulate.a, 1.0)
		hud.set_phase(GameFlow.Phase.SEA)
		await wait_process_frames(2)
		assert_false(badge.is_visible_in_tree())
		hud.free()


func test_settings_return_title_has_room_in_both_locales() -> void:
	for pixels: Vector2i in DEVICES:
		var safe := await _device(pixels)
		for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
			_text.set_locale(locale)
			UiSkinHd.set_locale(locale)
			var panel := PreferencesPanel.new()
			add_child(panel)
			if UiScale.mobile_layout:
				panel.platform = MobilePlatformServices.new()
			panel.leave = {"show": true}
			panel.open(AppSettings.defaults(), _text)
			panel.fit_area(safe)
			await wait_process_frames(4)
			var button := panel.find_child("ReturnTitle", true, false) as Button
			assert_eq(button.text, "返回标题" if locale == &"zh_Hans" else "返回標題")
			assert_true(safe.encloses(button.get_global_rect()))
			assert_false(button.get_global_rect().intersects(panel.back_button().get_global_rect()))
			var font := button.get_theme_font(&"font")
			var px := button.get_theme_font_size(&"font_size")
			var text_width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			assert_gte((button.size.x - text_width) * 0.5, 16 * UiScale.device_factor, str(screen))
			panel.free()


func test_story_focus_swaps_wax_and_paper_without_rescaling() -> void:
	var menu := MenuSpec.make(HeroSelectView.MENU)
	var profiles: Array[HeroProfile] = []
	for index: int in 2:
		profiles.append(HeroProfile.read(null, index, index, _text.plain))
		menu.options.append(MenuOption.make(index, TextRef.ui("hero.%d" % index)))
	profiles[1].focus.assign([&"trade", &"battle"])
	for pixels: Vector2i in DEVICES:
		await _device(pixels)
		var view := HeroSelectView.new()
		add_child(view)
		view.labeler = _text.plain
		view.set_art(_art, null)
		view.set_profiles(profiles)
		assert_true(view.present(menu))
		for index: int in profiles.size():
			view._cells[index].grab_focus()
			await wait_process_frames(1)
			for slot: int in HeroProfile.FOCUS_KINDS.size():
				var cell := view._focus_cells[slot]
				var lit := profiles[index].focus.has(HeroProfile.FOCUS_KINDS[slot])
				assert_true(cell.is_visible_in_tree())
				assert_eq(cell.modulate, Color.WHITE)
				assert_false(TextFit.overflows(cell))
				var plate := cell.get_theme_stylebox(&"normal")
				var ink := cell.get_theme_color(&"font_color")
				if lit:
					assert_true(plate is StyleBoxFlat)
					if plate is StyleBoxFlat:
						var seal: StyleBoxFlat = plate
						assert_gt(seal.border_width_top, 0)
						assert_gt(seal.bg_color.r, seal.bg_color.g * 2)
						assert_gt(ink.get_luminance(), seal.bg_color.get_luminance() + 0.5)
				else:
					assert_true(plate is StyleBoxTexture)
					assert_eq(ink, ParchmentSkin.INK)
		view.free()
