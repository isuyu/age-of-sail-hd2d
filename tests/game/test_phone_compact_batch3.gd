# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 用实际视口与节点全局矩形核对手机手势区、平板热区及桌面触屏布局。
extends HdReleaseTest

const TABLET: Vector2i = Vector2i(2560, 1600)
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
var _sizes: Dictionary[String, float] = {}


func before_each() -> void:
	_sizes.clear()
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
		IPAD, AIR:
			device = 2.0
		TABLET:
			device = 2.5
		Y700:
			device = 2.75
		SMALL:
			device = 2.75
		MAX_PHONE:
			device = 3.0
			safe = Rect2i(177, 0, 2514, 1257)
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
	var expected: Rect2 = Rect2(safe)
	if pixels == S22 or pixels == SMALL:
		expected.size.y -= 32 * device
	assert_eq(_room, expected)
	assert_eq(UiScale.is_tablet(), pixels in [Y700, IPAD, TABLET, AIR])
	assert_eq(UiScale.is_compact(), pixels in [S22, IPHONE, SMALL, MAX_PHONE])
	_host = GameUi.new()
	add_child_autofree(_host)
	_host.text_service = TextService.load_from("res://content/text")


func _inside(control: Control) -> void:
	var rect: Rect2 = control.get_global_rect()
	assert_true(_room.grow(0.1).encloses(rect), "%s %s 超出 %s" % [control.name, rect, _room])


func _open(spec: MenuSpec) -> void:
	if _host.active:
		_host.cancel()
		await wait_process_frames(1)
	var ask: Callable = func() -> void: await _host.choose(spec)
	ask.call()
	await wait_process_frames(3)


func _hot(node: Control, desktop: float = 0.0) -> void:
	assert_true(node.is_visible_in_tree(), str(node.name))
	_inside(node)
	var rect: Rect2 = node.get_global_rect()
	var side: float = minf(rect.size.x, rect.size.y)
	if UiScale.mobile_layout:
		assert_gte(side, UiScale.target() - 0.01, "%s %s %s" % [screen, node.name, rect])
	elif desktop > 0:
		assert_almost_eq(rect.size.y, desktop, 0.1, str(node.name))
	if desktop > 0:
		_sizes[str(node.name)] = snappedf(side, 0.01)


func _group(nodes: Array[Control]) -> void:
	for i: int in nodes.size():
		_hot(nodes[i])
		for j: int in i:
			assert_false(
				nodes[i].get_global_rect().intersects(nodes[j].get_global_rect()),
				(
					"%s %s 与 %s %s 重叠"
					% [
						nodes[i].name,
						nodes[i].get_global_rect(),
						nodes[j].name,
						nodes[j].get_global_rect()
					]
				)
			)


func _find(view: Control, key: String) -> Control:
	return view.find_child(key, true, false) as Control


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


func _cabin() -> CabinSpec:
	var spec: CabinSpec = CabinSpec.make_cabins(TextRef.ui("shipyard.cabins.title"))
	spec.ship_name = TextRef.ui("common.yes")
	spec.crew_min = 15
	spec.crew_max = 90
	spec.gun_slots = 30
	spec.crew = 60
	spec.guns = 16
	spec.charge = true
	spec.preview = func(crew: int, guns: int) -> Dictionary:
		return {
			"valid": true,
			"cargo_capacity": 450 - crew - guns,
			"overload": false,
			"guns_removed": maxi(0, 16 - guns),
			"fee": 3200,
			"cash_after": 4580 - (3200),
		}
	return spec


func _materials() -> MaterialPickSpec:
	var entries: Array[MenuOption] = []
	for index: int in 4:
		entries.append(MenuOption.make(index, ShipyardNewFlow.material_name(index)))
	var spec: MaterialPickSpec = MaterialPickSpec.make_materials(
		entries, TextRef.ui("facility.shipyard.new_ship")
	)
	spec.ship_type = -1
	spec.cargo = 600
	spec.crew_min = 20
	spec.crew_max = 120
	spec.cannons = 40
	spec.prices.assign([38000, 36800, 38800, 40400])
	spec.durabilities.assign([70, 60, 75, 85])
	return spec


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


func _popup_action(button: Control, desktop: float) -> void:
	var face: Rect2 = UiGeometry.rects(button).face
	assert_between(face.size.x / face.size.y, 2.8, 3.6)
	var extra := int(desktop - face.size.y) % 2
	_hot(button, desktop + extra)
	assert_eq(fmod(button.size.y - face.size.y, 2.0), 0.0)
	if UiScale.mobile_layout:
		assert_gte(button.size.y, HdNumberInput.touch_side())


func _loot() -> void:
	var view: LootDeskView = _host.loot_desk
	await _open(_desk(&"summary"))
	_popup_action(_find(view, "LootStart"), UiScale.ui_px(44))
	await _open(_desk(&"cargo"))
	_inside(_find(view, "LootSheet"))
	_group(
		[
			_find(view, "Pool0"),
			_find(view, "Pool1"),
			_find(view, "LootAll"),
			_find(view, "LootFinish")
		]
	)
	await RealInput.press(self, _find(view, "Pool0") as Button)
	await wait_process_frames(3)
	var controls: Array[Control] = [view._slider, view._amount.get_line_edit(), view._load]
	for key: String in ["Step-10", "Step-1", "Step1", "Step10", "Fill", "Prev", "Next"]:
		controls.append(_find(view, key))
	_group(controls)
	assert_gt(view._slider.size.x, view.stack.top().size.x * 0.8)
	var capture: LootDeskSpec = _desk(&"capture")
	for i: int in 5:
		capture.rows.append(_row(&"goods", i + 1, 3))
	for i: int in 2:
		capture.ships.append(_ship(i + 3, 100, 50))
	for i: int in 4:
		capture.targets.append(capture.targets[0])
	await _open(capture)
	assert_null(_find(view, "LootSheet"))
	_inside(_find(view, "LootCapture"))
	_group([_find(view, "LootCaptureFinish"), _find(view, "Close"), _find(view, "Target77")])


func _supply_and_duel(state: GameState) -> void:
	state.player.money = 42640
	state.player_fleet().ships[0].crew = 115
	state.party.water_percent = 100
	state.party.food_percent = 100
	await _open(FleetSupplySpec.create(FleetSupplyPlan.capture(state, 30)))
	var view: FleetSupplyView = A3Screens.of(_host).fleet_supply
	_inside(_find(view, "Bench"))
	var controls: Array[Control] = []
	for key: String in [
		"Details",
		"Mode0",
		"Mode1",
		"Mode2",
		"Less",
		"More",
		"Days",
		"DaySlider",
		"Days10",
		"Days30",
		"Days60",
		"Days90",
		"Days0",
		"Back",
		"ConfirmSupply"
	]:
		controls.append(_find(view, key))
	_group(controls)
	_hot(controls[0], UiScale.ui_px(44))
	_hot(controls[1], UiScale.ui_px(44))
	var left := _find(view, "Controls").get_global_rect()
	var bill := _find(view, "Bill").get_global_rect()
	assert_lte(left.end.x, bill.position.x)
	assert_true(left.grow(1).encloses(_find(view, "Days").get_global_rect()))
	assert_true(left.grow(1).encloses(_find(view, "Days10").get_global_rect()))
	view._toggle_detail()
	await wait_process_frames(3)
	_group([_find(view, "Back"), _find(view, "ConfirmSupply")])
	await _open(DuelChallengeCard.offer(Person.new(), Person.new()))
	var duel: HdDuelChallengeView = _host.duel_challenge
	_group([duel._yes, duel._no])
	_hot(duel._yes, 70)


func _workbenches() -> void:
	await _open(_cabin())
	var cabin: CabinView = A3Screens.of(_host).cabins
	var controls: Array[Control] = [cabin.ok_button(), _find(cabin, "Cancel")]
	for step: HdStepper in cabin.steppers():
		controls.append_array([step.minus, step.plus, step.box, step.slider])
	_group(controls)
	_hot(cabin.ok_button(), UiScale.ui_px(44))
	await _open(_materials())
	var materials: MaterialPickerView = A3Screens.of(_host).material_picker
	_group([materials.pick_button(), materials.back_button()])
	_popup_action(materials.pick_button(), UiScale.target())
	assert_eq(materials.back_button().size.x, materials.back_button().size.y)
	await _open(_ships())
	var board: RosterBoard = A3Screens.of(_host).roster
	var card := board.stack.top()
	_inside(card)
	_hot(card.close_button)
	for row: Button in board.rows():
		card.scroll.ensure_control_visible(row)
		await wait_process_frames(1)
		assert_true(card.scroll.get_global_rect().grow(1).encloses(row.get_global_rect()))
		_hot(row)


func _archives() -> void:
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.id = &"fleet.information.cargo"
	spec.title = TextRef.ui("archive.cargo")
	for i: int in 6:
		var value: TextRef = InformationText.message(0x395, [TextRef.ui("archive.goods"), i + 1])
		spec.fields.append(InformationText.row(&"cargo", value))
	await _open(spec)
	var pages: HdDossierPages = _host.info_dossier._board as HdDossierPages
	var buttons: Array[Control] = []
	for child: Node in pages.get_children():
		if child is Button:
			buttons.append(child as Button)
	assert_eq(buttons.size(), 3)
	_group(buttons)
	_hot(pages.back, 64)
	var menu: LedgerSpec = LedgerSpec.new(LedgerSpec.DISCOVERIES, [])
	for id: int in 10:
		menu.options.append(MenuOption.make(id, TextRef.ui("ledger.discovery")))
	await _open(menu)
	var ledger: HdLedgerView = A3Screens.of(_host).ledger
	_group([ledger.rows()[0], ledger.back_button(), _find(ledger, "Read")])
	_hot(ledger.rows()[0], UiScale.ui_px(48))
	_hot(ledger.back_button(), UiScale.ui_px(44))
	_hot(_find(ledger, "Read"), UiScale.ui_px(44))


func _duty(state: GameState) -> void:
	var ship: FleetShip = state.player_fleet().ships[0]
	ship.crew = 40
	for spec: InfoPanelSpec in [
		RationFlow.panel(state), CrewAssignFlow.ratio_panel(state, ship, [])
	]:
		await _open(spec)
		var sheet: HdArchiveSheet = A3Screens.of(_host).duty.sheet
		var controls: Array[Control] = []
		for child: Node in sheet.find_children("*", "Control", true, false):
			if (child is Button or child is HSlider) and (child as Control).is_visible_in_tree():
				controls.append(child as Control)
		assert_gte(controls.size(), 10)
		_group(controls)


func _screens(pixels: Vector2i) -> void:
	await _device(pixels)
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	await _loot()
	await _supply_and_duel(state)
	await _workbenches()
	await _archives()
	await _duty(state)
	print("B3 ", pixels, " ", _room, " target=", UiScale.target(), " ", _sizes)


func test_y700() -> void:
	await _screens(Y700)


func test_galaxy() -> void:
	await _screens(S22)


func test_iphone() -> void:
	await _screens(IPHONE)


func test_ipad() -> void:
	await _screens(IPAD)


func test_tablet() -> void:
	await _screens(TABLET)


func test_air() -> void:
	await _screens(AIR)


func test_small() -> void:
	await _screens(SMALL)


func test_max_phone() -> void:
	await _screens(MAX_PHONE)


func test_touch_desktop() -> void:
	await _screens(DESKTOP)
