# 验收：ACC-M13-INPUT、ACC-M13-HELP、ACC-X-DEVICE
# #299/#298：实际画廊、战斗菜单使用同一整行机制；帮助显示并消费当前改键。
extends GutTest


class GalleryCatalog:
	extends StoryGalleryCatalog

	func groups() -> Array[Dictionary]:
		var events: Array[Dictionary] = []
		for index: int in 30:
			events.append({"event": "SNR1:%08X" % index, "title": ""})
		return [{"hero": "test", "name": "", "events": events}]


func before_each() -> void:
	GameInputActions.ensure()
	GameInputBindings.reset()


func after_each() -> void:
	GameInputBindings.reset()


func test_combat_overflow_uses_whole_rows_and_blocks_when_paused() -> void:
	var overlay: CombatOverlay = CombatOverlay.new()
	add_child_autofree(overlay)
	overlay.begin()
	for index: int in 40:
		overlay.add_button("命令 %d" % index, &"command", index)
	await wait_process_frames(5)
	var controller: FrameScrollController = _controller(overlay)
	assert_not_null(controller)
	if controller == null:
		return
	controller.refresh()
	_assert_whole_rows(controller)
	controller.turn_page(1)
	await wait_process_frames(3)
	assert_gt(controller.scroll.scroll_vertical, 0)
	_assert_whole_rows(controller)
	overlay.paused = true
	var before: int = controller.scroll.scroll_vertical
	controller.turn_page(1)
	assert_eq(controller.scroll.scroll_vertical, before)


func test_gallery_variable_rows_share_controller_and_keep_touch_exit() -> void:
	# 暗幕铺满视口，画册使用内缩的内容区。无头窗口可能只有 64×64，独立指定两者。
	var viewport := SubViewport.new()
	viewport.size = Vector2i(640, 360)
	add_child_autofree(viewport)
	var area := Rect2(60, 0, 520, 360)
	var gallery: StoryGallery = StoryGallery.new()
	gallery.catalog = GalleryCatalog.new()
	viewport.add_child(gallery)
	gallery.open(TextService.load_from("res://content/text"))
	gallery.fit_area(area)
	await wait_process_frames(5)
	var controller: FrameScrollController = _controller(gallery)
	assert_not_null(controller)
	if controller == null:
		return
	controller.scroll.scroll_vertical = 0
	controller.refresh()
	_assert_whole_rows(controller)
	var back_before: Rect2 = gallery.back_button.get_global_rect()
	controller.turn_page(1)
	await wait_process_frames(3)
	assert_gt(gallery.back_button.modulate.a, 0.0)
	assert_gt(controller.scroll.scroll_vertical, 0)
	assert_eq(gallery.back_button.get_global_rect(), back_before, "翻页后返回不移动")
	assert_eq(gallery.get_global_rect(), viewport.get_visible_rect(), "暗幕覆盖整个视口")
	assert_true(gallery.get_global_rect().encloses(back_before))
	assert_true(area.encloses(back_before), "返回完整落在画册内容区")
	assert_false(controller.scroll.get_global_rect().intersects(back_before))
	assert_true(controller.allowed())
	for pressed: bool in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.position = back_before.get_center()
		touch.pressed = pressed
		viewport.push_input(touch, true)
		await wait_process_frames(1)
	assert_false(gallery.visible, "翻页后轻触返回一次即可退出")
	assert_false(controller.allowed())


func test_help_labels_follow_remap_and_original_enter_cannot_confirm() -> void:
	var replacement: InputEventKey = InputEventKey.new()
	replacement.keycode = KEY_Q
	var changed: Dictionary = GameInputBindings.rebind({}, &"app_confirm", "keyboard", replacement)
	var accepted: bool = changed["ok"]
	assert_true(accepted)
	GameInputBindings.apply(changed["keymaps"])
	var help: ModernHelp = ModernHelp.new()
	add_child_autofree(help)
	help.open(TextService.load_from("res://content/text"), &"classic")
	assert_true(
		help.controls_text().contains(GameInputBindings.binding_text(&"app_confirm", "keyboard"))
	)
	var old_key: InputEventKey = InputEventKey.new()
	old_key.keycode = KEY_ENTER
	old_key.pressed = true
	Input.parse_input_event(old_key)
	await wait_process_frames(2)
	old_key.pressed = false
	Input.parse_input_event(old_key)
	await wait_process_frames(2)
	assert_true(help.visible, "旧ui_accept不能关闭当前改为Q确认的帮助")
	replacement.pressed = true
	Input.parse_input_event(replacement)
	await wait_process_frames(2)
	assert_false(help.visible, "当前改键应在GUI默认键之前确认")


func _controller(root: Node) -> FrameScrollController:
	for child: Node in root.find_children("*", "Node", true, false):
		if child is FrameScrollController:
			return child as FrameScrollController
	return null


func _assert_whole_rows(controller: FrameScrollController) -> void:
	var shown: int = 0
	for row: Control in controller.rows():
		if row.modulate.a > 0.0:
			shown += 1
			assert_true(
				controller.scroll.get_global_rect().grow(0.05).encloses(row.get_global_rect())
			)
	assert_gt(shown, 0)
