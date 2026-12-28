# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 普通点击与整行代理都在原命中区作答。只对成功的指针点击请求轻震。
extends HdReleaseTest

const Motion = preload("res://game/ui/widgets/mobile_motion.gd")
const Haptics = preload("res://game/input/mobile_haptics.gd")

var _saved: Array
var _ui: GameUi
var _pulses: Array[int] = []
var _answers: Array[Choice] = []


func before_each() -> void:
	_saved = [
		UiScale.mobile_layout,
		UiScale.touch_probe,
		HdMenuLayout.art,
		Haptics._sink,
		Haptics._enabled,
		Haptics._paused,
		Haptics._last_ms,
		HdKeyHints.last_device
	]
	await super.before_each()
	UiScale.mobile_layout = true
	UiScale.touch_probe = func() -> bool: return true
	HdMenuLayout.art = ArtResolver.new()
	Haptics._sink = func(ms: int, _strength: float) -> void: _pulses.append(ms)
	Haptics.set_paused(false)
	Haptics.configure(true)
	Haptics._last_ms = -Haptics.COOLDOWN_MS
	_pulses.clear()
	_answers.clear()
	_ui = GameUi.new()
	add_child_autofree(_ui)
	_ui.text_service = TextService.load_from("res://content/text")
	_ui.answered.connect(func(answer: Choice) -> void: _answers.append(answer))


func after_each() -> void:
	_ui.release_for_quit()
	UiScale.mobile_layout = _saved[0]
	UiScale.touch_probe = _saved[1]
	HdMenuLayout.art = _saved[2]
	Haptics.configure(false)
	Haptics._sink = _saved[3]
	var paused: bool = _saved[5]
	var enabled: bool = _saved[4]
	Haptics.set_paused(paused)
	Haptics.configure(enabled)
	Haptics._last_ms = _saved[6]
	HdKeyHints.last_device = _saved[7]
	await super.after_each()


func _mouse(point: Vector2, down: bool, canceled: bool = false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.canceled = canceled
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.position = point
	event.global_position = point
	get_viewport().push_input(event, true)


func _button() -> Button:
	var button := Button.new()
	button.size = Vector2(220, 72)
	button.position = Vector2(400, 320)
	button.modulate = Color(0.8, 0.7, 0.6, 0.9)
	_ui.add_child(button)
	return button


func test_pointer_keeps_edges_and_answers_before_release_tween() -> void:
	var button := _button()
	MenuPress.watch(button)
	MenuPress.watch(button)
	var taps: Array[int] = []
	button.pressed.connect(func() -> void: taps.append(1))
	var area := button.get_global_rect()
	var point := area.position + Vector2(1, area.size.y / 2)
	await move(point)
	_mouse(point, true)
	var initial_scale: float = button.get_meta(Motion.SCALE, 1.0)
	assert_eq(initial_scale, 0.96)
	assert_eq(button.get_global_rect(), area)
	assert_eq(button.scale, Vector2.ONE)
	assert_eq(button.pivot_offset, Vector2.ZERO)
	assert_true(taps.is_empty())
	assert_eq(Haptics._pending, 0)
	_mouse(point, false)
	assert_eq(taps.size(), 1)
	assert_false(button.has_meta(MenuPress.DOWN))
	var tween: Tween = button.get_meta(Motion.TWEEN)
	assert_not_null(tween)
	if tween == null:
		return
	tween.custom_step(0.04)
	var ratio: float = button.get_meta(Motion.SCALE, 1.0)
	assert_gt(ratio, 0.96)
	assert_lt(ratio, 1.0)
	assert_eq(button.get_global_rect(), area)
	tween.custom_step(0.05)
	assert_false(button.has_meta(Motion.SCALE))
	assert_eq(button.modulate, Color(0.8, 0.7, 0.6, 0.9))
	await wait_process_frames(2)
	assert_eq(_pulses, [Haptics.LIGHT_MS] as Array[int])


func test_cancel_disable_hide_and_controller_interrupt_do_not_pulse() -> void:
	var button := _button()
	var point := button.get_global_rect().get_center()
	await move(point)
	button.disabled = true
	_mouse(point, true)
	assert_false(button.has_meta(Motion.SCALE))
	_mouse(point, false)
	button.disabled = false
	_mouse(point, true)
	_mouse(point, false, true)
	assert_false(button.has_meta(MenuPress.DOWN))
	_mouse(point, true)
	button.hide()
	assert_false(button.has_meta(Motion.SCALE))
	_mouse(point, false)
	button.show()
	_mouse(point, true)
	assert_true(button.has_meta(MenuPress.DOWN))
	_ui._track_device(InputEventJoypadButton.new())
	assert_false(button.has_meta(Motion.SCALE))
	_mouse(point, false)
	await wait_process_frames(2)
	assert_true(_pulses.is_empty())


func test_scroll_cancels_row_then_fresh_tap_answers_and_pulses() -> void:
	var menu := MenuSpec.make(&"combat.information")
	menu.title = TextRef.ui("common.yes")
	for i: int in 3:
		menu.options.append(MenuOption.make(i, TextRef.ui("common.yes")))
	_ui.choose(menu)
	var choice := A3Screens.of(_ui).choice
	assert_true(choice.has_meta(Motion.PROGRESS))
	await wait_process_frames(4)
	var row := choice.rows()[0]
	var point := row.get_global_rect().get_center()
	await move(point)
	_mouse(point, true)
	assert_true(row.has_meta(MenuPress.DOWN))
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = point + Vector2(0, 90)
	drag.global_position = drag.position
	get_viewport().push_input(drag, true)
	_mouse(drag.position, false)
	await wait_process_frames(3)
	assert_false(row.has_meta(MenuPress.DOWN))
	assert_false(row.has_meta(MenuPress.HELD))
	assert_true(_pulses.is_empty())
	assert_true(_answers.is_empty())
	await RealInput.press(self, row)
	assert_eq(_answers.size(), 1)
	assert_eq(_pulses, [Haptics.LIGHT_MS] as Array[int])


func test_reopening_panel_restarts_only_render_motion() -> void:
	var panel := _ui._panel
	_ui.confirm(TextRef.ui("common.yes"))
	assert_true(panel.has_meta(Motion.PROGRESS))
	var first: Tween = panel.get_meta(Motion.TWEEN)
	_ui.cancel()
	assert_false(panel.has_meta(Motion.PROGRESS))
	assert_false(first.is_valid())
	_ui.confirm(TextRef.ui("common.no"))
	var next: Tween = panel.get_meta(Motion.TWEEN)
	assert_ne(first, next)
	var area := panel.get_global_rect()
	var tint := panel.modulate
	next.custom_step(0.07)
	var progress: float = panel.get_meta(Motion.PROGRESS, 1.0)
	assert_gt(progress, 0.0)
	assert_lt(progress, 1.0)
	assert_eq(panel.get_global_rect(), area)
	assert_eq(panel.modulate, tint)
	next.custom_step(0.08)
	assert_false(panel.has_meta(Motion.PROGRESS))
	assert_eq(panel.get_global_rect(), area)
	_ui.cancel()


func test_standalone_preferences_and_quit_prompt() -> void:
	var settings := PreferencesPanel.new()
	add_child_autofree(settings)
	settings.hide()
	settings.platform = MobilePlatformServices.new()
	settings.open(AppSettings.defaults(), _ui.text_service)
	assert_true(settings.has_meta(Motion.PROGRESS))
	assert_true(settings.back_button().button_down.has_connections())
	settings.hide()
	assert_false(settings.has_meta(Motion.PROGRESS))
	var popup := QuitPrompt.new()
	add_child_autofree(popup)
	popup.open(_ui.text_service)
	assert_true(popup.has_meta(Motion.PROGRESS))
	assert_true(popup.no_button().button_down.has_connections())
	popup.fit_area(get_viewport().get_visible_rect())
	await RealInput.press(self, popup.no_button())
	assert_false(popup.visible)
	assert_false(popup.has_meta(Motion.PROGRESS))
	assert_eq(_pulses, [Haptics.LIGHT_MS] as Array[int], "作答立即隐藏的弹窗仍只震一次")


func test_desktop_keeps_original_depression_and_has_no_mobile_effects() -> void:
	UiScale.mobile_layout = false
	var button := _button()
	var area := button.get_global_rect()
	var point := area.get_center()
	await move(point)
	_mouse(point, true)
	assert_true(button.has_meta(MenuPress.DOWN))
	assert_false(button.has_meta(Motion.SCALE))
	_mouse(point, false)
	assert_false(button.has_meta(MenuPress.DOWN))
	assert_eq(button.get_global_rect(), area)
	_ui.confirm(TextRef.ui("common.yes"))
	assert_false(_ui._panel.has_meta(Motion.PROGRESS))
	await wait_process_frames(2)
	assert_true(_pulses.is_empty())
	_ui.cancel()


func test_held_draw_disconnects_on_release_interrupt_and_repress() -> void:
	var button := _button()
	MenuPress.watch(button)
	var point := button.get_global_rect().get_center()
	await move(point)
	_mouse(point, true)
	var first: MenuPress.HeldDraw = button.get_meta(MenuPress.HELD)
	assert_true(RenderingServer.frame_pre_draw.is_connected(first.draw))
	_mouse(point, false)
	assert_false(RenderingServer.frame_pre_draw.is_connected(first.draw))
	var bounce: Tween = button.get_meta(Motion.TWEEN)
	_mouse(point, true)
	assert_false(bounce.is_valid())
	var second: MenuPress.HeldDraw = button.get_meta(MenuPress.HELD)
	assert_true(RenderingServer.frame_pre_draw.is_connected(second.draw))
	button.grab_focus()
	button.release_focus()
	assert_false(RenderingServer.frame_pre_draw.is_connected(second.draw))
	assert_false(button.has_meta(Motion.SCALE))
	assert_false(button.has_meta(Motion.TWEEN))
	assert_false(button.is_in_group(Motion.ACTIVE))
	_mouse(point, false, true)
	# 固定模拟先 button_up 后 focus_exited 的顺序，不依赖平台如何派发失焦。
	button.grab_focus()
	MenuPress.begin(button)
	button.button_up.emit()
	var interrupted: Tween = button.get_meta(Motion.TWEEN)
	assert_true(interrupted.is_valid())
	button.release_focus()
	assert_false(interrupted.is_valid())
	assert_false(button.has_meta(Motion.SCALE))
	MenuPress.begin(button)
	var held: MenuPress.HeldDraw = button.get_meta(MenuPress.HELD)
	UiScale.mobile_layout = false
	held.draw()
	assert_false(RenderingServer.frame_pre_draw.is_connected(held.draw))
	assert_false(button.has_meta(MenuPress.DOWN))
	assert_false(button.has_meta(Motion.SCALE))
	assert_false(button.has_meta(MenuPress.HELD))


func test_free_held_button_disconnects_without_a_render_frame() -> void:
	var button := _button()
	MenuPress.begin(button)
	var held: MenuPress.HeldDraw = button.get_meta(MenuPress.HELD)
	var window := button.get_window()
	assert_true(window.focus_exited.is_connected(held.interrupt))
	assert_true(RenderingServer.frame_pre_draw.is_connected(held.draw))
	button.free()
	assert_false(window.focus_exited.is_connected(held.interrupt))
	assert_false(RenderingServer.frame_pre_draw.is_connected(held.draw))


func _pixel_bounds(view: SubViewport, expected: Rect2i) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	assert_eq(image.get_used_rect(), expected)


func test_pressed_pixels_survive_focus_and_layout_flush() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(340, 140)
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child_autofree(view)
	var button := Button.new()
	view.add_child(button)
	button.position = Vector2(20, 20)
	button.size = Vector2(300, 100)
	var face := StyleBoxFlat.new()
	face.bg_color = Color.WHITE
	face.anti_aliasing = false
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		button.add_theme_stylebox_override(state, face)
	button.add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	MenuPress.watch(button)
	await wait_process_frames(2)
	var area := button.get_global_rect()
	await _pixel_bounds(view, Rect2i(20, 20, 300, 100))
	var point := area.position + Vector2(1, 50)
	var taps: Array[int] = []
	button.pressed.connect(func() -> void: taps.append(1))
	var mouse := InputEventMouseButton.new()
	mouse.position = point
	mouse.global_position = point
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.button_mask = MOUSE_BUTTON_MASK_LEFT
	mouse.pressed = true
	view.push_input(mouse, true)
	assert_true(button.has_meta(MenuPress.DOWN))
	for step: int in 2:
		# 模拟排版刷新覆盖渲染变换。按钮的实际拾取边缘始终在原处。
		RenderingServer.canvas_item_set_transform(button.get_canvas_item(), button.get_transform())
		button.queue_redraw()
		await wait_process_frames(step + 1)
		await _pixel_bounds(view, Rect2i(26, 22, 288, 96))
		assert_eq(button.get_global_rect(), area)
		assert_eq(button.scale, Vector2.ONE)
	mouse.pressed = false
	mouse.button_mask = 0
	view.push_input(mouse, true)
	assert_eq(taps.size(), 1)
	assert_false(button.has_meta(MenuPress.HELD))
	var tween: Tween = button.get_meta(Motion.TWEEN)
	tween.custom_step(Motion.RELEASE_TIME + 0.01)
	await _pixel_bounds(view, Rect2i(20, 20, 300, 100))
