## UX-01：只分组已过规则层筛选的委任菜单。海域本身不作答，也不冒充海图上的港口。
class_name AutoPortPicker
extends RefCounted

const DIRECT_LIMIT := 7

var _stack: HdModalStack
var _ui: GameUi
var _menu: MenuSpec
var _groups: Dictionary[String, Array] = {}
var _region: String
var _hints: HdKeyHints


func _init(stack: HdModalStack, ui: GameUi, menu: MenuSpec) -> void:
	_stack = stack
	_ui = ui
	_menu = menu
	# HUD 和 GameUi 默认同层。后挂载的舰队栏会抢走最下排触点，委任结束立即还原。
	stack.tree_exiting.connect(_close.bind(ui.layer), CONNECT_ONE_SHOT)
	ui.layer = maxi(ui.layer, GameHud.LAYER + 1)
	if not UiScale.mobile_layout:
		_hints = HdKeyHints.detail(ui, HdMenuLayout.art, "hud.hint.select")
		_hints.drawn_caps = true
		var sets := HdKeyHints.detail_sets(ui, "hud.hint.select")
		for entries: Array in sets.values():
			entries[1][2] = ui.label(TextRef.ui("hud.hint.confirm"))
		_hints.show_hints(sets)
		stack.add_child(_hints)
		_hints.resized.connect(_fit_hints, CONNECT_DEFERRED)
	stack.reflow_requested.connect(_rebuild)
	_rebuild()


func _close(layer: int) -> void:
	_ui.layer = layer
	_ui._buttons.clear()


func _fit_hints() -> void:
	if not is_instance_valid(_hints) or not _hints.is_inside_tree():
		return
	var safe := DisplayLayout.control_safe_rect(_stack.get_viewport_rect().size)
	_hints.fit(safe, UiScale.factor / 1.5)
	HdPickList.dress_hints(_hints, HdMenuLayout.art)
	_stack.bottom_reserved = safe.end.y - _hints.position.y


func _rebuild() -> void:
	var nested := _stack.depth() == 2
	var index := maxi(0, _ui._buttons.find(_stack.get_viewport().gui_get_focus_owner()))
	var region_index := _groups.keys().find(_region)
	_groups.clear()
	if _menu.options.size() > DIRECT_LIMIT:
		_groups[""] = _menu.options
		# 原版有两个同名美洲交易区；按显示名合并，仍按原菜单的港口 ID 顺序收录。
		for port: MenuOption in _menu.options:
			var key := _ui.label(port.note if port.note != null else TextRef.ui("port_info.supply"))
			if not _groups.has(key):
				_groups[key] = []
			_groups[key].append(port)
		if nested:
			_region = _groups.keys()[region_index]
	_stack.clear()
	(_stack.get_parent() as Control).size = _stack.get_viewport_rect().size
	_fit_hints()
	if _groups.is_empty():
		_show(false, index)
	else:
		_show(true, region_index if nested else index)
		if nested:
			_show(false, index)
	_stack.layout.call_deferred()


func _name(key: String) -> String:
	if not key.is_empty():
		return key
	return _ui.label(TextRef.ui("item.tab_all")) + _ui.label(TextRef.ui("chart.legend.known_port"))


func _show(regions: bool, selected: int) -> void:
	var title := _ui.label(TextRef.ui("hud.sea.auto_port"))
	var nested := not regions and not _groups.is_empty()
	if nested:
		title += " · " + _name(_region)
	var card := HdOverlayCard.new(
		HdMenuLayout.art,
		title,
		_ui.label(TextRef.ui("common.back")),
		HdOverlayCard.Role.OVERVIEW,
		_menu.cancellable
	)
	card.slim = true
	var grid := GridContainer.new()
	grid.name = "Grid"
	card.content_root.add_child(grid)
	var items: Array = _groups.keys() if regions else _groups.get(_region, _menu.options)
	_ui._buttons.clear()
	for i: int in items.size():
		var button := Button.new()
		button.name = "Row%d" % i
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		HdWidgets.dress_row(button, HdMenuLayout.art, false)
		grid.add_child(button)
		_ui._buttons.append(button)
		if regions:
			var key: String = items[i]
			_row(button, _name(key), str(_groups[key].size()))
			button.pressed.connect(_open.bind(key, button))
		else:
			var option: MenuOption = items[i]
			button.set_meta(&"option", option)
			button.disabled = not option.enabled
			_row(
				button,
				_ui.label(option.label),
				_ui.label(option.note) if option.note != null else ""
			)
			button.pressed.connect(_pick.bind(option, button))
		if not UiScale.mobile_layout:
			MenuFocus.follow_pointer(button)
		if not button.disabled and (card.initial_focus == null or i == selected):
			card.initial_focus = button
	if items.is_empty():
		HdShipCard.line(card.content_root, _ui.label(TextRef.ui("chart.lookup.empty")))
	_fit_grid(card, grid)
	var parent := _stack.top()
	_stack.push(card, _back if nested else _ui.cancel)
	if parent != null:
		# 两层都带方叉，短名单不能露出底层的关闭牌。
		parent.hide()
	if _hints != null:
		_hints.move_to_front()


func _row(button: Button, title: String, note: String) -> void:
	var box := HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = UiScale.ui_px(10)
	box.offset_right = -box.offset_left
	box.add_theme_constant_override(&"separation", UiScale.ui_px(8))
	button.add_child(box)
	var caption := HdShipCard.line(box, title, true)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not note.is_empty():
		HdShipCard.line(box, note)
	button.accessibility_name = title + " " + note


func _fit_grid(card: HdOverlayCard, grid: GridContainer) -> void:
	var safe := DisplayLayout.control_safe_rect(_stack.get_viewport_rect().size)
	var area := HdModalStack.stage(safe, null, _stack.bottom_reserved)
	var cap := UiScale.popup_limit(card.role, safe.size, area.size)
	var gutter := (
		UiScale.ui_px(ParchmentSkin.GUTTER) + UiScale.ui_px(7 if UiScale.mobile_layout else 14)
	)
	var inner := floori(cap.x) - 2 * UiScale.popup_pad() - gutter
	var gap := UiScale.ui_px(8)
	var width := UiScale.ui_px(176)
	var height := maxi(ceili(UiScale.target()), UiScale.ui_px(48))
	for button: Button in _ui._buttons:
		var box := button.get_child(0) as HBoxContainer
		var size := box.get_combined_minimum_size()
		width = maxi(width, ceili(size.x + 2 * box.offset_left))
		height = maxi(height, ceili(size.y + UiScale.ui_px(6)))
	grid.columns = (
		2
		if UiScale.user_factor < 1.5 and 2 * width + gap <= inner and grid.get_child_count() > 1
		else 1
	)
	grid.add_theme_constant_override(&"h_separation", gap)
	card.grid_gap = UiScale.ui_px(2)
	grid.add_theme_constant_override(&"v_separation", card.grid_gap)
	# 超长自定义港名按实际字体和单列余宽折行，不用省略号或缩字。
	if width > inner:
		for button: Button in _ui._buttons:
			var box := button.get_child(0) as HBoxContainer
			var label := box.get_child(0) as Label
			var spare := inner - 2 * box.offset_left - box.get_combined_minimum_size().x
			if spare >= 0:
				continue
			var font := label.get_theme_font(&"font")
			var px := label.get_theme_font_size(&"font_size")
			var room := maxf(1, label.get_combined_minimum_size().x + spare)
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var measured := font.get_multiline_string_size(
				label.text, HORIZONTAL_ALIGNMENT_LEFT, room, px
			)
			height = maxi(height, ceili(measured.y + UiScale.ui_px(8)))
	card.grid_row_height = height
	for button: Button in _ui._buttons:
		button.custom_minimum_size = Vector2(mini(inner, width), height)


func _open(key: String, button: Button) -> void:
	if _ui.active and _stack.depth() == 1 and _stack.top().is_ancestor_of(button):
		button.grab_focus()
		_region = key
		_show(false, 0)


func _back() -> void:
	_stack.pop()
	var card := _stack.top()
	card.show()
	_ui._buttons.assign(card.content_root.get_node("Grid").get_children())
	# 字号变化后父层刚重建，压栈时尚无滚动范围。待共享栈还原后再保证选中行可见。
	card.scroll.ensure_control_visible.call_deferred(_ui._buttons[_groups.keys().find(_region)])


func _pick(option: MenuOption, button: Button) -> void:
	if _ui.active and option.enabled and _stack.top().is_ancestor_of(button):
		_ui.submit(Choice.answer(option.value))


func navigate(event: InputEvent) -> bool:
	if _stack.handle_input(event):
		return true
	var rows := _ui._buttons
	var index := rows.find(_stack.get_viewport().gui_get_focus_owner())
	if index < 0:
		return false
	var card := _stack.top()
	var grid := card.content_root.get_node("Grid") as GridContainer
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		var button := rows[index]
		if not card.scroll.get_global_rect().grow(1).encloses(button.get_global_rect()):
			card.scroll.ensure_control_visible(button)
			return true
		if button.has_meta(&"option"):
			var option: MenuOption = button.get_meta(&"option")
			_pick(option, button)
		else:
			var region: String = _groups.keys()[index]
			_open(region, button)
		return true
	var page := maxi(
		1, floori((card.scroll.size.y + card.grid_gap) / (card.grid_row_height + card.grid_gap))
	)
	var steps: Dictionary[StringName, int] = {
		&"app_left": -1,
		&"app_right": 1,
		&"app_up": -grid.columns,
		&"app_down": grid.columns,
		&"app_page_up": -page * grid.columns,
		&"app_page_down": page * grid.columns
	}
	for key: StringName in steps:
		if GameInputActions.pressed(event, key, true):
			var next := clampi(index + steps[key], 0, rows.size() - 1)
			rows[next].grab_focus()
			card.scroll.ensure_control_visible(rows[next])
			return true
	return false
