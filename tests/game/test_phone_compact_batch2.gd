# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 用实际视口与节点全局矩形核对手机手势区、平板热区及桌面触屏布局。
extends HdReleaseTest

const IPAD: Vector2i = Vector2i(2048, 1536)
const Y700: Vector2i = Vector2i(3040, 1904)
const S22: Vector2i = Vector2i(3088, 1440)
const IPHONE: Vector2i = Vector2i(2556, 1179)
const DESKTOP: Vector2i = Vector2i(1920, 1080)

var _touch: Callable
var _mobile: bool
var _form: int
var _art: ArtResolver
var _host: GameUi
var _room: Rect2


func before_each() -> void:
	_touch = UiScale.touch_probe
	_mobile = UiScale.mobile_layout
	_form = UiScale.form_override
	_art = HdMenuLayout.art
	await super.before_each()
	UiScale.touch_probe = func() -> bool: return true
	UiScale.form_override = -1
	HdMenuLayout.art = ArtResolver.new()


func after_each() -> void:
	if is_instance_valid(_host) and _host.active:
		_host.release_for_quit()
	HdMenuLayout.art = _art
	UiScale.touch_probe = _touch
	UiScale.mobile_layout = _mobile
	UiScale.form_override = _form
	DisplayLayout.reset_safe_area_source()
	await super.after_each()


func _device(pixels: Vector2i, inset: Rect2i = Rect2i()) -> void:
	var safe: Rect2i = Rect2i(Vector2i.ZERO, pixels)
	var device: float = 1.0
	UiScale.mobile_layout = pixels != DESKTOP
	match pixels:
		IPAD:
			device = 2.0
		Y700:
			device = 2.75
		S22:
			device = 3.75
			safe = Rect2i(100, 0, 2988, 1440)
		IPHONE:
			device = 3.0
			safe = Rect2i(177, 0, 2202, 1116)
	if inset.has_area():
		safe = inset
	DisplayLayout.set_safe_area_source(func() -> Array: return [safe, pixels, true])
	await use_size(pixels)
	UiScale.configure(device, 100, Vector2(pixels))
	_room = DisplayLayout.control_safe_rect(Vector2(pixels))
	assert_eq(_room, Rect2(100, 0, 2988, 1320) if pixels == S22 else Rect2(safe))
	assert_eq(UiScale.is_tablet(), pixels in [Y700, IPAD])
	assert_eq(UiScale.is_compact(), pixels == S22 or pixels == IPHONE)
	_host = GameUi.new()
	add_child_autofree(_host)
	_host.text_service = TextService.load_from("res://content/text")


func _inside(control: Control) -> void:
	var rect: Rect2 = control.get_global_rect()
	assert_true(_room.grow(0.1).encloses(rect), "%s %s 超出 %s" % [control.name, rect, _room])


func _height(button: Button, desktop: float) -> void:
	_inside(button)
	var height: float = button.get_global_rect().size.y
	if UiScale.mobile_layout:
		assert_gte(
			height, UiScale.target() - 0.01, "%s %s" % [button.name, button.get_global_rect()]
		)
	else:
		assert_almost_eq(height, desktop, 0.1, str(button.name))


func _supply() -> void:
	var spec: SupplyTableSpec = SupplyTableSpec.make_table(
		[MenuOption.make(SupplyTableSpec.TOGGLE, TextRef.ui("supply.load"))]
	)
	for uid: int in range(2000, 2010):
		spec.ships.append({"uid": uid, "ship_type": -1, "used": 85, "capacity": 120})
		for kind: StringName in HarborRules.KINDS:
			spec.options.append(MenuOption.make(spec.cells.size(), TextRef.ui("supply." + kind)))
			spec.cells.append({"uid": uid, "kind": kind, "stock_units": 10, "price": 5})
	spec.money = 100
	var answers: Array[Choice] = []
	var ask: Callable = func() -> void: answers.append(await _host.choose(spec))
	ask.call()
	await wait_process_frames(5)
	var view: SupplyTableView = A3Screens.of(_host).supply_table
	var bench: Control = view.get_node("Bench")
	_inside(bench)
	if UiScale.is_compact():
		assert_almost_eq(bench.get_global_rect().get_center().x, _room.get_center().x, 1.0)
	for tab: Button in view._tabs.tabs:
		_height(tab, 72)
	_height(view._quick, 52)
	var scroll: ScrollContainer = view.find_child("ShipScroll", true, false) as ScrollContainer
	var bar := scroll.get_v_scroll_bar()
	if bar.max_value > bar.page:
		assert_true(bar.is_visible_in_tree())
		_inside(bar)
		assert_false(bar.get_global_rect().intersects(view._quick.get_global_rect()))
	else:
		assert_true(scroll.get_global_rect().grow(1).encloses(view.cells()[-1].get_global_rect()))
	for index: int in 4:
		var button: Button = view.cells()[index]
		_height(button, 60)
		assert_true(scroll.get_global_rect().grow(1).encloses(button.get_global_rect()))
	if UiScale.mobile_layout:
		await RealInput.press(self, view.cells()[1])
		assert_eq(answers.size(), 1)
		if not answers.is_empty():
			assert_eq(answers[0].value, 1)
			answers.clear()
		await _number_card(view)
		# 规则层在数量卡取消后重新询问同一张表。
		ask.call()
		await wait_process_frames(4)
		bench = view.get_node("Bench")
		if UiScale.is_compact():
			assert_almost_eq(bench.get_global_rect().get_center().x, _room.get_center().x, 1.0)
	var back: Button = view.find_child("Back", true, false) as Button
	print(
		screen,
		" 补给 ",
		bench.get_global_rect(),
		" 页签/一键/格 ",
		view._tabs.tabs[0].size.y,
		"/",
		view._quick.size.y,
		"/",
		view.cells()[0].size.y
	)
	assert_not_null(back)
	_inside(back)
	assert_gte(back.size.y, HdNumberInput.touch_side())
	await RealInput.press(self, back)
	await wait_process_frames(2)
	assert_eq(answers.size(), 1)
	if not answers.is_empty():
		assert_true(answers[0].cancelled)


func _number_card(view: SupplyTableView) -> void:
	var area := SupplyTableView.available(view)
	var anchor := SupplyTableView.beside(_host)
	assert_true(_room.encloses(area))
	assert_almost_eq(anchor.position.y, area.position.y, 0.1)
	assert_almost_eq(anchor.end.x, area.end.x - SupplyTableView.ROOM_GAP, 0.1)
	var before := (view.get_node("Bench") as Control).get_global_rect()
	var replies: Array[Choice] = []
	var enter: Callable = func() -> void:
		replies.append(await _host.input_number(TextRef.ui("confirm.ask"), 0, 30))
	enter.call()
	await wait_process_frames(5)
	var bench: Control = view.get_node("Bench")
	var card: Rect2 = _host._panel.get_global_rect()
	assert_true(view.is_visible_in_tree())
	assert_true(_host._panel.is_visible_in_tree())
	_inside(_host._panel)
	assert_eq(bench.get_global_rect(), before)
	if card.intersects(before):
		assert_true(view.has_node("Shade"))
		assert_lte(card.end.y, view._spent.global_position.y + 0.5)
	else:
		assert_gte(card.position.x - before.end.x, SupplyTableView.ROOM_GAP - 0.5)
	print(screen, " 数量卡 ", card, " 表右缘 ", bench.get_global_rect().end.x)
	_host.cancel()
	await wait_process_frames(2)
	assert_eq(replies.size(), 1)
	if not replies.is_empty():
		assert_true(replies[0].cancelled)


func test_tablet_supply_card_respects_left_and_top_insets() -> void:
	await _device(Y700, Rect2i(78, 32, 2890, 1860))
	await _supply()


func test_phone_supply_card_respects_top_inset() -> void:
	await _device(IPHONE, Rect2i(177, 24, 2202, 1092))
	await _supply()


func _fleet() -> void:
	var shell: FleetPanelShell = FleetPanelShell.new()
	add_child_autofree(shell)
	shell.build(HdMenuLayout.art, "舰队", UiScale.factor / 1.5)
	await wait_process_frames(2)
	_height(shell._done, 60)
	assert_true(shell._panel.get_global_rect().grow(0.1).encloses(shell._done.get_global_rect()))
	var panel: Rect2 = shell._panel.get_global_rect()
	var done: Rect2 = shell._done.get_global_rect()
	var margin: float = panel.end.y - done.end.y
	var k: float = UiScale.factor / 1.5 * shell._panel.scale.y
	assert_almost_eq(margin, (28.0 if UiScale.mobile_layout else 14.0) * k, 0.1)
	if UiScale.mobile_layout:
		var rule: Control = shell._body.get_node("FootRule")
		assert_gte(done.position.y - rule.get_global_rect().end.y, 10.0 * k)
	_inside(shell._panel)
	print(screen, " 舰队完成 ", done, " 底距 ", margin)
	shell.hide()


func test_ipad_footer_clearance() -> void:
	await _device(IPAD)
	await _fleet()


func test_y700_supply_and_fleet() -> void:
	await _device(Y700)
	await _supply()
	await _fleet()


func test_android_supply_and_fleet() -> void:
	await _device(S22)
	await _supply()
	for percent: int in [100, 125, 150]:
		UiScale.configure(3.75, percent, Vector2(S22))
		await _fleet()


func test_ios_supply_and_fleet() -> void:
	await _device(IPHONE)
	await _supply()
	await _fleet()


func _battle() -> void:
	var hud: HdBattleHud = HdBattleHud.new()
	add_child_autofree(hud)
	hud.setup(HdMenuLayout.art, Theme.new(), _host.label, 1)
	var state: BattleHudState = BattleHudState.new()
	state.menu = CombatHudMenu.new()
	state.menu.id = &"combat.command"
	for index: int in 8:
		state.menu.options.append(CombatHudOption.make("指令", &"move", index))
	state.own = CombatHudUnit.new()
	state.enemy = CombatHudUnit.new()
	hud.show_state(state)
	await wait_process_frames(4)
	_inside(hud.command_panel)
	if UiScale.mobile_layout:
		var inset: float = 8 * UiScale.factor / 1.5
		var column: Rect2 = hud.command_panel.get_global_rect()
		assert_gte(column.position.x, _room.position.x + inset - 0.1)
		assert_lte(column.end.x, _room.end.x - inset + 0.1)
	_inside(hud.own_panel)
	_inside(hud.enemy_panel)
	assert_false(hud.command_panel.get_global_rect().intersects(hud.enemy_panel.get_global_rect()))
	assert_eq(hud.buttons.size(), 8)
	for button: Button in hud.buttons:
		# 齿轮底沿 + 间隔后剩 548 像素，八行各 68 减去行距 2。
		_height(button, 66)
		assert_true(hud.command_panel.get_global_rect().grow(1).encloses(button.get_global_rect()))
	hud.orders.set_done_text("完成", "返回")
	hud.orders.show_orders("命令", [PackedStringArray(["目标", "旗舰"])])
	await wait_process_frames(3)
	_inside(hud.orders.panel)
	_inside(hud.orders.title)
	for row: Button in hud.orders.rows:
		_height(row, 56)
	_height(hud.orders.done_button, 54)
	_height(hud.orders.back_button, 54)
	print(
		screen,
		" 海战指令/命令行/返回 ",
		hud.buttons[0].size.y,
		"/",
		hud.orders.rows[0].size.y,
		"/",
		hud.orders.back_button.size.y,
		" 指令栏 ",
		hud.command_panel.get_global_rect()
	)
	hud.orders.close()
	state.menu = null
	state.pick_attacking = true
	state.pick_action = 1
	hud.show_state(state)
	await wait_process_frames(3)
	hud.place_target([])
	_inside(hud.hint_strip)
	_inside(hud.target_card)


func test_y700_battle() -> void:
	await _device(Y700)
	await _battle()


func test_android_battle() -> void:
	await _device(S22)
	await _battle()


func test_android_large_battle_layout() -> void:
	await _device(S22)
	for percent: int in [125, 150]:
		UiScale.configure(3.75, percent, Vector2(S22))
		await _battle()


func test_ios_battle() -> void:
	await _device(IPHONE)
	await _battle()


func _duel() -> void:
	var table: DeckDuelFlow.Table = DeckDuelFlow.Table.new()
	table.catalog = DeckDuelCatalog.load_default()
	table.rng = GameRng.create_ext(5)
	var me: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, 20, 0, 0)
	me.set_hero(&"original:person:0")
	var foe: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, 10, 0, 0)
	table.game = DeckDuelMatch.new(table.catalog, me, foe)
	table.game.deal(table.rng)
	var spec: DeckDuelSpec = DeckDuelFlow.turn_spec(table, &"attack")
	var board: HdDuelDeckBoard = HdDuelDeckBoard.new()
	add_child_autofree(board)
	board.show_spec(spec)
	await wait_process_frames(4)
	var hand: HdDuelDeckHand = board.hand
	# 桌面牌表设计高 46，原有字体与样式可能使控件最小高更大。
	_height(hand.table_button, maxf(46, hand.table_button.get_combined_minimum_size().y))
	assert_gt(hand.discs.size(), 0)
	for disc: HdDuelDeckRound in hand.discs:
		_inside(disc)
		assert_false(hand.table_button.get_global_rect().intersects(disc.get_global_rect()))
	if UiScale.mobile_layout:
		hand.selected = hand.cards.size()
		hand._refresh()
		for button: Button in [hand.confirm_button, hand.cancel_button]:
			_height(button, 0)
			for disc: HdDuelDeckRound in hand.discs:
				assert_false(button.get_global_rect().intersects(disc.get_global_rect()))
		hand.selected = 0
		hand._refresh()
		for button: Button in [hand.confirm_button, hand.cancel_button]:
			_height(button, 0)
			assert_false(hand.goal_rect(hand.cards[0]).intersects(button.get_global_rect()))
	spec.finished = 1
	board.show_spec(spec)
	await wait_process_frames(4)
	_height(board._result_button, 74 if HdDuelDeckEndArt.ready() else 64)
	print(
		screen,
		" 牌表 ",
		hand.table_button.get_global_rect(),
		" 继续 ",
		board._result_button.get_global_rect()
	)
	board.hide()


func test_y700_duel() -> void:
	await _device(Y700)
	await _duel()


func test_android_duel() -> void:
	await _device(S22)
	await _duel()


func test_ios_duel() -> void:
	await _device(IPHONE)
	await _duel()


func _touch_at(index: int, point: Vector2, pressed: bool, canceled: bool = false) -> void:
	var event: InputEventScreenTouch = InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	get_viewport().push_input(event, true)


func _drag(index: int, point: Vector2) -> void:
	var event: InputEventScreenDrag = InputEventScreenDrag.new()
	event.index = index
	event.position = point
	get_viewport().push_input(event, true)


func _chart_interruptions(view: SeaChartView, center: Vector2, step: Vector2) -> void:
	_touch_at(0, center, true)
	_touch_at(0, center, false, true)
	assert_true(view._fingers.is_empty())
	assert_false(view._pressed)
	_touch_at(0, center, true)
	_touch_at(1, center, true)
	var zoom: float = view.camera.zoom
	_drag(1, center + step)
	assert_eq(view.camera.zoom, zoom, "两指起点重合时忽略零距离")
	_touch_at(2, center - step, true)
	_drag(2, center - step * 2)
	assert_eq(view.camera.zoom, zoom, "第三指不参与缩放")
	_touch_at(2, center - step * 2, false)
	assert_eq(view._fingers.size(), 2)
	_drag(1, center + step * 1.5)
	assert_gt(view.camera.zoom, zoom)
	_touch_at(1, center + step * 1.5, false, true)
	assert_true(view._panning)
	_touch_at(0, center, false)
	assert_false(view._panning)
	for reason: int in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_touch_at(0, center, true)
		_touch_at(1, center - step, true)
		assert_true(view._pressed and view._panning)
		view.notification(reason)
		assert_true(view._fingers.is_empty())
		assert_false(view._pressed or view._panning)
		_touch_at(0, center, false)
		_touch_at(1, center - step, false)
	_touch_at(0, center, true)
	view.hide()
	assert_true(view._fingers.is_empty())
	assert_false(view._pressed or view._panning)
	view.show()
	_touch_at(0, center, false)
	zoom = view.camera.zoom
	await RealInput.wheel(get_tree(), get_viewport(), center, false)
	assert_lt(view.camera.zoom, zoom, "触屏中断后仍能用滚轮缩放")


func _chart() -> void:
	var spec: SeaChartSpec = SeaChartSpec.new()
	spec.id = SeaChartSpec.SELECT
	spec.cell = Vector2i(10, 13)
	spec.charted.resize(SeaChartRules.ROWS * SeaChartRules.STRIDE)
	spec.charted.fill(false)
	var tiles: PackedByteArray = PackedByteArray()
	tiles.resize(2160 * 1080)
	spec.map = WorldMapDef.new(2160, 1080, tiles)
	var view: SeaChartView = _host.sea_chart
	var answers: Array[Choice] = []
	var ask: Callable = func() -> void: answers.append(await _host.choose(spec))
	ask.call()
	await wait_process_frames(4)
	var map: Rect2 = view._overlay.get_global_rect()
	_height(view._back, 52)
	var previous: Rect2
	for button: Button in view._zoom_buttons:
		_height(button, 60)
		if UiScale.mobile_layout:
			var rect := button.get_global_rect()
			assert_gt(rect.position.y, map.end.y)
			assert_almost_eq(rect.position.y, view._back.global_position.y, 0.1)
			assert_almost_eq(rect.size.y, view._back.size.y, 0.1)
			assert_false(rect.intersects(view._back.get_global_rect()))
		else:
			assert_true(map.encloses(button.get_global_rect()))
		assert_false(previous.intersects(button.get_global_rect()))
		previous = button.get_global_rect()
	print(screen, " 海图缩放 ", previous, " 返回 ", view._back.get_global_rect())
	if UiScale.mobile_layout:
		assert_false(view._hints.get_global_rect().intersects(view._back.get_global_rect()))
		view.camera.zoom = 2.0
		view.camera.center = Vector2(0.5, 0.5)
		var center: Vector2 = map.get_center()
		var step: Vector2 = Vector2(100, 0)
		_touch_at(0, center - step, true)
		_touch_at(1, center + step, true)
		_drag(1, center + step * 2)
		assert_almost_eq(view.camera.zoom, 3.0, 0.01)
		_touch_at(1, center + step * 2, false)
		_touch_at(0, center - step, false)
		var before: Vector2 = view.camera.center
		_touch_at(0, center, true)
		_drag(0, center + step)
		_touch_at(0, center + step, false)
		assert_ne(view.camera.center, before)
		await _chart_interruptions(view, center, step)
		assert_true(answers.is_empty(), "平移、捏合、中断和滚轮均不选格")
	await RealInput.press(self, view._back)
	assert_eq(answers.size(), 1)
	if not answers.is_empty():
		assert_true(answers[0].cancelled)


func test_android_chart() -> void:
	await _device(S22)
	await _chart()


func test_ios_chart() -> void:
	await _device(IPHONE)
	await _chart()


func test_desktop_touch_uses_design_sizes() -> void:
	await _device(DESKTOP)
	await _chart()
	await _supply()
	await _fleet()
	await _duel()
	await _battle()
