# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 文本操作以容器排版和面板缩放后的实际热区为准。图标、圆形步进、货格不参与比例检查。
extends HdReleaseTest

const Small = preload("res://tests/game/test_small_phone_batch12.gd")
const Screens = preload("res://tests/game/test_phone_compact_batch3.gd")
const Market = preload("res://tests/game/test_phone_compact_batch6.gd")
const Cards = preload("res://tests/game/test_phone_compact_batch7.gd")
const Cargo = preload("res://tests/game/test_a3_fleet_cargo_board.gd")
const LogBook = preload("res://tests/game/test_voyage_log_view.gd")
const S22: Array = ["S22", 3088, 1440, 3.75, 100, 1440]

var _old: Array
var _safe: Rect2
var _text: TextService
var _ui: GameUi


func before_each() -> void:
	_old = [
		UiScale.touch_probe,
		UiScale.mobile_layout,
		UiScale.form_override,
		HdMenuLayout.art,
		HdKeyHints.last_device
	]
	await super.before_each()
	UiScale.form_override = -1
	HdMenuLayout.art = ArtResolver.new()
	_text = TextService.load_from("res://content/text")


func after_each() -> void:
	if is_instance_valid(_ui):
		_ui.release_for_quit()
		_ui.free()
	UiScale.touch_probe = _old[0]
	UiScale.mobile_layout = _old[1]
	UiScale.form_override = _old[2]
	HdMenuLayout.art = _old[3]
	HdKeyHints.last_device = _old[4]
	DisplayLayout.reset_safe_area_source()
	await super.after_each()


func _device(config: Array) -> void:
	var width: int = config[1]
	var height: int = config[2]
	var density: float = config[3]
	var bottom: int = config[5]
	var pixels := Vector2i(width, height)
	var left: int = config[4]
	var area := Rect2i(left, 0, pixels.x - left, bottom)
	UiScale.mobile_layout = config[0] != "PC"
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [area, pixels, UiScale.mobile_layout]
	)
	await use_size(pixels)
	UiScale.configure(density, 100, Vector2(pixels))
	_safe = DisplayLayout.control_safe_rect(Vector2(pixels))


func test_pill_sizes() -> void:
	for config: Array in Small.DEVICES + [S22]:
		await _device(config)
		var h: float = UiScale.target()
		assert_eq(UiScale.pill_minimum(), Vector2(ceilf(2.2 * h), h))
		assert_eq(UiScale.pill_minimum(0, 2.5, 600), Vector2(600, h))
		assert_eq(UiScale.pill_minimum(77, 2.2), Vector2(170, 77))
		if not UiScale.mobile_layout:
			assert_eq(UiScale.text_minimum(Vector2(80, 52)), Vector2(80, 52))


func _inside(node: Node) -> Rect2:
	var control := node as Control
	var rect: Rect2 = control.get_global_rect()
	assert_true(control.is_visible_in_tree(), str(control.name))
	assert_true(_safe.grow(0.1).encloses(rect), "%s %s %s" % [screen, control.name, rect])
	return rect


func _actions(page: Node, names: Array[String]) -> void:
	var occupied: Array[Rect2] = []
	for key: String in names:
		var button := page.find_child(key, true, false) as Button
		assert_not_null(button, key)
		if button == null:
			continue
		var rect := _inside(button)
		var msg: String = "%s %s %s" % [screen, key, rect]
		var height := rect.size.y
		if key == "Back" and (page is SupplyTableView or page is FleetSupplyView):
			assert_gte(rect.size.x, float(UiScale.ui_px(84)), msg)
			assert_lte(rect.size.x, float(UiScale.ui_px(93)), msg)
		elif key == "Back" and page is InfoDossierView:
			assert_eq(rect.size.x, height, msg)
		elif page is FleetSupplyView and (key.begins_with("Days") or key.begins_with("Mode")):
			# 预设与模式都是分段选择，单格守触控下限和实测字宽。
			assert_gte(rect.size.x, UiScale.target(), msg)
		elif key in ["TradeBuy", "TradeSell"]:
			assert_eq(
				UiGeometry.violations(
					button, &"tab", DisplayLayout.control_safe_rect(button.get_viewport_rect().size)
				),
				PackedStringArray(),
				msg
			)
		else:
			assert_gte(rect.size.x + 1, 2.2 * height, msg)
		assert_gte(rect.size.y + 0.01, UiScale.target(), msg)
		var face: Font = button.get_theme_font(&"font")
		var px: int = button.get_theme_font_size(&"font_size")
		assert_lte(
			face.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x,
			button.size.x + 1,
			msg
		)
		for other: Rect2 in occupied:
			assert_false(rect.intersects(other), msg + str(other))
		occupied.append(rect)


func _show(menu: MenuSpec) -> void:
	if _ui.active:
		_ui.submit(Choice.cancel())
		await wait_process_frames(2)
	var open: Callable = func() -> void: await _ui.choose(menu)
	open.call()
	await wait_process_frames(5)


func _supply() -> SupplyTableSpec:
	var spec: SupplyTableSpec = SupplyTableSpec.make_table(
		[MenuOption.make(SupplyTableSpec.TOGGLE, TextRef.ui("supply.load"))]
	)
	spec.money = 100
	spec.spent = 123
	spec.ships.append({"uid": 7, "ship_type": -1, "used": 85, "capacity": 120})
	for kind: StringName in HarborRules.KINDS:
		spec.options.append(MenuOption.make(spec.cells.size(), TextRef.ui("supply." + kind)))
		spec.cells.append({"uid": 7, "kind": kind, "stock_units": 10, "price": 5})
	return spec


func _workbenches() -> void:
	var screens := Screens.new()
	var cargo := Cargo.new()
	var market := Market.new()
	var cards := Cards.new()
	var views: A3Screens = A3Screens.of(_ui)
	await _show(cards._deal())
	_inside(_ui.confirm_card._panel)
	_actions(_ui.confirm_card, ["DealDismiss", "DealYes", "DealNo"])
	assert_false(_ui.facility_view.key_hints._needs_touch_back())
	await _show(market._market(false, false))
	var board: Control = _ui.trade_desk._board
	_inside(board.get_node("DealCard"))
	_actions(board, ["TradeBuy", "TradeSell", "TradeHaggle", "TradeDeal"])
	var back := _inside(board.get_node("TradeBack"))
	assert_gte(back.size.y + 0.01, 44 * UiScale.device_factor)
	assert_lte(back.end.y, _inside(board.get_node("TradeBuy")).position.y)
	if UiScale.is_compact():
		var title: Label = board.get_node("TradeTitle")
		assert_eq(title.get_visible_line_count(), title.get_line_count())
		assert_false(TextFit.overflows(title) and title.get_line_count() == 1)
		var detail := board.get_node(
			"ContextRibbon" if board.has_node("ContextRibbon") else "TradeStock"
		)
		if title.visible and (detail as Control).visible:
			assert_false(
				_inside(title).intersects(_inside(detail)),
				str(screen, " ", title.get_rect(), (detail as Control).get_rect())
			)
		else:
			assert_true(title.visible or detail.name == &"ContextRibbon", str(screen))
	assert_false(_ui.facility_view.key_hints._needs_touch_back())
	await _show(_supply())
	var table: SupplyTableView = views.supply_table
	_inside(table.get_node("Bench"))
	_actions(table, ["Back", "QuickSupply"])
	var cost: Label = table.find_child("Spent", true, false)
	assert_eq(cost.get_theme_color(&"font_color"), ParchmentSkin.INK, "已扣花费不与剩余现金比较")
	var image: TextureRect = table.find_child("Picture", true, false)
	assert_not_null(image.texture)
	await _show(FleetSupplySpec.create(FleetSupplyPlan.new()))
	var quick: FleetSupplyView = views.fleet_supply
	_inside(quick.get_node("Bench"))
	_actions(
		quick,
		[
			"Back",
			"ConfirmSupply",
			"Details",
			"Days0",
			"Days10",
			"Days30",
			"Days60",
			"Days90",
			"Mode0",
			"Mode1",
			"Mode2"
		]
	)
	await _show(cargo._spec())
	_inside(views.fleet_cargo.shell._panel)
	_actions(views.fleet_cargo, ["Done", "LoadAll"])
	await _show(screens._materials())
	var picker: MaterialPickerView = views.material_picker
	_inside(picker.find_child("MaterialsPaper", true, false))
	_actions(picker, ["Pick"])
	assert_eq(UiGeometry.violations(picker.back_button(), &"square", _safe), PackedStringArray())
	var tiles: Array[Button] = picker.cards()
	assert_eq(tiles[0].position.x, tiles[2].position.x)
	assert_eq(tiles[1].position.x, tiles[3].position.x)
	assert_lt(tiles[0].position.x, tiles[1].position.x)
	assert_lt(tiles[0].position.y, tiles[2].position.y)
	var loot: LootDeskSpec = screens._desk(&"cargo")
	loot.quantity = 6
	await _show(loot)
	_inside(_ui.loot_desk.find_child("LootSheet", true, false))
	_actions(_ui.loot_desk, ["LootAll", "LootFinish"])
	await RealInput.press(self, _ui.loot_desk.find_child("Pool0", true, false) as Button)
	await wait_process_frames(3)
	_actions(_ui.loot_desk, ["LootLoad"])
	var reading: Label = _ui.loot_desk.find_child("SpaceReading", true, false)
	assert_false(TextFit.overflows(reading))
	assert_true(
		_inside(_ui.loot_desk.find_child("LootFleet", true, false)).encloses(_inside(reading))
	)
	for kind: StringName in HarborRules.KINDS:
		assert_eq(
			_ui.loot_desk._item_name(screens._row(kind, -1, 2)),
			_text.plain(TextRef.ui("supply." + String(kind)))
		)
	screens.free()
	cargo.free()
	market.free()
	cards.free()


func _pages() -> void:
	var book := LogBook.new()
	await _show(book._spec(23))
	_actions(_ui.voyage_log, ["Previous", "Next", "Back"])
	_inside(_ui.voyage_log._root.get_node("BookRail"))
	book.free()
	var person := InfoPanelSpec.new()
	person.id = InfoDossierView.PERSON
	person.title = TextRef.ui("common.yes")
	await _show(person)
	_actions(_ui.info_dossier, ["Back"])
	assert_true(_ui.info_dossier._veil.is_visible_in_tree())
	assert_false((_ui.info_dossier._board.get_node("KeyHints") as HdKeyHints)._needs_touch_back())
	var name_ref := TextRef.ui("fleet.ship", ["若昂·法雷尔"])
	var roster := RosterPickSpec.make_roster(
		&"fleet.captain.person",
		[MenuOption.make(1, name_ref)],
		RosterPickSpec.PERSON,
		[{"name": name_ref}]
	)
	await _show(roster)
	var view: RosterBoard = A3Screens.of(_ui).roster
	var name_label: Label = view.find_child("Name", true, false)
	_inside(name_label)
	assert_false(TextFit.overflows(name_label))
	assert_false(view._hints._needs_touch_back())
	_inside(view.stack.top().close_button)


func _blackjack() -> void:
	_ui.submit(Choice.cancel())
	await wait_process_frames(2)
	assert_true(
		_ui.facility_view.open_facility(HdMenuLayout.art, &"pub", 0, "里斯本", "酒馆", "1522", 1000)
	)
	var table: GambleTable = _ui.facility_view.gamble
	table.observe(TextRef.ui("pub.blackjack.first", [3]))
	table.observe(TextRef.ui("pub.blackjack.player", [[3, 5], 10, 100]))
	await _show(
		MenuSpec.make(
			&"pub.blackjack.action",
			[MenuOption.make(0, TextRef.ui("pub.hit")), MenuOption.make(1, TextRef.ui("pub.stand"))]
		)
	)
	_ui._layout()
	await wait_process_frames(5)
	var commands: Rect2 = _inside(_ui._panel)
	assert_eq(_ui._buttons.size(), 2)
	var occupied: Array[Rect2] = []
	for button: Button in _ui._buttons + [_ui._facility_back]:
		var rect: Rect2 = _inside(button)
		assert_true(commands.grow(1).encloses(rect), str(rect, commands))
		assert_gte(rect.size.x + 0.01, 2.2 * rect.size.y, str(rect))
		assert_gte(rect.size.y, UiScale.target())
		for other: Rect2 in occupied:
			assert_false(rect.intersects(other))
		occupied.append(rect)
	assert_eq(occupied[0].position.y, occupied[1].position.y)
	assert_lt(commands.end.x, table._at(GambleTable.CENTER - Vector2(122, 0)).x)
	_ui.submit(Choice.cancel())
	_ui.facility_view.close_facility()


func test_mobile_screens() -> void:
	for config: Array in [S22] + Small.DEVICES.slice(0, 9):
		await _device(config)
		_ui = GameUi.new()
		add_child(_ui)
		_ui.text_service = _text
		_ui._list.sort_children.connect(HdMenuLayout.settle.bind(_ui))
		var skin := Theme.new()
		skin.default_font = FontResolver.new().resolve(_text.locale())
		skin.default_font_size = UiScale.font_size(24)
		UiSkin.apply(skin, HdMenuLayout.art)
		_ui._root.theme = skin
		var quit := QuitPrompt.new()
		quit.theme = skin
		add_child(quit)
		quit.open(_text)
		quit.fit_area(_safe)
		await wait_process_frames(5)
		_inside(quit)
		_actions(quit, ["Yes", "No"])
		var wood := quit.get_theme_stylebox(&"panel") as StyleBoxFlat
		assert_gte(wood.bg_color.a, 0.95)
		quit.free()
		await _workbenches()
		await _pages()
		await _blackjack()
		_ui.release_for_quit()
		_ui.free()


func _touch(panel: MapPanel, point: Vector2, down: bool) -> void:
	var tap := InputEventScreenTouch.new()
	tap.position = point
	tap.pressed = down
	panel._input(tap)


func test_harbor_gestures_and_table_art() -> void:
	for config: Array in [S22, Small.DEVICES[0]]:
		await _device(config)
		var table := GambleTable.new()
		add_child(table)
		table.size = Vector2(screen)
		table.set_art(HdMenuLayout.art)
		table.observe(TextRef.ui("pub.blackjack.first", [3]))
		await wait_process_frames(2)
		assert_same(table._face, HdWidgets._texture(HdMenuLayout.art, "gamble.card.face"))
		assert_same(table._back, HdWidgets._texture(HdMenuLayout.art, "gamble.card.back"))
		assert_eq(table._face.get_size(), Vector2(280, 400))
		assert_eq(table._back.get_size(), Vector2(280, 400))
		table.free()
		var panel := MapPanel.new()
		panel.time_scale = 0
		panel.art = HdMenuLayout.art
		panel.title = "海港地图"
		add_child(panel)
		var city := CityMapDef.new()
		city.width = 4
		city.height = 4
		for badge: bool in [true, false]:
			panel.open_city(city, null, Vector2i.ZERO, [])
			var close: Vector2 = (
				_inside(panel._close_button).get_center() if badge else _safe.position + Vector2.ONE
			)
			var middle: Vector2 = _inside(panel._map).get_center()
			_inside(panel._frame)
			assert_true(panel._badge.visible)
			var style := panel._frame.get_theme_stylebox(&"panel") as StyleBoxTexture
			assert_same(
				style.texture, HdWidgets._texture(HdMenuLayout.art, "harbor_map.parchment_bg")
			)
			assert_same(
				panel._badge.texture, HdWidgets._texture(HdMenuLayout.art, "harbor_map.close_badge")
			)
			assert_gte(panel._close_button.size.x, 48 * UiScale.device_factor)
			_touch(panel, close, true)
			panel._accept_at = 0
			_touch(panel, close, false)
			assert_true(panel.is_open())
			_touch(panel, middle, true)
			_touch(panel, middle, false)
			assert_true(panel.is_open())
			_touch(panel, close, true)
			var drag := InputEventScreenDrag.new()
			drag.position = middle
			panel._input(drag)
			_touch(panel, close, false)
			assert_true(panel.is_open())
			_touch(panel, middle, true)
			_touch(panel, close, false)
			assert_true(panel.is_open())
			_touch(panel, close, true)
			assert_true(panel.is_open())
			_touch(panel, close, false)
			assert_false(panel.is_open())
		panel.free()
