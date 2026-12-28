# 名单与选择菜单（12-12 审查稿 09、10、16～20、26）。只接指定菜单，选项值及禁用、取消仍归流程。
class_name HdChoiceView
extends UiScreen

## 协调器按当前会话查人物；候选序号、战斗单位号不能当成人物或船只编号。
var person_for: Callable
var wheel: LodgeRestWheelView
var _menu: MenuSpec
var _style: HdChoiceRows
var _panel: PanelContainer
var _rows: Array[Button] = []
var _back: Button
var _focus: int = -1
var _scroll: FrameScrollController
var _hints: HdKeyHints
var _side_by_side: bool
var _pending: Button
var _shade: ColorRect
var _plates: Hd2dSeaPortLabels


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_shade = ColorRect.new()
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.color = Color(0, 0, 0, 0.45)
	add_child(_shade)
	visibility_changed.connect(_sync_plates)
	_hints = HdKeyHints.new()
	_hints.follows_input = true
	_hints.drawn_caps = true
	_hints.steady = true
	add_child(_hints)
	_hints.visibility_changed.connect(_hints_changed, CONNECT_DEFERRED)
	UiScale.listen(relabel)
	hide()


func present(menu: MenuSpec) -> bool:
	var table: bool = menu.id in [&"pub.blackjack.action", &"pub.dice.hold"]
	if (
		(UiScale.is_compact() or (UiScale.is_tablet() and table))
		and FacilityChrome.root_like(menu.id, host.facility_view.facility)
	):
		# 根菜单仍交宿主创建、作答和拍快照。等图标与“离开”就位后才分列。
		if not host._list.sort_children.is_connected(_facility_rows):
			host._list.sort_children.connect(_facility_rows, CONNECT_DEFERRED)
	if (
		(menu.id != &"lodge.rest_until" and not HdChoiceRows.accepts(menu))
		or not HdWidgets.has_cut(HdMenuLayout.art, "parchment.panel")
	):
		return false
	_menu = menu
	_focus = -1
	for index: int in menu.options.size():
		var option: MenuOption = menu.options[index]
		if (
			option.enabled
			and (_focus < 0 or (menu.initial_focus >= 0 and menu.initial_focus == option.value))
		):
			_focus = index
	show()
	relabel()
	return true


func _sync_plates() -> void:
	if not is_visible_in_tree():
		if is_instance_valid(_plates):
			_plates.show()
		_plates = null
		return
	if (
		host == null
		or host.navigation == null
		or not is_instance_valid(host.navigation.coordinator)
	):
		return
	var sea := host.navigation.coordinator.view as Hd2dSeaView
	if sea != null and is_instance_valid(sea.port_labels) and sea.port_labels.visible:
		_plates = sea.port_labels
		_plates.hide()


func owns_hints() -> bool:
	return true


func covers_dialogue() -> bool:
	return (
		_menu != null
		and (
			_menu.id in [HdChoiceRows.EQUIP, &"lodge.rest_until"] or _menu.id in HdChoiceRows.FLAGS
		)
	)


func hides_dialogue() -> bool:
	return covers_dialogue()


func current() -> int:
	return _focus


func rows() -> Array[Button]:
	return _rows


func back_button() -> Button:
	return _back


func relabel() -> void:
	if not visible or _menu == null:
		return
	if is_instance_valid(_panel):
		remove_child(_panel)
		_panel.queue_free()
	_rows.clear()
	_back = null
	_pending = null
	_scroll = null
	var safe: Rect2 = DisplayLayout.control_safe_rect(get_viewport_rect().size)
	wheel = null
	_shade.visible = (
		_menu.id != &"lodge.rest_until"
		and _menu.id != HdChoiceRows.EQUIP
		and _menu.id not in HdChoiceRows.FLAGS
	)
	if _menu.id == &"lodge.rest_until":
		_hints.clear()
		wheel = LodgeRestWheelView.new()
		_panel = wheel
		add_child(wheel)
		wheel.build(host, _menu, safe, _focus)
		wheel.selected.connect(_select_hour)
		_back = wheel.back
		return
	_style = HdChoiceRows.new(host, _menu, person_for, safe)
	var k: float = _style.k
	_side_by_side = _style.short_answers()
	_show_hints(safe)
	HdNumberGhost.release(host)
	_panel = PanelContainer.new()
	var paper := ParchmentSkin.panel(_style.art, k)
	paper.set_content_margin_all(UiScale.ui_px(10 if UiScale.is_compact() else 20))
	_panel.add_theme_stylebox_override(&"panel", paper)
	_panel.name = "ChoicePanel"
	add_child(_panel)
	_panel.custom_minimum_size.x = _style.width
	var body: VBoxContainer = VBoxContainer.new()
	body.add_theme_constant_override(&"separation", UiScale.ui_px(4 if UiScale.is_compact() else 8))
	_panel.add_child(body)
	var header := _style.heading(body)
	var main := HBoxContainer.new()
	main.add_theme_constant_override(&"separation", UiScale.ui_px(8))
	body.add_child(main)
	_style.preview(main)
	if _side_by_side:
		main.alignment = BoxContainer.ALIGNMENT_CENTER
		for option: MenuOption in _menu.options:
			var button := Button.new()
			main.add_child(button)
			button.text = host.label(option.label)
			var initial := _rows.size() == _focus
			HdWidgets.dress_action(
				button, _style.art, &"brass" if initial else &"ivory", ParchmentSkin.type_px(16)
			)
			var h := maxi(UiScale.ui_px(44), ceili(UiScale.target()))
			button.custom_minimum_size = Vector2(
				ParchmentSkin.action_width(button, h, Vector2(2.6, 3.6)), h
			)
			_wire(button, option)
	else:
		_build_list(main)
	if _menu.cancellable:
		_back = Button.new()
		header.add_child(_back)
		_back.text = host.label(TextRef.ui("common.back"))
		HdWidgets.dress_close(_back, _style.art)
		_back.theme_type_variation = &"HdFramedButton"
		_back.pressed.connect(host.cancel)
		_back.focus_entered.connect(_highlight.bind(_rows.size()))
		if _scroll != null:
			_scroll.footer = _back
		else:
			MenuFocus.follow_pointer(_back, _active)
	_place(safe)
	_place.call_deferred(safe)
	move_child(_hints, -1)
	if _focus < 0:
		_focus = _rows.size() if _back != null else 0
	if host.active:
		_focus_button()
	else:
		_highlight(_focus)


func _build_list(main: HBoxContainer) -> void:
	var right: VBoxContainer = VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override(&"separation", 0)
	main.add_child(right)
	_style.table_header(right)
	var viewport: ScrollContainer = ScrollContainer.new()
	viewport.name = "Choices"
	viewport.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	right.add_child(viewport)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override(
		&"separation", UiScale.ui_px(2 if UiScale.is_compact() else 4)
	)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	viewport.add_child(column)
	for option: MenuOption in _menu.options:
		var row: HdListRow = _style.make_row(option)
		column.add_child(row)
		_wire(row, option)
	if _menu.id in GameUi.PREFERENCE_MENUS:
		var extra: MenuOption = MenuOption.make(-1, TextRef.ui("preferences.menu_entry"))
		var settings: HdListRow = _style.make_row(extra)
		column.add_child(settings)
		host._settings_button = settings
		_wire(settings, extra)
	_scroll = HdPickList.PageScroll.new()
	_scroll.use_bar_only = true
	_panel.add_child(_scroll)
	_scroll.bind(viewport, column, _panel, _style.art, _active)
	_scroll.layout(UiScale.factor)
	HdPickList.dress_scroll(viewport, column, _style.art, false)
	var head := right.get_node_or_null(^"TableHead") as MarginContainer
	if head != null:
		var bar := viewport.get_v_scroll_bar()
		var align := func() -> void:
			var reserve := (
				ceili(bar.get_combined_minimum_size().x) + UiScale.ui_px(8) if bar.visible else 0
			)
			head.add_theme_constant_override(&"margin_right", reserve + UiScale.ui_px(8))
		bar.visibility_changed.connect(align)
		align.call()


func _wire(button: Button, option: MenuOption) -> void:
	if UiScale.is_compact():
		button.custom_minimum_size = button.custom_minimum_size.max(Vector2.ONE * UiScale.target())
	if _side_by_side:
		MenuFocus.follow_pointer(button, _active)
	button.disabled = not option.enabled
	DisabledHint.watch(button, option, host)
	button.focus_entered.connect(_highlight.bind(_rows.size()))
	button.pressed.connect(_answer.bind(button))
	_rows.append(button)


func _active() -> bool:
	return visible and host.active and host.menu_id == _menu.id


func _hints_changed() -> void:
	if wheel != null or not UiScale.mobile_layout or not visible or not is_instance_valid(_panel):
		return
	_place(DisplayLayout.control_safe_rect(get_viewport_rect().size))
	if _scroll != null and _focus >= 0 and _focus < _rows.size():
		_scroll.reveal_later(_rows[_focus])


func _place(safe: Rect2) -> void:
	if not visible or wheel != null or not is_instance_valid(_panel):
		return
	var side := (
		host.facility_view.visible
		and (_menu.id == HdChoiceRows.EQUIP or _menu.id in HdChoiceRows.FLAGS)
	)
	var region := HdPickList.work_area(host) if side else safe
	if not side and _hints.visible:
		region.end.y = minf(region.end.y, _hints.position.y - UiScale.ui_px(8))
	if _scroll != null:
		var right := _scroll.scroll.get_parent() as Control
		var main := right.get_parent() as Control
		var extra := main.get_combined_minimum_size().y - right.get_combined_minimum_size().y
		var height: float = (
			region.size.y if side else UiScale.decision_height(region.size.y, region.size.y)
		)
		var available := (
			height
			- _panel.get_combined_minimum_size().y
			+ extra
			+ _scroll.scroll.custom_minimum_size.y
		)
		_scroll.scroll.custom_minimum_size.y = HdPickList.whole_rows(_scroll.column, available)
	_panel.reset_size()
	var rect := Rect2(region.get_center() - _panel.size * 0.5, _panel.size)
	if side:
		rect.position = region.position
	elif HdMenuLayout.bottom_align and _style.roster():
		rect = HdSubPanel.beside_sub(host, rect, region)
	_panel.position = rect.position.round()


func _show_hints(safe: Rect2) -> void:
	var select: String = host.label(TextRef.ui("hud.hint.select"))
	var confirm: String = host.label(TextRef.ui("hud.hint.confirm"))
	var back: String = host.label(TextRef.ui("common.back"))
	var axis: String = "←→" if _side_by_side else "↑↓"
	var sets: Dictionary[StringName, Array] = {
		&"mouse": [["mouse_left", host.label(TextRef.ui("hud.hint.left_click")), confirm]],
		&"keyboard": [["", axis, select], ["enter", "Enter", confirm]],
		&"controller": [["", axis, select], ["a", "A", confirm]],
	}
	if _menu.cancellable:
		sets[&"mouse"].append(
			["mouse_right", host.label(TextRef.ui("preferences.hint.right_click")), back]
		)
		sets[&"keyboard"].append(["esc", "Esc", back])
		sets[&"controller"].append(["b", "B", back])
	_hints.set_art(_style.art)
	_hints.show_hints(sets)
	_hints.fit(safe, _style.k)
	HdPickList.dress_hints(_hints, _style.art)
	if HdKeyHints.last_device == &"touch":
		_hints.hide()


func _focus_button() -> void:
	if _focus == _rows.size() and _back != null:
		_back.grab_focus()
	elif _focus >= 0 and _focus < _rows.size():
		_rows[_focus].grab_focus()
		if _scroll != null:
			_scroll.reveal_later(_rows[_focus])


func _highlight(index: int) -> void:
	if _focus != index and _active():
		host.ui_sound.emit(&"cursor")
	_focus = index
	for i: int in _rows.size():
		var row: HdListRow = _rows[i] as HdListRow
		if row != null:
			row.selected = i == index
			HdWidgets.dress_row(row, _style.art, row.selected)


func _step(delta: int) -> void:
	var count: int = _rows.size() + int(_back != null)
	for offset: int in range(1, count + 1):
		var index: int = posmod(_focus + delta * offset, count)
		if (
			index == _rows.size()
			or not _rows[index].disabled
			or _rows[index].has_meta(&"lock_hint")
		):
			if index == _rows.size():
				_back.grab_focus()
			else:
				_rows[index].grab_focus()
			return


func handle_input(event: InputEvent) -> bool:
	if not _active() or event is InputEventMouse:
		return false
	if wheel != null:
		return wheel.handle_input(event)
	if _scroll != null and _scroll.use_bar_only and _scroll.page_key(event):
		return true
	if GameInputActions.pressed(event, &"app_confirm"):
		if _focus >= 0 and _focus < _rows.size():
			_confirm(_rows[_focus])
		elif _back != null:
			host.cancel()
		return true
	for key: StringName in [&"app_up", &"app_down", &"app_left", &"app_right"]:
		if GameInputActions.pressed(event, key, true):
			var delta: int = -1 if key in [&"app_left", &"app_up"] else 1
			_step(delta)
			return true
	return false


func _confirm(button: Button) -> void:
	if button.disabled:
		DisabledHint.refuse(button)
		return
	if _scroll != null and not _whole(button):
		if _pending != null:
			return
		_pending = button
		_scroll.reveal_later(button)
		await get_tree().process_frame
		await get_tree().process_frame
		if not is_instance_valid(button) or _pending != button:
			return
		_pending = null
		if not button.has_focus() or not _whole(button):
			return
	_answer(button)


func _whole(button: Button) -> bool:
	return (
		button.modulate.a > 0
		and _scroll.scroll.get_global_rect().grow(0.1).encloses(button.get_global_rect())
	)


func _answer(button: Button) -> void:
	if not _active() or button.disabled or not _rows.has(button):
		return
	if button == host._settings_button:
		host.preferences_requested.emit()
		return
	var option: MenuOption = button.get_meta(&"option")
	host.submit(Choice.answer(option.value))


func _facility_rows() -> void:
	if not host.active or not host._panel.visible:
		return
	if not host.facility_view.visible or not FacilityChrome.is_root(host) or host._kind != &"menu":
		return
	var table: bool = host.menu_id in [&"pub.blackjack.action", &"pub.dice.hold"]
	var safe: Rect2 = DisplayLayout.control_safe_rect(get_viewport_rect().size)
	var blackjack: bool = host.menu_id == &"pub.blackjack.action"
	if not UiScale.is_compact() and not (blackjack and UiScale.is_tablet()):
		if table and UiScale.is_tablet():
			host._panel.position = host.facility_view.gamble.place_commands(safe, host._panel.size)
		return
	var k: float = host.facility_view.layout_scale() / 1.5
	var paired: bool = host._buttons.size() >= 4 or blackjack
	if paired:
		HdChoiceRows.pair_commands(host, k)
	for button: Button in host._buttons:
		button.custom_minimum_size.y = UiScale.target()
		if blackjack:
			button.custom_minimum_size = UiScale.pill_minimum()
	if is_instance_valid(host._facility_back):
		host._facility_back.custom_minimum_size.y = UiScale.target()
		if blackjack:
			host._facility_back.custom_minimum_size = UiScale.pill_minimum()
	var panel: PanelContainer = host._panel
	var room: float = safe.size.y * 0.78
	var content: float = host._list.get_combined_minimum_size().y
	var chrome: float = HdMenuLayout.fit_height(host) - content
	if content + chrome > room:
		content = HdPickList.whole_rows(
			host._list, maxf(UiScale.target(), room - chrome - 2 * UiScale.target())
		)
	host._scroll.custom_minimum_size.y = content
	var width: float = (744 if paired else 456) * k
	if table:
		width = minf(width, safe.size.x * 0.32)
	panel.size = Vector2(width, ceilf(content + chrome))
	panel.position = (
		(safe.position + Vector2(safe.size.x * 0.06, (safe.size.y - panel.size.y) * 0.5)).round()
	)
	if host.facility_view.facility == &"bank":
		var ledger := BankLedger.find(host.facility_view)
		if is_instance_valid(ledger) and ledger.visible:
			# 紧凑根菜单改为两列后，账本不能再沿用单列菜单的设计坐标。
			var gap := UiScale.ui_px(8)
			var bust := host.facility_view.clerk.get_global_rect()
			var right := bust.position.x + bust.size.x * 0.14 - gap
			var left := panel.get_global_rect().end.x + gap
			ledger.size.x = clampf(right - left, 0, BankLedger.RECT.size.x * k)
			ledger.global_position.x = left
	if blackjack:
		panel.position = host.facility_view.gamble.place_commands(safe, panel.size)
	host._refresh_whole_rows.call_deferred()


func _select_hour(hour: int) -> void:
	_focus = hour
