# 验收：ACC-X-DEVICE、ACC-M06-TRADE
# 真数据满包。保留原始槽位、两步回答和商店行号，展示按物品编号合并。
extends HdReleaseTest

const Fixture = preload("res://tests/support/full_item_bag.gd")
const CONFIGS := [
	[Vector2i(1920, 1080), 1.0, 100, Rect2i(0, 0, 1920, 1080), 20],
	[Vector2i(1920, 1080), 1.0, 150, Rect2i(0, 0, 1920, 1080), 20],
	[Vector2i(3040, 1904), 2.75, 100, Rect2i(0, 0, 3040, 1904), 20],
	[Vector2i(2532, 1170), 3.0, 100, Rect2i(141, 0, 2250, 1110), 15],
	[Vector2i(2520, 1080), 3.0, 100, Rect2i(90, 0, 2340, 1020), 15],
	[Vector2i(1280, 720), 2.25, 150, Rect2i(0, 0, 1280, 648), 12],
]
var _saved: Array
var _host: GameUi
var _view: ItemBagView
var _session: GameSession
var _ctx: FlowContext
var _choices: Array[int] = []


func before_each() -> void:
	await super.before_each()
	_saved = [
		UiScale.touch_probe,
		UiScale.mobile_layout,
		UiScale.form_override,
		HdMenuLayout.art,
		HdMenuLayout.anchor,
		HdMenuLayout.bottom_align,
		HdMenuLayout.hide_back,
		HdKeyHints.last_device
	]
	var directory := OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("真实随身物需 NEWKOUKAI2_DATA")
		return
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
	UiScale.form_override = -1
	HdMenuLayout.art = ArtResolver.new()
	HdMenuLayout.anchor = Rect2(1200, 128, 360, 800)
	HdMenuLayout.bottom_align = true
	HdMenuLayout.hide_back = false
	_host = GameUi.new()
	add_child_autofree(_host)
	_host.text_service = TextService.load_from(directory.path_join("text"))
	var data := GameData.load_from(directory)
	assert_not_null(data)
	if data == null:
		return
	_session = GameSession.new(data, GameInteraction.new(_host, null), EventBus.new())
	_session.adopt(GameState.new_game(data, 2))
	var hero: int = data.selectable_heroes()[2]["id"]
	_ctx = _session.ctx
	_ctx.state.player.hero_id = hero
	_ctx.state.meta.hero = hero
	NewGameFlow.commit(_session)
	_ctx.state.world.current_port_id = 0
	Fixture.fill(_session)
	var co := GameUiCoordinator.new()
	co.session = _session
	_host.navigation.coordinator = co
	add_child_autofree(co)
	_view = _host.item_bag
	_choices.clear()
	await _size(CONFIGS[0])


func after_each() -> void:
	if is_instance_valid(_host) and _host.active:
		_host.release_for_quit()
	DisplayLayout.reset_safe_area_source()
	UiScale.touch_probe = _saved[0]
	UiScale.mobile_layout = _saved[1]
	UiScale.form_override = _saved[2]
	HdMenuLayout.art = _saved[3]
	HdMenuLayout.anchor = _saved[4]
	HdMenuLayout.bottom_align = _saved[5]
	HdMenuLayout.hide_back = _saved[6]
	HdKeyHints.last_device = _saved[7]
	await super.after_each()


func _size(config: Array) -> void:
	var pixels: Vector2i = config[0]
	var safe: Rect2i = config[3]
	var density: float = config[1]
	var percent: int = config[2]
	UiScale.mobile_layout = density > 1
	HdKeyHints.last_device = &"touch" if UiScale.mobile_layout else &"mouse"
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [safe, pixels, UiScale.mobile_layout]
	)
	await use_size(pixels)
	UiScale.configure(density, percent, Vector2(pixels))
	UiScale.announce()


func _open(sea: bool = false) -> void:
	HdMenuLayout.bottom_align = not sea
	HdMenuLayout.hide_back = sea
	_ctx.state.world.current_port_id = -1 if sea else 0
	_host.choose(ItemUseFlow.picker(_ctx))
	await wait_process_frames(5)


func _capacity() -> String:
	return (_view._panel.get_node(^"Capacity") as Label).text


func _visible_ids() -> Array[int]:
	var ids: Array[int] = []
	var clip := _view._clip.get_global_rect()
	for i: int in _view._cards.size():
		var card := _view._cards[i]
		if clip.intersects(card.get_global_rect()):
			assert_true(clip.encloses(card.get_global_rect()), str(screen))
			assert_gt(card.get_parent_control().modulate.a, 0.0)
			var slot: int = _view._groups[i][0]
			ids.append(_view._meta(slot).item_id)
	return ids


func _spacing(card: Button) -> void:
	var icon := (card.get_node(^"ItemIcon") as Control).get_rect()
	var qty := card.get_node(^"Quantity") as Label
	assert_false(card.has_node(^"CaptionStrip"))
	assert_false(card.has_node(^"Caption"))
	assert_almost_eq(card.size.x / card.size.y, 1.0, 0.05)
	assert_almost_eq(icon.size.x / card.size.x, 0.76, 0.01)
	assert_almost_eq(icon.size.y / card.size.y, 0.76, 0.01)
	var area := Rect2(Vector2.ZERO, card.size)
	assert_true(area.encloses(icon))
	assert_true(area.encloses(qty.get_rect()))
	assert_false(TextFit.overflows(qty))
	assert_gt(qty.get_rect().get_center().x, area.get_center().x)
	assert_gt(qty.get_rect().get_center().y, area.get_center().y)
	var badge := card.get_node_or_null(^"EquippedLabel") as Control
	if badge != null:
		assert_true(area.encloses(badge.get_rect()))
		assert_false(badge.get_rect().intersects(qty.get_rect()))


func _geometry(count: int) -> void:
	assert_true(_view.visible)
	assert_eq(_visible_ids().size(), count, str(screen))
	assert_true(_view._clip.get_v_scroll_bar().visible)
	var last := _view._cards[_view._columns - 1]
	var bar := _view._clip.get_v_scroll_bar()
	assert_eq(UiGeometry.pair_errors(last, bar, &"gutter"), PackedStringArray(), str(screen))
	assert_almost_eq(
		bar.global_position.x - last.get_global_rect().end.x, 8.0 * UiScale.ui_unit(), 1.0
	)
	assert_eq(
		UiGeometry.violations(_view._back, &"square", get_viewport().get_visible_rect()),
		PackedStringArray()
	)
	assert_string_contains(_capacity(), "200 / 200")
	var paper := _view._panel.get_global_rect()
	var detail := _view._buttons.get_parent_control().get_global_rect()
	assert_true(paper.encloses(detail))
	assert_false(_view._clip.get_global_rect().intersects(detail))
	assert_gte(_view._body.get_parent_control().size.y, float(_view._body.get_line_height()))
	var hits: Array[Rect2] = []
	for child: Button in _view.find_children("*", "Button", true, false):
		if not child.visible:
			continue
		if not (child.name.begins_with("Tab") or child.name in [&"Select", &"Back"]):
			continue
		var hit := child.get_global_rect()
		if child.name.begins_with("Tab"):
			var rail := _view._panel.get_node(^"Bookmarks") as ScrollContainer
			assert_true(paper.grow(1).encloses(rail.get_global_rect()))
			assert_gte(hit.position.x, rail.global_position.x - 1)
			assert_lte(hit.end.x, rail.get_global_rect().end.x + 1)
			if child.name == &"Tab0":
				assert_true(rail.get_global_rect().grow(1).encloses(hit))
		else:
			assert_true(paper.grow(1).encloses(hit), str(hit))
		assert_gte(minf(hit.size.x, hit.size.y), 48.0 * UiScale.device_factor)
		for other: Rect2 in hits:
			assert_false(hit.grow(-0.1).intersects(other))
		hits.append(hit)
	for i: int in count:
		var card := _view._cards[i]
		_spacing(card)
		var rect := card.get_global_rect()
		assert_gte(minf(rect.size.x, rect.size.y), 48.0 * UiScale.device_factor)
		for other: Rect2 in hits:
			assert_false(rect.grow(1).intersects(other))
		hits.append(rect)


func test_full_grid_bounds_and_spacing() -> void:
	if _ctx == null:
		return
	for config: Array in CONFIGS:
		await _size(config)
		for sea: bool in [false, true]:
			await _open(sea)
			var visible_count: int = config[4]
			if screen == Vector2i(1280, 720):
				visible_count = 15 if sea else 12
			_geometry(visible_count)
			_host.cancel()
			await wait_process_frames(2)


func test_categories_and_all_pages() -> void:
	if _ctx == null:
		return
	await _open(true)
	assert_eq(_view._pick.options.size(), 200)
	assert_eq(_view._all.size(), 90)
	assert_eq(_view._tabs.size(), 7)
	var unique := {}
	var total := 0
	for tab: int in range(1, 7):
		await _key(KEY_E)
		assert_eq(_view._tab, tab)
		assert_eq(_view._clip.scroll_vertical, 0)
		for group: Array in _view._groups:
			var slot: int = group[0]
			var id: int = _view._meta(slot).item_id
			assert_false(unique.has(id))
			unique[id] = true
			total += group.size()
	assert_eq(unique.size(), 90)
	assert_eq(total, 200)
	await _key(KEY_Q)
	assert_eq(_view._tab, 5)
	var shoulder := InputEventJoypadButton.new()
	shoulder.pressed = true
	shoulder.button_index = JOY_BUTTON_RIGHT_SHOULDER
	assert_true(_view.handle_input(shoulder))
	await wait_process_frames(3)
	assert_eq(_view._tab, 6)
	shoulder.button_index = JOY_BUTTON_LEFT_SHOULDER
	assert_true(_view.handle_input(shoulder))
	await wait_process_frames(3)
	assert_eq(_view._tab, 5)
	await RealInput.press(self, _view._panel.find_child("Tab0", true, false) as Button)
	await wait_process_frames(4)
	assert_eq(_view._tab, 0)
	for i: int in 5:
		if i > 0:
			await _key(KEY_PAGEDOWN)
		for id: int in _visible_ids():
			unique.erase(id)
	assert_eq(_view._page.text, "第 5 / 5 页")
	assert_true(unique.is_empty())
	await _key(KEY_HOME)
	assert_eq(_view._page.text, "第 1 / 5 页")


func _answer_once() -> void:
	var slot := await _host.choose(ItemUseFlow.picker(_ctx))
	if slot.cancelled:
		return
	_choices.append(slot.value)
	var id: int = _ctx.state.party.item_ids[slot.value]
	var definition := _ctx.data.item(id)
	var item := ItemUseRules.item_state(_ctx.state, id)
	var fields := ItemUseFlow.detail_fields(_ctx, definition, item)
	var key := _ctx.data.key_of(&"items", id)
	var action := await _host.choose(ItemUseFlow.action_menu(definition, fields, true, key))
	if action.cancelled:
		return
	_choices.append(action.value)
	if action.value == 1:
		assert_true(_ctx.services.economy.remove_first_carried_item(id))
	else:
		assert_true(_ctx.services.fleet.equip_item(id))
	_host.choose(ItemUseFlow.picker(_ctx))


func test_action_contract_and_refresh_after_consumption_and_equip() -> void:
	if _ctx == null:
		return
	_answer_once()
	await wait_process_frames(5)
	assert_string_contains(_view._name.text, "×100")
	await RealInput.press(self, _view._select)
	await wait_process_frames(5)
	assert_eq(_choices, [0, 1])
	assert_string_contains(_capacity(), "199 / 200")
	assert_string_contains(_view._name.text, "×99")
	_host.cancel()
	_answer_once()
	await wait_process_frames(5)
	await RealInput.press(self, _view._cards[0])
	assert_string_contains(_view._stat.text, "▲ +10")
	await RealInput.press(self, _view._select)
	await wait_process_frames(5)
	assert_eq(_choices, [0, 1, 1, 0])
	assert_true(_view._cards[0].has_node(^"EquippedLabel"))
	assert_false(_view._cards[1].has_node(^"EquippedLabel"))
	assert_eq(_view._select.text, _host.label(TextRef.ui("supply.dump")))
	await _key(KEY_RIGHT)
	assert_string_contains(_view._stat.text, "▼ -10")


func _drag_list(clip: ScrollContainer) -> void:
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = clip.get_global_rect().get_center()
	get_viewport().push_input(touch, true)
	var drag := InputEventScreenDrag.new()
	drag.position = touch.position - Vector2.DOWN * clip.size.y * 0.8
	get_viewport().push_input(drag, true)
	touch.position = drag.position
	touch.pressed = false
	get_viewport().push_input(touch, true)
	await wait_process_frames(5)
	assert_gt(clip.scroll_vertical, 0)


func test_drag_does_not_activate_item() -> void:
	if _ctx == null:
		return
	await _size(CONFIGS[3])
	await _open(true)
	await _drag_list(_view._clip)
	assert_eq(_host.menu_id, &"item.pick")
	assert_eq(_view._slot, 0)
	assert_eq(_ctx.state.party.item_ids.size(), 200)


func test_shop_sell_maps_scroll_to_first_slots() -> void:
	if _ctx == null:
		return
	for i: int in [0, 3]:
		var config: Array = CONFIGS[i]
		await _size(config)
		var spec := TradeDeskSpec.start(&"shop_sell")
		TradeDeskRows.shop_sell(_ctx, spec)
		_host.choose(spec)
		await wait_process_frames(5)
		var desk := _host.trade_desk
		var rows := desk._scroll.get_node(^"Rows") as VBoxContainer
		assert_eq(spec.rows.size(), 200)
		assert_eq(rows.get_child_count(), 90)
		assert_true(desk._scroll.get_v_scroll_bar().visible)
		if UiScale.mobile_layout:
			await _drag_list(desk._scroll)
			assert_eq(spec.selected, 0)
			var controller := desk._scroll.get_node(^"ShopScroll") as FrameScrollController
			controller.reset_pointer()
			desk._scroll.scroll_vertical = 0
		var point := desk._scroll.get_global_rect().get_center()
		await RealInput.wheel(get_tree(), get_viewport(), point, false)
		assert_gt(desk._scroll.scroll_vertical, 0)
		await _key(KEY_PAGEDOWN)
		assert_gt(spec.selected, 0)
		await _key(KEY_PAGEUP)
		assert_lt(spec.selected, 10)
		var bar := desk._scroll.get_v_scroll_bar()
		desk._scroll.scroll_vertical = roundi(bar.max_value - bar.page)
		await wait_process_frames(4)
		var last := desk._scroll.get_node(^"Rows/TradeRow89") as Button
		assert_true(desk._scroll.get_global_rect().grow(1).encloses(last.get_global_rect()))
		await RealInput.press(self, last)
		assert_eq(spec.selected, 89)
		_host.cancel()
		await wait_process_frames(2)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		get_viewport().push_input(event)
		await get_tree().process_frame
	await get_tree().process_frame


## 商店两页都要按扣除铜条后的货行宽度排。三位数堆叠与最长报价不能让给滚动条。
func test_shop_gutter_excludes_counts_prices_and_tabs() -> void:
	if _ctx == null:
		return
	for config: Array in CONFIGS:
		await _size(config)
		for mode: StringName in [&"shop_buy", &"shop_sell"]:
			var spec := TradeDeskSpec.start(&"shop_sell")
			TradeDeskRows.shop_sell(_ctx, spec)
			# 将真实物品铺到进货页，强制两种模式都出现滚动条。
			spec.mode = mode
			_host.choose(spec)
			await wait_process_frames(5)
			var desk := _host.trade_desk
			var clip := desk._scroll
			var bar := clip.get_v_scroll_bar()
			assert_true(bar.visible)
			var row := clip.get_node(^"Rows/TradeRow0") as Button
			var price := row.get_node(^"ShelfPrice") as Label
			var name_box := row.get_node(^"ShelfName") as Label
			var qty := row.get_node_or_null(^"ShelfCount") as Label
			if mode == &"shop_sell":
				assert_not_null(qty)
				assert_eq(qty.text, "×100")
				assert_false(qty.get_global_rect().intersects(name_box.get_global_rect()))
				assert_false(qty.get_global_rect().intersects(price.get_global_rect()))
				assert_false(TextFit.overflows(qty))
			assert_false(
				clip.get_global_rect().intersects(
					(desk._board.get_node(^"TradeSell") as Button).get_global_rect()
				)
			)
			for entry: Button in clip.get_node(^"Rows").get_children():
				var text := entry.get_node(^"ShelfPrice") as Control
				assert_lt(text.get_global_rect().end.x, bar.global_position.x)
				assert_true(entry.get_global_rect().grow(1).encloses(text.get_global_rect()))
				assert_false(
					text.get_global_rect().intersects(
						(entry.get_node(^"ShelfName") as Control).get_global_rect()
					)
				)
			if UiScale.mobile_layout:
				var back := desk._board.get_node(^"TradeBack") as Button
				assert_gte(back.size.y + 0.01, 44 * UiScale.device_factor)
				assert_lte(back.get_global_rect().end.y, clip.global_position.y)
				var role := &"single"
				if desk._haggle != null or desk._board.has_node(^"TradeEquip"):
					role = &"compact" if config[0] == Vector2i(1280, 720) else &"primary"
				var safe := DisplayLayout.control_safe_rect(desk.get_viewport_rect().size)
				assert_eq(
					UiGeometry.violations(desk._deal, role, safe),
					PackedStringArray(),
					str(config[0], mode, role)
				)
			_host.cancel()
			await wait_process_frames(2)


func test_original_capacity_and_three_digit_stacks() -> void:
	if _ctx == null:
		return
	_session.extended.item_bag_200 = false
	var slots := _ctx.state.party.item_ids
	slots.resize(20)
	slots[18] = -1
	slots[19] = -1
	await _open()
	assert_string_contains(_capacity(), "18 / 20")
	_host.cancel()
	Fixture.fill(_session)
	# 80 种，首堆 120 件，圣香油两件。保留 200 个真实非空槽。
	for i: int in range(80, 199):
		slots[i] = 41
	await _size(CONFIGS[5])
	await _open()
	assert_eq(_view._all.size(), 80)
	assert_string_contains(_capacity(), "200 / 200")
	var qty := _view._cards[0].get_node(^"Quantity") as Label
	assert_eq(qty.text, "×120")
	assert_false(TextFit.overflows(qty))
	_spacing(_view._cards[0])
	_host.cancel()
	var spec := TradeDeskSpec.start(&"shop_sell")
	TradeDeskRows.shop_sell(_ctx, spec)
	_host.choose(spec)
	await wait_process_frames(5)
	var row := _host.trade_desk._scroll.get_node(^"Rows/TradeRow0") as Button
	var price := row.get_node(^"ShelfPrice") as Label
	var amount := row.get_node(^"ShelfCount") as Label
	assert_eq(amount.text, "×120")
	assert_false(TextFit.overflows(amount))
	assert_false(amount.get_rect().intersects(price.get_rect()))
	assert_true(Rect2(Vector2.ZERO, row.size).encloses(amount.get_rect()))
