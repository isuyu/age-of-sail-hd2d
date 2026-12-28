# 验收：ACC-X-DEVICE、ACC-M05-CITY。接真实交互口，检查预览与提交的边界。
extends HdReleaseTest

const Orders = preload("res://tests/flows/test_city_fleet_orders.gd")
var _saved: Array
var _host: GameUi
var _orders: Orders
var _ctx: FlowContext
var _answers: Array[Choice] = []


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	_saved = [
		UiScale.mobile_layout,
		UiScale.form_override,
		UiScale.touch_probe,
		HdMenuLayout.art,
		HdMenuLayout.bottom_align,
		HdSubPanel.ship_summary,
		HdKeyHints.last_device
	]
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return true
	HdMenuLayout.art = ArtResolver.new()
	HdMenuLayout.bottom_align = true
	HdKeyHints.last_device = &"touch"
	await use_size(Vector2i(1280, 720))
	UiScale.configure(2.25, 100, Vector2(1280, 720))
	_host = GameUi.new()
	add_child_autofree(_host)
	_host.text_service = TextService.load_from("res://content/text")
	_host.answered.connect(func(answer: Choice) -> void: _answers.append(answer))
	_answers.clear()
	var box := GameTextBox.new()
	add_child_autofree(box)
	_orders = Orders.new()
	add_child_autofree(_orders)
	_orders.before_each()
	var data := _orders.data
	var state := _orders.port_state()
	var bus := EventBus.new()
	_ctx = FlowContext.new(
		state, data, GameInteraction.new(_host, box), bus, Services.for_state(state, data, bus)
	)
	HdSubPanel.ship_summary = func(uid: int, key: StringName) -> Dictionary:
		return ShipSummary.of(_host, _ctx, uid, key)
	_host.reference_resolver = func(ref: TextRef) -> TextRef:
		if ref.id == &"ui:fleet.ship":
			return TextRef.ui("name.value", ["海燕%d" % ref.args[0]])
		return ref


func after_each() -> void:
	if _host.active:
		_host.release_for_quit()
	UiScale.mobile_layout = _saved[0]
	UiScale.form_override = _saved[1]
	UiScale.touch_probe = _saved[2]
	HdMenuLayout.art = _saved[3]
	HdMenuLayout.bottom_align = _saved[4]
	HdSubPanel.ship_summary = _saved[5]
	HdKeyHints.last_device = _saved[6]
	await super.after_each()


func test_last_pick_keeps_order_on_cancel_then_answers_219_once() -> void:
	var ships := _orders.uids(_ctx.state)
	FormationFlow.run(_ctx)
	await wait_process_frames(4)
	var board := A3Screens.of(_host).fleet_formation
	board._pick(2)
	await wait_process_frames(3)
	board._pick(0)
	await wait_process_frames(3)
	assert_true(await click_control(board.cards()[0]))
	await wait_process_frames(2)
	assert_eq(board.stack.depth(), 2)
	assert_eq(_answers.size(), 2)
	assert_eq(_orders.uids(_ctx.state), ships)
	await click(board.stack.top().get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	await wait_process_frames(2)
	assert_eq(board.stack.depth(), 1)
	assert_eq(board.spec().lineup.size(), 2)
	assert_eq(_answers.size(), 2)
	assert_true(await click_control(board.undo_button()))
	await wait_process_frames(2)
	assert_eq(board.spec().lineup.size(), 1)
	assert_true(await click_control(board.done_button()))
	await wait_process_frames(3)
	assert_true(await click_control(board.stack.top().initial_focus))
	await wait_process_frames(4)
	assert_false(_host.active)
	assert_eq(_answers.size(), 5)
	assert_eq(_answers[3].value, FormationFlow.DONE)
	assert_eq(_answers[4].value, ConfirmCardSpec.YES)
	assert_eq(_orders.uids(_ctx.state), [ships[2], ships[0], ships[1]])


func test_back_from_first_slot_leaves_formation() -> void:
	FormationFlow.run(_ctx)
	await wait_process_frames(3)
	await click(Vector2(20, 20), MOUSE_BUTTON_RIGHT)
	await wait_process_frames(2)
	assert_false(_host.active)
	assert_eq(_answers.size(), 1)
	assert_true(_answers[0].cancelled)


func test_crew_balance_writes_ratios_and_exit_keeps_changes() -> void:
	var ship := _ctx.state.player_fleet().ships[0]
	ship.crew = 101
	var inv := ShipRules.inventory(_ctx.state, ship.ship_uid)
	inv.sailing_crew_percent = 80
	inv.secondary_crew_percent = 5
	CrewAssignFlow.run(_ctx, _ctx.services.fleet, ship.ship_uid)
	await wait_process_frames(3)
	var view := A3Screens.of(_host).duty
	assert_true(await click_control(view._balance))
	await wait_process_frames(4)
	assert_eq(view._crew_ratios, [34, 33, 33])
	assert_eq(inv.sailing_crew_percent, 34)
	assert_eq(inv.secondary_crew_percent, 33)
	assert_eq(_answers.size(), 2)
	assert_true(await click_control(view.sheet.back))
	await wait_process_frames(2)
	assert_true(_answers[-1].cancelled)
	assert_false(_host.active)
	assert_eq(inv.sailing_crew_percent, 34)


func test_scrap_requires_explicit_danger_action() -> void:
	var ships := _orders.uids(_ctx.state)
	ScrapShipFlow.run(_ctx)
	await wait_process_frames(4)
	var view := A3Screens.of(_host).info_card
	assert_true(_host._buttons[0].disabled)
	assert_not_null(_host._buttons[0].find_child("Ship", true, false))
	assert_true(await click_control(_host._buttons[1]))
	await wait_process_frames(3)
	assert_eq(view.leaf.depth(), 2)
	var review := view.leaf.top()
	assert_eq(review.initial_focus, review.footer_bar.get_child(0))
	assert_true(await click_control(review.initial_focus))
	await wait_process_frames(3)
	assert_eq(_orders.uids(_ctx.state), ships)
	assert_eq(view.leaf.depth(), 1)
	assert_true(await click_control(_host._buttons[1]))
	await wait_process_frames(3)
	assert_true(await click_control(view.leaf.top().footer_bar.get_child(1) as Button))
	await wait_process_frames(3)
	assert_eq(_orders.uids(_ctx.state), [ships[0], ships[2]])
	assert_true(await click_control(view.leaf.top().close_button))
	assert_false(_host.active)


func _root_menu(key: StringName) -> void:
	var root := MenuSpec.make(key)
	for i: int in 4:
		root.options.append(MenuOption.make(i, TextRef.ui("common.yes")))
	_host.choose(root)
	await wait_process_frames(4)
	_host.submit(Choice.answer(0))
	HdNumberGhost.restore_root(_host)
	assert_false(_host.facility_view.has_node(HdNumberGhost.NAME))
	assert_false(_host.facility_view.has_meta(HdNumberGhost.STASH))


func test_facility_paper_and_bank_pair_leave_no_snapshot() -> void:
	var facility := _host.facility_view
	facility.open_facility(HdMenuLayout.art, &"guild", 0, "里斯本", "公会", "1522", 1000)
	await _root_menu(&"facility.guild")
	var spec := InfoCardSpec.card(TextRef.ui("common.yes"))
	spec.lines([TextRef.ui("common.no")])
	_host.choose(spec)
	await wait_process_frames(4)
	var card := A3Screens.of(_host).info_card._paper
	var room := HdModalStack.stage(DisplayLayout.control_safe_rect(Vector2(screen)), facility)
	var lane := HdModalStack.beside_clerk(room, facility, card.size)
	assert_almost_eq(card.get_global_rect().get_center(), lane.get_center(), Vector2.ONE)
	assert_true(lane.grow(1).encloses(card.get_global_rect()))
	assert_true(await click_control(card.close_button))
	assert_false(_host.active)
	facility.close_facility()
	BankLedger.attach(facility, _ctx)
	facility.open_facility(HdMenuLayout.art, &"bank", 0, "里斯本", "银行", "1522", 1000)
	await _root_menu(&"facility.bank")
	_host.input_number(TextRef.ui("facility.bank.deposit"), 0, 1000)
	await wait_process_frames(5)
	var book := BankLedger.find(facility).get_global_rect()
	var amount := _host._panel.get_global_rect()
	assert_false(facility.has_node(HdNumberGhost.NAME))
	assert_false(book.intersects(amount))
	var bust := facility.clerk.get_global_rect()
	var head := Rect2(
		bust.position + bust.size * Vector2(0.14, 0.03), bust.size * Vector2(0.68, 0.48)
	)
	var pair := book.merge(amount)
	assert_false(pair.intersects(head))
	assert_gte(
		pair.position.y, facility.hd_bar.get_global_rect().end.y + ceilf(8 * UiScale.ui_unit())
	)
	assert_true(DisplayLayout.control_safe_rect(Vector2(screen)).encloses(pair))
	_host.cancel()
	facility.close_facility()
