# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 对白底板贴屏，正文和翻页触点避开手势区，单人及多人立绘压入本页框顶。
extends HdReleaseTest

## 视口、设备倍率、左侧留量、系统上报的底部留量、预期触控区底沿。
## 前两档 Android 未上报手势区，按 32dp 兜底。三档平板均显式注入底部留量。
const DEVICES: Array[Array] = [
	[Vector2i(3088, 1440), 3.75, 100, 0, 1320],
	[Vector2i(2400, 1080), 3.0, 88, 0, 984],
	[Vector2i(1334, 750), 2.0, 0, 42, 708],
	[Vector2i(2532, 1170), 3.0, 141, 60, 1110],
	[Vector2i(3040, 1904), 2.75, 0, 88, 1816],
	[Vector2i(2360, 1640), 2.0, 0, 40, 1600],
	[Vector2i(2048, 1536), 2.0, 0, 42, 1494],
	[Vector2i(1920, 1080), 1.0, 0, 0, 1080],
]

var _old: Array
var _safe: Rect2
var _device: float


func before_each() -> void:
	_old = [
		UiScale.touch_probe,
		UiScale.mobile_layout,
		UiScale.form_override,
		HdMenuLayout.art,
		HdKeyHints.last_device,
		UiSkinHd.locale,
		HdMenuLayout.anchor,
		HdMenuLayout.hide_back,
		HdMenuLayout.bottom_align,
		HdMenuLayout.grow_up,
		HdMenuLayout.row_height,
		HdSaveLayout.load_only
	]
	await super.before_each()
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
	UiScale.form_override = -1
	HdMenuLayout.art = ArtResolver.new()
	UiSkinHd.set_locale(&"zh_Hans")


func after_each() -> void:
	UiScale.touch_probe = _old[0]
	UiScale.mobile_layout = _old[1]
	UiScale.form_override = _old[2]
	HdMenuLayout.art = _old[3]
	HdKeyHints.last_device = _old[4]
	var locale: StringName = _old[5]
	UiSkinHd.set_locale(locale)
	HdMenuLayout.anchor = _old[6]
	HdMenuLayout.hide_back = _old[7]
	HdMenuLayout.bottom_align = _old[8]
	HdMenuLayout.grow_up = _old[9]
	HdMenuLayout.row_height = _old[10]
	HdSaveLayout.load_only = _old[11]
	DisplayLayout.reset_safe_area_source()
	await super.after_each()


func _screen(config: Array) -> void:
	var pixels: Vector2i = config[0]
	_device = config[1]
	var left: int = config[2]
	var bottom: int = config[3]
	var area := Rect2i(left, 0, pixels.x - left, pixels.y - bottom)
	UiScale.mobile_layout = pixels != Vector2i(1920, 1080)
	HdKeyHints.last_device = &"touch" if UiScale.mobile_layout else &"mouse"
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [area, pixels, UiScale.mobile_layout]
	)
	await use_size(pixels)
	UiScale.configure(_device, 100, Vector2(screen))
	_safe = DisplayLayout.control_safe_rect(Vector2(screen))
	var expected_bottom: float = config[4]
	assert_eq(_safe.end.y, expected_bottom, str(screen))


func _box() -> GameTextBox:
	var box := GameTextBox.new()
	add_child(box)
	box.set_process(false)
	var skin := Theme.new()
	UiSkin.apply(skin, HdMenuLayout.art)
	box._panel.theme = skin
	box.portrait.resolver = HdMenuLayout.art
	box.set_continue_art(HdMenuLayout.art)
	return box


func _show_page(box: GameTextBox, rows: int) -> void:
	var message := FormattedText.new()
	message.text = "请上船。" + "\n准备出海。".repeat(rows - 1)
	box._start(message)
	box.tick(5.0)
	await wait_process_frames(2)
	var panel := box._panel.get_global_rect()
	var body := box._body.get_global_rect()
	var arrow := box._continue.get_global_rect()
	var hot := box._next.get_global_rect()
	var tag := str(screen, " ", box.layout, " ", rows, " 行 ", panel, body, arrow, hot)
	assert_eq(panel, box.panel_rect(), tag)
	assert_almost_eq(panel.end.y, float(screen.y), 1.0, tag)
	assert_gte(panel.position.x, _safe.position.x - 1.0, tag)
	assert_lte(panel.end.x, _safe.end.x + 1.0, tag)
	assert_true(box._continue.is_visible_in_tree(), tag)
	assert_eq(box._advance_row.modulate.a, 1.0, tag)
	for rect: Rect2 in [body, arrow, hot]:
		assert_lte(rect.end.y, _safe.end.y + 1.0, tag)
		assert_true(panel.grow(1).encloses(rect), tag)
	if screen == Vector2i(2532, 1170):
		assert_eq(panel.end.y, 1170.0, tag)
		assert_lte(maxf(body.end.y, maxf(arrow.end.y, hot.end.y)), 1110.0, tag)
	if UiScale.mobile_layout:
		assert_lte(body.end.x, hot.position.x + 1.0, tag)
	if box.portrait.visible:
		var ring: Control = box.portrait.get_node(^"Frame")
		assert_lte(ring.get_global_rect().end.y, _safe.end.y + 1.0, tag)
		assert_true(panel.grow(1).encloses(ring.get_global_rect()), tag)


func _check_rows(box: GameTextBox, overlay: StoryOverlay = null) -> void:
	var previous := 0.0
	for rows: int in [1, 2, 3]:
		await _show_page(box, rows)
		var panel := box.panel_rect()
		var height := _safe.end.y - panel.position.y
		var tag := str(screen, " ", box.layout, " ", rows, " 行 ", panel)
		if UiScale.mobile_layout:
			assert_eq(box._page_rows, rows, tag)
			assert_gt(height, previous, tag)
			if rows == 1:
				assert_lte(height, screen.y * 0.18 + 1.0, tag)
			previous = height
		if overlay != null:
			if UiScale.mobile_layout:
				assert_eq(HdStoryBox.box_rect(Vector2(screen)), panel, tag)
			var clip := overlay._cast.get_global_rect().end.y
			var stand: TextureRect = (
				overlay._solo if overlay._solo_mode() else overlay._stands[StoryOverlay.STAND_RIGHT]
			)
			assert_true(overlay._cast.clip_contents and stand.is_visible_in_tree(), tag)
			assert_gte(clip, panel.position.y, tag)
			assert_almost_eq(
				clip, panel.position.y + screen.y * StoryStandFit.CLIP_OVERLAP, 1.0, tag
			)
			assert_gte(stand.get_global_rect().end.y + 1.0, clip, tag)
	if UiScale.mobile_layout:
		# 先点底板手势区，再点真正的翻页三角。
		await click(Vector2(box.panel_rect().get_center().x, screen.y - 2.0))
		assert_true(box.active, str(screen))
		await click(box._continue.get_global_rect().get_center())
		assert_false(box.active, str(screen))
	box.dismiss()


func test_standalone_and_story_clip_follow_the_current_page() -> void:
	for config: Array in DEVICES:
		await _screen(config)
		var box := _box()
		box.set_speaker("工匠", null)
		await _check_rows(box)
		var overlay := StoryOverlay.new()
		add_child(overlay)
		overlay.configure(HdMenuLayout.art, box)
		overlay.time_scale = 0.0
		for tier: StringName in [StoryPresenterBase.TIER_B, StoryPresenterBase.TIER_A]:
			overlay.begin_event("sprint3a", tier, false)
			overlay.select_window(1, [1] as Array[int])
			overlay.show_portrait(1, 0)
			box.set_speaker("工匠", null)
			await _check_rows(box, overlay)
			box.set_speaker("工匠", PlaceholderTexture2D.new())
			await _show_page(box, 1)
			box.dismiss()
			overlay.end_event()
		overlay.free()
		box.free()


func test_port_and_sea_buttons_yield_to_mobile_dialogue() -> void:
	for config: Array in DEVICES:
		await _screen(config)
		var box := _box()
		var host := GameUi.new()
		var coordinator := GameUiCoordinator.new()
		add_child(host)
		add_child(coordinator)
		coordinator.platform = DesktopPlatformServices.new()
		var store := AppSettings.new(MemorySaveBackend.new())
		coordinator.configure(
			host, box, store, store.load_settings(), "res://content", HdMenuLayout.art
		)
		UiScale.configure(_device, 100, Vector2(screen))
		var hud := coordinator.hud
		box.at_sea = hud.is_sea
		for phase: int in [GameFlow.Phase.PORT, GameFlow.Phase.SEA]:
			coordinator.attach_view(null, phase)
			var button := hud.sea_menu.button if hud.is_sea() else hud.city_menu.button
			assert_true(button.is_visible_in_tree(), str(screen, phase))
			await _show_page(box, 1)
			assert_eq(box._sea_paper(), hud.is_sea(), str(screen, phase))
			assert_eq(button.is_visible_in_tree(), not UiScale.mobile_layout, str(screen, phase))
			box.advance()
			assert_true(button.is_visible_in_tree(), str(screen, phase))
		coordinator.free()
		host.free()
		box.free()
