# 鼠标按下当帧下沉，移动端点按从中心缩小。只改画布绘制，不移动布局和命中矩形。
class_name MenuPress
extends RefCounted

const Motion = preload("res://game/ui/widgets/mobile_motion.gd")
const Haptics = preload("res://game/input/mobile_haptics.gd")
const DOWN: StringName = &"menu_depressed"
const ORIGIN := &"mobile_press_origin"
const RELEASED := &"mobile_press_released"
const HELD := &"mobile_press_held"


## 按下后的焦点与容器排版可能重写画布变换。只在按住期间监听绘制，始终以当前布局为准。
class HeldDraw:
	var button: BaseButton
	var window: Window

	func _init(target: BaseButton) -> void:
		button = target
		window = target.get_window()
		RenderingServer.frame_pre_draw.connect(draw)
		if window != null:
			window.focus_exited.connect(interrupt)

	func draw() -> void:
		if not is_instance_valid(button):
			detach()
			return
		if not UiScale.mobile_layout or button.disabled or not button.is_visible_in_tree():
			interrupt()
			return
		Motion._draw_button(Motion.PRESS_SCALE, button)

	func interrupt() -> void:
		MenuPress.cancel(button)

	func detach() -> void:
		RenderingServer.frame_pre_draw.disconnect(draw)
		if is_instance_valid(window):
			window.focus_exited.disconnect(interrupt)


static func _stop_hold(button: BaseButton) -> void:
	if button.has_meta(HELD):
		var held: HeldDraw = button.get_meta(HELD)
		held.detach()
		button.remove_meta(HELD)


static func watch(button: BaseButton) -> void:
	if not button.button_down.is_connected(_native_down.bind(button)):
		button.button_down.connect(_native_down.bind(button))
		button.button_up.connect(end.bind(button))
		button.mouse_exited.connect(cancel.bind(button))
	if UiScale.mobile_layout and not button.gui_input.is_connected(_pointer.bind(button)):
		button.gui_input.connect(_pointer.bind(button))
		button.pressed.connect(_accepted.bind(button))
		button.tree_exiting.connect(cancel.bind(button))
		# 失焦时原生 button_up 可能先结束按住并启动回弹，须覆盖这两段状态。
		button.focus_exited.connect(_focus_lost.bind(button))
		if not button.visibility_changed.is_connected(cancel.bind(button)):
			button.visibility_changed.connect(cancel.bind(button))


## 设置、画廊等也可脱离 GameUi 单独打开。重建纸面时只给新按钮接线。
static func watch_page(panel: Control) -> void:
	if not UiScale.mobile_layout:
		return
	Motion.watch_panel(panel)
	for child: Node in panel.find_children("*", "BaseButton", true, false):
		watch(child as BaseButton)


## 独立退出和恢复默认问句会在打开前给是、否重新换肤。仅沿按钮行找到问句本身。
static func watch_prompt(button: Button) -> void:
	var parent := button.get_parent()
	while parent is BoxContainer:
		parent = parent.get_parent()
	if parent is QuitPrompt:
		Motion.watch_panel(parent as Control)
		watch(button)


static func _focus_lost(button: BaseButton) -> void:
	if button.has_meta(Motion.SCALE):
		cancel(button)


static func _native_down(button: BaseButton) -> void:
	# 原生 button_down 也可能来自键盘、手柄；移动端只认指针或滚动控制器明确接手的点按。
	if not UiScale.mobile_layout:
		begin(button)


static func _pointer(event: InputEvent, button: BaseButton) -> void:
	if not UiScale.mobile_layout:
		if button.has_meta(Motion.SCALE):
			cancel(button)
		return
	if event is InputEventMouseMotion or event is InputEventScreenDrag:
		if button.has_meta(ORIGIN):
			var point: Vector2 = (
				(event as InputEventMouseMotion).position
				if event is InputEventMouseMotion
				else (event as InputEventScreenDrag).position
			)
			if _moved(button, point) or not Rect2(Vector2.ZERO, button.size).has_point(point):
				cancel(button)
		return
	var at: Vector2
	var canceled: bool
	if event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		if click.button_index != MOUSE_BUTTON_LEFT:
			return
		at = click.position
		canceled = click.canceled
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		at = touch.position
		canceled = touch.canceled
	else:
		return
	if canceled:
		cancel(button)
	elif event.is_pressed():
		if not button.disabled and not button.has_meta(DOWN):
			button.set_meta(ORIGIN, at)
			begin(button)
	elif button.has_meta(ORIGIN):
		if _moved(button, at) or not Rect2(Vector2.ZERO, button.size).has_point(at):
			cancel(button)
		else:
			end(button)


static func _moved(button: BaseButton, point: Vector2) -> bool:
	var start: Vector2 = button.get_meta(ORIGIN)
	return start.distance_to(point) > 6.0 * UiScale.device_factor


static func begin(button: BaseButton) -> void:
	if not is_instance_valid(button) or button.disabled:
		return
	if not UiScale.mobile_layout and button.has_meta(Motion.SCALE):
		cancel(button)
	if button.has_meta(DOWN):
		return
	if UiScale.mobile_layout:
		if not button.is_visible_in_tree():
			return
		watch(button)
		button.remove_meta(RELEASED)
		button.set_meta(DOWN, true)
		Motion.press(button)
		button.set_meta(HELD, HeldDraw.new(button))
		return
	button.set_meta(DOWN, true)
	if not button.visibility_changed.is_connected(cancel.bind(button)):
		button.visibility_changed.connect(cancel.bind(button), CONNECT_ONE_SHOT)
	var transform: Transform2D = button.get_transform()
	var inset: Vector2 = Vector2(minf(3.0, button.size.x * 0.025), minf(2.0, button.size.y * 0.04))
	transform = transform.translated_local(
		inset + Vector2.DOWN * clampf(3.0 * UiScale.factor, 2, 5)
	)
	transform = transform.scaled_local(Vector2.ONE - 2 * inset / button.size.max(Vector2.ONE))
	var rid: RID = button.get_canvas_item()
	RenderingServer.canvas_item_set_transform(rid, transform)
	RenderingServer.canvas_item_set_self_modulate(
		rid, button.self_modulate * Color(0.8, 0.76, 0.67)
	)


static func end(button: BaseButton) -> void:
	if not is_instance_valid(button) or not button.has_meta(DOWN):
		return
	_stop_hold(button)
	button.remove_meta(DOWN)
	if button.has_meta(Motion.SCALE):
		button.remove_meta(ORIGIN)
		Motion.release(button)
		# 列表先 end 再校验松手行。仅同一次分发中真正发出 pressed 才轻震。
		if UiScale.mobile_layout and not button.disabled and button.is_visible_in_tree():
			button.set_meta(RELEASED, true)
			button.remove_meta.call_deferred(RELEASED)
		return
	_restore_desktop(button)


static func _accepted(button: BaseButton) -> void:
	if UiScale.mobile_layout and is_instance_valid(button) and button.has_meta(RELEASED):
		button.remove_meta(RELEASED)
		Haptics.light()


static func cancel(button: BaseButton) -> void:
	if not is_instance_valid(button):
		return
	_stop_hold(button)
	if button.has_meta(Motion.SCALE):
		button.remove_meta(DOWN)
		button.remove_meta(ORIGIN)
		Motion.clear(button)
	elif button.has_meta(DOWN):
		button.remove_meta(DOWN)
		_restore_desktop(button)


static func _restore_desktop(button: BaseButton) -> void:
	var restore := cancel.bind(button)
	if (
		not button.gui_input.is_connected(_pointer.bind(button))
		and button.visibility_changed.is_connected(restore)
	):
		button.visibility_changed.disconnect(restore)
	var rid: RID = button.get_canvas_item()
	RenderingServer.canvas_item_set_transform(rid, button.get_transform())
	RenderingServer.canvas_item_set_self_modulate(rid, button.self_modulate)
