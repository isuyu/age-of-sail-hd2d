# 积载分配。调量卡编辑的是本船新总量，提交与退出仍经 ShipCargoAllocateFlow。
class_name FleetCargoBoard
extends FleetPanelShell.Board

const STEPS: Array[int] = [-10, -1, 1, 10]
var _spec: CargoBoardSpec
var _cards: Array[Button] = []
var _load_all: Button
var _preview_bar: BoxContainer
var _balance: Label
var _frozen := false
var _resume := false
var _discard: ConfirmCardSpec
var _tabs: ScrollContainer
var _ship_band: HBoxContainer
var _selector: ShipSelector


func spec() -> CargoBoardSpec:
	return _spec


func cards() -> Array[Button]:
	return _cards


func load_all_button() -> Button:
	return _load_all


func focus_row() -> int:
	return _focus


func step_box() -> LineEdit:
	return _field.get_line_edit() if stack.depth() > 1 and is_instance_valid(_field) else null


func _ships() -> Array:
	return _spec.board.get("ships", [])


func _ship_data() -> Dictionary:
	return _ships()[_spec.ship] if _spec.ship >= 0 and _spec.ship < _ships().size() else {}


func _rows_data() -> Array:
	return _ship_data().get("rows", [])


func _ship_name(index: int) -> String:
	return host.label(_spec.ship_names[index]) if index < _spec.ship_names.size() else ""


func _item_name(index: int) -> String:
	return host.label(_spec.item_names[index]) if index < _spec.item_names.size() else ""


func present(menu: MenuSpec) -> bool:
	if HdMenuLayout.art == null or not menu is CargoBoardSpec:
		return false
	var next := menu as CargoBoardSpec
	var keep := (
		_resume
		and _spec != null
		and next.ship_uid() == _spec.ship_uid()
		and next.ship == _spec.ship
	)
	_spec = next
	_frozen = false
	_discard = null
	_resume = false
	if not keep:
		_focus = 0
	else:
		overview.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
		overview.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	_show(_spec.section)
	_refresh(host.label(TextRef.ui("fleet.cargo.title")), menu.cancellable, keep)
	return true


func _has_pool_cargo() -> bool:
	for item: Dictionary in _spec.board.get("pool", []):
		if item.get("amount", 0) > 0:
			return true
	return false


func lingers(choice: Choice) -> bool:
	HdNumberGhost.release_port(host)
	if _frozen:
		_resume = (
			(choice.cancelled or choice.value != 1)
			if _has_pool_cargo()
			else (not choice.cancelled and choice.value == 0)
		)
		_frozen = false
		return false
	_resume = CargoBoardSpec.command(choice) != CargoBoardSpec.Command.TAB
	if choice.cancelled:
		_frozen = true
		overview.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		overview.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	return true


func keeps_for(kind: StringName) -> bool:
	if _frozen and kind == &"confirm":
		_show_discard.call_deferred()
		return true
	return false


## 主机先把确认题交给通用确认屏。仅在本次余货确认时接回原题，保留原是/否作答与禁用守卫。
func _show_discard() -> void:
	if not visible or not _frozen or not host.active or not host.confirm_card.visible:
		return
	var question := host.confirm_card.spec()
	var ask := question.ask
	if (
		ask == null
		or ask.id != &"ui:shipyard.confirm"
		or ask.args.is_empty()
		or ask.args[0] != 0xd3
	):
		return
	host.confirm_card.hide()
	_discard = question
	_discard_card()


func _discard_card() -> void:
	var card := _decision(_zh("确认丢弃暂存余货", "確認丟棄暫存餘貨"), _discard.cancellable)
	card.name = "Discard"
	var losses := GridContainer.new()
	losses.columns = 2
	losses.add_theme_constant_override(&"h_separation", UiScale.ui_px(12))
	losses.add_theme_constant_override(&"v_separation", UiScale.ui_px(3))
	card.content_root.add_child(losses)
	for i: int in _rows_data().size():
		var data: Dictionary = _rows_data()[i]
		var amount: int = data.get("pending", 0)
		if amount <= 0:
			continue
		var key := (
			"shipyard.cargo.discard_row_supply"
			if data.get("kind") in [&"water", &"food"]
			else "shipyard.cargo.discard_row"
		)
		var text := host.label(TextRef.ui(key, [_spec.item_names[i], amount])).strip_edges()
		_line(losses, "Loss%d" % i, text, 16, true, true)
	var no := _action(
		card,
		"No",
		host.label(TextRef.ui("common.no")),
		host.submit.bind(Choice.answer(0)),
		&"ivory"
	)
	var yes := _action(
		card, "Yes", _zh("确认丢弃", "確認丟棄"), host.submit.bind(Choice.answer(1)), &"danger"
	)
	yes.disabled = _discard.yes_blocked
	card.initial_focus = no
	stack.push(card, host.cancel)


func _rebuild() -> void:
	if not _frozen:
		if is_instance_valid(_selector) and _selector.opened():
			stack.pop()
		super._rebuild()
		return
	_show_hints()
	_refresh(overview.heading.text, overview.cancellable, true)
	overview.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	overview.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	if _discard != null:
		_discard_card()


func _fill() -> void:
	overview.scroll.name = "RowScroll"
	_ship_tabs()
	var head := _box(overview.band, false, 0)
	head.custom_minimum_size.y = UiScale.ui_px(23 if UiScale.is_compact() else 32)
	_cells(head, -1, {})
	var bar := overview.scroll.get_v_scroll_bar()
	var align := func() -> void:
		if is_instance_valid(head):
			(head.get_child(-1) as Control).custom_minimum_size.x = (
				UiScale.ui_px(24 + ParchmentSkin.GUTTER) + (bar.size.x if bar.visible else 0.0)
			)
	head.resized.connect(align)
	bar.visibility_changed.connect(align)
	head.tree_exiting.connect(bar.visibility_changed.disconnect.bind(align), CONNECT_ONE_SHOT)
	for i: int in _rows_data().size():
		var data: Dictionary = _rows_data()[i]
		var key := StringName("%s/%s" % [data.get("kind"), data.get("goods_id")])
		var row := _list_row(key, 44 if UiScale.is_compact() else 48)
		row.offset_left = 0
		row.offset_right = 0
		row.add_theme_constant_override(&"separation", 0)
		_cells(row, i, data)
	_status(overview.footer_bar, 0)
	_load_all = _action(
		overview, "LoadAll", host.label(TextRef.ui("fleet.cargo.load_all")), _on_load_all, &"ivory"
	)
	_load_all.disabled = not _has_pool_cargo()


func _ship_tabs() -> void:
	_cards.clear()
	if is_instance_valid(_ship_band) and _ship_band.get_parent() != null:
		_ship_band.get_parent().remove_child(_ship_band)
		_ship_band.queue_free()
	_ship_band = HBoxContainer.new()
	_ship_band.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ship_band.add_theme_constant_override(&"separation", UiScale.ui_px(4))
	_tabs = ScrollContainer.new()
	_tabs.name = "Ships"
	_tabs.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_tabs.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.follow_focus = true
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	_ship_band.add_child(_tabs)
	overview.header_padding = 3 if UiScale.is_compact() else 0
	if UiScale.is_compact():
		var header := overview._header.get_child(0) as HBoxContainer
		overview.heading.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		overview.heading.custom_minimum_size.x = UiScale.ui_px(80)
		header.add_child(_ship_band)
		header.move_child(_ship_band, 1)
	else:
		overview.heading.custom_minimum_size.x = 0
		overview.heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		overview.band.add_child(_ship_band)
	var strip := _box(_tabs, false, 4) as HBoxContainer
	for i: int in _ships().size():
		var data: Dictionary = _ships()[i]
		var tab := Button.new()
		tab.name = "Ship%d" % i
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.custom_minimum_size = Vector2(
			UiScale.ui_px(120 if UiScale.is_compact() else 138),
			maxf(UiScale.target(), UiScale.ui_px(44))
		)
		tab.mouse_filter = Control.MOUSE_FILTER_PASS
		tab.pressed.connect(_tab.bind(i))
		HdWidgets.dress_action(
			tab, _art, &"wood" if i == _spec.ship else &"ivory", ParchmentSkin.type_px(15)
		)
		strip.add_child(tab)
		_cards.append(tab)
		var column := _box(tab, true, 1)
		column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		column.offset_left = UiScale.ui_px(8)
		column.offset_right = -column.offset_left
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		var title := _line(column, "ShipName", _ship_name(i), 15, true, true)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if i == _spec.ship:
			title.add_theme_color_override(&"font_color", ParchmentSkin.CREAM)
		var used: int = data.get("used", 0)
		var capacity: int = data.get("capacity", 0)
		var bar := FleetPanelShell.bar(
			used,
			capacity,
			Vector2(UiScale.ui_px(90 if UiScale.is_compact() else 100), UiScale.ui_px(7))
		)
		bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		column.add_child(bar)
	_selector = null
	_ship_band.resized.connect(_fit_tabs)
	_tabs.resized.connect(_fit_tabs)


func _fit_tabs() -> void:
	if _cards.is_empty() or _ship_band.size.x <= 0:
		return
	var gap := UiScale.ui_px(4)
	var pitch := UiScale.ui_px(108 if UiScale.is_compact() else 138) + gap
	var overflow := _cards.size() * pitch > _ship_band.size.x + gap
	if overflow and _selector == null:
		var rows: Array[Dictionary] = []
		for i: int in _ships().size():
			var ship: Dictionary = _ships()[i]
			var detail := (
				host.label(TextRef.ui("harbor.table.space")) + " %d/%d" % [ship.used, ship.capacity]
			)
			rows.append(
				{"title": _ship_name(i), "detail": detail, "available": ship.used < ship.capacity}
			)
		_selector = ShipSelector.new(host, stack, rows, _spec.ship)
		_selector.chosen.connect(_tab)
		_ship_band.add_child(_selector)
	if _selector != null:
		_selector.visible = overflow
	_tabs.visible = not overflow
	if not overflow:
		var count := maxi(1, floori((_ship_band.size.x + gap) / pitch))
		for tab: Button in _cards:
			tab.custom_minimum_size.x = floorf((_ship_band.size.x + gap) / count) - gap


func _cells(box: BoxContainer, index: int, data: Dictionary) -> void:
	var heading := index < 0
	var goods := _box(box, false, 6)
	goods.size_flags_stretch_ratio = 1.5
	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(UiScale.ui_px(48), 0 if heading else UiScale.ui_px(32))
	goods.add_child(icon)
	if not heading:
		var kind: StringName = data.get("kind", &"goods")
		var id: int = data.get("goods_id", -1)
		icon.texture = (
			UiSkinHd.goods_icon(_art, id)
			if kind == &"goods"
			else UiSkinHd.texture(_art, "parchment.loss." + str(kind))
		)
	var title := host.label(TextRef.ui("fleet.cargo.goods")) if heading else _item_name(index)
	_line(goods, "Goods", title, 15 if heading else 16, true, true)
	var pending := _zh("暂存池", "暫存池") if heading else str(data.get("pending", 0))
	var loaded := _zh("本船已装", "本船已裝") if heading else str(data.get("amount", 0))
	for text: String in [pending, loaded]:
		var label := _line(box, "Number", text, 15 if heading else 17, not heading, true)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var margin := Control.new()
		margin.custom_minimum_size.x = UiScale.ui_px(24)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(margin)


func _status(parent: Control, change: int) -> void:
	var used: int = _ship_data().get("used", 0)
	var capacity: int = _ship_data().get("capacity", 0)
	var column := _box(parent, true, 1)
	var title := _zh("本船舱位", "本船艙位") if parent == overview.footer_bar else _ship_name(_spec.ship)
	_line(column, "Used", "%s  %d / %d" % [title, used + change, capacity], 15, true, true)
	column.add_child(
		FleetPanelShell.bar(
			used + change,
			capacity,
			Vector2(UiScale.ui_px(140 if UiScale.is_compact() else 200), UiScale.ui_px(8))
		)
	)


func _active() -> bool:
	return visible and host.active and not _frozen and host.menu_id == _spec.id


func _pick(index: int) -> void:
	if not _active() or stack.depth() != 1 or index < 0 or index >= _rows.size():
		return
	_set_focus(index)
	var data: Dictionary = _rows_data()[index]
	_value = data.get("amount", 0)
	_detail()


func _detail() -> void:
	var data: Dictionary = _rows_data()[_focus]
	var card := _decision(_zh("搬运 · ", "搬運 · ") + _item_name(_focus))
	var limit: int = data.get("limit", -1)
	var band := _box(card.content_root) if UiScale.is_compact() else card.content_root
	_balance = _line(band, "Balance", "", 15, true, true)
	_balance.size_flags_stretch_ratio = 2.1
	_balance.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_bar = _box(card.footer_bar)
	_controls(card, 0, maxi(0, limit), STEPS, [_zh("装满", "裝滿"), "卸空"], band)
	shell._done.disabled = limit < 0
	if limit < 0:
		_balance.text = _zh("本船货物种类已满", "本船貨物種類已滿")
	stack.push(card, _close_amount)


func _close_amount() -> void:
	stack.pop()
	shell._done = overview.footer_bar.get_node("Done") as Button


func _preview() -> void:
	var data: Dictionary = _rows_data()[_focus]
	var current: int = data.get("amount", 0)
	var pending: int = data.get("pending", 0)
	var diff := _value - current
	_balance.text = (
		_zh("← 卸回暂存  %d　　　本船已装  %d →", "← 卸回暫存  %d　　　本船已裝  %d →") % [pending - diff, _value]
	)
	_clear(_preview_bar)
	_status(_preview_bar, diff)


func _submit() -> void:
	if _active() and not shell._done.disabled:
		host.submit(CargoBoardSpec.set_amount(_focus, _value))


func _tab(index: int) -> void:
	if (
		_active()
		and stack.depth() == 1
		and index >= 0
		and index < _cards.size()
		and index != _spec.ship
	):
		host.submit(CargoBoardSpec.tab(index))


func _on_load_all() -> void:
	if _active() and stack.depth() == 1:
		host.submit(CargoBoardSpec.load_all())


func handle_input(event: InputEvent) -> bool:
	if _frozen:
		return _discard_input(event)
	if not _active():
		return false
	if (
		_selector != null
		and (stack.depth() == 1 or _selector.opened())
		and _selector.handle_input(event)
	):
		return true
	if stack.depth() == 1:
		for action: StringName in [&"app_page_up", &"app_page_down"]:
			if GameInputActions.pressed(event, action):
				_tab(_spec.ship + (-1 if action == &"app_page_up" else 1))
				return true
	return super.handle_input(event)


func _discard_input(event: InputEvent) -> bool:
	if _discard == null or not host.active:
		return false
	if stack.handle_input(event):
		return true
	for action: StringName in [&"app_left", &"app_right"]:
		if GameInputActions.pressed(event, action):
			var key := "No" if action == &"app_left" else "Yes"
			(stack.top().footer_bar.get_node(key) as Button).grab_focus()
			return true
	return false
