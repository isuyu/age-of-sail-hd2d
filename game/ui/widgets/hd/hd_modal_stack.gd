# 一个栈只持有一层暗幕。由宿主转发 GameUi 的 app_cancel（包括 Android 返回）和右键。
class_name HdModalStack
extends Control

signal reflow_requested
signal rejected


class Layer:
	var card: HdOverlayCard
	var on_cancel: Callable
	var focus_before: Control
	var focus_key: StringName
	var scroll_offset: int


var facility: FacilityView
var bottom_reserved := 0.0
var veil := ColorRect.new()
var _layers: Array[Layer] = []


func _init() -> void:
	name = "ModalStack"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.name = "Veil"
	veil.color = Color(0, 0, 0, 0.45)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	veil.mouse_force_pass_scroll_events = false
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.gui_input.connect(_backdrop)
	add_child(veil)
	veil.hide()


func _enter_tree() -> void:
	UiScale.listen(_rescale)


func _exit_tree() -> void:
	UiScale.unlisten(_rescale)


func depth() -> int:
	return _layers.size()


func top() -> HdOverlayCard:
	return _layers[-1].card if depth() else null


func push(card: HdOverlayCard, on_cancel := Callable(), focus_key: StringName = &"") -> void:
	var layer := Layer.new()
	layer.card = card
	layer.on_cancel = on_cancel
	layer.focus_before = get_viewport().gui_get_focus_owner()
	layer.focus_key = focus_key
	if layer.focus_before != null and focus_key.is_empty():
		layer.focus_key = layer.focus_before.get_meta(&"focus_key", &"")
	if top() != null:
		layer.scroll_offset = top().scroll.scroll_vertical
		top().mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		top().focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_layers.append(layer)
	add_child(card)
	if card.close_button != null:
		card.close_button.pressed.connect(request_back)
	_activate()
	card.fit(_area(card))
	var first := card.initial_focus
	if first == null:
		first = card.content_root.find_next_valid_focus()
	if first != null and card.is_ancestor_of(first):
		# 首轮容器排序前滚动区高度为零，follow_focus 会把首行整个滚出去。
		card.scroll.follow_focus = false
		first.grab_focus()
		card.scroll.follow_focus = true
		if card.scroll.is_ancestor_of(first):
			card.scroll.ensure_control_visible.call_deferred(first)


func pop() -> void:
	if depth() == 0:
		return
	var layer: Layer = _layers.pop_back()
	remove_child(layer.card)
	layer.card.queue_free()
	_activate()
	_restore.call_deferred(layer, top())


func clear() -> void:
	while depth():
		var layer: Layer = _layers.pop_back()
		remove_child(layer.card)
		layer.card.queue_free()
	veil.hide()


func _activate() -> void:
	veil.visible = depth() > 0
	if top() == null:
		return
	top().mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	top().focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	move_child(top(), -1)
	move_child(veil, top().get_index() - 1)


func _focusable(node: Control) -> bool:
	return (
		is_instance_valid(node)
		and node.is_visible_in_tree()
		and node.get_focus_mode_with_override() != Control.FOCUS_NONE
		and not (node is BaseButton and (node as BaseButton).disabled)
	)


func _restore(layer: Layer, parent: HdOverlayCard) -> void:
	if parent != top() or not is_visible_in_tree():
		return
	var target := layer.focus_before
	if (
		not is_instance_valid(target)
		or not _focusable(target)
		or (parent != null and not parent.is_ancestor_of(target))
	):
		target = null
		if parent != null and not layer.focus_key.is_empty():
			for node: Control in parent.find_children("*", "Control", true, false):
				if node.get_meta(&"focus_key", &"") == layer.focus_key and _focusable(node):
					target = node
					break
	if target == null and parent != null:
		if (
			is_instance_valid(parent.initial_focus)
			and _focusable(parent.initial_focus)
			and parent.is_ancestor_of(parent.initial_focus)
		):
			target = parent.initial_focus
		else:
			for node: Control in parent.find_children("*", "Control", true, false):
				if _focusable(node):
					target = node
					break
	if target != null:
		target.grab_focus()
	if parent != null:
		parent.scroll.scroll_vertical = layer.scroll_offset


func handle_input(event: InputEvent) -> bool:
	if top() == null or not GameInputActions.pressed(event, &"app_cancel"):
		return false
	request_back()
	return true


func request_back() -> void:
	if top() == null or HdEditableNumber.TouchNumberPad.close_active(get_tree()):
		return
	var edit := get_viewport().gui_get_focus_owner() as LineEdit
	if edit != null and top().is_ancestor_of(edit) and edit.is_editing():
		edit.unedit()
		edit.release_focus()
		return
	if not top().cancellable:
		rejected.emit()
	elif _layers[-1].on_cancel.is_valid():
		_layers[-1].on_cancel.call()
	else:
		pop()


func _backdrop(event: InputEvent) -> void:
	veil.accept_event()
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		if top() != null and top().close_on_backdrop:
			request_back()


## 保护顶栏和底带。只对显式接入的卡使用，旧栈仍按原始安全区排。
func _area(card: HdOverlayCard = null) -> Rect2:
	var safe := DisplayLayout.control_safe_rect(get_viewport_rect().size)
	if card != null and not card.slim:
		safe.size.y -= bottom_reserved
		return safe
	var room := stage(safe, facility, bottom_reserved)
	if card == null:
		return room
	# 用首层构图判定整栈的轴心，第二层变窄也不横跳。
	var base := _layers[0].card if not _layers.is_empty() else card
	var extent := UiScale.popup_limit(base.role, safe.size, room.size, base.long_list)
	if base.preferred_units > 0:
		extent.x = minf(extent.x, UiScale.ui_px(base.preferred_units))
	return beside_clerk(room, facility, extent)


static func stage(safe: Rect2, view: FacilityView = null, bottom := 0.0) -> Rect2:
	var margin := ceilf((8 if UiScale.is_compact() else 12) * UiScale.ui_unit())
	var top := safe.position.y
	var hud := GameHud._current
	var inside := is_instance_valid(view) and view.is_visible_in_tree()
	if inside and view.hd_bar.is_visible_in_tree():
		top = maxf(top, view.hd_bar.get_global_rect().end.y)
	elif is_instance_valid(hud) and hud.top_bar != null and hud.top_bar.is_visible_in_tree():
		top = maxf(top, hud.top_bar.get_global_rect().end.y)
	if is_instance_valid(hud) and hud.gear.is_valid():
		var gear: Control = hud.gear.call()
		if is_instance_valid(gear) and gear.is_visible_in_tree():
			top = maxf(top, gear.get_global_rect().end.y)
	var end := safe.end.y - bottom
	var keyboard := (
		DisplayServer.virtual_keyboard_get_height()
		if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD)
		else 0
	)
	if keyboard > 0:
		end = minf(end, DisplayServer.window_get_size().y - keyboard)
	var room := safe.grow_individual(-margin, 0, -margin, 0)
	room.position.y = ceilf(top + margin)
	room.end.y = maxf(room.position.y, floorf(end - margin))
	return room


static func beside_clerk(room: Rect2, view: FacilityView, extent: Vector2) -> Rect2:
	if (
		not is_instance_valid(view)
		or not view.is_visible_in_tree()
		or view.facility == &"palace"
		or not view.clerk.is_visible_in_tree()
		or view.clerk.texture == null
	):
		return room
	var bust := view.clerk.get_global_rect()
	var head := Rect2(
		bust.position + bust.size * Vector2(0.14, 0.03), bust.size * Vector2(0.68, 0.48)
	)
	var centered := Rect2(room.get_center() - extent * 0.5, extent)
	if bust.get_center().x > room.get_center().x and centered.intersects(head):
		var right := floorf(bust.position.x + bust.size.x * 0.135 - UiScale.ui_px(8))
		if right - room.position.x >= minf(extent.x, UiScale.ui_px(320)):
			room.end.x = minf(room.end.x, right)
	return room


func _rescale() -> void:
	if is_visible_in_tree() and depth():
		reflow_requested.emit()
		layout()


func layout() -> void:
	for layer: Layer in _layers:
		layer.card.fit(_area(layer.card))
