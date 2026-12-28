# 水手编组。人数题只预览人数和水手池，真正的分配由 CrewAssignFlow 提交。
class_name FleetCrewBoard
extends FleetPanelShell.Personnel

const STEPS: Array[int] = [-10, -1, 1, 10]
var _pool_label: Label
var _count: Label


func present(menu: MenuSpec) -> bool:
	return _present(menu, FleetPanelSpec.CREW, _zh("水手编组", "水手編組"))


func cards() -> Array[Button]:
	return _rows


func pool_now() -> int:
	if _number == null:
		return _spec.pool if _spec != null else 0
	var crew: int = _spec.row(_chosen).get("crew", 0)
	return maxi(0, _spec.pool + crew - _value)


func _pool_text() -> String:
	return "待分配水手：%d 人" % pool_now()


func _ship_name(index: int) -> String:
	var ref := _spec.options[index].label
	if ref.id == &"ui:fleet.crew.ship_count" and not ref.args.is_empty() and ref.args[0] is TextRef:
		ref = ref.args[0]
	return host.label(ref)


func _fill() -> void:
	overview.keep_subtitle = true
	overview.subtitle.text = _pool_text()
	var co := host.navigation.coordinator
	var small := UiScale.is_compact()
	var narrow := (
		small and (UiScale.user_factor > 1 or get_viewport_rect().size.x < UiScale.ui_px(680))
	)
	for i: int in _spec.options.size():
		var option := _spec.options[i]
		var data := _spec.row(i)
		var kind: int = data.get("ship_type", -1)
		var type_name: String = data.get("type_name", "")
		var minimum: int = data.get("min_crew", 0)
		if is_instance_valid(co) and co.session != null:
			var definition := co.session.ctx.data.ship_type(kind)
			if definition != null:
				type_name = host.label(TextRef.of(StringName(definition.name_text_id)))
				minimum = definition.min_crew
		var box := _list_row(
			str(option.value),
			maxi(48, ceili(40 * UiScale.user_factor)) if narrow else (48 if small else 68),
			option.enabled
		)
		var side := Vector2(80, 46) if small else Vector2(110, 62)
		var ship := TextureRect.new()
		ship.name = "Ship"
		ship.texture = ShipArt.thumbnail(_art, kind)
		ship.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ship.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ship.custom_minimum_size = (side * UiScale.ui_unit()).round()
		ship.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ship.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ship.flip_h = true
		ShipArt.fit(ship, ship.custom_minimum_size)
		RosterBoard._ink(ship)
		box.add_child(ship)
		var identity: Control = _box(box, true, 0) if narrow else box
		_line(identity, "Name", _ship_name(i), 15 if narrow else 17, true, true)
		_line(identity, "Type", type_name, 12 if narrow else 15, false, true)
		var crew: int = data.get("crew", 0)
		var capacity: int = data.get("capacity", 0)
		if narrow:
			box.add_theme_constant_override(&"separation", UiScale.ui_px(4))
			box.offset_left = UiScale.ui_px(4)
			box.offset_right = -box.offset_left
		var column := _box(box, true, 0 if narrow else 2)
		column.size_flags_horizontal = Control.SIZE_SHRINK_END
		var count := _line(
			column,
			"Count",
			host.label(TextRef.ui("fleet.crew.row", [crew, capacity])),
			14 if narrow else 15,
			true
		)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var lower := _box(column, false, 3) if narrow else column
		var track := FleetPanelShell.bar(
			crew,
			capacity,
			Vector2(UiScale.ui_px(42 if narrow else (146 if small else 184)), UiScale.ui_px(8))
		)
		track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lower.add_child(track)
		var note := _line(
			lower if narrow else box, "Minimum", "最低 %d 人" % minimum, 12 if narrow else 14
		)
		note.custom_minimum_size.x = UiScale.ui_px(
			(66 if narrow else 78) * maxf(1, UiScale.user_factor)
		)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if crew < minimum:
			note.add_theme_color_override(&"font_color", Color("8a3529"))


func _detail() -> void:
	var title := _ship_name(_chosen)
	if UiScale.user_factor <= 1:
		title += " · 分配水手"
	var card := _decision(title, _number.cancellable)
	_pool_label = card.subtitle
	_count = _line(card.footer_bar, "Value", "", 16, true, true)
	var capacity: int = _spec.row(_chosen).get("capacity", 0)
	var band := _box(card.content_root) if UiScale.is_compact() else card.content_root
	var limit := _line(
		band, "Most", host.label(TextRef.ui("fleet.crew.most", [_number.maximum, capacity])), 15
	)
	limit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_controls(card, _number.minimum, _number.maximum, STEPS, ["最多"], band)
	stack.push(card, host.cancel, str(_spec.options[_chosen].value))


func _preview() -> void:
	var capacity: int = _spec.row(_chosen).get("capacity", 0)
	_count.text = host.label(TextRef.ui("fleet.crew.row", [_value, capacity]))
	_pool_label.text = _pool_text()
