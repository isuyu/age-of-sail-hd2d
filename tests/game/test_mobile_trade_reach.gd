# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 交易柜台的直接成交、可讲价的现金缺口和带底部手势区的平板缩窗。
extends HdReleaseTest

const Fixture = preload("res://tests/game/test_trade_desk_view.gd")

var _saved: Array
var _host: GameUi
var _answers: Array[Choice] = []
var _safe: Rect2


func before_each() -> void:
	_saved = [
		UiScale.mobile_layout,
		UiScale.form_override,
		UiScale.touch_probe,
		DisplayLayout._safe_area_source,
		HdMenuLayout.art,
		HdKeyHints.last_device
	]
	await super.before_each()
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
	HdMenuLayout.art = ArtResolver.new()
	HdKeyHints.last_device = &"touch"
	_host = GameUi.new()
	add_child_autofree(_host)
	_host.text_service = TextService.load_from("res://content/text")
	_host.answered.connect(func(answer: Choice) -> void: _answers.append(answer))
	_answers.clear()


func after_each() -> void:
	_host.release_for_quit()
	UiScale.mobile_layout = _saved[0]
	UiScale.form_override = _saved[1]
	UiScale.touch_probe = _saved[2]
	var source: Callable = _saved[3]
	DisplayLayout.set_safe_area_source(source)
	HdMenuLayout.art = _saved[4]
	HdKeyHints.last_device = _saved[5]
	await super.after_each()


func _window(pixels: Vector2i, area: Rect2i, percent: int, density: float = 2.0) -> void:
	DisplayLayout.set_safe_area_source(func() -> Array: return [area, pixels, true])
	await use_size(pixels)
	UiScale.configure(density, percent, Vector2(pixels))
	UiScale.announce()
	await wait_process_frames(4)
	_safe = DisplayLayout.control_safe_rect(Vector2(pixels))


func _market(count: int = 2) -> TradeDeskSpec:
	var fixture := Fixture.new()
	var spec := fixture._desk()
	spec.rows[0].price = 100
	spec.money = 5000
	for i: int in range(2, count):
		spec.rows.append(fixture._row(i, 100))
	fixture.free()
	return spec


func _open(spec: TradeDeskSpec) -> void:
	_answers.clear()
	_host.choose(spec)
	await wait_process_frames(5)
	assert_true(_host.trade_desk.is_visible_in_tree())


func _press(key: String) -> void:
	var button := _host.trade_desk._board.find_child(key, true, false) as BaseButton
	assert_not_null(button, key)
	if button != null:
		await RealInput.press(self, button)
		await wait_process_frames(3)


func _say() -> Label:
	return _host.trade_desk._board.find_child("TradeSay", true, false) as Label


func _answer(value: int) -> void:
	assert_eq(_answers.size(), 1)
	if _answers.size() == 1:
		assert_false(_answers[0].cancelled)
		assert_eq(_answers[0].value, value)


func test_trade_defaults_to_limit_and_selecting_does_not_submit() -> void:
	await _window(Vector2i(2048, 1536), Rect2i(0, 0, 2048, 1496), 150)
	var spec := _market()
	await _open(spec)
	assert_eq(spec.quantity, 6)
	await _press("TradeDeal")
	_answer(TradeDeskSpec.DEAL)
	await _open(spec)
	await _press("TradeShip2")
	assert_eq(spec.ship, 2)
	assert_eq(spec.quantity, 20)
	await _press("TradeRow1")
	assert_eq(spec.selected, 1)
	assert_eq(spec.quantity, 16)
	assert_true(_answers.is_empty())
	await _press("TradeDeal")
	_answer(TradeDeskSpec.DEAL)


func test_partial_cash_keeps_haggle_and_explicit_replies() -> void:
	await _window(Vector2i(1600, 1200), Rect2i(32, 24, 1536, 1136), 100)
	var spec := _market()
	spec.money = 75
	var desk := _host.trade_desk
	var reason := _host.label(TextRef.ui("confirm.short"))
	await _open(spec)
	assert_eq(spec.quantity, 0)
	assert_true(desk._deal.disabled)
	assert_false(desk._haggle.disabled)
	assert_eq(_say().text, reason + " → " + desk._haggle.text)
	assert_eq(_say().get_theme_color(&"font_color"), TradeDeskView.BAD)
	await click(desk._deal.get_global_rect().get_center())
	assert_true(_answers.is_empty())
	await _press("TradeHaggle")
	_answer(TradeDeskSpec.HAGGLE)
	spec.stage = &"haggle"
	spec.asked = 100
	spec.say = TextRef.ui("trade.haggle_card_lead")
	await _open(spec)
	assert_eq(_say().text, _host.label(spec.say))
	await _press("TradeGiveUp")
	assert_eq(_answers.size(), 1)
	if not _answers.is_empty():
		assert_true(_answers[0].cancelled)
	spec.stage = &"trade"
	spec.say = null
	spec.rows[0].can_haggle = false
	spec.just_dealt = true
	await _open(spec)
	assert_false(desk._board.has_node("ContextRibbon"))
	await _press("TradeRow0")
	assert_eq(_say().text, reason)
	assert_true(desk._haggle.disabled)
	assert_true(desk._deal.disabled)
	assert_true(_answers.is_empty())
	await _press("TradeSell")
	_answer(TradeDeskSpec.SWITCH)


func _check_actions(tag: String) -> void:
	var desk := _host.trade_desk
	var back: Button = desk._board.get_node("TradeBack")
	var bottom := desk._deal.get_global_rect().end.y
	assert_lte(back.get_global_rect().end.y, desk._scroll.global_position.y, tag)
	for button: Button in [desk._haggle, desk._deal]:
		assert_almost_eq(button.get_global_rect().end.y, bottom, 0.1, tag)
		assert_almost_eq(button.size.y, back.size.y, 0.1, tag)
		assert_lte(desk._balance.get_global_rect().end.y, button.global_position.y, tag)


func test_tablet_action_baseline_and_market_header() -> void:
	await _window(Vector2i(3040, 1904), Rect2i(0, 0, 3040, 1904), 100, 2.75)
	var facility := _host.facility_view
	assert_true(facility.open_facility(HdMenuLayout.art, &"market", 0, "里斯本", "交易所", "1522", 5000))
	await _open(_market())
	_check_actions("3040")
	assert_true(facility.hd_bar.is_visible_in_tree())
	await _press("TradeBack")
	assert_true(facility.hd_bar.is_visible_in_tree())


func test_compact_cash_hint_and_header_restore_after_refit() -> void:
	await _window(Vector2i(1280, 720), Rect2i(0, 0, 1280, 648), 150, 2.25)
	var facility := _host.facility_view
	assert_true(facility.open_facility(HdMenuLayout.art, &"market", 0, "里斯本", "交易所", "1522", 75))
	assert_true(facility.hd_bar.is_visible_in_tree())
	var spec := _market()
	spec.money = 75
	await _open(spec)
	var desk := _host.trade_desk
	var shelf: Panel = desk._board.get_node("TradeShelf")
	assert_false(shelf.get_global_rect().intersects(facility.hd_bar.get_global_rect()))
	assert_true(facility.hd_bar.visible)
	assert_eq(_say().text, _host.label(TextRef.ui("confirm.short")) + " → " + desk._haggle.text)
	assert_true(desk._deal.disabled)
	assert_false(desk._haggle.disabled)
	facility.fit_area()
	await wait_process_frames(2)
	assert_true(facility.hd_bar.visible)
	await _press("TradeBack")
	assert_true(facility.hd_bar.is_visible_in_tree())
	assert_eq(_answers.size(), 1)
	if not _answers.is_empty():
		assert_true(_answers[0].cancelled)


func _check_layout(tag: String) -> void:
	_check_actions(tag)
	var desk := _host.trade_desk
	var board := desk._board
	var inner := _safe.grow(1)
	var page: ScrollContainer = board.get_node("ContextRibbon/TradeSayScroll")
	assert_false(desk._scroll.has_node("Rivets"))
	assert_true((desk._scroll.get_node("ShopScroll") as FrameScrollController).use_bar_only)
	var occupied: Array[Rect2] = [page.get_global_rect(), desk._scroll.get_global_rect()]
	for key: String in ["TradeShelf", "DealCard"]:
		var paper := board.get_node(key) as Control
		assert_true(inner.encloses(paper.get_global_rect()), tag + key)
	var buttons: Array[Control] = []
	for key: String in [
		"TradeBuy",
		"TradeSell",
		"TradeBack",
		"TradeHaggle",
		"TradeDeal",
		"TradeMinus",
		"TradePlus",
		"TradeNumber",
		"TradeSlider",
		"TradeShips"
	]:
		buttons.append(board.get_node(key) as Control)
	for button: Control in buttons:
		var rect := button.get_global_rect()
		var msg := str(tag, button.name, rect)
		assert_true(button.is_visible_in_tree(), msg)
		assert_true(inner.encloses(rect), msg)
		assert_gte(rect.size.y + 0.01, 44 * UiScale.device_factor, msg)
		if button.name in [&"TradeDeal", &"TradeHaggle"]:
			assert_gte(rect.size.x + 0.01, rect.size.y * 2.2, msg)
		for other: Rect2 in occupied:
			assert_false(rect.grow(-0.1).intersects(other), msg + str(other))
		occupied.append(rect)
	var last := board.find_child("TradeRow11", true, false) as Button
	assert_true(desk._scroll.get_global_rect().grow(1).encloses(last.get_global_rect()), tag)
	assert_false(desk._total.get_global_rect().intersects(desk._number.get_global_rect()), tag)


func test_live_resize_keeps_selection_clerk_scroll_and_cancel() -> void:
	await _window(Vector2i(2048, 1536), Rect2i(0, 0, 2048, 1496), 80)
	var spec := _market(12)
	spec.selected = 11
	spec.ship = 2
	spec.quantity = 4
	spec.note.append(TextRef.ui("trade.no_permit"))
	spec.say = TextRef.ui("fleet.ship", ["这批货的价格还可以再商量。".repeat(30)])
	await _open(spec)
	_check_layout("平板")
	for percent: int in [80, 150]:
		await _window(Vector2i(1600, 1200), Rect2i(32, 24, 1536, 1136), percent)
		_check_layout(str(screen, percent))
		assert_eq(spec.selected, 11)
		assert_eq(spec.ship, 2)
		assert_eq(spec.quantity, 4)
		var page := _say().get_parent() as ScrollContainer
		var drag := InputEventScreenDrag.new()
		drag.position = page.get_global_rect().get_center()
		drag.relative = Vector2.UP * 48
		get_viewport().push_input(drag, true)
		await wait_process_frames(2)
		assert_gt(page.scroll_vertical, 0)
		assert_true(_answers.is_empty())
	await _press("TradeBack")
	assert_eq(_answers.size(), 1)
	if not _answers.is_empty():
		assert_true(_answers[0].cancelled)


func test_sell_all_and_offer_remain_explicit_actions() -> void:
	await _window(Vector2i(1600, 1200), Rect2i(32, 24, 1536, 1136), 150)
	var spec := _market()
	spec.mode = &"market_sell"
	for row: TradeDeskRow in spec.rows:
		row.ship_uid = 1
		row.amount = 8
	spec.rows[0].group = spec.ships[0].name
	await _open(spec)
	assert_eq(spec.quantity, 8)
	await _press("TradeAll")
	_answer(TradeDeskSpec.ALL)
	var offer := _market()
	offer.stage = &"haggle"
	offer.asked = 100
	offer.offer = 90
	await _open(offer)
	var other: Button = _host.trade_desk._board.get_node("TradeSell")
	assert_true(other.disabled)
	assert_true(_answers.is_empty())
	await _press("TradeOffer")
	_answer(TradeDeskSpec.DEAL)
	assert_eq(offer.offer, 90)


func test_mobile_shortfall_is_localized_and_preserves_desktop_and_row_reasons() -> void:
	var spec := _market()
	spec.money = 75
	var row := spec.row()
	_host.text_service.set_locale(&"zh_Hant")
	await _window(Vector2i(2048, 1536), Rect2i(0, 0, 2048, 1496), 100)
	await _open(spec)
	assert_eq(_say().text, "金幣不夠 → 講價")
	_host.cancel()
	row.enabled = false
	row.reason = TextRef.ui("market.insufficient_price")
	await _open(spec)
	assert_eq(_say().text, _host.label(row.reason))
	assert_true(_host.trade_desk._haggle.disabled)
	_host.cancel()
	row.enabled = true
	row.reason = null
	for mobile: bool in [true, false]:
		UiScale.mobile_layout = mobile
		await _window(Vector2i(1280, 720), Rect2i(0, 0, 1280, 720), 100, 2.25 if mobile else 1.0)
		await _open(spec)
		if mobile:
			assert_eq(_say().text, "金幣不夠 → 講價")
		else:
			assert_false(_host.trade_desk._board.has_node("ContextRibbon"))
		_host.cancel()


func test_free_space_and_empty_slot_must_be_on_the_same_ship() -> void:
	await _window(Vector2i(2048, 1536), Rect2i(0, 0, 2048, 1496), 150)
	var spec := _market()
	spec.ship = -1
	spec.ships[0].enabled = false
	spec.ships[0].free = 0
	spec.ships[1].enabled = false
	spec.ships[1].slots = 1
	spec.ships[1].goods.append([0, 80])
	await _open(spec)
	var desk := _host.trade_desk
	assert_eq(_say().text, _host.label(TextRef.ui("market.no_empty_slot")))
	assert_true(desk._deal.disabled)
	assert_true(desk._haggle.disabled)
	var full := desk._board.find_child("TradeShip1", true, false) as Button
	var occupied := desk._board.find_child("TradeShip2", true, false) as Button
	var free := full.get_child(1) as Label
	var slots := occupied.get_child(2) as Label
	assert_eq(free.get_theme_color(&"font_color"), TradeDeskView.BAD)
	assert_eq(slots.get_theme_color(&"font_color"), TradeDeskView.BAD)
	await click(occupied.get_global_rect().get_center())
	assert_eq(spec.ship, -1)
	assert_true(_answers.is_empty())


## 真实设施顶栏与交易纸面同时入树，日期按生产格式传入，缩放后检查实际文字宽度。
func test_market_and_shop_viewports() -> void:
	var facility := _host.facility_view
	var desk := _host.trade_desk
	for config: Array in [
		[2400, 1080, 3.0],
		[3088, 1440, 3.75],
		[1280, 720, 2.25],
		[2560, 1600, 2.5],
		[2048, 1536, 2.0],
		[2184, 1968, 2.75],
		[1920, 1080, 1.0]
	]:
		var w: int = config[0]
		var h: int = config[1]
		var pixels := Vector2i(w, h)
		var dpi: float = config[2]
		UiScale.mobile_layout = dpi > 1
		await _window(pixels, Rect2i(Vector2i.ZERO, pixels), 100, dpi)
		var date := _host.label(TextRef.ui("facility.status.date", [1522, 12, 28, 16, 40]))
		for market: bool in [true, false]:
			var kind := &"market" if market else &"item_shop"
			var caption := "交易所" if market else "道具店"
			assert_true(
				facility.open_facility(HdMenuLayout.art, kind, 0, "里斯本", caption, date, 123456789)
			)
			var spec := _market(10)
			spec.ships.resize(1)
			if market:
				spec.note.append(TextRef.ui("trade.no_permit"))
			else:
				spec.mode = &"shop_buy"
				for row: TradeDeskRow in spec.rows:
					row.goods_id = -1
			await _open(spec)
			var bar := facility.hd_bar
			var board := desk._board
			var back := board.get_node("TradeBack") as Button
			var tag := str(pixels, kind)
			assert_true(bar.is_visible_in_tree(), tag)
			assert_eq(bar.right_labels[0].text, date, tag)
			assert_eq(bar.right_labels[1].text, facility.money_label.text, tag)
			assert_eq(UiGeometry.violations(back, &"back", _safe), PackedStringArray(), tag)
			var prev := back.get_global_rect()
			assert_true(bar.get_global_rect().intersects(prev), tag)
			for label: Label in [bar.left_label, bar.right_labels[0], bar.right_labels[1]]:
				assert_false(TextFit.overflows(label), tag + label.text)
				assert_lte(prev.end.x, label.global_position.x, tag)
				prev = label.get_global_rect()
				assert_true(bar.get_global_rect().grow(1).encloses(prev), tag)
			assert_eq(facility.dialogue.modulate.a, 0.0, tag)
			var occupied: Array[Rect2] = [bar.get_global_rect()]
			for key: String in ["TradeShelf", "DealCard"]:
				var area := (board.get_node(key) as Control).get_global_rect()
				assert_true(_safe.grow(1).encloses(area), tag + key)
				for other: Rect2 in occupied:
					assert_false(area.intersects(other), tag + key)
				occupied.append(area)
			if market:
				_check_market_rows(desk, tag)
				assert_false(board.has_node("TradeQuarter") or board.has_node("TradeHalf"), tag)
				await _press("TradeMinus")
				assert_eq(spec.quantity, 5, tag)
				await _press("TradeMax")
				assert_eq(spec.quantity, 6, tag)
				desk._scroll.ensure_control_visible(
					board.find_child("TradeRow3", true, false) as Control
				)
				await wait_process_frames(3)
				await _press("TradeRow3")
				assert_eq(spec.selected, 3, tag)
				assert_true(_answers.is_empty())
			else:
				assert_eq(
					UiGeometry.violations(desk._deal, &"single", _safe), PackedStringArray(), tag
				)
			await _press("TradeBack")
			assert_eq(facility.dialogue.modulate.a, 1.0, tag)
			assert_true(facility.hd_bar.is_visible_in_tree(), tag)


func _check_market_rows(desk: TradeDeskView, tag: String) -> void:
	var board := desk._board
	assert_false(board.has_node("TradeShips"), tag)
	var strip := board.get_node("TradeShipStatus") as Label
	assert_false(TextFit.overflows(strip), tag)
	var page := desk._scroll.get_global_rect().grow(1)
	var whole := 0
	for row: Control in desk._scroll.get_node("Rows").get_children():
		if page.encloses(row.get_global_rect()) and row.modulate.a > 0:
			whole += 1
		var title := row.get_node("GoodsName") as Label
		var price := row.get_node("GoodsPrice") as Label
		var rate := row.get_node("GoodsRate") as Label
		assert_lte(title.get_rect().end.x, price.position.x, tag)
		assert_lte(price.get_rect().end.x, rate.position.x, tag)
	var capacity := floori(desk._scroll.size.y / ceilf(44 * UiScale.ui_unit()))
	assert_gte(whole, mini(capacity, 5) if UiScale.is_compact() else 7, tag)
	assert_gte(whole, 3, tag)
	var bar := desk._scroll.get_v_scroll_bar()
	var first := board.find_child("TradeRow0", true, false) as Button
	assert_eq(UiGeometry.violations(first, &"row", _safe), PackedStringArray(), tag)
	if bar.visible:
		assert_eq(UiGeometry.pair_errors(first, bar, &"gutter"), PackedStringArray(), tag)
	var compact := desk._deal.size.x < 2.6 * desk._deal.size.y
	var limit := board.get_node("TradeMax") as Button
	var tool := &"tight_tool" if limit.size.x < 1.6 * limit.size.y else &"tool"
	assert_eq(UiGeometry.violations(limit, tool, _safe), PackedStringArray(), tag)
	assert_eq(limit.size.y, desk._number.size.y, tag)
	assert_eq(
		UiGeometry.violations(desk._deal, &"compact" if compact else &"primary", _safe),
		PackedStringArray(),
		tag
	)
	assert_eq(
		UiGeometry.violations(desk._haggle, &"compact" if compact else &"secondary", _safe),
		PackedStringArray(),
		tag
	)
	for key: String in ["TradeMinus", "TradePlus"]:
		assert_eq(
			UiGeometry.violations(board.get_node(key) as Control, &"square", _safe),
			PackedStringArray(),
			tag + key
		)
	var taken: Array[Rect2] = [strip.get_global_rect()]
	for key: String in [
		"TradeMinus",
		"TradePlus",
		"TradeNumber",
		"TradeSlider",
		"TradeMax",
		"TradeDeal",
		"TradeHaggle"
	]:
		var rect := (board.get_node(key) as Control).get_global_rect()
		if UiScale.mobile_layout:
			assert_gte(minf(rect.size.x, rect.size.y) + 0.01, 44 * UiScale.device_factor, tag + key)
		for area: Rect2 in taken:
			assert_false(area.intersects(rect.grow(-0.1)), tag + key)
		taken.append(rect)


func test_market_touch_scroll_and_directional_follow() -> void:
	GameInputActions.register()
	for size: Vector2i in [Vector2i(2400, 1080), Vector2i(2560, 1600)]:
		await _window(size, Rect2i(Vector2i.ZERO, size), 100, 3.0 if size.y == 1080 else 2.5)
		var spec := _market(18)
		await _open(spec)
		var desk := _host.trade_desk
		var clip := desk._scroll
		var touch := InputEventScreenTouch.new()
		touch.pressed = true
		touch.position = clip.get_global_rect().get_center()
		get_viewport().push_input(touch, true)
		var drag := InputEventScreenDrag.new()
		drag.position = touch.position - Vector2.DOWN * clip.size.y * 0.4
		get_viewport().push_input(drag, true)
		touch.position = drag.position
		touch.pressed = false
		get_viewport().push_input(touch, true)
		await wait_process_frames(5)
		assert_gt(clip.scroll_vertical, 0)
		assert_eq(spec.selected, 0)
		var up := InputEventKey.new()
		up.keycode = KEY_UP
		up.pressed = true
		var down := InputEventJoypadButton.new()
		down.button_index = JOY_BUTTON_DPAD_DOWN
		down.pressed = true
		for event: InputEvent in [up, down]:
			assert_true(desk.handle_input(event))
			await wait_process_frames(5)
			var target := 17 if event == up else 0
			assert_eq(spec.selected, target)
			var row := desk._board.find_child("TradeRow%d" % target, true, false) as Button
			assert_true(desk._scroll.get_global_rect().grow(1).encloses(row.get_global_rect()))
			assert_gt(row.modulate.a, 0.0)
		assert_true(_answers.is_empty())
		await _press("TradeBack")


func _ship_screen(pixels: Vector2i) -> void:
	UiScale.mobile_layout = pixels.x >= 2400
	HdKeyHints.last_device = &"touch" if UiScale.mobile_layout else &"keyboard"
	var density := 1.0 if not UiScale.mobile_layout else (3.0 if pixels.x == 2400 else 2.5)
	await _window(pixels, Rect2i(Vector2i.ZERO, pixels), 100, density)


func _ships(count: int) -> TradeDeskSpec:
	var spec := _market()
	var fixture := Fixture.new()
	spec.ships.clear()
	for i: int in count:
		var ship := fixture._ship(7 + i * 3, 1300)
		ship.name = TextRef.ui("fleet.ship", ["大明郑和宝船"])
		spec.ships.append(ship)
	fixture.free()
	spec.ship = spec.ships[0].uid
	return spec


func _key_event(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	return event


func _open_grid(selector: ShipSelector, count: int) -> void:
	var current := selector.get_node("Current") as Button
	var summary := current.get_global_rect()
	assert_gte(summary.size.y, float(UiScale.ui_px(50 if UiScale.is_compact() else 56)))
	for label: Label in current.get_children():
		assert_true(summary.grow(1).encloses(label.get_global_rect()))
		assert_false(TextFit.overflows(label), label.text)
	for key: String in ["ShipChoose", "ShipNext"]:
		var button := selector.get_node(key) as Button
		assert_almost_eq(button.get_global_rect().get_center().y, summary.get_center().y, 1.0)
		assert_gte(button.size.y, ceilf(44 * UiScale.ui_unit()))
		assert_gte(button.size.x, ceilf(44 * UiScale.ui_unit()))
		assert_true(_safe.encloses(button.get_global_rect()))
	await RealInput.press(self, selector.get_node("ShipChoose") as Button)
	await wait_process_frames(5)
	assert_true(selector.opened())
	var picker := selector._picker
	assert_eq(selector._cards.size(), count)
	assert_true(_safe.encloses(picker.get_global_rect()))
	assert_lte(picker.size.x, picker._cap.x + 1)
	assert_lte(picker.size.y, picker._cap.y + 1)
	var page := picker.scroll.get_global_rect().grow(1)
	var visible_count := mini(6, count) if UiScale.is_compact() else count
	for i: int in count:
		var card := selector._cards[i]
		assert_eq(
			page.encloses(card.get_global_rect()),
			i < visible_count,
			str(screen, i, page, card.get_global_rect())
		)
		assert_gte(card.size.y, ceilf(44 * UiScale.ui_unit()))
		for label: Label in card.get_children():
			assert_true(card.get_global_rect().grow(1).encloses(label.get_global_rect()))
			assert_false(TextFit.overflows(label), label.text)
		if i % 2 == 1:
			assert_eq(card.position.y, selector._cards[i - 1].position.y)
			assert_false(card.get_rect().intersects(selector._cards[i - 1].get_rect()))
	assert_eq(picker.scroll.get_v_scroll_bar().visible, count > visible_count)
	if count > visible_count:
		var touch := InputEventScreenTouch.new()
		touch.position = selector._cards[4].get_global_rect().get_center()
		touch.pressed = true
		get_viewport().push_input(touch, true)
		var drag := InputEventScreenDrag.new()
		drag.position = touch.position - Vector2(0, page.size.y * 0.8)
		drag.relative = drag.position - touch.position
		get_viewport().push_input(drag, true)
		touch.position = drag.position
		touch.pressed = false
		get_viewport().push_input(touch, true)
		await wait_process_frames(3)
		assert_true(selector.opened())
		assert_true(page.encloses(selector._cards[-1].get_global_rect()))
	assert_true(_answers.is_empty())


func test_trade_ship_summary_threshold_and_direct_selection() -> void:
	for pixels: Vector2i in [
		Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2400, 1080), Vector2i(2560, 1600)
	]:
		await _ship_screen(pixels)
		var slots := 2 if UiScale.is_compact() else 3
		for count: int in range(1, 11):
			var spec := _ships(count)
			await _open(spec)
			var desk := _host.trade_desk
			assert_eq(desk._selector != null, count > slots)
			if count > 1:
				var key := "ShipSummary" if count > slots else "TradeShips"
				var strip := desk._board.get_node(key) as Control
				var stock := desk._board.get_node("TradeStock") as Label
				assert_eq(strip.size.y, float(UiScale.ui_px(50 if UiScale.is_compact() else 56)))
				assert_lte(stock.get_global_rect().end.y, strip.global_position.y + 1)
				assert_lte(strip.get_global_rect().end.y, desk._slider.global_position.y + 1)
			if count > slots:
				await _open_grid(desk._selector, count)
				await RealInput.press(self, desk._selector._cards[-1])
				await wait_process_frames(4)
				assert_eq(spec.ship, spec.ships[-1].uid)
				assert_eq(desk._ship_stack.depth(), 0)
				assert_true(desk.handle_input(_key_event(KEY_Y)))
				assert_eq(spec.ship, spec.ships[0].uid)
			elif count > 1:
				var first := desk._board.find_child("TradeShip7", true, false) as Button
				var free := first.get_child(1) as Label
				var used := first.get_child(2) as Label
				assert_false(
					free.get_rect().intersects(used.get_rect()),
					str(pixels, free.get_rect(), used.get_rect())
				)
				assert_false(TextFit.overflows(free))
				assert_false(TextFit.overflows(used))
				await _press("TradeShip%d" % spec.ships[-1].uid)
				assert_eq(spec.ship, spec.ships[-1].uid)
			assert_true(_answers.is_empty())
			await _press("TradeBack")


func test_trade_next_available_and_all_full() -> void:
	await _ship_screen(Vector2i(1920, 1080))
	var spec := _ships(10)
	spec.ships[1].free = 0
	spec.ships[2].slots = 1
	spec.ships[2].goods.append([1, 8])
	await _open(spec)
	var desk := _host.trade_desk
	await _press("ShipNext")
	assert_eq(spec.ship, spec.ships[3].uid)
	for ship: TradeDeskShip in spec.ships:
		ship.enabled = false
		ship.free = 0
	spec.ship = -1
	desk._rebuild()
	await wait_process_frames(4)
	await _press("ShipNext")
	assert_eq(spec.ship, spec.ships[1].uid)
	assert_true(desk._deal.disabled)
	assert_true(desk._haggle.disabled)
	await _press("TradeBack")


func test_picker_cancel_paths_and_two_column_navigation() -> void:
	await _ship_screen(Vector2i(1920, 1080))
	var spec := _ships(10)
	await _open(spec)
	var desk := _host.trade_desk
	for exit: int in 5:
		await _press("ShipChoose")
		var selector := desk._selector
		assert_true(selector.opened())
		assert_true(desk.handle_input(_key_event(KEY_RIGHT)))
		assert_true(desk.handle_input(_key_event(KEY_DOWN)))
		assert_true(selector._cards[3].has_focus())
		match exit:
			0:
				assert_true(desk.handle_input(_key_event(KEY_ESCAPE)))
			1:
				await RealInput.click(get_tree(), get_viewport(), Vector2(5, 5), MOUSE_BUTTON_RIGHT)
			2:
				await RealInput.press(self, selector._picker.close_button)
			3:
				await RealInput.click(get_tree(), get_viewport(), Vector2(5, 5))
			4:
				var pad := InputEventJoypadButton.new()
				pad.pressed = true
				pad.button_index = JOY_BUTTON_B
				assert_true(desk.handle_input(pad))
		await wait_process_frames(3)
		assert_false(selector.opened())
		assert_eq(spec.ship, spec.ships[0].uid)
		assert_true(_answers.is_empty())
	assert_true(desk.handle_input(_key_event(KEY_TAB)))
	await wait_process_frames(4)
	for code: Key in [KEY_RIGHT, KEY_DOWN, KEY_DOWN, KEY_DOWN, KEY_DOWN, KEY_ENTER]:
		assert_true(desk.handle_input(_key_event(code)))
	assert_eq(spec.ship, spec.ships[-1].uid)
	await _press("ShipChoose")
	for code: JoyButton in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_A]:
		var joy := InputEventJoypadButton.new()
		joy.button_index = code
		joy.pressed = true
		assert_true(desk.handle_input(joy))
	assert_eq(spec.ship, spec.ships[6].uid)
	await _press("TradeBack")


func _check_cargo_header() -> void:
	var board := A3Screens.of(_host).fleet_cargo
	var panel := board.overview
	var header := panel._header
	var wood := header.get_theme_stylebox(&"panel") as HdSurface
	# 热区容器可能比木纹大，必须量实际牌面。
	var face := wood.face_rect(header.get_global_rect())
	var current := board._selector.get_node("Current") as Button
	for button: Button in board._selector.get_children():
		assert_true(face.encloses(button.get_global_rect()), button.name)
	assert_true(face.encloses(panel.close_button.get_global_rect()))
	var card := current.get_global_rect()
	assert_gt(card.position.y, face.position.y)
	assert_almost_eq(card.get_center().y, face.get_center().y, 1.0)
	assert_lt(face.end.y, panel.band.global_position.y)
	assert_lte(panel.size.y, panel._cap.y)
	for i: int in 2:
		assert_true(panel.scroll.get_global_rect().encloses(board.rows()[i].get_global_rect()))
	assert_true(panel.scroll.get_v_scroll_bar().visible)
	assert_true(panel.get_global_rect().encloses(panel.footer_bar.get_global_rect()))


func test_cargo_strip_full_fleet_can_reach_and_choose_last_ship() -> void:
	for pixels: Vector2i in [
		Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2400, 1080), Vector2i(2560, 1600)
	]:
		await _ship_screen(pixels)
		for count: int in range(1, 11):
			var fixture := preload("res://tests/game/test_a3_fleet_cargo_board.gd").new()
			var spec := fixture._spec()
			fixture.free()
			var ships: Array = spec.board.ships
			if count == 1:
				ships.pop_back()
				spec.ship_names.pop_back()
				spec.options.pop_back()
				spec.rows.pop_back()
			for i: int in range(2, count):
				var sample: Dictionary = ships[1]
				ships.append(sample.merged({"uid": 10 + i}, true))
				spec.ship_names.append(TextRef.ui("fleet.ship", ["船%d" % i]))
				spec.options.append(MenuOption.make(10 + i, spec.ship_names[i]))
				spec.rows.append({"ship_type": 1})
			_answers.clear()
			_host.choose(spec)
			await wait_process_frames(6)
			var board := A3Screens.of(_host).fleet_cargo
			var gap := UiScale.ui_px(4)
			var needed := (UiScale.ui_px(108 if UiScale.is_compact() else 138) + gap) * count - gap
			assert_eq(board._tabs.visible, needed <= board._ship_band.size.x)
			if board._selector != null and board._selector.visible:
				if UiScale.is_compact():
					_check_cargo_header()
				await _open_grid(board._selector, count)
				await RealInput.press(self, board._selector._cards[-1])
			else:
				assert_true(
					board._tabs.get_global_rect().grow(1).encloses(
						board.cards()[-1].get_global_rect()
					)
				)
				if count == 1:
					_host.cancel()
					await wait_process_frames(2)
					continue
				await RealInput.press(self, board.cards()[-1])
			assert_eq(_answers.size(), 1)
			if not _answers.is_empty():
				assert_eq(CargoBoardSpec.numbers(_answers[0]), [count - 1] as Array[int])


func test_pub_ship_bar_and_details_show_crew_without_replacing_health() -> void:
	for pixels: Vector2i in [Vector2i(1920, 1080), Vector2i(2400, 1080), Vector2i(2560, 1600)]:
		await _ship_screen(pixels)
		for crew: int in [100, 20, 10, 0]:
			var spec := PickListSpec.make_pick(
				&"pub.crew.ship", [MenuOption.make(1, TextRef.ui("common.yes"))], &"ship"
			)
			var data := {
				"bar": Vector2i(crew, 100),
				"durability": Vector2i(70, 80),
				"crew": crew,
				"crew_min": 20,
				"crew_max": 100,
				"ship_type": 1
			}
			spec.rows.append(data)
			_host.choose(spec)
			await wait_process_frames(5)
			var view := A3Screens.of(_host).pick_list
			var row := view.rows()[0]
			var bar := row.find_child("Bar", true, false) as HdProgressBar
			assert_true(row.get_global_rect().grow(1).encloses(bar.get_global_rect()))
			assert_true(bar.empty_warn)
			if crew == 0:
				assert_eq(bar.value_label.get_theme_color(&"font_color"), HdPickCard.WARN_INK)
			assert_eq(bar.value_label.text, "%d/100" % crew)
			var color := "green" if crew >= 20 else ("red" if crew == 0 else "gold")
			assert_eq(ShipPickCard.crew_color(data), color)
			if UiScale.is_compact():
				await RealInput.press(self, row)
				await wait_process_frames(5)
			var pairs := view.card().find_child("Pairs", true, false) as GridContainer
			var value := pairs.get_child(3) as Label
			assert_eq((pairs.get_child(1) as Label).text, "70/80")
			assert_eq(value.text, "%d/100" % crew)
			var ink := (
				ParchmentSkin.INK
				if crew >= 20
				else (HdPickCard.WARN_INK if crew == 0 else Color("905800"))
			)
			assert_eq(value.get_theme_color(&"font_color"), ink)
			_host.cancel()
			await wait_process_frames(3)
