# 船长与职务任命。两问由 PostAssignFlow 驱动，只读快照和在职者，不在界面修改规则状态。
class_name RosterBoard
extends UiScreen

const SHIP_LINE := 1.2
const SHIP_INK: Shader = preload("res://game/ui/fleet/roster_ship_ink.gdshader")

var stack := HdModalStack.new()
var _spec: RosterPickSpec
var _overview: HdOverlayCard
var _art: ArtResolver
var _rows: Array[Button] = []
var _current := -1
var _hints := HdKeyHints.new()
var _port_hud: GameHud
var _owned_title: String


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(stack)
	stack.reflow_requested.connect(_rebuild)
	stack.rejected.connect(func() -> void: host.ui_sound.emit(&"reject"))
	_hints.min_width = 0
	_hints.follows_input = true
	_hints.steady = true
	_hints.drawn_caps = true
	add_child(_hints)
	_hints.resized.connect(_dress_hints, CONNECT_DEFERRED)
	tree_exiting.connect(_restore_title)
	hide()


func present(menu: MenuSpec) -> bool:
	if not menu is RosterPickSpec or HdMenuLayout.art == null:
		return false
	var previous := _spec
	_spec = menu as RosterPickSpec
	_art = HdMenuLayout.art
	show()
	move_to_front()
	_title_bar()
	_show_hints()
	if _spec.parent != null:
		# GameUi 在每次作答时隐藏整屏。仍是同一问的父表就原样留住，不重置滚动位。
		if previous != _spec.parent or stack.depth() != 1:
			stack.clear()
			_overview = _push(_spec.parent, _spec.parent_value)
		_push(_spec, _spec.initial_focus)
	elif (
		previous != null
		and previous.parent != null
		and previous.parent.id == menu.id
		and previous.parent.side == _spec.side
		and stack.depth() == 2
	):
		# 任命、婉拒或取消后规则层重问。先换底表数据，再让栈按业务键找回新行。
		_fill(_overview, _spec, previous.parent_value)
		stack.pop()
		stack.layout()
	else:
		stack.clear()
		_overview = _push(_spec, _spec.initial_focus)
	_focus(_current)
	return true


func _push(menu: RosterPickSpec, value: int) -> HdOverlayCard:
	var picking := menu.stage == RosterPickSpec.PERSON
	var role := HdOverlayCard.Role.OVERLAY if picking else HdOverlayCard.Role.OVERVIEW
	var title := host.label(
		InformationText.menu(
			OrganizationMenuFlow.TEXT[1 if menu.stage == RosterPickSpec.POST else 0]
		)
	)
	if picking and menu.ask != null:
		title = host.label(menu.ask)
	var card := HdOverlayCard.new(
		_art, title, host.label(TextRef.ui("common.back")), role, menu.cancellable
	)
	card.slim = true
	card.name = "Candidates" if picking else "Overview"
	_fill(card, menu, value)
	stack.push(card, host.cancel, str(menu.parent_value))
	return card


func _fill(card: HdOverlayCard, menu: RosterPickSpec, value: int) -> void:
	_clear(card.content_root)
	_rows.clear()
	_current = -1
	var tight := UiScale.is_compact() and get_viewport_rect().size.x < UiScale.ui_px(680)
	card.content_root.add_theme_constant_override(&"separation", UiScale.ui_px(1 if tight else 3))
	var picking := menu.stage == RosterPickSpec.PERSON
	var list := card.list_parent(
		menu.options.size(), get_viewport_rect().size, 250 if picking else 0
	)
	card.role = (
		HdOverlayCard.Role.OVERVIEW
		if not picking or card.long_list or UiScale.user_factor > 1
		else HdOverlayCard.Role.DECISION
	)
	card.preferred_units = 600 if picking else 570
	card.long_list = menu.options.size() >= 3
	card.compact_form = card.long_list and not card.paired
	for i: int in menu.options.size():
		var option := menu.options[i]
		var row := _row(menu, i, card.paired)
		row.set_meta(&"focus_key", StringName(str(option.value)))
		row.pressed.connect(_submit.bind(menu, i))
		row.focus_entered.connect(_select.bind(menu, i))
		_rows.append(row)
		list.add_child(row)
		if option.enabled and (_current < 0 or option.value == value):
			_current = i
	card.initial_focus = _rows[_current] if _current >= 0 else null
	if _current >= 0:
		_mark(_current, true)


func _rebuild() -> void:
	_show_hints()
	var value := _spec.options[_current].value if _current >= 0 else -1
	if _spec.parent != null:
		_fill(_overview, _spec.parent, _spec.parent_value)
	_fill(stack.top(), _spec, value)
	_focus(_current)


func _title_bar() -> void:
	_port_hud = _hud()
	if (
		_port_hud == null
		or _spec.side == null
		or _port_hud.is_sea()
		or not _port_hud.overlay_title.is_empty()
	):
		return
	var side: String = host.label(_spec.side.title) if _spec.side.title != null else ""
	if not side.is_empty():
		_owned_title = FacilityChrome._port_heading(_port_hud.port_scene(), side, host.label)
		_port_hud.set_overlay(_owned_title)


func _restore_title() -> void:
	if (
		is_instance_valid(_port_hud)
		and is_instance_valid(_port_hud.top_bar)
		and is_instance_valid(_port_hud.city_menu.button)
		and not _owned_title.is_empty()
		and _port_hud.overlay_title == _owned_title
	):
		_port_hud.set_overlay("")
	_port_hud = null
	_owned_title = ""


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not visible:
		_restore_title()


func _hud() -> GameHud:
	if not is_inside_tree():
		return null
	for node: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if node is GameHud:
			return node as GameHud
	return null


func spec() -> RosterPickSpec:
	return _spec


func current() -> int:
	return _current


func rows() -> Array[Button]:
	return _rows


func handle_input(event: InputEvent) -> bool:
	if stack.handle_input(event):
		return true
	var paired := stack.top().paired
	for action: StringName in [&"app_up", &"app_down", &"app_left", &"app_right"]:
		var horizontal := action == &"app_left" or action == &"app_right"
		if horizontal and not paired:
			continue
		if GameInputActions.pressed(event, action, true):
			var step := -1 if action == &"app_up" or action == &"app_left" else 1
			if paired and not horizontal:
				step *= 2
			var index := _current + step
			while index >= 0 and index < _rows.size() and _rows[index].disabled:
				index += step
			_focus(index)
			return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		_submit(_spec, _current)
		return true
	return false


func _focus(index: int) -> void:
	if index >= 0 and index < _rows.size():
		_rows[index].grab_focus()
		stack.top().scroll.ensure_control_visible.call_deferred(_rows[index])


func _select(menu: RosterPickSpec, index: int) -> void:
	if menu == _spec and index != _current:
		if _current >= 0:
			_mark(_current, false)
		_current = index
		_mark(index, true)


func _mark(index: int, selected: bool) -> void:
	var row := _rows[index] as HdListRow
	row.selected = selected
	HdWidgets.dress_row(row, _art, selected)


func _submit(menu: RosterPickSpec, index: int) -> void:
	if menu == _spec and index >= 0 and menu.options[index].enabled:
		_select(menu, index)
		host.submit(Choice.answer(menu.options[index].value))


func _show_hints() -> void:
	stack.bottom_reserved = 0
	if UiScale.mobile_layout:
		_hints.clear()
		return
	var sets := HdKeyHints.detail_sets(host, "hud.hint.select")
	for entries: Array in sets.values():
		entries[1][2] = host.label(TextRef.ui("hud.hint.confirm"))
		if not _spec.cancellable:
			entries.pop_back()
	_hints.set_art(_art)
	_hints.show_hints(sets)
	_dress_hints()


func _dress_hints() -> void:
	if not visible or not _hints.visible or UiScale.mobile_layout:
		return
	var safe := DisplayLayout.control_safe_rect(get_viewport_rect().size)
	var k := UiScale.factor / 1.5
	_hints.fit(safe, k)
	FleetPanelShell.dress_hints(_hints, _art)
	var strip := _hints.get_theme_stylebox(&"panel")
	strip.set_content_margin_all(UiScale.ui_px(8))
	_hints.fit(safe, k)
	stack.bottom_reserved = safe.end.y - _hints.position.y + UiScale.ui_px(8)


func owns_hints() -> bool:
	return _hints.visible


func _row(menu: RosterPickSpec, index: int, paired: bool) -> HdListRow:
	var option := menu.options[index]
	var data := menu.row(index)
	var compact := UiScale.is_compact()
	var row := HdListRow.make(_art, "", UiScale.ui_unit() / 1.5)
	row.name = "Row%d" % index
	row.disabled = not option.enabled
	var box: HBoxContainer = row.get_child(0)
	_clear(box)
	box.offset_left = UiScale.ui_px(4 if compact else 9)
	box.offset_right = -box.offset_left
	box.add_theme_constant_override(
		&"separation", UiScale.ui_px(2 if paired else (5 if compact else 8))
	)
	var title := _text(data.get("name", option.label))
	if menu.stage == RosterPickSpec.PERSON:
		row._name = _candidate(box, data, title)
	else:
		row._name = _position_row(box, menu, index, title)
	# 离树时容器尚未排版，直接按最终字库预留双行的行距和字高。
	var lines := ceili(UiSkinHd.font(true).get_height(ParchmentSkin.type_px(17)))
	lines += ceili(UiSkinHd.font(false).get_height(ParchmentSkin.type_px(14)))
	row.custom_minimum_size.y = maxf(
		maxf(
			UiScale.target(),
			UiScale.ui_px(56 if compact and not paired else (59 if compact else 66))
		),
		lines + UiScale.ui_px(4)
	)
	HdWidgets.dress_row(row, _art, false)
	return row


func _position_row(box: HBoxContainer, menu: RosterPickSpec, index: int, title: String) -> Label:
	var data := menu.row(index)
	var holder: Person = data.get("person")
	var type_name: String = data.get("type_name", "")
	var coordinator := host.navigation.coordinator
	var ctx: FlowContext
	if is_instance_valid(coordinator) and coordinator.session != null:
		ctx = coordinator.session.ctx
	var value := menu.options[index].value
	if menu.stage == RosterPickSpec.SHIP:
		var type_id: int = data.get("ship_type", -1)
		var height := UiScale.ui_px(56 if UiScale.is_compact() else 62)
		var width := roundf(height * 16.0 / 9)
		if UiScale.is_compact():
			width = UiScale.ui_px(72)
		var picture := Vector2(width, height)
		var ship := _picture(ShipArt.thumbnail(_art, type_id), picture)
		ship.name = "Ship"
		ShipArt.fit(ship, picture)
		_ink(ship)
		box.add_child(ship)
		if ctx != null:
			var definition := ctx.data.ship_type(type_id)
			if definition != null:
				type_name = host.label(TextRef.of(StringName(definition.name_text_id)))
			var cargo := ShipRules.inventory(ctx.state, value)
			if cargo != null and holder == null:
				holder = ctx.state.person(cargo.captain_id)
	elif ctx != null and holder == null:
		for member: Person in ctx.services.fleet.list_crew_members():
			if member.post == value:
				holder = member
				break
	var text := _column(box)
	text.size_flags_stretch_ratio = 0.78
	var caption := _line(text, "Name", title, 17, true)
	if not type_name.is_empty():
		_line(text, "Type", type_name, 14)
	_face(box, holder)
	var sub := _line(box, "Sub", _text(data.get("sub", "")), 16)
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return caption


func _candidate(box: HBoxContainer, data: Dictionary, title: String) -> Label:
	var person: Person = data.get("person")
	_face(box, person)
	var text := _column(box)
	var caption := _line(text, "Name", title, 17, true)
	if data.has("tag"):
		var badge := _line(text, "Tag", _text(data.tag), 13)
		badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var seal := HdSurface.new(Color(ParchmentSkin.GOLD, 0.28), ParchmentSkin.COPPER)
		seal.content_margin_left = UiScale.ui_px(6)
		seal.content_margin_right = UiScale.ui_px(6)
		badge.add_theme_stylebox_override(&"normal", seal)
		var font := badge.get_theme_font(&"font")
		var tag_size := (
			maxi(16, ceili(12 * UiScale.device_factor))
			if UiScale.is_compact()
			else ParchmentSkin.type_px(13)
		)
		badge.custom_minimum_size.x = ceili(
			font.get_string_size(badge.text, 0, -1, tag_size).x + seal.get_minimum_size().x + 2
		)
	if person != null:
		_ability(box, "navigation", person.nav_level)
		_ability(box, "battle", person.battle_level)
		if not UiScale.is_compact():
			_ability(box, "sword", person.swordplay)
	return caption


func _ability(box: HBoxContainer, key: String, value: int) -> void:
	var column := _column(box)
	column.size_flags_horizontal = Control.SIZE_SHRINK_END
	var base := UiScale.ui_px((30 if UiScale.is_compact() else 36) * maxf(1, UiScale.user_factor))
	var digits := UiSkinHd.font(true).get_string_size("100", 0, -1, ParchmentSkin.type_px(17))
	column.custom_minimum_size.x = maxf(base, ceilf(digits.x))
	var label := host.label(TextRef.ui("notice.major.person." + key))
	_line(column, "Stat", label, 14).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_line(column, "Value", str(value), 17, true).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _face(box: HBoxContainer, person: Person) -> void:
	var side := Vector2.ONE * UiScale.ui_px(56 if UiScale.is_compact() else 62)
	if person == null:
		var spacer := Control.new()
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		spacer.custom_minimum_size = side
		box.add_child(spacer)
		return
	var id := PortraitIds.person(person, PortraitIds.nation(person, Callable()))
	var face := HdPickCard.framed(_art, DialogMedallion.face_for(_art, id), side)
	face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(face)


func _column(box: HBoxContainer) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 0)
	box.add_child(column)
	return column


func _line(parent: Control, key: String, text: String, units: int, bold := false) -> Label:
	var label := Label.new()
	label.name = key
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(label)
	var font := ParchmentSkin.type_px(units)
	ParchmentSkin.text(label, ParchmentSkin.INK if bold else ParchmentSkin.NOTE, font, bold)
	TextFit.apply(
		label,
		TextFit.Mode.SHRINK,
		minf(1, (maxf(16, ceili(12 * UiScale.device_factor)) + 0.01) / font),
		font
	)
	return label


## 过渡版（用户 11-19 定“轻一档”）：大线稿缩到列表尺寸时，副文字褐、按显示尺寸取浓墨轻加粗，
## 线不发虚也不成剪影。美术的小尺寸专用线稿入库后（ShipArt.thumbnail 取到）原样线性缩放显示；彩图不动。
static func _ink(rect: TextureRect) -> void:
	var texture: Texture2D = rect.texture
	if ShipArt.is_small(texture):
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		return
	if not ShipArt.is_lineart(texture):
		return
	var shown: Vector2 = rect.custom_minimum_size
	var scale: float = minf(shown.x / texture.get_width(), shown.y / texture.get_height())
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SHIP_INK
	material.set_shader_parameter(&"footprint", 1.0 / maxf(scale, 0.001))
	material.set_shader_parameter(&"thickness", SHIP_LINE)
	rect.material = material
	rect.self_modulate = Color.WHITE
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func _picture(texture: Texture2D, side: Vector2) -> TextureRect:
	var rect: TextureRect = TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = side
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _clear(box: Node) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _text(value: Variant) -> String:
	if value is TextRef:
		var ref: TextRef = value
		return host.label(ref)
	return str(value)
