# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 酒馆赌桌与确认纸面共用设施实际宽度，覆盖平板、刘海与手势区。
extends HdReleaseTest

var _saved: Array
var _host: GameUi
var _safe: Rect2
var _answers: Array[Choice] = []


func before_each() -> void:
	_saved = [UiScale.touch_probe, UiScale.mobile_layout, UiScale.form_override, HdMenuLayout.art]
	await super.before_each()
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return true
	HdMenuLayout.art = ArtResolver.new()
	_host = GameUi.new()
	add_child_autofree(_host)
	_host.text_service = TextService.load_from("res://content/text")
	_host.reference_resolver = ModernUiRefs.resolve.bind(null, null)
	_host.answered.connect(func(answer: Choice) -> void: _answers.append(answer))
	_answers.clear()
	var skin := Theme.new()
	skin.default_font = FontResolver.new().resolve(_host.text_service.locale())
	_host._root.theme = skin
	_host._list.sort_children.connect(HdMenuLayout.settle.bind(_host))


func after_each() -> void:
	if _host.active:
		_host.release_for_quit()
	DisplayLayout.reset_safe_area_source()
	UiScale.touch_probe = _saved[0]
	UiScale.mobile_layout = _saved[1]
	UiScale.form_override = _saved[2]
	HdMenuLayout.art = _saved[3]
	await super.after_each()


func _screen(pixels: Vector2i, device: float, safe: Rect2i, percent: int) -> void:
	DisplayLayout.set_safe_area_source(func() -> Array: return [safe, pixels, true])
	await use_size(pixels)
	UiScale.configure(device, percent, Vector2(pixels))
	UiScale.announce()
	await wait_process_frames(2)
	_safe = DisplayLayout.control_safe_rect(Vector2(pixels))


func _bounds(group: Rect2) -> void:
	var edge: Vector2 = Vector2(0.05, 0.05)
	var pad: Vector2 = edge * _safe.size - Vector2.ONE
	assert_true(
		Rect2(_safe.position + pad, _safe.size - pad * 2).encloses(group), str(_safe, " ", group)
	)


func _hit(node: Control) -> Rect2:
	var rect: Rect2 = node.get_global_rect()
	assert_true(node.is_visible_in_tree(), str(node.name))
	assert_gte(
		minf(rect.size.x, rect.size.y), ceilf(44 * UiScale.device_factor) - 0.1, str(node.name)
	)
	assert_true(_safe.grow(1).encloses(rect))
	return rect


func _deal() -> ConfirmCardSpec:
	var state: GameState = GameState.new()
	state.player = PlayerState.new()
	state.player.money = 10000
	state.world = WorldState.new()
	state.world.supply_price_port_id = 0
	var economy: EconomyService = EconomyService.new(state, null, null)
	return ConfirmCardSpec.deal(
		economy,
		TextRef.ui("fleet.ship", ["圣玛丽亚孔塞桑"]),
		10,
		TextRef.ui("fleet.ship", ["耐久 80 / 100"]),
		2400,
		300
	)


func _raw(value: String) -> TextRef:
	return TextRef.ui("fleet.ship", [value])


func _accept(button: Button, expected: int) -> void:
	_answers.clear()
	assert_true(await click_control(button))
	assert_eq(_answers.size(), 1)
	if not _answers.is_empty():
		assert_false(_answers[0].cancelled)
		assert_eq(_answers[0].value, expected)
	if _host.active:
		_host.submit(Choice.cancel())
	await wait_process_frames(2)


func _papers() -> void:
	var order := ConfirmCardSpec.commission(
		1, _raw("运送货物"), [[_raw("目的地"), _raw("里斯本")]], _raw("若昂・法雷尔・德・阿尔梅达")
	)
	for spec: ConfirmCardSpec in [_deal(), order, ConfirmCardSpec.question(_raw("确定离开吗？"))]:
		_host.choose(spec)
		await wait_process_frames(7)
		var view := _host.confirm_card
		var paper: Rect2 = view._panel.get_global_rect()
		_bounds(paper)
		var buttons: Array[Rect2] = []
		for node: Node in view._column.find_children("*", "Button", true, false):
			var hit := _hit(node as Control)
			assert_true(paper.grow(1).encloses(hit), str(paper, hit))
			for prior: Rect2 in buttons:
				assert_false(prior.intersects(hit))
			buttons.append(hit)
		if view.commission_card():
			var card := view._column.find_child("CommissionCard", true, false) as Control
			assert_eq(card.get_parent(), view._column)
			assert_lt(card.get_global_rect().end.y, view._yes.get_global_rect().position.y)
			assert_true(paper.grow(1).encloses(card.get_global_rect()))
			_check_signature(card.size.x)
		else:
			assert_gte(paper.end.y - view._yes.get_global_rect().end.y, 10.0)
		if view.deal_card():
			await _accept(view._no, ConfirmCardSpec.NO)
		else:
			await _accept(view._yes, ConfirmCardSpec.YES)


func _check_signature(width: float) -> void:
	var font := UiSkinHd.serif()
	var room := width * 0.5745
	var px := roundi(width * CommissionCardPainter.CLIENT_SIZE)
	var short := CommissionCardPainter._client_lines(font, "委托方　商会", px, room)
	assert_eq(short.size(), 1)
	for label: String in ["委托方　若昂・法雷尔・德・阿尔梅达", "委託方　若昂・法雷爾・德・阿爾梅達"]:
		var lines := CommissionCardPainter._client_lines(font, label, px, room)
		assert_eq(lines.size(), 2)
		assert_eq("　".join(lines), label)
		for line: String in lines:
			assert_lte(font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, room)


func _check_bet(f: FacilityView) -> void:
	var table := f.gamble
	table.observe(TextRef.ui("pub.blackjack.first", [3]))
	f.show_line("这一局，您打算下注多少？", _host.get_ui_theme(), ParchmentSkin.INK)
	_host.input_number(_raw("下注金额"), 1, 1000)
	await wait_process_frames(7)
	var card := _host._panel.get_global_rect()
	_bounds(card)
	if card.position.y < _safe.position.y + PreferenceGear.bottom():
		assert_lte(card.end.x, _safe.end.x - PreferenceGear.slot_width() + 0.5)
	assert_false(card.intersects(f.hd_bar.get_global_rect()))
	assert_false(
		card.intersects(f.dialogue.get_global_rect()), str(card, f.dialogue.get_global_rect())
	)
	var face := Rect2(table._at(Vector2(1024, 456)), GambleTable.CARD * table._k())
	assert_false(card.intersects(face))
	var count: int = 0
	for node: Node in _host._list.find_children("*", "Control", true, false):
		if (node is Button or node is HSlider) and (node as Control).is_visible_in_tree():
			assert_true(card.grow(1).encloses(_hit(node as Control)))
			count += 1
	assert_gte(count, 5)
	_host.submit(Choice.cancel())
	await wait_process_frames(2)


func _table() -> void:
	var f := _host.facility_view
	assert_true(f.open_facility(HdMenuLayout.art, &"pub", 0, "里斯本", "酒馆", "1522", 1000))
	var table := f.gamble
	table.labeler = _host.label
	await wait_process_frames(3)
	await _check_bet(f)
	table.observe(TextRef.ui("pub.dice.bet_prompt", [0]))
	for i: int in 3:
		table.observe(TextRef.ui("pub.dice.hand", [i, [1, 2, 3, 4, 5], [1, 0, 0, 0, 1], 80]))
	f.show_line("哪些骰子需要保留？", _host.get_ui_theme(), ParchmentSkin.INK)
	var dice := Rect2(table._at(Vector2(834, 226)), Vector2(492, 395) * table._k())
	var stake := table.plaque_rect()
	_bounds(stake)
	assert_false(dice.intersects(stake))
	assert_false(dice.intersects(f.dialogue.get_global_rect()))
	assert_false(stake.intersects(f.hd_bar.get_global_rect()))
	assert_gte(stake.position.y, _safe.position.y + PreferenceGear.bottom() - 0.1)
	var opts: Array[MenuOption] = []
	for i: int in 6:
		opts.append(MenuOption.make(i, _raw(str(i + 1))))
	_host.choose(MenuSpec.make(&"pub.dice.hold", opts))
	await wait_process_frames(8)
	var menu := _host._panel.get_global_rect()
	_bounds(menu)
	assert_false(menu.intersects(dice))
	assert_false(
		menu.intersects(f.dialogue.get_global_rect()), str(menu, f.dialogue.get_global_rect())
	)
	await _accept(_host._buttons[2], 2)
	assert_null(f.get_node_or_null(HdNumberGhost.NAME))
	_host.choose(ConfirmCardSpec.question(TextRef.ui("pub.blackjack.again")))
	await wait_process_frames(7)
	assert_null(f.get_node_or_null(HdNumberGhost.NAME))
	var view := _host.confirm_card
	var rect := view._panel.get_global_rect().merge(view._seal.get_global_rect())
	_bounds(rect)
	assert_false(rect.intersects(dice), str(rect, dice))
	assert_false(rect.intersects(f.hd_bar.get_global_rect()))
	assert_false(_hit(view._yes).intersects(_hit(view._no)))
	await _accept(view._no, ConfirmCardSpec.NO)
	f.close_facility()


func _shipyard(percent: int, pixels: Vector2i) -> void:
	var yard := _host.facility_view
	assert_true(yard.open_facility(HdMenuLayout.art, &"shipyard", 0, "里斯本", "船厂", "1522", 1000))
	var options: Array[MenuOption] = []
	for cmd: String in ["new_ship", "used_ship", "remodel", "repair", "sell", "invest"]:
		options.append(MenuOption.make(options.size(), TextRef.ui("facility.shipyard." + cmd)))
	_host.choose(MenuSpec.make(&"facility.shipyard", options))
	await wait_process_frames(6)
	_host.submit(Choice.answer(1))
	await wait_process_frames(2)
	yard.show_line("这艘船您看怎么样？开价 2,400 金币。", _host.get_ui_theme(), ParchmentSkin.INK)
	_host.choose(_deal())
	await wait_process_frames(7)
	_check_offer(yard)
	if percent in [80, 150]:
		UiScale.configure(UiScale.device_factor, 230 - percent, Vector2(pixels))
		UiScale.announce()
		await wait_process_frames(7)
		_check_offer(yard)
	await _accept(_host.confirm_card._no, ConfirmCardSpec.NO)
	yard.close_facility()
	await wait_process_frames(2)


func _check_offer(yard: FacilityView) -> void:
	var ghost := yard.get_node(HdNumberGhost.NAME) as HdMenuSnapshot
	assert_true(ghost.is_visible_in_tree())
	assert_eq(ghost.selected, 1)
	assert_true(yard.dialogue.is_visible_in_tree())
	var parent := ghost.get_global_rect()
	var card := _host.confirm_card
	var paper := card._panel.get_global_rect()
	var gear := Rect2(
		_safe.end.x - UiScale.px(16) - UiScale.target(PreferenceGear.GEAR.x),
		_safe.position.y + UiScale.px(8),
		UiScale.target(PreferenceGear.GEAR.x),
		UiScale.target(PreferenceGear.GEAR.y)
	)
	_bounds(paper.merge(parent))
	assert_lt(parent.end.x, paper.position.x)
	for box: Rect2 in [paper, parent]:
		for obstacle: Rect2 in [
			gear, yard.hd_bar.get_global_rect(), yard.dialogue.get_global_rect()
		]:
			assert_false(box.intersects(obstacle), str(_safe, " ", box, " ", obstacle))
	var dismiss := card._column.find_child("DealDismiss", true, false) as Button
	for button: Button in [card._yes, card._no, dismiss]:
		assert_true(paper.grow(1).encloses(_hit(button)))


func _check(pixels: Vector2i, dpi: float, safe: Rect2i) -> void:
	for percent: int in [80, 100, 125, 150]:
		await _screen(pixels, dpi, safe, percent)
		await _papers()
		await _table()
		await _shipyard(percent, pixels)


func test_tablets() -> void:
	await _check(Vector2i(3040, 1904), 2.75, Rect2i(0, 0, 3040, 1904))
	await _check(Vector2i(2360, 1640), 2.0, Rect2i(0, 0, 2360, 1600))
	await _check(Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496))
	await _check(Vector2i(2160, 1440), 2.0, Rect2i(54, 0, 2106, 1392))


func test_phones() -> void:
	await _check(Vector2i(1280, 720), 2.25, Rect2i(0, 0, 1280, 648))
	await _check(Vector2i(2400, 1080), 3.0, Rect2i(0, 0, 2400, 984))
	await _check(Vector2i(2556, 1179), 3.0, Rect2i(177, 0, 2202, 1116))
	await _check(Vector2i(2868, 1320), 3.0, Rect2i(186, 0, 2496, 1257))
	await _check(Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1320))
