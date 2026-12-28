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


func _bounds(tag: String, bounds: Rect2, with_anchor: bool = false) -> void:
	var start: Vector2 = (bounds.position - _safe.position) / _safe.size
	var finish: Vector2 = (_safe.end - bounds.end) / _safe.size
	var area: float = bounds.get_area() / _safe.get_area()
	var msg: String = (
		"B6 %s %s area %.2f L/R/T/B %.2f %.2f %.2f %.2f"
		% [_device, tag, 100 * area, 100 * start.x, 100 * finish.x, 100 * start.y, 100 * finish.y]
	)
	print(msg)
	assert_gte(start.x, 0.05, msg)
	assert_gte(start.y, 0.07, msg)
	if with_anchor:
		var inset := (GameHud.TOP_BAR.position * (UiScale.factor / 1.5)).ceil()
		assert_almost_eq(bounds.end, _safe.end - inset, Vector2.ONE, msg)
	else:
		assert_gte(finish.x, 0.05, msg)
		assert_gte(finish.y, 0.07, msg)
	assert_lte(area, 0.65, msg)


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


func _hud() -> GameHud:
	var hud: GameHud = GameHud.new()
	add_child(hud)
	hud.set_skin(_skin(), HdMenuLayout.art)
	hud.set_labels(["情报", "人事", "舰队", "指令", "随身物", "系统"] as Array[String], true, "菜单")
	return hud


func _open(hud: GameHud, sea: bool) -> Array[Button]:
	hud.set_phase(GameFlow.Phase.SEA if sea else GameFlow.Phase.PORT)
	var buttons: Array[Button] = hud.command_buttons.slice(0, hud.action_count())
	if sea:
		hud.set_sea_open(true)
		buttons.append(hud.anchor_button)
		buttons.append(hud.sea_menu.button)
	else:
		hud.set_menu_open(true)
		if hud.city_menu._unfold != null and hud.city_menu._unfold.is_valid():
			hud.city_menu._unfold.custom_step(0.5)
		buttons.append(hud.city_menu.button)
	return buttons


func _host() -> GameUi:
	var ui: GameUi = GameUi.new()
	add_child(ui)
	ui.text_service = _text
	ui._root.theme = _skin()
	return ui


## 按港口与海上的实际命令构造不同长度的列表，含人事禁用项的纸签。
func _options(key: StringName, sea: bool) -> Array[MenuOption]:
	var result: Array[MenuOption] = []
	if key in SeaSubPanel.SAIL:
		var number: int = 46 if key == &"sea.46" else 29
		for action: StringName in SeaMenuFlow.ACTIONS:
			var label: TextRef = TextRef.ui("voyage.menu.%d.%s" % [number, action])
			result.append(MenuOption.make(result.size(), label))
		return result
	var offsets: Array[int]
	match key:
		&"fleet.information":
			offsets = InfoMenuFlow.OFFSETS
		&"city.sidebar.menu27", &"sea.menu27":
			offsets = OrganizationMenuFlow.TEXT
		&"city.sidebar.fleet", &"sea.fleet":
			offsets = FleetMenuFlow.TEXT
		&"city.sidebar.menu28", &"sea.menu28":
			offsets = CommandMenuFlow.TEXT
		&"city.sidebar.options":
			offsets = CitySideMenuFlow.OPTIONS_TEXT
		&"city.sidebar.functions":
			offsets = CitySideMenuFlow.FUNCTIONS_TEXT
	for index: int in offsets.size():
		if not sea and key == &"fleet.information" and index == InfoMenuFlow.PORT_CHART:
			continue
		var command: bool = key in [&"city.sidebar.menu28", &"sea.menu28"]
		if command and (index == 3 or (not sea and index < 3)):
			continue
		var option: MenuOption = MenuOption.make(index, InformationText.menu(offsets[index]))
		if key in [&"city.sidebar.menu27", &"sea.menu27"] and index == 1:
			option.enabled = false
			option.note = TextRef.ui("fleet.no_mates_tag")
		result.append(option)
	if key == &"fleet.information":
		result.append(MenuOption.make(InfoMenuFlow.CURRENT_TASK, TextRef.ui("info.current_task")))
	return result


func _submenu(ui: GameUi, sea: bool, key: StringName, main: Rect2) -> void:
	HdMenuLayout.anchor = Rect2(222, 176, 336, 652) if sea else Rect2(1200, 128, 360, 800)
	HdMenuLayout.bottom_align = not sea
	HdMenuLayout.hide_back = sea
	HdMenuLayout.row_height = 56.0 if sea else 60.0
	HdMenuLayout.port_title = "情报"
	HdMenuLayout.grow_up = false
	var options: Array[MenuOption] = _options(key, sea)
	var count: int = options.size()
	var task: Callable = func() -> void: await ui.choose(MenuSpec.make(key, options))
	task.call()
	await wait_process_frames(5)
	var group: Rect2 = ui._panel.get_global_rect()
	for item: Control in [ui._title, ui._rivet_up, ui._rivet_down]:
		if item.is_visible_in_tree():
			group = group.merge(item.get_global_rect())
	assert_false(group.intersects(main), str(key) + " " + str(group) + " / " + str(main))
	_bounds(("sea/" if sea else "port/") + str(key), main.merge(group), true)
	assert_false(group.intersects(_gear()))
	assert_eq(ui._buttons.size(), count)
	for row: Button in ui._buttons:
		assert_gte(row.get_global_rect().size.y, _target)
	var page: Rect2 = ui._scroll.get_global_rect()
	assert_true(group.encloses(page))
	if sea and key in SeaSubPanel.SAIL:
		assert_gte(page.size.y, 2 * _target, _device)
		if ui._rivet_down.visible:
			var note := ui._menu_column.find_child(SeaSubPanel.NOTE_NODE, true, false) as Label
			var arrow := ui._rivet_down._slot.get_global_rect()
			assert_gte(arrow.position.y - note.get_global_rect().end.y, 6 * UiScale.device_factor)
	for hint: Control in [ui._rivet_up, ui._rivet_down]:
		if hint.is_visible_in_tree():
			assert_false(page.intersects(_hit(hint, [main])))
	assert_gt(ui._buttons[0].modulate.a, 0.0)
	assert_true(page.grow(0.5).encloses(_hit(ui._buttons[0], [main])))
	ui._scroll.scroll_vertical = 100000
	await wait_process_frames(3)
	assert_true(page.grow(0.5).encloses(_hit(ui._buttons[-1], [main])))
	assert_gt(ui._buttons[-1].modulate.a, 0.0)
	ui.submit(Choice.cancel())
	await wait_process_frames(2)


func test_command_groups() -> void:
	for config: Array in PHONES:
		await _screen(config)
		assert_true(UiScale.is_compact())
		var hud: GameHud = _hud()
		var ui: GameUi = _host()
		ui._list.sort_children.connect(HdMenuLayout.settle.bind(ui))
		for sea: bool in [false, true]:
			var buttons: Array[Button] = _open(hud, sea)
			assert_eq(buttons.size(), 7)
			var rects: Array[Rect2] = []
			var group: Rect2 = (
				buttons[0].get_global_rect() if sea else hud.command_panel.get_global_rect()
			)
			for button: Button in buttons:
				group = group.merge(_hit(button, rects))
			assert_false(group.intersects(_gear()))
			_bounds("sea" if sea else "port", group, true)
			print(
				"B6 ",
				_device,
				" sea=",
				sea,
				" row/entry ",
				buttons[0].size.y,
				"/",
				buttons[-1].size.y
			)
			var keys: Array[StringName] = SeaSubPanel.ROOTS if sea else HdSubPanel.ROOTS
			for key: StringName in keys:
				await _submenu(ui, sea, key, group)
		ui.free()
		hud.free()


func _market(selling: bool, haggle: bool) -> TradeDeskSpec:
	var spec: TradeDeskSpec = TradeDeskSpec.start(&"market_sell" if selling else &"market_buy")
	spec.money = 123456789
	spec.ship = 1
	spec.say = TextRef.ui("fleet.ship", ["这个价格怎么样？"])
	if haggle:
		spec.stage = &"haggle"
		spec.asked = 12345
		spec.offer = 11000
	for index: int in 6:
		var row: TradeDeskRow = TradeDeskRow.new()
		row.key = index
		row.goods_id = index
		row.name = TextRef.ui("fleet.ship", ["胡椒与肉豆蔻混装香料"])
		row.price = 12345
		row.base_price = 9999
		row.rate = 138
		if selling:
			row.ship_uid = 1
			row.amount = 50
		spec.rows.append(row)
	for index: int in 3:
		var ship: TradeDeskShip = TradeDeskShip.new()
		ship.uid = index + 1
		ship.name = TextRef.ui("fleet.ship", ["圣玛丽亚孔塞桑"])
		ship.capacity = 1800
		ship.free = 1234
		ship.slots = 5
		spec.ships.append(ship)
	return spec


func _check_trade(desk: TradeDeskView, spec: TradeDeskSpec) -> void:
	assert_true(desk.present(spec))
	await wait_process_frames(5)
	var board: Control = desk._board
	var bounds: Rect2 = (board.get_node("DealCard") as Panel).get_global_rect()
	var rects: Array[Rect2] = []
	var price: Label = board.get_node("TradePrice")
	var title: Label = board.get_node("TradeTitle")
	assert_true(title.text.contains("胡椒与肉豆蔻混装香料"))
	assert_eq(price.text, "12,345")
	assert_false(title.get_global_rect().intersects(price.get_global_rect()))
	for node: Node in board.get_children():
		if node is Panel or node is Label:
			var element: Control = node as Control
			bounds = bounds.merge(element.get_global_rect())
		elif node is BaseButton or node is Range:
			bounds = bounds.merge(_hit(node as Control, rects))
	assert_gte(rects.size(), 9)
	assert_true(board.has_node("TradeBack"))
	assert_not_null(desk._number)
	assert_not_null(desk._slider)
	assert_not_null(desk._deal)
	if spec.stage == &"trade" and spec.buying():
		assert_not_null(desk._haggle)
		if UiScale.is_compact():
			for button: Button in desk._selector.get_children():
				_hit(button, rects)
		else:
			var ship: Button = board.find_child("TradeShip1", true, false)
			_hit(ship, rects)
			var space: Label = ship.get_child(1) as Label
			var slots: Label = ship.get_child(2) as Label
			assert_gt(slots.position.x - space.position.x - space.size.x, 12.0)
	elif spec.stage == &"trade":
		assert_true(board.has_node("TradeAll"))
	else:
		var paper: Control = board.get_node("FacilityDecision/DecisionPaper")
		assert_true(paper.has_node("TradeOffer"))
		assert_true(paper.get_global_rect().encloses(desk._slider.get_global_rect()))
	assert_false(desk._scroll.has_node("Rivets"))
	var controller := desk._scroll.get_node("ShopScroll") as FrameScrollController
	assert_true(controller.use_bar_only)
	var page: Rect2 = desk._scroll.get_global_rect()
	for index: int in spec.rows.size():
		var row: Button = board.find_child("TradeRow%d" % index, true, false)
		assert_gte(row.size.y, 36 * UiScale.device_factor)
		var name_box: Label = row.get_node("GoodsName")
		var amount: Label = null
		for child: Node in row.get_children():
			if child is Label and (child as Label).text == price.text:
				amount = child
		assert_not_null(amount)
		assert_false(name_box.get_rect().intersects(amount.get_rect()))
		if index == 0 or index == spec.rows.size() - 1:
			desk._scroll.scroll_vertical = 0 if index == 0 else 100000
			await wait_process_frames(2)
			assert_true(page.grow(1).encloses(row.get_global_rect()))
			assert_gt(row.modulate.a, 0.0)
	print(
		"B6 ",
		_device,
		" trade row/back/slider ",
		(board.find_child("TradeRow0", true, false) as Button).size.y,
		"/",
		(board.get_node("TradeBack") as Control).size.y,
		"/",
		desk._slider.size.y
	)
	assert_true(_safe.grow(1).encloses(bounds))


func test_trade_actions_and_prices() -> void:
	for config: Array in PHONES:
		await _screen(config)
		var ui: GameUi = _host()
		await _check_trade(ui.trade_desk, _market(false, false))
		await _check_trade(ui.trade_desk, _market(true, false))
		await _check_trade(ui.trade_desk, _market(false, true))
		await _check_trade(ui.trade_desk, _market(true, true))
		ui.free()


func _gallery() -> StoryGallery:
	var gallery: StoryGallery = StoryGallery.new()
	var replay: StoryReplay = StoryReplay.new()
	add_child_autofree(replay)
	gallery.setup(StoryGalleryStore.new(MemorySaveBackend.new()), replay)
	add_child(gallery)
	gallery.open(_text)
	return gallery


func test_gallery_rows_and_footer() -> void:
	for config: Array in PHONES:
		await _screen(config)
		var gallery: StoryGallery = _gallery()
		for unlocked: bool in [false, true]:
			if unlocked:
				gallery.close()
				for key: String in gallery.buttons:
					gallery.store.unlock(key)
				gallery.open(_text)
			await wait_process_frames(5)
			var rects: Array[Rect2] = []
			var paper: Rect2 = gallery._canvas.get_global_rect()
			for child: Node in gallery._canvas.get_children():
				if child is Control:
					paper = paper.merge((child as Control).get_global_rect())
			_bounds("gallery", paper)
			_hit(gallery.back_button, rects)
			_hit(gallery._replay_button, rects)
			var page: Rect2 = gallery._scroll.get_global_rect()
			assert_false(page.intersects(gallery.back_button.get_global_rect()))
			assert_true(gallery._scroll.get_v_scroll_bar().is_visible_in_tree())
			for hint: FacilityScrollHint in [gallery._frame_scroll.up, gallery._frame_scroll.down]:
				assert_false(hint.visible)
				assert_true(hint.disabled)
				assert_eq(hint.mouse_filter, Control.MOUSE_FILTER_IGNORE)
			var rows: Array[Button] = gallery.buttons.values()
			print(
				"B6 ",
				_device,
				" gallery row/back ",
				rows[0].size.y,
				"/",
				gallery.back_button.size.y
			)
			assert_gt(rows.size(), 2)
			var hits: Array[Rect2] = rects.duplicate()
			for i: int in 3:
				assert_true(page.grow(1).encloses(_hit(rows[i], hits)))
				assert_eq(rows[i].modulate.a, 1.0)
			for row: Button in rows:
				assert_gte(row.size.y, _target)
			for index: int in [0, rows.size() - 1]:
				gallery._scroll.scroll_vertical = 0 if index == 0 else 100000
				await wait_process_frames(3)
				assert_true(page.grow(1).encloses(_hit(rows[index], rects.duplicate())))
		gallery.free()


func test_desktop_touch_and_tablet_keep_original_geometry() -> void:
	for config: Array in [
		[1920, 1080, 1.0, Rect2i(0, 0, 1920, 1080), 1080],
		[3040, 1904, 2.75, Rect2i(0, 0, 3040, 1904), 1904]
	]:
		await _screen(config)
		assert_false(UiScale.is_compact())
		var hud: GameHud = _hud()
		var k: float = UiScale.factor / 1.5
		for sea: bool in [false, true]:
			var buttons: Array[Button] = _open(hud, sea)
			if sea and UiScale.is_tablet():
				# 平板海上菜单改为铜锚上方两列三行，停船在右下格。
				var hit := maxf(UiScale.target(), ceilf(48 * UiScale.device_factor))
				assert_eq(buttons.size(), 7)
				assert_eq(buttons[6].get_rect(), hud.city_menu.button.get_rect())
				for i: int in 6:
					assert_almost_eq(buttons[i].size.y, hit, 1.0)
					assert_gte(buttons[i].size.x, 2.2 * buttons[i].size.y)
					assert_eq(buttons[i].position.x, buttons[i % 2].position.x)
					assert_eq(buttons[i].position.y, buttons[i - i % 2].position.y)
					if i >= 2:
						assert_gt(buttons[i].position.y, buttons[i - 2].get_rect().end.y)
				assert_gt(buttons[1].position.x, buttons[0].get_rect().end.x)
				assert_lt(buttons[5].get_rect().end.y, buttons[6].position.y)
			else:
				var height: float = UiScale.menu_height((56 if sea else 60) * k)
				assert_almost_eq(buttons[0].size.y, height, 1.0)
				assert_almost_eq(buttons[0].position.x, buttons[1].position.x, 1.0)
		hud.free()
		var ui: GameUi = _host()
		var desk: TradeDeskView = ui.trade_desk
		desk.present(_market(false, false))
		var back: Button = desk._board.get_node("TradeBack")
		var floor_h := ceilf(48 * UiScale.device_factor) if UiScale.is_tablet() else 0.0
		assert_gte(back.size.y, 44 * UiScale.device_factor)
		assert_gte(desk._slider.size.y, 44 * UiScale.device_factor)
		assert_lte(back.get_global_rect().end.y, desk._scroll.global_position.y)
		ui.free()
		var gallery: StoryGallery = _gallery()
		await wait_process_frames(4)
		assert_almost_eq(gallery.back_button.size.y, maxf(floor_h, 64 * gallery._k), 1.0)
		var row: Button = gallery.buttons.values()[0]
		assert_almost_eq(row.size.y, maxf(floor_h, 90 * gallery._k), 1.0)
		gallery.free()


func test_auto_port_centers_leaf_without_ghost() -> void:
	for config: Array in PHONES:
		await _screen(config)
		var ui: GameUi = _host()
		var hud: GameHud = _hud()
		_open(hud, true)
		HdMenuLayout.anchor = Rect2(222, 176, 336, 652)
		HdMenuLayout.bottom_align = false
		HdMenuLayout.hide_back = true
		HdMenuLayout.row_height = 56.0
		ui._list.sort_children.connect(HdMenuLayout.settle.bind(ui))
		for key: StringName in SeaSubPanel.LEAVES:
			var root: MenuSpec = MenuSpec.make(&"sea.29", _options(&"sea.29", true))
			var sail: Callable = func() -> void: await ui.choose(root)
			sail.call()
			await wait_process_frames(5)
			ui.submit(Choice.answer(0))
			var ports: MenuSpec = MenuSpec.make(key)
			for index: int in 16:
				var port := MenuOption.make(index, TextRef.ui("fleet.ship", ["里斯本%d" % index]))
				port.note = TextRef.ui("fleet.ship", ["海域%d" % index])
				ports.options.append(port)
			var ask: Callable = func() -> void: await ui.choose(ports)
			ask.call()
			await wait_process_frames(5)
			assert_null(HdNumberGhost.port_ghost(ui))
			var leaf := A3Screens.of(ui).info_card.leaf
			var card := leaf.top()
			assert_not_null(card.close_button)
			assert_true(_safe.grow(1).encloses(card.get_global_rect()))
			assert_almost_eq(
				card.get_global_rect().get_center(), leaf._area().get_center(), Vector2.ONE
			)
			assert_true(
				card.scroll.get_global_rect().grow(1).encloses(ui._buttons[5].get_global_rect())
			)
			# 滚到最后一组，进入后点方叉。滚动位置与焦点必须回到原行。
			card.scroll.scroll_vertical = 100000
			await wait_process_frames(3)
			var offset := card.scroll.scroll_vertical
			assert_gt(offset, 0)
			var last := ui._buttons[-1]
			assert_true(await click_control(last))
			await wait_process_frames(4)
			assert_eq(leaf.depth(), 2)
			assert_true(await click_control(leaf.top().close_button))
			await wait_process_frames(4)
			assert_eq(leaf.depth(), 1)
			assert_true(last.has_focus())
			assert_eq(card.scroll.scroll_vertical, offset)
			card.scroll.scroll_vertical = 0
			await wait_process_frames(3)
			# 点“全部已知港”，再验证长名单的首尾整行。
			assert_true(await click_control(ui._buttons[0]))
			await wait_process_frames(4)
			assert_eq(leaf.depth(), 2)
			card = leaf.top()
			assert_almost_eq(
				card.get_global_rect().get_center(), leaf._area().get_center(), Vector2.ONE
			)
			assert_true(
				card.scroll.get_global_rect().grow(1).encloses(ui._buttons[5].get_global_rect())
			)
			for index: int in [0, 15]:
				card.scroll.scroll_vertical = 0 if index == 0 else 100000
				await wait_process_frames(3)
				assert_gte(ui._buttons[index].size.y, ceilf(48 * UiScale.device_factor))
				assert_true(
					card.scroll.get_global_rect().grow(1).encloses(
						_hit(ui._buttons[index], [card.close_button.get_global_rect()])
					)
				)
			# 末项聚焦后切到 150%，不能退层、丢失选中港，返回后重新定位海域。
			ui._buttons[-1].grab_focus()
			UiScale.configure(UiScale.device_factor, 150, get_viewport().get_visible_rect().size)
			leaf._rescale()
			await wait_process_frames(6)
			card = leaf.top()
			assert_eq(leaf.depth(), 2)
			assert_eq((card.content_root.get_child(0) as GridContainer).columns, 1)
			assert_true(ui._buttons[-1].has_focus())
			assert_true(
				card.scroll.get_global_rect().grow(1).encloses(ui._buttons[-1].get_global_rect())
			)
			await click(card.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
			await wait_process_frames(4)
			assert_eq(leaf.depth(), 1)
			assert_true(ui._buttons[0].has_focus())
			ui.submit(Choice.cancel())
			assert_eq(ui.layer, GameHud.LAYER)
		ui.free()
		hud.free()


func _shop(mode: StringName, speech: String) -> TradeDeskSpec:
	var spec: TradeDeskSpec = TradeDeskSpec.start(mode)
	spec.money = 5000
	spec.bag_size = 20
	spec.say = TextRef.ui("fleet.ship", [speech])
	for index: int in 8:
		var row: TradeDeskRow = TradeDeskRow.new()
		row.key = index
		row.goods_id = -1
		row.rate = -1
		row.price = 500
		row.name = TextRef.ui("trade.buy")
		row.desc_key = "item.desc.original:item:24"
		row.can_haggle = not spec.buying()
		spec.rows.append(row)
	spec.selected = spec.rows.size() - 1
	return spec


func test_shop_modes_and_dialog_height() -> void:
	for config: Array in PHONES:
		await _screen(config)
		var ui: GameUi = _host()
		var desk: TradeDeskView = ui.trade_desk
		for mode: StringName in [&"shop_buy", &"shop_sell"]:
			var short_box: Rect2
			for long_text: bool in [false, true]:
				var speech: String = "请选购。" if not long_text else "请看看这件商品的说明。".repeat(24)
				assert_true(desk.present(_shop(mode, speech)))
				await wait_process_frames(6)
				var dialogue: Control = desk._board.get_node("ContextRibbon")
				var page: ScrollContainer = dialogue.get_node("TradeSayScroll")
				var label: Label = page.get_node("TradeSay")
				var rect: Rect2 = dialogue.get_global_rect()
				assert_eq(label.text, speech)
				assert_true(rect.encloses(page.get_global_rect()))
				assert_eq(page.get_v_scroll_bar().visible, long_text)
				if long_text:
					assert_eq(rect, short_box)
				else:
					short_box = rect
					assert_gte(page.size.y, label.get_minimum_size().y)
				var hits: Array[Rect2] = []
				var bounds: Rect2 = rect
				for item: Node in desk._board.get_children():
					if item is Panel:
						bounds = bounds.merge((item as Panel).get_global_rect())
					elif item is Button:
						bounds = bounds.merge(_hit(item as Button, hits))
				var last: Button = desk._board.find_child("TradeRow7", true, false)
				assert_true(desk._scroll.get_global_rect().grow(1).encloses(_hit(last, hits)))
				assert_true(desk._deal.is_visible_in_tree())
				assert_true(_safe.grow(1).encloses(bounds))
		ui.free()
