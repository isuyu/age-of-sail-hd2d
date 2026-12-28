# 移动菜单只动渲染画布。控件属性仍由排版和业务持有，拾取、焦点与作答不等动画结束。
extends RefCounted

const PRESS_SCALE := 0.96
const RELEASE_TIME := 0.08
const PANEL_TIME := 0.14
const SCALE := &"mobile_press_scale"
const PROGRESS := &"mobile_panel_progress"
const TWEEN := &"mobile_motion_tween"
const ACTIVE := &"mobile_motion_active"


## 只挂在整块纸面或对话框上，避免子项逐层叠加。已打开的独立面板也可在建完后接入。
static func watch_panel(panel: Control) -> void:
	var refresh := _visibility.bind(panel)
	if not UiScale.mobile_layout or panel.visibility_changed.is_connected(refresh):
		return
	panel.visibility_changed.connect(refresh)
	panel.tree_exiting.connect(clear.bind(panel))
	_visibility(panel)


static func _visibility(panel: Control) -> void:
	clear(panel)
	if not UiScale.mobile_layout or not panel.is_visible_in_tree():
		return
	_draw_panel(0.0, panel)
	var tween := _start(panel)
	tween.tween_method(_draw_panel.bind(panel), 0.0, 1.0, PANEL_TIME)


static func press(button: BaseButton) -> void:
	clear(button)
	button.add_to_group(ACTIVE)
	_draw_button(PRESS_SCALE, button)


static func release(button: BaseButton) -> void:
	if not button.has_meta(SCALE):
		return
	if not UiScale.mobile_layout or not button.is_visible_in_tree() or button.disabled:
		clear(button)
		return
	var tween := _start(button)
	tween.tween_method(_draw_button.bind(button), PRESS_SCALE, 1.0, RELEASE_TIME)


static func _start(item: Control) -> Tween:
	var tween := item.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.set_ignore_time_scale(true)
	item.set_meta(TWEEN, tween)
	if not item.is_in_group(ACTIVE):
		item.add_to_group(ACTIVE)
	tween.finished.connect(clear.bind(item))
	return tween


static func _draw_button(ratio: float, button: BaseButton) -> void:
	button.set_meta(SCALE, ratio)
	var inset := button.size * (1.0 - ratio) * 0.5
	var pose := button.get_transform().translated_local(inset).scaled_local(Vector2.ONE * ratio)
	RenderingServer.canvas_item_set_transform(button.get_canvas_item(), pose)


static func _draw_panel(progress: float, panel: Control) -> void:
	panel.set_meta(PROGRESS, progress)
	var rid := panel.get_canvas_item()
	var shift := Vector2.DOWN * (1.0 - progress) * 6.0 * UiScale.device_factor
	RenderingServer.canvas_item_set_transform(rid, panel.get_transform().translated_local(shift))
	var tint := panel.modulate
	tint.a *= progress
	RenderingServer.canvas_item_set_modulate(rid, tint)


## 关闭、重开、切手柄时撤销提前结束的动画。始终恢复当下布局，不能写回打开时的旧坐标。
static func clear(item: Control) -> void:
	if item.has_meta(TWEEN):
		var tween: Tween = item.get_meta(TWEEN)
		item.remove_meta(TWEEN)
		tween.kill()
	if not item.is_in_group(ACTIVE):
		return
	item.remove_from_group(ACTIVE)
	var rid := item.get_canvas_item()
	if item.has_meta(PROGRESS):
		item.remove_meta(PROGRESS)
		RenderingServer.canvas_item_set_modulate(rid, item.modulate)
	item.remove_meta(SCALE)
	RenderingServer.canvas_item_set_transform(rid, item.get_transform())
