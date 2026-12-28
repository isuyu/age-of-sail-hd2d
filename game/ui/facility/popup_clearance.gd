# 数量卡与确认卡共用。先在顶栏、对白及装饰之间排版；放不下才临时收起相交的高层画布。
# 保留节点自己的 visible，避免下一次重排把已让位的像章当作空地，导致反复显隐。
class_name PopupClearance
extends RefCounted

var _ui: GameUi
var _portraits: DialogPortraits
var _hidden: Array[CanvasLayer] = []
var _covered_line: Dictionary[Control, Color] = {}


func bind(ui: GameUi) -> void:
	_ui = ui
	var view := ui.facility_view
	for item: Control in [
		ui._panel, ui.confirm_card._panel, view.dialogue, view.medallion, view.nameplate
	]:
		_watch(item)
	ui.confirm_card.visibility_changed.connect(sync)
	ui.tree_exiting.connect(_restore)


func bind_portraits(portraits: DialogPortraits) -> void:
	_portraits = portraits
	for item: Control in [portraits._medal, portraits._nameplate, portraits.text_box._panel]:
		_watch(item)


func _watch(item: Control) -> void:
	item.item_rect_changed.connect(sync, CONNECT_DEFERRED)
	item.visibility_changed.connect(sync, CONNECT_DEFERRED)


## 只收起本次相交的画布。对白变高、换人、折行或窗口变化后按新矩形重新判断。
func sync() -> void:
	if not is_instance_valid(_ui) or not _ui.is_inside_tree() or not is_instance_valid(_ui._panel):
		return
	var rect := Rect2()
	if _ui._panel.is_visible_in_tree() and _ui._kind in [&"number", &"confirm", &"name"]:
		rect = _ui._panel.get_global_rect()
	elif _ui.confirm_card.is_visible_in_tree() and not _ui.confirm_card.decision_open():
		rect = _ui.confirm_card._panel.get_global_rect()
	if not rect.has_area():
		_restore()
		return
	var view := _ui.facility_view
	var hit := view.visible and _hits(rect, view.dialogue)
	# 设施底框和最后一句台词位于卡片下面；不能留下被卡片切成一半的问句。
	if hit:
		for item: Control in [view.dialogue, view.line]:
			if not _covered_line.has(item):
				_covered_line[item] = item.self_modulate
				item.self_modulate.a = 0
	else:
		_restore_line()
	_cover(view._name_layer, hit or _hits(rect, view.nameplate) or _hits(rect, view.medallion))
	if is_instance_valid(_portraits):
		var box := _portraits.text_box
		var text_hit := _hits(rect, box._panel)
		_cover(box, text_hit)
		_cover(
			_portraits,
			text_hit or _hits(rect, _portraits._medal) or _hits(rect, _portraits._nameplate)
		)


func _hits(rect: Rect2, item: Control) -> bool:
	return item.visible and rect.intersects(item.get_global_rect())


func _cover(layer: CanvasLayer, hide: bool) -> void:
	if hide and layer.visible:
		_hidden.append(layer)
		layer.hide()
	elif not hide and _hidden.has(layer):
		_hidden.erase(layer)
		layer.show()


func _restore_line() -> void:
	for item: Control in _covered_line:
		if is_instance_valid(item):
			item.self_modulate = _covered_line[item]
	_covered_line.clear()


func _restore() -> void:
	_restore_line()
	for layer: CanvasLayer in _hidden:
		if is_instance_valid(layer):
			layer.show()
	_hidden.clear()


## 设施外独立对白也在第 11、12 层。上置对白要让出下方空间。
func room(safe: Rect2) -> Rect2:
	var view := _ui.facility_view
	var area := FacilityChrome.work_area(view, safe)
	if view.visible or not is_instance_valid(_portraits):
		return area
	var gap := ceilf(4 * UiScale.device_factor)
	var top := safe.position.y
	var bottom := safe.end.y
	var box := _portraits.text_box._panel
	for item: Control in [box, _portraits._medal, _portraits._nameplate]:
		if item.visible:
			var rect := item.get_global_rect()
			if box.get_global_rect().get_center().y < safe.get_center().y:
				top = maxf(top, rect.end.y + gap)
			else:
				bottom = minf(bottom, rect.position.y - gap)
	return Rect2(safe.position.x, top, safe.size.x, maxf(0, bottom - top))


## 优先保留物理触点。只在整张卡连安全区都放不下时才缩小。
func place(panel: Control, safe: Rect2, extra: float = 0.0) -> void:
	var area := room(safe)
	if panel.size.y + extra > area.size.y:
		area = FacilityChrome.work_area(_ui.facility_view, safe, false)
		# 先贴顶栏下沿，尽量只撤像章，保留说话内容。
		if _ui.facility_view.visible:
			panel.global_position.y = area.position.y + extra
	if area.size.y <= extra:
		area = safe
	PanelFit.fit(panel, Rect2(0, -extra, panel.size.x, panel.size.y + extra), area)
	sync()
