# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 整组量取展开面板、标题和返回钮；遮罩和常驻顶栏不算活动纸面。
extends HdReleaseTest

const PHONES: Array[Array] = [
	[3088, 1440, 3.75, Rect2i(100, 0, 2988, 1440), 1320],
	[2556, 1179, 3.0, Rect2i(177, 0, 2202, 1116), 1116],
	[2868, 1320, 3.0, Rect2i(186, 0, 2496, 1257), 1257],
	[2400, 1080, 2.75, Rect2i(0, 0, 2400, 1080), 992],
	[2400, 1080, 3.0, Rect2i(0, 0, 2400, 1080), 984],
]
const LARGE: Array[Array] = [
	[2048, 1536, 2.0, Rect2i(0, 0, 2048, 1536), 1536],
	[2360, 1640, 2.0, Rect2i(0, 0, 2360, 1640), 1640],
	[2560, 1600, 2.5, Rect2i(0, 0, 2560, 1600), 1600],
	[3040, 1904, 2.75, Rect2i(0, 0, 3040, 1904), 1904],
	[1920, 1080, 1.0, Rect2i(0, 0, 1920, 1080), 1080],
]
const Workbenches = preload("res://tests/game/test_phone_compact_batch3.gd")
const Menus = preload("res://tests/game/test_phone_compact_batch7.gd")
const Table = preload("res://tests/game/test_a3_supply_table.gd")
const Cargo = preload("res://tests/game/test_a3_fleet_cargo_board.gd")
const Crew = preload("res://tests/game/test_a3_fleet_crew_board.gd")
const Wage = preload("res://tests/game/test_a3_fleet_wage_board.gd")
const Desks = preload("res://tests/game/test_phone_compact_batch6.gd")
const Cards = preload("res://tests/game/test_a3_info_card.gd")
var _old: Array
var _safe: Rect2
var _target: float
var _device: String
var _text: TextService


func before_each() -> void:
	_old = [
		UiScale.touch_probe,
		UiScale.mobile_layout,
		UiScale.form_override,
		HdMenuLayout.art,
		HdMenuLayout.anchor,
		HdMenuLayout.bottom_align,
		HdMenuLayout.hide_back,
		HdMenuLayout.row_height,
		HdMenuLayout.port_title,
		HdMenuLayout.grow_up,
		HdKeyHints.last_device
	]
	await super.before_each()
	UiScale.touch_probe = func() -> bool: return true
	UiScale.form_override = -1
	HdMenuLayout.art = ArtResolver.new()
	_text = TextService.load_from("res://content/text")


func after_each() -> void:
	UiScale.touch_probe = _old[0]
	UiScale.mobile_layout = _old[1]
	UiScale.form_override = _old[2]
	HdMenuLayout.art = _old[3]
	HdMenuLayout.anchor = _old[4]
	HdMenuLayout.bottom_align = _old[5]
	HdMenuLayout.hide_back = _old[6]
	HdMenuLayout.row_height = _old[7]
	HdMenuLayout.port_title = _old[8]
	HdMenuLayout.grow_up = _old[9]
	HdKeyHints.last_device = _old[10]
	DisplayLayout.reset_safe_area_source()
	await super.after_each()


func _screen(config: Array) -> void:
	var width: int = config[0]
	var height: int = config[1]
	var size_px: Vector2i = Vector2i(width, height)
	var device: float = config[2]
	var inset: Rect2i = config[3]
	UiScale.mobile_layout = device > 1.0
	HdKeyHints.last_device = &"touch" if UiScale.mobile_layout else &"mouse"
	DisplayLayout.set_safe_area_source(func() -> Array: return [inset, size_px, true])
	await use_size(size_px)
	UiScale.configure(device, 100, Vector2(size_px))
	_safe = DisplayLayout.control_safe_rect(Vector2(size_px))
	_target = UiScale.target()
	_device = "%d@%s" % [size_px.x, device]
	var bottom: int = config[4]
	assert_eq(roundi(_safe.end.y), bottom)


func _bounds(tag: String, bounds: Rect2) -> void:
	var start: Vector2 = (bounds.position - _safe.position) / _safe.size
	var finish: Vector2 = (_safe.end - bounds.end) / _safe.size
	var area: float = bounds.get_area() / _safe.get_area()
	var msg: String = (
		"B8 %s %s area %.2f L/R/T/B %.2f %.2f %.2f %.2f"
		% [_device, tag, 100 * area, 100 * start.x, 100 * finish.x, 100 * start.y, 100 * finish.y]
	)
	print(msg)
	if not UiScale.mobile_layout:
		assert_true(_safe.grow(1).encloses(bounds), msg)
		return
	if UiScale.is_tablet():
		assert_lte(area, 0.65, msg)
	assert_gte(minf(start.x, finish.x), 0.08 if UiScale.is_tablet() else 0.05, msg)
	assert_gte(minf(start.y, finish.y), 0.08 if UiScale.is_tablet() else 0.07, msg)
	assert_true(_safe.encloses(bounds), msg)


func _hit(node: Control, others: Array[Rect2]) -> Rect2:
	var rect: Rect2 = node.get_global_rect()
	var msg: String = "%s %s %s" % [_device, node.name, rect]
	assert_true(node.is_visible_in_tree(), msg)
	assert_true(_safe.encloses(rect), msg)
	if UiScale.mobile_layout:
		assert_gte(minf(rect.size.x, rect.size.y), _target - 0.01, msg)
	for other: Rect2 in others:
		assert_false(rect.intersects(other), msg + " / " + str(other))
	others.append(rect)
	return rect


func _skin() -> Theme:
	var skin: Theme = Theme.new()
	skin.default_font = FontResolver.new().resolve(_text.locale())
	skin.default_font_size = UiScale.font_size(24)
	UiSkin.apply(skin, HdMenuLayout.art)
	return skin


func _host() -> GameUi:
	var ui: GameUi = GameUi.new()
	add_child(ui)
	ui.text_service = _text
	ui._root.theme = _skin()
	ui._list.sort_children.connect(HdMenuLayout.settle.bind(ui))
	return ui


func _open(ui: GameUi, menu: MenuSpec) -> void:
	var task: Callable = func() -> void: await ui.choose(menu)
	task.call()
	await wait_process_frames(6)


func _close(ui: GameUi) -> void:
	ui.submit(Choice.cancel())
	await wait_process_frames(2)


func _options(count: int) -> Array[MenuOption]:
	var result: Array[MenuOption] = []
	for i: int in count:
		result.append(MenuOption.make(i, TextRef.ui("fleet.ship", ["选项%d" % i])))
	return result


func _bench(tag: String, view: Control) -> Rect2:
	var paper: Control = view.get_node("Bench")
	var title: Control = view.get_node("HdTitle")
	var group: Rect2 = paper.get_global_rect().merge(title.get_global_rect())
	assert_eq(paper.scale, Vector2.ONE, tag)
	_bounds(tag, group)
	return group


func _settings() -> void:
	var panel: PreferencesPanel = PreferencesPanel.new()
	add_child(panel)
	panel.platform = MobilePlatformServices.new()
	panel.leave = {"show": true}
	panel.save_source = func() -> SessionSettings: return SessionSettings.new()
	panel.open(AppSettings.defaults(), _text)
	panel.fit_area(_safe)
	for index: int in PreferencesPanel.PAGES.size():
		panel._show_page(index)
		await wait_process_frames(5)
		var hits: Array[Rect2] = []
		for tab: Button in panel._tabs:
			_hit(tab, hits)
		_hit(panel.back_button(), hits)
		_bounds("settings%d" % index, panel.get_global_rect())
		for row: Button in panel._column.get_children():
			if row.visible:
				panel._scroll.ensure_control_visible(row)
				await wait_process_frames(1)
				var box: Rect2 = _hit(row, hits.duplicate())
				assert_true(panel._scroll.get_global_rect().grow(1).encloses(box), str(row.name))
	panel._ask_restore()
	await wait_process_frames(4)
	var prompt: QuitPrompt = panel._restore_prompt
	assert_true(prompt._blocker.is_visible_in_tree())
	var buttons: Array[Rect2] = []
	_hit(prompt._yes, buttons)
	_hit(prompt._no, buttons)
	_bounds("reset", panel.get_global_rect().merge(prompt.get_global_rect()))
	var veil: ColorRect = prompt._blocker.get_node("Veil")
	assert_eq(veil.get_global_rect(), get_viewport().get_visible_rect())
	assert_gt(veil.color.a, 0.0)
	prompt._answer(false)
	assert_false(veil.is_visible_in_tree())
	panel._open_bindings()
	await wait_process_frames(2)
	var keys: HdBindingPage = panel._hd_bindings
	assert_false(panel._body.is_visible_in_tree())
	assert_true(_safe.encloses((keys.get_node("Paper") as Control).get_global_rect()))
	keys._focus_cell(keys._order.find(&"app_stop"), 0)
	keys._begin_capture(keys.cell(&"app_stop", "keyboard"))
	var event: InputEventKey = InputEventKey.new()
	event.pressed = true
	event.keycode = KEY_TAB
	event.physical_keycode = KEY_TAB
	keys._capture_input(event)
	await wait_process_frames(2)
	assert_true(keys._warn.is_visible_in_tree())
	assert_true(_safe.encloses(keys._warn.get_global_rect()))
	keys._stop_capture()
	keys._ask_reset()
	await wait_process_frames(3)
	assert_true(keys._veil.is_visible_in_tree())
	assert_true(_safe.encloses(keys._ask.get_global_rect()))
	assert_true(keys._veil.get_global_rect().encloses(keys._ask.get_global_rect()))
	keys._answer_reset(false)
	panel.free()


func _workbenches(ui: GameUi) -> void:
	var fixtures: Workbenches = Workbenches.new()
	var screens: A3Screens = A3Screens.of(ui)
	# content/text 只有界面包，补上正式包里的材料名，避免把资源 ID 当成中文名量宽。
	var materials: MaterialPickSpec = fixtures._materials()
	var names: Array[String] = ["柚木", "杉木", "山毛榉", "橡木"]
	for i: int in materials.options.size():
		materials.options[i].label = TextRef.ui("fleet.ship", [names[i]])
	await _open(ui, materials)
	var view: MaterialPickerView = screens.material_picker
	var overlay := view.find_child("MaterialsPaper", true, false) as HdOverlayCard
	var paper := overlay.get_global_rect() if overlay != null else _bench("materials", view)
	if overlay != null:
		assert_true(_safe.grow(1).encloses(paper))
		assert_eq(view.back_button(), overlay.close_button)
	var hits: Array[Rect2] = []
	for button: Button in view.cards() + [view.pick_button(), view.back_button()]:
		assert_true(paper.grow(1).encloses(_hit(button, hits)))
	for button: Button in view.cards():
		for key: String in ["Name", "Price", "Durability"]:
			var label: Label = button.find_child(key, true, false)
			assert_true(
				button.get_global_rect().grow(1).encloses(label.get_global_rect()), label.text
			)
	await _close(ui)
	await _open(ui, fixtures._cabin())
	var cabin: CabinView = screens.cabins
	assert_true(_safe.encloses((cabin.get_node("Bench") as Control).get_global_rect()))
	_hit(cabin.ok_button(), [])
	await _close(ui)
	fixtures.free()


func test_fleet_overviews_use_safe_area() -> void:
	for config: Array in PHONES + LARGE:
		await _screen(config)
		var ui := _host()
		var screens := A3Screens.of(ui)
		var cargo: Cargo = Cargo.new()
		await _open(ui, cargo._spec())
		_fleet("cargo", screens.fleet_cargo.shell)
		await _close(ui)
		cargo.free()
		var crew: Crew = Crew.new()
		await _open(ui, crew._ships())
		_fleet("crew", screens.fleet_crew.shell)
		await _close(ui)
		crew.free()
		var wage: Wage = Wage.new()
		await _open(ui, wage._people())
		_fleet("wage", screens.fleet_wage.shell)
		await _close(ui)
		wage.free()
		ui.free()


func _fleet(tag: String, shell: FleetPanelShell) -> void:
	var paper: Rect2 = shell._panel.get_global_rect()
	assert_true(
		DisplayLayout.control_safe_rect(shell.get_viewport_rect().size).grow(1).encloses(paper), tag
	)
	var done := _hit(shell._done, [])
	assert_eq(shell._panel.scale, Vector2.ONE)
	var card := shell._panel as HdOverlayCard
	assert_true(paper.encloses(card.heading.get_global_rect()))
	assert_false(card.scroll.get_global_rect().intersects(done))
	var plate: Rect2 = UiGeometry.rects(shell._done).face
	assert_true(done.encloses(plate))
	assert_gte(paper.end.y - done.end.y, float(UiScale.ui_px(5 if card.compact_form else 10)))
	assert_gte(paper.end.y - plate.end.y, float(UiScale.ui_px(10)))
	assert_lt(card.heading.get_global_rect().position.y, done.position.y)


func _quick(ui: GameUi) -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.player.money = 42640
	state.player_fleet().ships[0].crew = 115
	state.party.water_percent = 100
	state.party.food_percent = 100
	await _open(ui, FleetSupplySpec.create(FleetSupplyPlan.capture(state, 30)))
	var view: FleetSupplyView = A3Screens.of(ui).fleet_supply
	var paper: Rect2 = _bench("quick", view)
	var hits: Array[Rect2] = []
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
		var node: Control = view.find_child(key, true, false)
		if not UiScale.mobile_layout and key == "Days":
			continue
		assert_true(paper.grow(1).encloses(_hit(node, hits)), key)
	var header: Control = view.find_child("SummaryHeader", true, false)
	assert_lte(view._presets[-1].get_global_rect().end.y, header.get_global_rect().position.y)
	for label: Label in [view._space, view._note, view._cost, view._balance]:
		assert_true(paper.grow(1).encloses(label.get_global_rect()))
		for hit: Rect2 in hits:
			assert_false(hit.intersects(label.get_global_rect()), label.text)
	view._toggle_detail()
	await wait_process_frames(3)
	_bench("quick detail", view)
	_hit(view._ok, [])
	await _close(ui)


func _supply(ui: GameUi) -> void:
	var table: Table = Table.new()
	var view: SupplyTableView = A3Screens.of(ui).supply_table
	for dumping: bool in [true, false]:
		await _open(ui, table._spec(dumping, 8))
		var paper: Rect2 = _bench("supply", view)
		var hits: Array[Rect2] = []
		for tab: Button in view._tabs.tabs:
			_hit(tab, hits)
		if UiScale.mobile_layout:
			_hit(view.find_child("Back", true, false) as Button, hits)
		for i: int in 4:
			assert_true(paper.encloses(_hit(view.cells()[i], hits)))
		if dumping:
			await _close(ui)
	ui.submit(Choice.answer(0))
	var ask: Callable = func() -> void: await ui.input_number(TextRef.ui("supply.water"), 0, 30)
	ask.call()
	await wait_process_frames(6)
	var form: Rect2 = ui._panel.get_global_rect()
	var group: Rect2 = _bench("supply behind", view)
	_bounds("quantity", group.merge(form))
	assert_false(group.intersects(form), str(group, form))
	var scroll: Control = view.find_child("ShipScroll", true, false)
	for key: String in ["Cell0", "Cell1", "Cell2", "Cell3", "SpaceText"]:
		var node: Control = view.find_child(key, true, false)
		assert_true(
			scroll.get_global_rect().grow(1).encloses(node.get_global_rect()),
			str(key, node.get_global_rect(), scroll.get_global_rect())
		)
	assert_true(form.grow(1).encloses(_hit(ui._number, [])))
	await _close(ui)
	table.free()


func _ship(ui: GameUi) -> void:
	var spec: ShipDetailSpec = ShipDetailSpec.make_detail(
		TextRef.ui("fleet.ship", ["圣玛丽亚孔塞桑"]), 3, 12
	)
	spec.ship_type = 10
	spec.stock_no = 2
	spec.price = 1234567
	spec.intro = TextRef.ui("fleet.ship", ["这艘船船体结实、货舱宽敞，适合远洋贸易；但转向迟缓，遇上暴风时要格外小心。"])
	spec.question = TextRef.ui("fleet.ship", ["要用 1,234,567 金币买下这艘圣玛丽亚孔塞桑吗？"])
	await _open(ui, spec)
	var ship: ShipDetailView = ui.ship_detail
	var paper: Rect2 = ship._panel.get_global_rect()
	var dialogue: Rect2 = ship._dialog.get_global_rect()
	var group: Rect2 = paper.merge(dialogue)
	assert_true(_safe.grow(1).encloses(group))
	if UiScale.mobile_layout:
		assert_lte(dialogue.position.y - paper.end.y, UiScale.ui_px(10) + 1.0)
		assert_true(paper.grow(1).encloses(ship._price_box.get_global_rect()))
		assert_false(paper.intersects(dialogue))
		var hits: Array[Rect2] = []
		for node: Control in [ship._previous, ship._next, ship._yes, ship._no]:
			assert_true(group.encloses(_hit(node, hits)))
		assert_false(ship._question.get_global_rect().intersects(ship._yes.get_global_rect()))
	await _close(ui)


func test_paper_and_overlays() -> void:
	for config: Array in PHONES + LARGE:
		await _screen(config)
		await _settings()
		var ui: GameUi = _host()
		await _workbenches(ui)
		await _quick(ui)
		await _ship(ui)
		await _supply(ui)
		ui.free()


func test_cabin_with_offset_safe_area() -> void:
	await _screen([2400, 1080, 3.0, Rect2i(180, 85, 2110, 899), 984])
	var ui: GameUi = _host()
	var fixtures: Workbenches = Workbenches.new()
	await _open(ui, fixtures._cabin())
	var view: CabinView = A3Screens.of(ui).cabins
	var paper: Control = view.get_node("Bench")
	assert_true(_safe.encloses(paper.get_global_rect()))
	assert_true(
		paper.get_global_rect().encloses(
			(view.find_child("HdTitle", true, false) as Control).get_global_rect()
		)
	)
	for stepper: HdStepper in view.steppers():
		assert_eq(UiGeometry.violations(stepper.minus, &"square", _safe), PackedStringArray())
		assert_eq(UiGeometry.violations(stepper.plus, &"square", _safe), PackedStringArray())
		assert_almost_eq(stepper.slider.size.x, stepper.size.x, 1.0)
	_hit(view.ok_button(), [])
	await _close(ui)
	ui.free()
	fixtures.free()


func _port() -> InfoCardSpec:
	var spec: InfoCardSpec = InfoCardSpec.card(
		TextRef.ui("fleet.ship", ["里斯本"]), PortInfoCard.flag(0)
	)
	spec.pairs([[TextRef.ui("lodge.support.owner"), "葡萄牙"]])
	var rows: Array[Dictionary] = []
	for i: int in 6:
		rows.append({"icon": PortInfoCard.flag(i), "name": CombatText.nation(i), "value": 100})
	return spec.rule().table(rows).lines([TextRef.ui("lodge.support.note")])


func _power() -> PowerBoardSpec:
	var spec: PowerBoardSpec = PowerBoardSpec.new()
	spec.id = &"palace.power"
	spec.title = TextRef.ui("palace.power.none")
	spec.summary = TextRef.ui("palace.power.total", [3])
	spec.header = TextRef.ui("palace.power.none")
	for region: int in 8:
		var label: TextRef = TextRef.ui("palace.power.count", [region])
		spec.options.append(MenuOption.make(region, label))
		spec.cells.append([label])
		spec.regions.append([])
		spec.incomes.append(PowerBoardSpec.NO_PORTS)
	return spec


func test_cards_scroll_seals_and_power() -> void:
	var cards: Cards = Cards.new()
	for config: Array in PHONES + LARGE:
		await _screen(config)
		var ui: GameUi = _host()
		var specs: Array[InfoCardSpec] = [
			cards._card(InfoCardSpec.PLACE_CENTER),
			_port(),
			FortuneCard.career(
				{"nav_gap": 1240, "battle_gap": 380, "fame_message": 547, "fame_gap": 500}
			),
			FortuneCard.spec(
				&"life", [[TextRef.ui("fortune.card.luck"), FortuneCard.tier("luck", 2)]]
			)
		]
		for i: int in specs.size():
			await _open(ui, specs[i])
			var view: InfoCardView = A3Screens.of(ui).info_card
			var paper: Rect2 = view._panel.get_global_rect()
			assert_eq(view._on_scroll, i >= 2)
			for device: StringName in [&"touch", &"controller", &"touch"]:
				view._hints.set_device(device)
				await wait_process_frames(3)
				var footer: Rect2 = view._hints.get_global_rect()
				paper = view._panel.get_global_rect()
				if UiScale.mobile_layout:
					assert_true(view._hints.is_visible_in_tree())
					var gap: float = (footer.position.y - paper.end.y) / view._k()
					assert_almost_eq(gap, 20.0 if i >= 2 else 12.0, 2.0)
					assert_almost_eq(paper.get_center().x, footer.get_center().x, 1.0)
					if device == &"touch":
						assert_gte(view._hints.group_rect(0).size.y, _target)
					_bounds("info%d/%s" % [i, device], paper.merge(footer))
				else:
					assert_true(_safe.grow(1).encloses(footer))
			await _close(ui)
		await _open(ui, _power())
		var dossier: InfoDossierView = ui.info_dossier
		if UiScale.mobile_layout:
			var page: ScrollContainer = dossier._region_scroll
			for row: Button in dossier._regions:
				page.ensure_control_visible(row)
				await wait_process_frames(1)
				assert_true(page.get_global_rect().grow(1).encloses(_hit(row, [])))
		await _close(ui)
		ui.free()
	cards.free()


func test_title_and_departure_input_switch() -> void:
	var menus: Menus = Menus.new()
	for config: Array in PHONES + LARGE:
		await _screen(config)
		var ui: GameUi = _host()
		if UiScale.is_compact():
			HdMenuLayout.anchor = Rect2(752, 642, 416, 362)
			HdMenuLayout.grow_up = true
			HdMenuLayout.row_height = 52.0
			var menu: MenuSpec = MenuSpec.make(&"app.title")
			menu.cancellable = false
			for key: String in ["title.load", "title.new", "title.options", "title.quit"]:
				menu.options.append(MenuOption.make(menu.options.size(), TextRef.ui(key)))
			await _open(ui, menu)
			ui._layout()
			await wait_process_frames(3)
			var rows: Dictionary = {}
			var hits: Array[Rect2] = []
			for button: Button in ui._buttons:
				if button.visible:
					var hit: Rect2 = _hit(button, hits)
					rows[roundi(hit.position.y)] = true
			assert_eq(hits.size(), 5)
			ui._buttons.erase(ui._settings_button)
			assert_eq(ui._buttons.size(), 5)
			assert_true(TitleMenu._wide(ui))
			ui._buttons.append(ui._settings_button)
			assert_eq(rows.size(), 2)
			_bounds("title", ui._panel.get_global_rect())
			await _close(ui)
			HdMenuLayout.anchor = Rect2()
			HdMenuLayout.grow_up = false
		var hero: HeroSelectView = menus._heroes(ui)
		for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
			_text.set_locale(locale)
			await _open(ui, MenuSpec.make(HeroSelectView.MENU, _options(6)))
			ui._track_device(InputEventJoypadButton.new())
			assert_true(hero.ask(TextRef.ui("new_game.hero_confirm")))
			await wait_process_frames(3)
			var card: DeparturePanel = hero.departure()
			var full: String = _text.plain(TextRef.ui("new_game.depart.hint", [card.limit]))
			var touch: String = _text.plain(TextRef.ui("new_game.depart.hint_touch", [card.limit]))
			assert_ne(full, touch)
			assert_true(touch.contains(str(card.limit)))
			assert_eq(card._status.text, full)
			ui._track_device(InputEventScreenTouch.new())
			assert_eq(card._status.text, touch if UiScale.mobile_layout else full)
			ui._track_device(InputEventJoypadButton.new())
			assert_eq(card._status.text, full)
			await _close(ui)
		_text.set_locale(&"zh_Hans")
		ui.free()
	menus.free()


func test_gallery_mask_trade_rows_and_confirm_scroll() -> void:
	var desks: Desks = Desks.new()
	var placements := {}
	for config: Array in PHONES + LARGE:
		await _screen(config)
		var ui: GameUi = _host()
		var gallery: StoryGallery = StoryGallery.new()
		var replay: StoryReplay = StoryReplay.new()
		add_child(replay)
		gallery.setup(StoryGalleryStore.new(MemorySaveBackend.new()), replay)
		add_child(gallery)
		gallery.open(_text)
		await wait_process_frames(4)
		assert_eq(gallery.get_global_rect(), get_viewport().get_visible_rect())
		if UiScale.is_compact():
			_bounds("gallery", gallery._canvas.get_global_rect())
		gallery.free()
		replay.free()
		var desk: TradeDeskView = ui.trade_desk
		var spec: TradeDeskSpec = desks._market(false, false)
		spec.selected = spec.rows.size() - 1
		# 末行用简繁货表中最长的实货名，覆盖火漆签居右和下移。其余行保留十字长名。
		spec.rows[-1].name = TextRef.ui("fleet.ship", ["玻璃器皿"])
		spec.rows[-1].tag = TextRef.ui("trade.specialty")
		assert_true(desk.present(spec))
		await wait_process_frames(5)
		var last: Button = desk._board.find_child("TradeRow5", true, false)
		assert_true(desk._scroll.get_global_rect().grow(1).encloses(last.get_global_rect()))
		if UiScale.is_compact():
			var goods := last.get_node(^"GoodsName") as Label
			var tag: Label
			for child: Node in last.get_children():
				if child is Label and child != goods:
					var dress: Callable = child.get_meta(&"ui_dress", Callable())
					if dress.get_method() == &"dress_seal":
						tag = child as Label
						break
			assert_not_null(tag, _device)
			if tag != null:
				assert_eq(tag.text, ui.label(spec.rows[-1].tag), _device)
				# 下移时透明的货名 Label 可占满整行，量取实际字形的外接矩形。
				assert_eq(goods.text, ui.label(spec.rows[-1].name), _device)
				var name_rect := goods.get_character_bounds(0)
				for i in goods.text.length():
					var glyph := goods.get_character_bounds(i)
					assert_true(glyph.has_area(), _device)
					name_rect = name_rect.merge(glyph)
				name_rect.position += goods.position
				assert_false(name_rect.intersects(tag.get_rect()), _device)
				placements[tag.position.y >= name_rect.end.y] = true
		desk.hide()
		if UiScale.is_compact():
			var items: Array[Array] = []
			for index: int in 30:
				items.append(
					["crew", TextRef.ui("confirm.crew"), TextRef.ui("confirm.people", [5])]
				)
			await _open(ui, ConfirmCardSpec.make_loss("试航船", items))
			var card: ConfirmCardView = ui.confirm_card
			var scroll: ScrollContainer = card._column.get_child(0) as ScrollContainer
			assert_true(scroll.get_v_scroll_bar().is_visible_in_tree())
			scroll.scroll_vertical = 100000
			await wait_process_frames(2)
			assert_gt(scroll.scroll_vertical, 0)
			assert_false(_hit(card._yes, []).intersects(scroll.get_global_rect()))
			_bounds("confirm", card._panel.get_global_rect())
			await _close(ui)
		ui.free()
	assert_eq(placements.size(), 2, "五档手机应覆盖火漆签居右与下移")
	desks.free()


func test_high_scale_pick_with_ghost() -> void:
	var menus: Menus = Menus.new()
	for config: Array in PHONES:
		await _screen(config)
		for percent: int in [125, 150]:
			UiScale.configure(
				UiScale.device_factor, percent, get_viewport().get_visible_rect().size
			)
			var ui: GameUi = _host()
			assert_true(
				ui.facility_view.open_facility(
					HdMenuLayout.art, &"shipyard", 0, "里斯本", "造船厂", "1522", 1000
				)
			)
			await _open(ui, MenuSpec.make(&"facility.shipyard", _options(6)))
			ui.submit(Choice.answer(1))
			await wait_process_frames(2)
			await _open(ui, menus._tasks())
			var pick: HdPickList = A3Screens.of(ui).pick_list
			var panel: Rect2 = pick._panel.get_global_rect()
			assert_gte(panel.size.x, UiScale.ui_px(108) - 0.1)
			var group := panel.merge(_hit(pick._back, []))
			var root: Control = pick._panel
			if root is HdOverlayCard:
				assert_eq(pick._back, (root as HdOverlayCard).close_button)
			else:
				group = group.merge(pick._card.get_global_rect())
			assert_false(ui.facility_view.has_node(HdNumberGhost.NAME))
			assert_true(_safe.grow(1).encloses(group))
			await _close(ui)
			ui.free()
	menus.free()
