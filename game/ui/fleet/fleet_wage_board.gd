# 薪资名录。规则层婉拒时不发数字题，不预先打开调薪卡。
class_name FleetWageBoard
extends FleetPanelShell.Personnel

const STEPS: Array[int] = [-50, -10, 10, 50]
var _change: Label
var _delta: Label


func present(menu: MenuSpec) -> bool:
	return _present(menu, FleetPanelSpec.WAGE, host.label(TextRef.ui("fleet.wage.title")))


func _wage(index: int) -> int:
	return _spec.row(index).get("wage", 0)


func totals() -> Vector2i:
	var total := 0
	if _spec != null:
		for i: int in _spec.rows.size():
			total += _wage(i)
	return Vector2i(total, total if _number == null else total - _wage(_chosen) + _value)


func _identity(box: Control, index: int, detail: bool) -> void:
	var data := _spec.row(index)
	var person: Person = data.get("person")
	var texture: Texture2D
	if person != null:
		var portrait := PortraitIds.person(person, PortraitIds.nation(person, Callable()))
		texture = DialogMedallion.face_for(_art, portrait)
	var small := UiScale.is_compact()
	var side := (68 if small else 84) if detail else (42 if small else 58)
	var face := HdPickCard.framed(_art, texture, Vector2.ONE * UiScale.ui_px(side))
	face.name = "Face"
	face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(face)
	var ref: TextRef = data.get("name", _spec.options[index].label)
	var post: TextRef = data.get("post")
	var role := host.label(post) if post != null else "航海士"
	if not detail and person != null:
		role += " · " + _zh("忠诚 ", "忠誠 ") + str(person.loyalty)
	if detail:
		var column := _box(box, true, 0 if small and UiScale.user_factor > 1 else 2)
		# 短屏大字仍保留三行，按头像高度限制字号，避免滚条反复出现改变文本宽度。
		var large := small and UiScale.user_factor > 1
		_line(column, "Name", host.label(ref), 12 if large else 17, true, true)
		_line(column, "Post", role, 11 if large else 14, false, true)
		if not _number.spoken.is_empty():
			_line(column, "Ask", _number.spoken, 11 if large else 14, false, true)
	elif overview.paired:
		box.offset_left = UiScale.ui_px(5)
		box.offset_right = -box.offset_left
		box.add_theme_constant_override(&"separation", UiScale.ui_px(5))
		var identity := _box(box, true, 0)
		identity.size_flags_stretch_ratio = 1.8
		_line(identity, "Name", host.label(ref), 16, true, true)
		_line(identity, "Post", role, 13, false, true)
	else:
		_line(box, "Name", host.label(ref), 17, true, true).size_flags_stretch_ratio = 1.45
		_line(box, "Post", role, 15, false, true).size_flags_stretch_ratio = 1.4


func _fill() -> void:
	_list_parent = overview.list_parent(_spec.options.size(), get_viewport_rect().size, 250, 3)
	for i: int in _spec.options.size():
		var option := _spec.options[i]
		var box := _list_row(
			str(option.value),
			(48 if overview.paired else 44) if UiScale.is_compact() else 64,
			option.enabled
		)
		_identity(box, i, false)
		var wage := _line(box, "Wage", host.label(DisplayFormat.purse(_wage(i))), 17, true, true)
		wage.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var total := host.label(TextRef.ui("fleet.wage.total", [DisplayFormat.purse(totals().x)]))
	_line(overview.footer_bar, "Note", total, 16, true, true)


func _detail() -> void:
	var card := _decision(host.label(TextRef.ui("fleet.wage.title")), _number.cancellable)
	var head := _box(card.content_root, false, 3 if UiScale.is_compact() else 10)
	_identity(head, _chosen, true)
	var preview := _box(head, true, 0)
	_change = _line(preview, "Change", "", 15, true, true)
	_change.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if UiScale.is_compact():
		preview.size_flags_stretch_ratio = 1.34
		card.scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	_delta = card.subtitle
	var low := clampi(_wage(_chosen), _number.minimum, _number.maximum)
	_line(
		card.footer_bar,
		"Range",
		host.label(TextRef.ui("fleet.wage.range", [low, _number.maximum])),
		15,
		false,
		true
	)
	_controls(card, low, _number.maximum, STEPS, [], preview if UiScale.is_compact() else null)
	stack.push(card, host.cancel, str(_spec.options[_chosen].value))


func _preview() -> void:
	var current := _wage(_chosen)
	_change.text = host.label(TextRef.ui("fleet.wage.change", [current, _value]))
	TextFit.refresh(_change)
	_delta.text = _zh("酬金差额 ", "酬金差額 ") + "+%d" % (_value - current)
