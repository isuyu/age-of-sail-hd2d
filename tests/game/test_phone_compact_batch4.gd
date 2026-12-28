# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 用实际视口与节点全局矩形核对手机手势区、平板热区及桌面触屏布局。
extends HdReleaseTest

const AIR: Vector2i = Vector2i(2360, 1640)
const IPAD: Vector2i = Vector2i(2048, 1536)
const Y700: Vector2i = Vector2i(3040, 1904)
const S22: Vector2i = Vector2i(3088, 1440)
const SMALL: Vector2i = Vector2i(2400, 1080)
const MAX_PHONE: Vector2i = Vector2i(2868, 1320)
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


func _device(pixels: Vector2i, small_factor: float = 2.75) -> void:
	var safe: Rect2i = Rect2i(Vector2i.ZERO, pixels)
	var device: float = 1.0
	UiScale.mobile_layout = pixels != DESKTOP
	match pixels:
		IPAD, AIR:
			device = 2.0
			safe.size.y -= 40
		Y700:
			device = 2.75
		SMALL:
			device = small_factor
		MAX_PHONE:
			device = 3.0
			safe = Rect2i(186, 0, 2496, 1257)
		S22:
			device = 3.75
			safe = Rect2i(100, 0, 2988, 1440)
		IPHONE:
			device = 3.0
			safe = Rect2i(177, 0, 2202, 1116)
	DisplayLayout.set_safe_area_source(func() -> Array: return [safe, pixels, true])
	await use_size(pixels)
	UiScale.configure(device, 100, Vector2(pixels))
	_room = DisplayLayout.control_safe_rect(Vector2(pixels))
	var expected: Rect2 = Rect2(safe)
	if pixels == S22 or pixels == SMALL:
		expected.size.y -= 32 * device
	assert_eq(_room, expected)
	assert_eq(UiScale.is_tablet(), pixels in [Y700, IPAD, AIR])
	assert_eq(UiScale.is_compact(), pixels in [S22, IPHONE, SMALL, MAX_PHONE])
	_host = GameUi.new()
	add_child_autofree(_host)
	_host.text_service = TextService.load_from("res://content/text")


func _inside(control: Control) -> void:
	var rect: Rect2 = control.get_global_rect()
	assert_true(_room.grow(0.1).encloses(rect), "%s %s 超出 %s" % [control.name, rect, _room])


func _hot(control: Control, desktop: float) -> void:
	_inside(control)
	assert_true(control.is_visible_in_tree(), str(control.name))
	var rect: Rect2 = control.get_global_rect()
	if UiScale.mobile_layout:
		assert_gte(rect.size.y, UiScale.target(), "%s %s" % [control.name, rect])
	else:
		assert_almost_eq(rect.size.y, desktop, 0.01, str(control.name))


func _apart(a: Control, b: Control) -> void:
	assert_false(
		a.get_global_rect().intersects(b.get_global_rect()),
		"%s %s 与 %s %s 相交" % [a.name, a.get_global_rect(), b.name, b.get_global_rect()]
	)


## 已迁移清单的铜条只提示触屏滚动，桌面保留拖动。无溢出时不展示假滚条。
func _check_list(scroll: ScrollContainer) -> void:
	var bar := scroll.get_v_scroll_bar()
	assert_null(scroll.get_node_or_null("Rivets"))
	assert_eq(bar.visible, bar.max_value > bar.page)
	if not bar.visible:
		return
	assert_eq(
		bar.mouse_filter,
		Control.MOUSE_FILTER_IGNORE if UiScale.mobile_layout else Control.MOUSE_FILTER_STOP
	)
	assert_true(scroll.get_global_rect().grow(1).encloses(bar.get_global_rect()))
	var at := scroll.get_global_rect().get_center()
	await RealInput.wheel(get_tree(), get_viewport(), at, false)
	assert_gt(scroll.scroll_vertical, 0)
	await RealInput.wheel(get_tree(), get_viewport(), at, true)
	assert_eq(scroll.scroll_vertical, 0)


# 141–144 用实物控件及旋转后的牌背外接矩形，避免只测空白牌桌。
func _check_skip(board: HdDuelDeckBoard, spec: DeckDuelSpec, gear: Rect2) -> void:
	var lesson: HdDuelDeckTutorial = board.tutorial
	for step: StringName in [
		DeckDuelTutorial.BUBBLE,
		DeckDuelTutorial.ASK,
		DeckDuelTutorial.WRONG,
		DeckDuelTutorial.EXPLAIN
	]:
		spec.tutorial = DeckDuelTutorial.step_info(1, 11, "出牌与距离", step, "先选择一张手牌，查看招式与攻击距离。", [])
		board.show_spec(spec)
		await wait_process_frames(4)
		var skip: Rect2 = lesson._skip.get_global_rect()
		_hot(lesson._skip, 50.0)
		assert_gte(skip.size.x, UiScale.target())
		assert_false(skip.intersects(gear))
		assert_true(board._used_title.is_visible_in_tree())
		_apart(lesson._skip, board._used_title)
		assert_gt(board._enemy_backs.get_child_count(), 0)
		for node: Node in board._enemy_backs.get_children():
			var card: Control = node as Control
			var rotated: Rect2 = card.get_global_transform() * Rect2(Vector2.ZERO, card.size)
			assert_false(skip.intersects(rotated), "%s %s 牌背 %s" % [step, skip, rotated])
		if step == DeckDuelTutorial.EXPLAIN:
			_apart(lesson._skip, lesson._explain)
		else:
			assert_true(lesson._bubble.visible)
			_apart(lesson._skip, lesson._bubble)
	print(
		"B4 跳过 ",
		screen,
		" ",
		lesson._skip.get_global_rect(),
		" 已出 ",
		board._used_title.get_global_rect()
	)


func _tutorial() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 120
	add_child_autofree(layer)
	var board: HdDuelDeckBoard = HdDuelDeckBoard.new()
	layer.add_child(board)
	var table: DeckDuelFlow.Table = DeckDuelTutorial.arranged_table(DeckDuelTutorial.load_script())
	var spec: DeckDuelSpec = DeckDuelFlow.turn_spec(table, &"")
	spec.tutorial = DeckDuelTutorial.step_info(
		1, 11, "教学", DeckDuelTutorial.BUBBLE, "观察对方的动作。", ["rail"]
	)
	board.show_spec(spec)
	await wait_process_frames(5)
	var lesson: HdDuelDeckTutorial = board.tutorial
	_hot(lesson._skip, 50.0)
	_apart(lesson._skip, lesson._bubble)
	var gear: Rect2 = Rect2(
		_room.end.x - PreferenceGear.slot_width(),
		_room.position.y,
		PreferenceGear.slot_width(),
		PreferenceGear.bottom()
	)
	assert_false(gear.intersects(lesson._skip.get_global_rect()))
	if UiScale.mobile_layout:
		await _check_skip(board, spec, gear)
	spec.tutorial = DeckDuelTutorial.step_info(11, 11, "", DeckDuelTutorial.END, "", [])
	board.show_spec(spec)
	await wait_process_frames(6)
	_inside(lesson._end)
	_inside(lesson._end_scroll)
	assert_gt(lesson._end_scroll.size.y, 0.0)
	await _check_list(lesson._end_scroll)
	for action: Button in [lesson._start, lesson._again]:
		_hot(action, UiScale.ui_px(44))
		_apart(action, lesson._end_scroll)
	_apart(lesson._again, lesson._start)
	_apart(lesson._end_title, lesson._end_scroll)
	if not UiScale.mobile_layout:
		assert_almost_eq(lesson._end.get_global_rect().get_center().x, _room.get_center().x, 1.0)
	layer.queue_free()
	await wait_process_frames(2)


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
	var scroll: ScrollContainer = view.find_child("ShipScroll", true, false) as ScrollContainer
	await _check_list(scroll)
	_apart(scroll, view._quick)
	for tab: Button in view._tabs.tabs:
		_apart(scroll, tab)
	_apart(scroll, view.find_child("Back", true, false) as Control)
	_host.cancel()
	await wait_process_frames(2)


func _open(spec: MenuSpec) -> void:
	if _host.active:
		_host.cancel()
		await wait_process_frames(2)
	var ask: Callable = func() -> void: await _host.choose(spec)
	ask.call()
	await wait_process_frames(4)


func _side() -> MenuSpec:
	var side: MenuSpec = MenuSpec.make(&"city.sidebar.menu27")
	for index: int in 6:
		side.options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	return side


func _ships(ship_type: int = 1) -> RosterPickSpec:
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	for uid: int in [2000, 2001, 2002]:
		options.append(MenuOption.make(uid, TextRef.ui("fleet.ship", ["船%d" % uid])))
		rows.append({"ship_type": ship_type, "sub": TextRef.ui("fleet.captain.vacant")})
	var spec: RosterPickSpec = RosterPickSpec.make_roster(
		&"fleet.captain.ship", options, RosterPickSpec.SHIP, rows
	)
	spec.side = _side()
	spec.side_value = 0
	spec.ask = TextRef.ui("fleet.captain.ask_ship")
	return spec


func _people(parent: RosterPickSpec) -> RosterPickSpec:
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	for id: int in [0, 5, 7]:
		options.append(MenuOption.make(id, TextRef.ui("fleet.hero")))
		rows.append({"tag": TextRef.ui("fleet.post.vacant")} if id == 5 else {})
	var spec: RosterPickSpec = RosterPickSpec.make_roster(
		&"fleet.captain.person", options, RosterPickSpec.PERSON, rows
	)
	spec.side = parent.side
	spec.side_value = 0
	spec.parent = parent
	spec.parent_value = 2001
	spec.ask = TextRef.ui("fleet.captain.ask", ["白鸥号"])
	return spec


func _row(kind: StringName, goods: int, amount: int) -> LootDeskRow:
	return LootDeskRow.of(ShipCargoAmount.new(kind, goods, amount))


func _ship(uid: int, capacity: int, used: int) -> LootDeskShip:
	var ship: LootDeskShip = LootDeskShip.new()
	ship.uid = uid
	ship.name = TextRef.ui("combat.loot.fleet")
	ship.capacity = capacity
	ship.used = used
	return ship


func _desk(stage: StringName) -> LootDeskSpec:
	var desk: LootDeskSpec = LootDeskSpec.start()
	desk.stage = stage
	desk.money = 1240
	desk.rows = [_row(&"food", -1, 30), _row(&"water", -1, 25), _row(&"goods", 0, 12)]
	desk.ships = [_ship(1, 100, 94), _ship(2, 100, 40)]
	desk.ship = 1
	var target: LootDeskTarget = LootDeskTarget.new()
	target.id = 77
	target.name = TextRef.ui("combat.loot.fleet")
	target.durability = 42
	target.max_durability = 80
	target.crew = 18
	desk.targets = [target]
	desk.capture_left = 1
	return desk


func _roster_and_ledgers() -> void:
	var ships: RosterPickSpec = _ships()
	for roster: RosterPickSpec in [ships, _people(ships)]:
		await _open(roster)
		var card := A3Screens.of(_host).roster.stack.top()
		var scroll := card.scroll
		assert_null(scroll.get_node_or_null("Rivets"))
		_hot(card.close_button, UiScale.ui_px(44))
		_apart(card.close_button, scroll)
		if scroll.get_v_scroll_bar().visible:
			scroll.scroll_vertical = 9999
			await wait_process_frames(2)
			assert_gt(scroll.scroll_vertical, 0)
	for kind: StringName in [LedgerSpec.GOODS, LedgerSpec.MARKET]:
		var sheet: LedgerSpec = LedgerSpec.new(kind, [])
		for i: int in 4:
			var label: TextRef = TextRef.ui("ledger.goods")
			sheet.options.append(MenuOption.make(i, label))
			sheet.goods_names[i] = label
			sheet.quantities[i] = 30
		if kind == LedgerSpec.MARKET:
			sheet.statement = TextRef.ui("ledger.market")
			sheet.quotes.append(
				LedgerSpec.Line.new(TextRef.ui("ledger.goods"), &"goods", 1, 123, 134)
			)
		await _open(sheet)
		var ledger: HdLedgerView = A3Screens.of(_host).ledger
		var scroll: ScrollContainer = ledger.find_child("Choices", true, false) as ScrollContainer
		assert_false(scroll.has_node(^"Rivets"))
		_apart(scroll, ledger.back_button())
		_hot(ledger.back_button(), 0)
		var bar := scroll.get_v_scroll_bar()
		assert_eq(bar.is_visible_in_tree(), bar.max_value > bar.page)
		assert_eq(bar.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		for i: int in 3:
			_hot(ledger.rows()[i], 0)
			assert_true(
				scroll.get_global_rect().grow(1).encloses(ledger.rows()[i].get_global_rect())
			)
		if bar.max_value > bar.page:
			assert_eq(
				UiGeometry.pair_errors(scroll.get_child(0) as Control, bar, &"gutter"),
				PackedStringArray()
			)
			await RealInput.wheel(
				get_tree(), get_viewport(), scroll.get_global_rect().get_center(), false
			)
			assert_gt(scroll.scroll_vertical, 0)


func test_air_rounded_pool_and_real_overflow() -> void:
	await _device(AIR)
	for stage: StringName in [&"cargo", &"capture"]:
		var desk: LootDeskSpec = _desk(stage)
		await _open(desk)
		var scroll := _host.loot_desk.stack.top().scroll
		assert_null(scroll.get_node_or_null("Rivets"))
		var bar := scroll.get_v_scroll_bar()
		assert_lte(bar.max_value - bar.page, 1.0)
		for i: int in 8:
			if stage == &"cargo":
				desk.rows.append(_row(&"goods", i + 1, 1))
			else:
				desk.targets.append(desk.targets[0])
		await _open(desk)
		scroll = _host.loot_desk.stack.top().scroll
		assert_true(scroll.get_v_scroll_bar().visible)
		await _check_list(scroll)
		_apart(scroll, _host.loot_desk.stack.top().footer_bar)


func test_safe_edge_and_horizontal() -> void:
	await _device(S22)
	var layer: CanvasLayer = CanvasLayer.new()
	layer.offset = Vector2(8, 17)
	add_child_autofree(layer)
	for horizontal: bool in [false, true]:
		var scroll: ScrollContainer = ScrollContainer.new()
		scroll.position = _room.position - layer.offset + Vector2.ONE * 38
		scroll.size = _room.size - Vector2.ONE * 76
		layer.add_child(scroll)
		var content: Control = Control.new()
		content.custom_minimum_size = scroll.size * (Vector2(2, 1) if horizontal else Vector2(1, 2))
		scroll.add_child(content)
		var rivets: RivetScroll = RivetScroll.attach(scroll, null, horizontal)
		await wait_process_frames(4)
		for hint: FacilityScrollHint in [rivets.up, rivets.down]:
			assert_true(hint.visible)
			_apart(hint, scroll)
			var rect: Rect2 = hint.get_global_rect()
			rect.position += layer.offset
			assert_true(_room.encloses(rect))
			assert_eq(rect.size.x if horizontal else rect.size.y, 38.0)


func test_small_at_three() -> void:
	await _device(SMALL, 3.0)
	await _tutorial()
	await _supply()
	await _roster_and_ledgers()


func _screens(pixels: Vector2i) -> void:
	await _device(pixels)
	await _tutorial()
	await _supply()
	if UiScale.is_compact():
		await _roster_and_ledgers()


func test_y700() -> void:
	await _screens(Y700)


func test_air() -> void:
	await _screens(AIR)


func test_ipad() -> void:
	await _screens(IPAD)


func test_galaxy() -> void:
	await _screens(S22)


func test_max_phone() -> void:
	await _screens(MAX_PHONE)


func test_iphone() -> void:
	await _screens(IPHONE)


func test_small() -> void:
	await _screens(SMALL)


func test_touch_desktop() -> void:
	await _screens(DESKTOP)
