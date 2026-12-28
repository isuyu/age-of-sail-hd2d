# 设施内底框只讲述。需要作答时收起底框，独立决策框挂在当前 UiScreen 上。
extends PanelContainer

enum State { HUB, STORY, CHOICE, WORKBENCH, INSPECT, INPUT }

const Decision = preload("res://game/ui/facility/facility_decision.gd")
const SCROLL_STEP: float = 36.0

var state := State.HUB
var decision: Decision


func guest(stage: FacilityView) -> bool:
	var id := stage.medallion_portrait()
	if not stage._dialog_speaker_active or stage._dialog_speaker_id.is_empty():
		return false
	if stage.medallion.face.texture == null or stage.medallion.mask.texture == null:
		return false
	if stage.barmaid.visible:
		return id != stage.barmaid_id
	return id != stage.clerk_id and id != stage._clerk_face


func route(menu: MenuSpec) -> void:
	if menu is TradeDeskSpec:
		state = State.WORKBENCH
		hide()
	elif menu is InfoPanelSpec:
		state = State.INSPECT
	else:
		state = State.HUB


func story() -> void:
	if state != State.STORY:
		state = State.STORY
		(get_parent() as FacilityView).fit_area()


func choosing() -> bool:
	return state == State.CHOICE


func arrange(safe: Rect2, origin: Vector2, k: float) -> void:
	if state != State.STORY:
		var h := 132 if UiScale.is_tablet() else 184
		position = origin + Vector2(752, 1056 - h) * k
		size = Vector2(1152, h) * k
		return
	var height: float = 166 * k
	if UiScale.mobile_layout:
		height = maxf(height, 59 * UiScale.device_factor)
	var width := minf(1760 * k, safe.size.x * 0.92)
	size = Vector2(width, minf(height, safe.size.y * 0.38))
	position = Vector2(safe.get_center().x - width / 2, safe.end.y - size.y - 24 * k)


func can_pair(ui: GameUi, spec: ConfirmCardSpec) -> bool:
	if ui.facility_view.gamble.on_table():
		return false
	if spec != null and (spec.notice or spec.layout == ConfirmCardSpec.LAYOUT_COMMISSION):
		return false
	return true


func release() -> void:
	if is_instance_valid(decision):
		decision.get_parent().remove_child(decision)
		decision.queue_free()
	decision = null
	if choosing():
		state = State.HUB


func present_actions(view: ConfirmCardView) -> void:
	var keep_no := is_instance_valid(view._no) and view._no.has_focus()
	release()
	state = State.CHOICE
	hide()
	view.host.facility_view.line.hide()
	view._seal.hide()
	if is_instance_valid(view._hints):
		view._hints.hide()
	decision = Decision.new()
	view.add_child(decision)
	decision.present(view)
	view._focus_first(keep_no)


func _scroll(parent: Control, area: Rect2) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.position = area.position
	scroll.size = area.size
	parent.add_child(scroll)
	return scroll


func _text(parent: Control, value: String, ink: Color, font: int, bold: bool = false) -> Label:
	var line := Label.new()
	line.text = value
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_EXPAND_FILL
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ParchmentSkin.text(line, ink, font, bold)
	parent.add_child(line)
	return line


func ribbon(desk: TradeDeskView, area: Rect2, content: Dictionary) -> void:
	var ribbon_panel := Panel.new()
	ribbon_panel.name = "ContextRibbon"
	ribbon_panel.position = area.position
	ribbon_panel.size = area.size
	ribbon_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	desk._board.add_child(ribbon_panel)
	var stage := desk.host.facility_view
	var left := 12 * desk._k
	if guest(stage):
		var medal := DialogMedallion.new()
		ribbon_panel.add_child(medal)
		medal.set_art(desk._art)
		medal.show_face(stage.medallion.face.texture)
		var scale := area.size.y / DialogMedallion.CANVAS.size.y
		medal.place(-DialogMedallion.CANVAS.position * scale, scale)
		left += area.size.y
	var scroll := _scroll(
		ribbon_panel, Rect2(left, 0, area.size.x - left - 12 * desk._k, area.size.y)
	)
	scroll.name = "TradeSayScroll"
	var value: String = content["text"]
	var ink: Color = content["color"]
	var bold: bool = content["bold"]
	var line := _text(scroll, value, ink, ceili(minf(29 * desk._k, area.size.y * 0.69)), bold)
	line.name = "TradeSay"
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


## 手柄右摇杆与触屏拖动滚动超长店员对白（鼠标滚轮由 ScrollContainer 原生处理）。
func handle_scroll(board: Control, event: InputEvent) -> bool:
	var scroll := board.find_child("TradeSayScroll", true, false) as ScrollContainer
	if scroll == null or not scroll.is_visible_in_tree():
		return false
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	if bar == null or bar.max_value <= bar.page + 1.0:
		return false
	var limit: int = ceili(bar.max_value - bar.page)
	if event is InputEventJoypadMotion:
		var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
		if motion.axis != JOY_AXIS_RIGHT_Y or absf(motion.axis_value) < 0.35:
			return false
		scroll.scroll_vertical = clampi(
			scroll.scroll_vertical + roundi(motion.axis_value * SCROLL_STEP), 0, limit
		)
		return true
	if event is InputEventScreenDrag:
		return _scroll_by_drag(scroll, event as InputEventScreenDrag)
	return false


static func _scroll_by_drag(scroll: ScrollContainer, drag: InputEventScreenDrag) -> bool:
	if not scroll.is_visible_in_tree() or absf(drag.relative.y) < 0.5:
		return false
	if not scroll.get_global_rect().has_point(drag.position):
		return false
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	if bar == null or bar.max_value <= bar.page + 1.0:
		return false
	var limit: int = ceili(bar.max_value - bar.page)
	scroll.scroll_vertical = clampi(scroll.scroll_vertical - roundi(drag.relative.y), 0, limit)
	return true
