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
		HdMenuLayout.grow_up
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
	DisplayLayout.reset_safe_area_source()
	await super.after_each()


func _screen(config: Array) -> void:
	var width: int = config[0]
	var height: int = config[1]
	var size_px: Vector2i = Vector2i(width, height)
	var device: float = config[2]
	var inset: Rect2i = config[3]
	UiScale.mobile_layout = device > 1.0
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
		"B7 %s %s area %.2f L/R/T/B %.2f %.2f %.2f %.2f"
		% [_device, tag, 100 * area, 100 * start.x, 100 * finish.x, 100 * start.y, 100 * finish.y]
	)
	print(msg)
	assert_gte(minf(start.x, finish.x), 0.05, msg)
	assert_gte(minf(start.y, finish.y), 0.07, msg)
	assert_true(_safe.encloses(bounds), msg)


func _hit(node: Control, others: Array[Rect2]) -> Rect2:
	var rect: Rect2 = node.get_global_rect()
	var msg: String = "%s %s %s" % [_device, node.name, rect]
	assert_true(node.is_visible_in_tree(), msg)
	assert_true(_safe.encloses(rect), msg)
	assert_gte(minf(rect.size.x, rect.size.y), _target, msg)
	for other: Rect2 in others:
		assert_false(rect.intersects(other), msg + " / " + str(other))
	others.append(rect)
	return rect


func _gear() -> Rect2:
	var width: float = PreferenceGear.slot_width()
	return Rect2(_safe.end.x - width, _safe.position.y, width, PreferenceGear.bottom())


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


func _group(tag: String, paper: Rect2, hits: Array[Rect2]) -> void:
	var shortest: float = INF
	for rect: Rect2 in hits:
		paper = paper.merge(rect)
		shortest = minf(shortest, minf(rect.size.x, rect.size.y))
	_bounds("%s min=%s" % [tag, shortest], paper)
	assert_false(paper.intersects(_gear()), tag)


func _options(count: int) -> Array[MenuOption]:
	var result: Array[MenuOption] = []
	for i: int in count:
		result.append(MenuOption.make(i, TextRef.ui("fleet.ship", ["选项%d" % i])))
	return result


func _title(ui: GameUi, quit: bool) -> void:
	HdMenuLayout.anchor = Rect2(752, 642, 416, 362)
	HdMenuLayout.grow_up = true
	HdMenuLayout.row_height = 52.0
	var menu: MenuSpec = MenuSpec.make(&"app.title")
	menu.cancellable = false
	for key: String in ["title.load", "title.new", "title.options", "title.quit"]:
		if quit or key != "title.quit":
			menu.options.append(MenuOption.make(menu.options.size(), TextRef.ui(key)))
	await _open(ui, menu)
	ui._layout()
	await wait_process_frames(4)
	HdMenuLayout.anchor = Rect2()
	HdMenuLayout.grow_up = false


func _heroes(ui: GameUi) -> HeroSelectView:
	var hero: HeroSelectView = HeroSelectView.new()
	hero.labeler = ui.label
	hero.host = ui
	ui._root.add_child(hero)
	hero.set_art(HdMenuLayout.art, null)
	ui.hero_select = hero
	var profiles: Array[HeroProfile] = []
	for index: int in 6:
		var profile: HeroProfile = HeroProfile.new()
		profile.id = index
		profile.value = index
		profile.short_name = "主角%d" % index
		profile.first_name = profile.short_name
		profile.last_name = "费雷拉"
		profile.full_name = profile.first_name + "·" + profile.last_name
		profile.nation = "葡萄牙"
		profile.nation_key = "portugal"
		profile.port = "里斯本"
		profile.age = 18
		profile.abilities = [["统率", 50], ["剑术", 60], ["航海", 70]]
		profile.key = HeroProfile.INTRO[index][0]
		profile.figure_left = HeroProfile.INTRO[index][1]
		profile.tag = ui.label(TextRef.ui("hero_intro.%s.tag" % profile.key))
		profile.summary = ui.label(TextRef.ui("hero_intro.%s.body" % profile.key))
		profile.focus = [&"adventure"]
		profiles.append(profile)
	hero.set_profiles(profiles)
	return hero


func test_title_heroes_departure() -> void:
	for config: Array in PHONES:
		await _screen(config)
		var ui: GameUi = _host()
		for quit: bool in [false, true]:
			await _title(ui, quit)
			var hits: Array[Rect2] = []
			for button: Button in ui._buttons:
				if button.visible:
					var rect: Rect2 = _hit(button, hits)
					assert_true(ui._scroll.get_global_rect().grow(1).encloses(rect))
					assert_gt(button.modulate.a, 0.0)
			assert_eq(hits.size(), 5 if quit else 4)
			_group("title", ui._panel.get_global_rect(), hits)
			await _close(ui)
		var hero: HeroSelectView = _heroes(ui)
		await _open(ui, MenuSpec.make(HeroSelectView.MENU, _options(6)))
		for index: int in 6:
			hero._select(index)
			await wait_process_frames(2)
			var hits: Array[Rect2] = []
			for button: Button in hero._cells + [hero._accept, hero._back]:
				assert_true(hero._grid_panel.get_global_rect().encloses(_hit(button, hits)))
			var card: Rect2 = hero._info_panel.get_global_rect().merge(
				hero._info_title.get_global_rect()
			)
			assert_false(card.intersects(hero._grid_panel.get_global_rect()))
			assert_lte(hero._summary.get_line_count(), hero._summary.max_lines_visible)
			_group("hero%d" % index, card.merge(hero._grid_panel.get_global_rect()), hits)
		assert_true(hero.ask(TextRef.ui("new_game.hero_confirm")))
		await wait_process_frames(3)
		var panel: DeparturePanel = hero.departure()
		assert_false(panel._status.text.contains("用手"))
		assert_false(panel._status.text.is_empty())
		var controls: Array[Rect2] = []
		for control: Control in [panel.go, panel.back, panel.edits()[0], panel.edits()[1]]:
			assert_true(panel._panel.get_global_rect().encloses(_hit(control, controls)))
			assert_false(control.get_global_rect().intersects(panel._status.get_global_rect()))
		_group(
			"departure",
			panel._panel.get_global_rect().merge(panel._seal.get_global_rect()),
			controls
		)
		await _close(ui)
		ui.free()


func test_help_and_paging() -> void:
	for config: Array in PHONES:
		await _screen(config)
		var help: HdHelpPage = HdHelpPage.new()
		add_child(help)
		help.open(_text, &"modern")
		help.set_device(&"mouse")
		assert_eq(help.device, &"touch")
		for index: int in ModernHelp.PAGES.size():
			help.turn_page(index - help.page)
			await wait_process_frames(3)
			var hits: Array[Rect2] = []
			for tab: Button in help._tabs:
				_hit(tab, hits)
			_hit(help._done, hits)
			var body: Control = help._clip if index == 0 else help._body_clip
			assert_false(body.get_global_rect().intersects(help._done.get_global_rect()))
			if help._progress.visible:
				assert_eq(help._progress.mouse_filter, Control.MOUSE_FILTER_IGNORE)
				help._page_scroll(1)
				assert_gt(help._progress.value, 0.0)
			var paper: Control = help._canvas.get_node("Paper")
			var title: Control = help._canvas.get_node("Title")
			for rect: Rect2 in hits:
				assert_true(paper.get_global_rect().grow(1).encloses(rect), str(rect))
				assert_false(title.get_global_rect().intersects(rect))
			_group("help%d" % index, paper.get_global_rect().merge(title.get_global_rect()), hits)
			assert_true(help._hints.items().is_empty())
			if index == 0:
				for node: Node in help._keys.find_children("*", "Label", true, false):
					for term: String in ["鼠标", "键盘", "手柄", "滚轮", "左键", "右键"]:
						assert_false((node as Label).text.contains(term))
		help.free()


func _map() -> MapPanel:
	var panel: MapPanel = MapPanel.new()
	panel.time_scale = 0.0
	panel.art = HdMenuLayout.art
	add_child(panel)
	panel.title = "海港地图"
	panel.footer = _text.plain(TextRef.ui(MapPanel.footer_key()))
	var city: CityMapDef = CityMapDef.new()
	city.width = 4
	city.height = 4
	city.tiles.assign([0, 1, 2, 3, 16, 17, 18, 19, 0, 1, 2, 3, 0, 0, 0, 0])
	city.collision_meta.assign([0, 1, 2, 3])
	var tiles: Image = Image.create_empty(256, 240, false, Image.FORMAT_RGBA8)
	panel.open_city(city, tiles, Vector2i(2, 2), [] as Array[Dictionary])
	return panel


func test_map_quit_and_ring() -> void:
	for config: Array in PHONES:
		await _screen(config)
		var map: MapPanel = _map()
		await wait_process_frames(3)
		var hits: Array[Rect2] = []
		assert_false(map._map.get_global_rect().intersects(_hit(map._close_button, hits)))
		_group("map", map._frame.get_global_rect().merge(map._title.get_global_rect()), hits)
		map.free()
		var prompt: QuitPrompt = QuitPrompt.new()
		prompt.theme = _skin()
		add_child(prompt)
		prompt.open(_text)
		prompt.fit_area(Rect2(Vector2.ZERO, Vector2(screen)))
		await wait_process_frames(5)
		hits.clear()
		_hit(prompt.yes_button(), hits)
		_hit(prompt.no_button(), hits)
		_group("quit", prompt.get_global_rect(), hits)
		assert_lt(prompt.get_global_rect().get_center().distance_to(_safe.get_center()), 2.0)
		prompt.free()
		var ring: HdQuickRing = HdQuickRing.new()
		add_child(ring)
		for point: Vector2 in [Vector2(0.5, 0.35), Vector2(0.95, 0.9)]:
			hits.clear()
			SeaQuickLink.open_ring(
				ring,
				77,
				Vector2(screen) * point,
				[["侦察", ""], ["交涉", ""], ["战斗", "夜间无法开战"]],
				HdMenuLayout.art,
				_safe
			)
			await wait_process_frames(3)
			var bounds: Rect2 = ring.buttons[0].get_global_rect()
			for button: TextureButton in ring.buttons:
				_hit(button, hits)
			for tag: Node in ring.find_children("*", "PanelContainer", true, false):
				bounds = bounds.merge((tag as Control).get_global_rect())
			_group("ring", bounds, hits)
			ring.close()
		ring.free()


func test_facility_menus_and_game_choices() -> void:
	for config: Array in PHONES:
		await _screen(config)
		var ui: GameUi = _host()
		for kind: StringName in FacilityMenuFlow.COMMANDS:
			var view: FacilityView = ui.facility_view
			var supply: bool = kind == &"supply_port"
			var port: StringName = &"original:port:106" if supply else &"original:port:0"
			assert_true(
				view.open_facility(
					HdMenuLayout.art, kind, 3 if supply else 0, "里斯本", "店铺", "1522", 1000, port
				)
			)
			var root: MenuSpec = MenuSpec.make(StringName("facility." + String(kind)))
			var source: Array = FacilityMenuFlow.COMMANDS[kind]
			var commands: Array = source.duplicate()
			var extra: Array = FacilityMenuFlow.MODERN_COMMANDS.get(kind, [])
			commands.append_array(extra)
			for cmd: StringName in commands:
				root.options.append(
					MenuOption.make(root.options.size(), TextRef.ui("facility.%s.%s" % [kind, cmd]))
				)
			var menus: Array[MenuSpec] = [root]
			if kind == &"palace":
				menus.append(MenuSpec.make(&"palace.grant", _options(2)))
			if kind == &"pub":
				menus.append(MenuSpec.make(&"pub.blackjack.action", _options(2)))
				menus.append(MenuSpec.make(&"pub.dice.hold", _options(6)))
			for menu: MenuSpec in menus:
				await _open(ui, menu)
				ui._layout()
				await wait_process_frames(4)
				var hits: Array[Rect2] = []
				for button: Button in ui._buttons + [ui._facility_back]:
					var rect: Rect2 = _hit(button, hits)
					assert_true(ui._panel.get_global_rect().grow(1).encloses(rect))
					assert_same(ui._facility_button_at(rect.get_center()), button)
				_group(str(menu.id), ui._panel.get_global_rect(), hits)
				await _close(ui)
			view.close_facility()
		for key: StringName in [
			&"world.collector",
			&"guild.country",
			&"lodge.rest_until",
			&"app.sea_options",
			&"story.choice"
		]:
			var spec := MenuSpec.make(key, _options(2 if key == &"story.choice" else 7))
			if key == &"lodge.rest_until":
				spec = LodgeRestUntilFlow._menu(71)
			await _open(ui, spec)
			var choice: HdChoiceView = A3Screens.of(ui).choice
			var hits: Array[Rect2] = []
			_hit(choice.back_button(), hits)
			if key == &"lodge.rest_until":
				_hit(choice.wheel.confirm, hits)
				_hit(choice.wheel.drum, hits)
			if choice._scroll != null:
				for hint: Control in [choice._scroll.up, choice._scroll.down]:
					if hint.visible:
						_hit(hint, hits)
				for row: Button in choice.rows():
					choice._scroll.reveal(row)
					await wait_process_frames(2)
					assert_true(
						choice._scroll.scroll.get_global_rect().grow(1).encloses(
							_hit(row, hits.duplicate())
						)
					)
			else:
				for row: Button in choice.rows():
					_hit(row, hits)
			_group(str(key), choice._panel.get_global_rect(), hits)
			await _close(ui)
		ui.free()


func _tasks() -> TaskOfferMenuSpec:
	var options: Array[MenuOption] = []
	var offers: Array[TaskOffer] = []
	for index: int in 5:
		var offer: TaskOffer = TaskOffer.new()
		offer.row = index
		offer.mode = index + 1
		offers.append(offer)
		options.append(MenuOption.make(index, TaskEntryFlow.offer_label(offer)))
	return TaskOfferMenuSpec.of(options, offers)


func _figurehead() -> PickListSpec:
	var options: Array[MenuOption] = []
	for kind: int in range(1, 4):
		options.append(MenuOption.make(kind, TextRef.ui("shipyard.figurehead", [kind])))
	return ShipyardRemodelFlow._figurehead_list(options, 1)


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


func test_pick_tasks_figurehead_and_deal() -> void:
	for config: Array in PHONES:
		await _screen(config)
		var ui: GameUi = _host()
		for menu: PickListSpec in [
			PickListSpec.make_pick(&"shipyard.repair.ship", _options(3)),
			_tasks(),
			_figurehead(),
			PickListSpec.make_pick(&"shipyard.sell.ship", _options(12))
		]:
			await _open(ui, menu)
			var pick: HdPickList = A3Screens.of(ui).pick_list
			var rects: Array[Rect2] = []
			var bounds := pick._panel.get_global_rect()
			assert_true(pick._panel is HdOverlayCard)
			if menu.cancellable:
				assert_true(bounds.encloses(_hit(pick._back, rects)))
			assert_true(await click_control(pick.rows()[pick.current()]))
			await wait_process_frames(4)
			assert_eq(pick.stack.depth(), 2)
			var detail := pick.stack.top()
			var actions: Array[Rect2] = [_hit(detail.close_button, [])]
			assert_eq(pick.action_buttons().size(), maxi(1, menu.actions.size()))
			for action: Button in pick.action_buttons():
				assert_true(detail.get_global_rect().encloses(_hit(action, actions)))
				assert_gt(detail.get_global_rect().end.y - action.get_global_rect().end.y, 10.0)
			assert_true(await click_control(detail.close_button))
			await wait_process_frames(3)
			assert_eq(pick.stack.depth(), 1)
			var page: Rect2 = pick._scroll.get_global_rect()
			assert_false(pick._scroll.has_node(^"Rivets"))
			assert_false(pick._frame_scroll.up.visible or pick._frame_scroll.down.visible)
			var bar := pick._scroll.get_v_scroll_bar()
			if bar.visible:
				assert_eq(UiGeometry.pair_errors(pick._list, bar, &"gutter"), PackedStringArray())
			for row: Button in pick.rows():
				pick._scroll.ensure_control_visible(row)
				await wait_process_frames(2)
				assert_true(page.grow(1).encloses(_hit(row, rects.duplicate())))
			rects.append(pick.rows()[-1].get_global_rect())
			assert_true(_safe.grow(1).encloses(bounds))
			await _close(ui)
		for spec: ConfirmCardSpec in [
			_deal(),
			ConfirmCardSpec.make_price(TextRef.ui("confirm.repair"), 260, 5000),
			ConfirmCardSpec.question(TextRef.ui("new_game.hero_confirm"))
		]:
			await _open(ui, spec)
			var card: ConfirmCardView = ui.confirm_card
			var bounds: Rect2 = card._panel.get_global_rect()
			var hits: Array[Rect2] = []
			for node: Node in card._column.find_children("*", "Button", true, false):
				var button: Button = node as Button
				if button.is_visible_in_tree():
					assert_true(bounds.encloses(_hit(button, hits)))
					assert_gt(bounds.end.y - button.get_global_rect().end.y, 12.0)
			assert_eq(hits.size(), 3 if card.deal_card() else 2)
			if card._seal.visible:
				bounds = bounds.merge(card._seal.get_global_rect())
			_group("deal" if card.deal_card() else "confirm", bounds, hits)
			await _close(ui)
		ui.free()


## 移动端普通调量的确认、返回固定在滚动区外，赌桌仍在滚动区内。
func _number_footer(ui: GameUi, hits: Array[Rect2]) -> void:
	var footer := ui._menu_column.get_node(^"NumberActions") as HBoxContainer
	var buttons := footer.find_children("*", "Button", true, false)
	assert_eq(buttons.size(), 2)
	for button: Button in buttons:
		var hit := _hit(button, hits)
		assert_true(ui._panel.get_global_rect().encloses(hit))
		assert_false(ui._scroll.get_global_rect().intersects(hit))


func test_number_and_bet() -> void:
	for config: Array in PHONES:
		await _screen(config)
		var ui: GameUi = _host()
		for bet: bool in [false, true]:
			if bet:
				ui.facility_view.open_facility(
					HdMenuLayout.art, &"pub", 0, "里斯本", "酒馆", "1522", 1000
				)
				var table: GambleTable = ui.facility_view.gamble
				table.labeler = ui.label
				table.set_art(HdMenuLayout.art)
				table.observe(TextRef.ui("pub.blackjack.first", [3]))
			var prompt: TextRef = TextRef.ui("fleet.ship", ["下注金额" if bet else "补给数量"])
			var task: Callable = func() -> void: await ui.input_number(prompt, 0, 9999)
			task.call()
			await wait_process_frames(6)
			var hits: Array[Rect2] = []
			var page: Rect2 = ui._scroll.get_global_rect()
			_hit(ui._number.get_line_edit(), hits)
			for node: Node in ui._list.find_children("*", "Control", true, false):
				if (node is Button or node is HSlider) and (node as Control).is_visible_in_tree():
					assert_true(page.grow(1).encloses(_hit(node as Control, hits)))
			if not bet:
				_number_footer(ui, hits)
			assert_gte(hits.size(), 6)
			assert_false((ui._list.get_node("PadHint") as Label).visible)
			_group("bet" if bet else "number", ui._panel.get_global_rect(), hits)
			await _close(ui)
		ui.free()


func _slots(invalid: bool) -> SaveMenuSpec:
	var menu: SaveMenuSpec = SaveMenuSpec.new()
	menu.id = &"app.load"
	menu.title = TextRef.ui("menu.app.load")
	menu.cancellable = true
	for index: int in 8:
		var status: SaveSlotStatus = SaveSlotStatus.new()
		status.slot = "slot_%02d" % (index + 1)
		status.exists = true
		status.valid = true
		var info: SaveSlotInfo = SaveSlotInfo.new()
		info.slot = status.slot
		info.hero_id = 0
		info.hero_name = "若昂"
		info.hero_full = TextRef.ui("fleet.ship", ["若昂・法雷尔"])
		info.rank_label = TextRef.ui("fleet.ship", ["公爵"])
		info.date = GameDate.new()
		info.port_name = "里斯本"
		info.kind = &"manual"
		info.gold = 12000
		status.info = info
		menu.slots.append(status)
		var slot: TextRef = TextRef.ui("save.slot", [index + 1])
		var option: MenuOption = MenuOption.make(index, slot)
		if invalid and index < 3:
			status.valid = false
			status.info = null
			status.reason = &"json"
			option.enabled = false
			option.label = TextRef.ui("save.corrupt_slot", [slot])
		menu.options.append(option)
	return menu


func test_save_and_invalid_slots() -> void:
	for config: Array in PHONES:
		await _screen(config)
		var ui: GameUi = _host()
		for mode: int in 3:
			var invalid: bool = mode == 1
			HdMenuLayout.bottom_align = mode == 2
			HdMenuLayout.anchor = Rect2(1200, 128, 360, 800) if mode == 2 else Rect2()
			await _open(ui, _slots(invalid))
			var list: SaveSlotList = ui._slot_list
			var hits: Array[Rect2] = []
			_hit(ui._facility_back, hits)
			for hint: Control in [list._previous, list._next]:
				assert_false(hint.is_visible_in_tree())
			assert_true(list._row_scroll.get_v_scroll_bar().is_visible_in_tree())
			for row: Button in list._all_buttons:
				list._row_scroll.ensure_control_visible(row)
				await wait_process_frames(2)
				assert_true(
					list._row_scroll.get_global_rect().grow(1).encloses(_hit(row, hits.duplicate()))
				)
			assert_eq(ui._panel.scale, Vector2.ONE)
			_group(
				str(["save", "invalid", "port_save"][mode]),
				ui._panel.get_global_rect().merge(ui._title.get_global_rect()),
				hits
			)
			await _close(ui)
		HdMenuLayout.bottom_align = false
		HdMenuLayout.anchor = Rect2()
		ui.free()


func test_quit_reloads_density_and_desktop_touch_keeps_design() -> void:
	for config: Array in [
		[3040, 1904, 2.75, Rect2i(0, 0, 3040, 1904), 1904],
		[2560, 1600, 2.5, Rect2i(0, 0, 2560, 1600), 1600],
		[2360, 1640, 2.0, Rect2i(0, 0, 2360, 1600), 1600],
		[2048, 1536, 2.0, Rect2i(0, 0, 2048, 1496), 1496],
		[1920, 1080, 1.0, Rect2i(0, 0, 1920, 1080), 1080]
	]:
		UiScale.configure(1.0, 100, Vector2(3040, 1904))
		var prompt: QuitPrompt = QuitPrompt.new()
		add_child(prompt)
		await _screen(config)
		assert_false(UiScale.is_compact())
		prompt.open(_text)
		assert_eq(prompt.yes_button().custom_minimum_size.y, _target)
		prompt.fit_area(_safe)
		await wait_process_frames(4)
		var hits: Array[Rect2] = []
		_hit(prompt.yes_button(), hits)
		_hit(prompt.no_button(), hits)
		if screen.x == 3040:
			assert_eq(_target, 121.0)
			assert_eq(prompt.no_button().size.y, 121.0)
		_bounds("quit", prompt.get_global_rect())
		prompt.free()
		var ui: GameUi = _host()
		await _title(ui, false)
		var k: float = UiScale.factor / 1.5
		assert_same(ui._buttons[0].get_parent(), ui._list)
		assert_almost_eq(ui._buttons[0].size.y, UiScale.menu_height(TitleMenu.ROW * k), 1.0)
		await _close(ui)
		await _open(ui, PickListSpec.make_pick(&"shipyard.repair.ship", _options(3)))
		var pick: HdPickList = A3Screens.of(ui).pick_list
		assert_almost_eq(pick.rows()[0].size.y, float(UiScale.ui_px(48)), 1.0)
		await _close(ui)
		await _open(ui, _deal())
		var deal_height := 52 * k
		if UiScale.mobile_layout:
			deal_height = maxf(deal_height, maxf(_target, ceilf(48 * UiScale.device_factor)))
		assert_almost_eq(ui.confirm_card._yes.size.y, deal_height, 1.0)
		await _close(ui)
		ui.free()
		var map: MapPanel = _map()
		assert_almost_eq(map._close_button.size.y, UiScale.menu_height(UiScale.px(32)), 1.0)
		map.free()


func test_layered_facility_and_long_confirmation() -> void:
	for config: Array in PHONES:
		await _screen(config)
		var ui: GameUi = _host()
		assert_true(
			ui.facility_view.open_facility(
				HdMenuLayout.art, &"shipyard", 0, "里斯本", "造船厂", "1522", 1000
			)
		)
		for mode: int in 3:
			await _open(ui, MenuSpec.make(&"facility.shipyard", _options(6)))
			ui.submit(Choice.answer(1))
			await wait_process_frames(2)
			assert_false(ui.facility_view.has_node(HdNumberGhost.NAME))
			var rects: Array[Rect2] = []
			var panel: Rect2
			if mode == 0:
				await _open(ui, _tasks())
				var pick: HdPickList = A3Screens.of(ui).pick_list
				panel = pick._panel.get_global_rect()
				assert_true(panel.encloses(_hit(pick._back, [])))
				assert_true(pick.action_buttons().is_empty())
				assert_false(ui.facility_view.has_node(HdNumberGhost.NAME))
				assert_true(_safe.grow(1).encloses(panel))
				await _close(ui)
				continue
			elif mode == 1:
				await _open(ui, _deal())
				panel = ui.confirm_card._panel.get_global_rect()
			else:
				var task: Callable = func() -> void:
					await ui.input_number(TextRef.ui("confirm.repair"), 0, 3000)
				task.call()
				await wait_process_frames(6)
				panel = ui._panel.get_global_rect()
				assert_false(ui.facility_view.has_node(HdNumberGhost.NAME))
				rects.clear()
				_number_footer(ui, rects)
				_group("layer2", panel, rects)
				await _close(ui)
				continue
			assert_false(ui.facility_view.has_node(HdNumberGhost.NAME))
			_group("layer%d" % mode, panel, rects)
			await _close(ui)
		ui.facility_view.close_facility()
		var items: Array[Array] = []
		for i: int in 30:
			items.append(["crew", TextRef.ui("confirm.crew"), TextRef.ui("confirm.people", [5])])
		await _open(ui, ConfirmCardSpec.make_loss("试航船", items))
		var card: ConfirmCardView = ui.confirm_card
		var scroll: ScrollContainer = card._column.get_child(0) as ScrollContainer
		assert_not_null(scroll)
		scroll.scroll_vertical = 100000
		await wait_process_frames(3)
		assert_gt(scroll.scroll_vertical, 0)
		var hits: Array[Rect2] = []
		for button: Button in [card._yes, card._no]:
			assert_false(scroll.get_global_rect().intersects(_hit(button, hits)))
		_group("long", card._panel.get_global_rect(), hits)
		await _close(ui)
		ui.free()
