## 编队沿用槽号作答。完成前在本地审阅，取消不会让 FormationFlow 清空已选队形。
class_name FleetFormationBoard
extends FleetPanelShell.Board

const Layout = preload("res://game/ui/fleet/formation_layout.gd")
const Column = preload("res://game/ui/fleet/formation_column.gd")
const DASH_GOLD: Color = Color("feed9a")
const CURRENT_FILL: Color = Color("c29e55")
const DASH_BROWN: Color = Color("8a6a3e")
const DASH: float = 6.0


## 舰位框：填色（已排、当前）加虚线边（当前金、空位棕）；已排的用实线卡面样式，不画虚线。
class SlotFrame:
	extends Panel

	var fill: Color = Color.TRANSPARENT
	var dash: Color = Color.TRANSPARENT
	var glow: bool = false
	var k: float = 1.0

	func _draw() -> void:
		if fill.a > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), fill)
		if dash.a <= 0.0:
			return
		var width: float = maxf(1.0, roundf(3.0 * k))
		var step: float = FleetFormationBoard.DASH * k
		var inset: float = width * 0.5
		if glow:
			# 定稿帧 17：当前舰位亮金虚线外一圈淡光晕（由外到内渐浓）。
			for ring: int in 3:
				var spread: float = (3 - ring) * 2.0 * k
				var halo: Color = Color(dash, 0.12 + 0.08 * ring)
				draw_rect(
					Rect2(Vector2.ONE * -spread, size + Vector2.ONE * spread * 2.0),
					halo,
					false,
					maxf(1.0, 2.0 * k)
				)
		var corners: Array[Vector2] = [
			Vector2(inset, inset),
			Vector2(size.x - inset, inset),
			Vector2(size.x - inset, size.y - inset),
			Vector2(inset, size.y - inset),
		]
		for side: int in 4:
			draw_dashed_line(corners[side], corners[(side + 1) % 4], dash, width, step)


var _spec: FleetPanelSpec
var _panel: Layout
var _waiting: Column
var _lineup_scroll: Column
var _slots: Array[Control] = []
var _arrow: TextureRect
var _undo: Button
var _pending: Choice
var _approved := false
var _direct := false


func present(menu: MenuSpec) -> bool:
	if (
		HdMenuLayout.art == null
		or not menu is FleetPanelSpec
		or (menu as FleetPanelSpec).kind != FleetPanelSpec.FORMATION
	):
		return false
	_spec = menu
	_pending = null
	_approved = false
	_direct = false
	_focus = 0
	HdNumberGhost.release_port(host)
	_show(_spec.section)
	_rebuild()
	return true


func lingers(choice: Choice) -> bool:
	if host._kind == &"confirm":
		return false
	return not choice.cancelled or not _spec.lineup.is_empty()


func keeps_for(kind: StringName) -> bool:
	return kind == &"confirm"


func ask(question: TextRef) -> bool:
	if (
		not visible
		or _spec == null
		or question == null
		or question.id != FormationFlow.message(219).id
	):
		return false
	if _approved:
		# choose 尚未开始等待 answered。只对本次已确认的 219 作答，切屏后不得补发。
		_answer_approved.call_deferred()
	else:
		_direct = true
		if not asking():
			_review()
	return true


func _answer_approved() -> void:
	if _approved and visible and host.active and host._kind == &"confirm":
		_approved = false
		host.submit(Choice.answer(ConfirmCardSpec.YES))


func asking() -> bool:
	return stack.depth() == 2


func final_lineup() -> Array[Dictionary]:
	var result: Array[Dictionary] = _spec.lineup.duplicate()
	result.append_array(_spec.rows)
	return result


func spec() -> FleetPanelSpec:
	return _spec


func cards() -> Array[Button]:
	return _rows


func slots() -> Array[Control]:
	return _slots


func undo_button() -> Button:
	return _undo


func done_button() -> Button:
	return shell._done


func _rebuild() -> void:
	var reviewing := asking()
	_show_hints()
	stack.clear()
	_rows.clear()
	_slots.clear()
	var count := maxi(_spec.places, _spec.lineup.size() + _spec.options.size())
	var title := host.label(_spec.title) if _spec.title != null else _zh("编队", "編隊")
	_panel = Layout.new(_art, title, "", count)
	_panel.footer_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	var empty := _spec.lineup.is_empty()
	var back := empty
	var undo := host.label(TextRef.ui("common.back" if back else "fleet.formation.undo"))
	_undo = _action(_panel, "Undo", undo, host.cancel, &"ivory")
	shell._done = _action(_panel, "Done", host.label(TextRef.ui("fleet.panel.done")), _done)
	if UiScale.is_compact():
		_progress(count)
	else:
		for key: String in ["waiting", "lineup"]:
			var label := _line(
				_panel.band, key, host.label(TextRef.ui("fleet.formation." + key)), 16, true, true
			)
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.push(_panel, host.cancel)
	_list()
	if not UiScale.is_compact():
		_lineup(count)
		_arrow = TextureRect.new()
		_arrow.name = "Arrow"
		_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_arrow.texture = HdWidgets._texture(_art, "fleet.arrow.pointer")
		_arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_arrow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_arrow.size = Vector2.ONE * UiScale.ui_px(32)
		_panel.body.add_child(_arrow)
	if not _rows.is_empty():
		_set_focus(_focus)
	if reviewing:
		_review()


func _progress(count: int) -> void:
	var strip := ScrollContainer.new()
	strip.name = "Progress"
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	strip.scroll_deadzone = UiScale.ui_px(6)
	_panel.band.add_child(strip)
	var group := _box(strip, false, 4)
	for i: int in count:
		var current := i == _spec.lineup.size()
		var placed := i < _spec.lineup.size()
		var chip := PanelContainer.new()
		chip.name = "Slot%d" % i
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var skin := (
			ParchmentSkin.brass(_art, &"normal") if current else ParchmentSkin.well(_art, placed)
		)
		skin.set_content_margin_all(UiScale.ui_px(4))
		skin.content_margin_left = UiScale.ui_px(7)
		skin.content_margin_right = UiScale.ui_px(7)
		chip.add_theme_stylebox_override(&"panel", skin)
		group.add_child(chip)
		var text := host.label(TextRef.ui("fleet.formation.slot", [i + 1]))
		if not placed and not current:
			text = str(i + 1)
		if placed:
			var ship_name: TextRef = _spec.lineup[i]["name"]
			text = "%d · %s" % [i + 1, host.label(ship_name)]
		var label := _line(chip, "Name", text, 14, placed or current)
		if not current:
			label.add_theme_color_override(&"font_color", ParchmentSkin.CREAM)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_slots.append(chip)
		if current:
			var reveal := _show_slot.bind(strip, chip)
			group.resized.connect(reveal, CONNECT_DEFERRED)
			strip.resized.connect(reveal, CONNECT_DEFERRED)


## 同帧可能同时收到容器和内容的 resized，按槽的局部坐标定位，避免两次累计滚动。
func _show_slot(strip: ScrollContainer, chip: Control) -> void:
	if not is_instance_valid(strip) or not is_instance_valid(chip):
		return
	var start := 0.0
	for slot: Control in _slots:
		if slot == chip or slot.position.x + strip.size.x >= chip.position.x + chip.size.x:
			start = slot.position.x
			break
	strip.scroll_horizontal = roundi(start)


func _column(left: bool, count: int) -> VBoxContainer:
	var area := _panel.waiting if left else _panel.lineup
	var key := "Waiting" if left else "Lineup"
	if UiScale.mobile_layout:
		var col := Column.new()
		col.name = key + "Scroll"
		col.rows.name = key
		_panel.body.add_child(col)
		col.setup(area, count, _panel.shown, _panel.row, _panel.gap)
		col.install_bar(_art)
		if left:
			_waiting = col
			col.picked.connect(_pick)
			col.moved.connect(_place_arrow)
			col.settled.connect(_follow_swipe)
		else:
			_lineup_scroll = col
			col.reveal(_spec.lineup.size())
		return col.rows
	var scroll := ScrollContainer.new()
	scroll.name = key + "Scroll"
	scroll.position = area.position
	scroll.size = area.size
	scroll.follow_focus = true
	_panel.body.add_child(scroll)
	var list := VBoxContainer.new()
	list.name = key
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override(&"separation", _panel.gap)
	FleetPanelShell.scroll_list(scroll, list, _art)
	if left:
		scroll.get_v_scroll_bar().value_changed.connect(_place_arrow.unbind(1))
	return list


func _list() -> void:
	var list := _column(true, _spec.options.size())
	for i: int in _spec.options.size():
		var option := _spec.options[i]
		var row := Button.new()
		row.name = "Ship%d" % i
		row.custom_minimum_size.y = _panel.row
		row.disabled = not option.enabled
		if UiScale.mobile_layout:
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.focus_mode = Control.FOCUS_NONE
		else:
			row.focus_entered.connect(_select.bind(i))
			MenuFocus.follow_pointer(row)
		row.pressed.connect(_pick.bind(i))
		list.add_child(row)
		_rows.append(row)
		var box := _ship_line(row, _spec.row(i), option.label, false)
		if (
			UiScale.is_compact()
			and HdSubPanel.ship_summary.is_valid()
			and not option.label.args.is_empty()
			and option.label.args[0] is int
		):
			var info: Dictionary = HdSubPanel.ship_summary.call(option.label.args[0], _spec.id)
			if not info.is_empty():
				_line(box, "Type", str(info.type), 14, false, true)
				_line(
					box,
					"Condition",
					"%s %d/%d" % [info.durability_label, info.durability, info.max_durability],
					14,
					true
				)


func _lineup(count: int) -> void:
	var column := _column(false, count)
	for i: int in count:
		var frame := SlotFrame.new()
		frame.name = "Slot%d" % i
		frame.k = UiScale.ui_unit() / 1.5
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.custom_minimum_size.y = _panel.row
		frame.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
		if i < _spec.lineup.size():
			var data := _spec.lineup[i]
			frame.add_theme_stylebox_override(&"panel", ParchmentSkin.well(_art))
			_ship_line(
				frame, data, TextRef.ui("fleet.formation.slot_named", [i + 1, data.name]), true
			)
		else:
			var current := i == _spec.lineup.size()
			frame.fill = CURRENT_FILL if current else Color.TRANSPARENT
			frame.dash = DASH_GOLD if current else DASH_BROWN
			frame.glow = current
			_ship_line(frame, {}, TextRef.ui("fleet.formation.slot", [i + 1]), true)
		column.add_child(frame)
		_slots.append(frame)
	if not UiScale.mobile_layout and count:
		var scroll := column.get_parent().get_parent() as ScrollContainer
		scroll.ensure_control_visible.call_deferred(_slots[mini(count - 1, _spec.lineup.size())])


func _ship_line(parent: Control, data: Dictionary, ref: TextRef, slot: bool) -> BoxContainer:
	var box := _box(parent)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = UiScale.ui_px(10)
	box.offset_right = -box.offset_left
	var kind: int = data.get("ship_type", -1)
	if not slot and kind >= 0:
		HdShipCard.picture(box, _art, kind)
	_line(box, "Name", host.label(ref), 16, true, true)
	if slot and kind >= 0:
		HdShipCard.picture(box, _art, kind)
	return box


func _select(index: int) -> void:
	_focus = index
	for i: int in _rows.size():
		HdWidgets.dress_row(_rows[i], _art, i == index)
	_place_arrow.call_deferred()


func _set_focus(index: int) -> void:
	if index < 0 or index >= _rows.size():
		return
	_select(index)
	if UiScale.mobile_layout:
		_undo.release_focus()
		shell._done.release_focus()
		_waiting.reveal(index)
	else:
		_rows[index].grab_focus()


func _place_arrow() -> void:
	if UiScale.is_compact() or not is_instance_valid(_arrow) or _rows.is_empty():
		return
	var y := _rows[_focus].global_position.y - _panel.body.global_position.y
	_arrow.visible = y >= 0 and y + _panel.row <= _panel.waiting.size.y
	_arrow.position = Vector2(
		(_panel.body.size.x - _arrow.size.x) / 2, y + (_panel.row - _arrow.size.y) / 2
	)


func _follow_swipe(first: int) -> void:
	_set_focus(clampi(_focus, first, first + _panel.shown - 1))


func _pick(index: int) -> void:
	if (
		asking()
		or not visible
		or not host.active
		or index < 0
		or index >= _rows.size()
		or _rows[index].disabled
	):
		return
	var answer := Choice.answer(_spec.options[index].value)
	if _rows.size() > 1:
		host.submit(answer)
	else:
		_pending = answer
		_review()


func _done() -> void:
	if visible and host.active and not asking():
		_pending = Choice.answer(FormationFlow.DONE)
		_review()


func _review() -> void:
	var card := _decision(host.label(TextRef.ui("fleet.formation.confirm")), false)
	card.name = "FormationReview"
	card.slim = true
	card.preferred_units = 440 if UiScale.is_compact() else 520
	card.footer_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	var order := final_lineup()
	var grid := GridContainer.new()
	grid.columns = 2 if order.size() > 4 and UiScale.user_factor <= 1.0 else 1
	grid.add_theme_constant_override(&"h_separation", UiScale.ui_px(12))
	grid.add_theme_constant_override(&"v_separation", UiScale.ui_px(2))
	card.content_root.add_child(grid)
	for i: int in order.size():
		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var well := ParchmentSkin.well(_art)
		well.content_margin_left = UiScale.ui_px(8)
		well.content_margin_right = UiScale.ui_px(8)
		cell.add_theme_stylebox_override(&"panel", well)
		var line := _box(cell, false, 6)
		grid.add_child(cell)
		_line(line, "Place", host.label(TextRef.ui("fleet.formation.slot", [i + 1])), 14)
		var ship_name: TextRef = order[i].name
		_line(line, "Name", host.label(ship_name), 15, true, true)
		cell.custom_minimum_size.y = UiScale.ui_px(26 if UiScale.is_compact() else 36)
	_action(card, "Cancel", host.label(TextRef.ui("common.cancel")), _dismiss, &"ivory")
	card.initial_focus = _action(card, "Accept", host.label(TextRef.ui("common.confirm")), _confirm)
	card.cancellable = true
	stack.push(card, _dismiss)


func _dismiss() -> void:
	if _direct:
		host.submit(Choice.answer(ConfirmCardSpec.NO))
	elif not _approved:
		stack.pop()
		_pending = null


func _confirm() -> void:
	if _approved or not asking() or not host.active:
		return
	if _direct:
		host.submit(Choice.answer(ConfirmCardSpec.YES))
	elif _pending != null:
		_approved = true
		host.submit(_pending)


func handle_input(event: InputEvent) -> bool:
	if not visible or not host.active:
		return false
	if not asking():
		if (
			GameInputActions.pressed(event, &"app_confirm")
			and _undo.has_focus()
			and not event is InputEventMouseButton
		):
			host.cancel()
			return true
		return super.handle_input(event)
	return _review_input(event)


func _review_input(event: InputEvent) -> bool:
	if stack.handle_input(event):
		return true
	var card := stack.top()
	var yes := card.initial_focus
	var no := card.footer_bar.get_child(0) as Button
	for action: StringName in [&"app_left", &"app_right", &"app_up", &"app_down"]:
		if GameInputActions.pressed(event, action):
			(no if yes.has_focus() else yes).grab_focus()
			return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		if no.has_focus():
			_dismiss()
		else:
			_confirm()
		return true
	return false
