# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 单挑攻防和甲板手牌，桌面沿用原有坐标。
extends HdReleaseTest

var _saved: Array
var _host: GameUi
var _safe: Rect2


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


func _hit(node: Control) -> Rect2:
	var rect: Rect2 = node.get_global_rect()
	assert_true(node.is_visible_in_tree(), str(node.name))
	assert_gte(
		minf(rect.size.x, rect.size.y), ceilf(44 * UiScale.device_factor) - 0.1, str(node.name)
	)
	assert_true(_safe.grow(1).encloses(rect))
	return rect


func _deck(hero: StringName, distance: int = 0) -> DeckDuelSpec:
	var table: DeckDuelFlow.Table = DeckDuelFlow.Table.new()
	table.catalog = DeckDuelCatalog.load_default()
	table.rng = GameRng.create_ext(5)
	var me: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, 20, 0, 0)
	me.set_hero(hero)
	var foe: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, 10, 0, 0)
	table.game = DeckDuelMatch.new(table.catalog, me, foe)
	table.game.deal(table.rng)
	if distance > 0:
		table.game.distance = distance
	return DeckDuelFlow.turn_spec(table, &"attack")


func _duel_state() -> DuelHudState:
	var state: DuelHudState = DuelHudState.new()
	state.exchange = 3
	state.max_exchanges = 10
	state.player = _side("若昂", 86)
	state.opponent = _side("罗伯托", 54)
	var menu: CombatHudMenu = CombatHudMenu.new()
	menu.id = &"duel.attack"
	# 原版单挑攻方三项（MAIN 0x473A8），带对齐空格。
	var captions: Array[String] = ["劈  刺", "横  斩", "力  劈"]
	for index: int in captions.size():
		menu.options.append(CombatHudOption.make(captions[index], &"choice", index))
	state.menu = menu
	return state


func _side(display_name: String, value: int) -> DuelHudSide:
	var side: DuelHudSide = DuelHudSide.new()
	side.display_name = display_name
	side.value = value
	side.max_value = 100
	return side


func _check_hud() -> void:
	var hud := HdDuelHud.new()
	add_child(hud)
	hud.setup(HdMenuLayout.art, _host.get_ui_theme(), _host.label, 6)
	var state := _duel_state()
	state.exchange = 20
	state.message = "若昂的劈刺被罗伯托化解。"
	hud.show_state(state)
	await wait_process_frames(4)
	var gear := Rect2(
		_safe.end.x - PreferenceGear.slot_width(),
		_safe.position.y,
		PreferenceGear.slot_width(),
		PreferenceGear.bottom()
	)
	var others: Array[Rect2] = [gear]
	for node: Control in [
		hud.plates[0], hud.plates[1], hud.round_plate, hud.message, hud.button_row
	]:
		var rect := node.get_global_rect()
		assert_true(_safe.grow(1).encloses(rect), str(node.name, rect))
		for other: Rect2 in others:
			assert_false(rect.intersects(other), str(_safe, rect, other))
		others.append(rect)
	assert_almost_eq(hud.round_plate.get_global_rect().get_center().x, _safe.get_center().x, 1.0)
	assert_almost_eq(hud.button_row.get_global_rect().get_center().x, _safe.get_center().x, 1.0)
	assert_lte(hud.button_row.get_global_rect().end.y, _safe.end.y - 0.05 * _safe.size.y + 1)
	for btn: Button in hud.buttons:
		var hit := _hit(btn)
		assert_gte(hit.size.y, ceilf(48 * UiScale.device_factor))
		assert_gte(hit.size.x, hit.size.y * 2.2 - 0.01, str(_safe, hit))
	for gauge: HdProgressBar in hud.bars:
		assert_gte(
			gauge.value_label.get_theme_constant(&"outline_size"), ceili(UiScale.device_factor)
		)
	for field: Label in [
		hud.message,
		hud.round_plate,
		hud.names[0],
		hud.names[1],
		hud.bars[0].value_label,
		hud.bars[1].value_label
	]:
		assert_gte(
			field.get_theme_font_size(&"font_size"),
			ceili(12 * UiScale.device_factor),
			str(_safe, field.text)
		)
	var replies: Array[int] = []
	hud.command.connect(func(_action: StringName, value: int) -> void: replies.append(value))
	assert_true(await click_control(hud.buttons[1]))
	assert_eq(replies, [1])
	hud.free()


func _check_table(board: HdDuelDeckBoard) -> void:
	var sheet: HdDuelDeckTable = board._table
	var confirm := InputEventAction.new()
	confirm.action = &"app_confirm"
	confirm.pressed = true
	board.hand._input(confirm)
	assert_eq(board.hand._hold, 0.0)
	assert_true(await click_control(board.hand.table_button))
	await wait_process_frames(3)
	assert_true(sheet.visible)
	assert_eq(board.hand._hold, -1.0)
	assert_true(_safe.grow(1).encloses(sheet.group_rect()), str(sheet.group_rect()))
	var close: Rect2 = _hit(sheet._close)
	assert_gte(close.size.y, ceilf(48 * UiScale.device_factor) - 0.01)
	for i: int in sheet._keys.size():
		var area: Rect2 = sheet._r(sheet._cell(i))
		assert_gte(area.size.y, ceilf(48 * UiScale.device_factor) - 0.01)
		var at: Vector2 = sheet._sheet.get_global_transform_with_canvas() * area.get_center()
		await RealInput.click(get_tree(), sheet.get_viewport(), at)
		assert_eq(sheet.selected_key(), sheet._keys[i])
		var fly: Rect2 = sheet._fly.get_global_rect()
		assert_false(close.intersects(fly), str(close, fly))
		assert_true(sheet.visible)
	assert_true(await click_control(sheet._close))
	assert_false(sheet.visible, "关闭钮")
	assert_true(await click_control(board.hand.table_button))
	assert_true(sheet.visible, "再打开")
	# 窄屏单排步法可能在牌表或克怕卡后面。前景必须截住点击，暗幕才可关闭。
	var first: Control = board.hand.discs[0]
	var at_first := first.get_global_rect().get_center()
	if (
		sheet.panel.get_global_rect().has_point(at_first)
		or sheet._fly.get_global_rect().has_point(at_first)
	):
		assert_true(await click_control(first))
		assert_true(sheet.visible, "点前景不关表")
		assert_eq(board.hand.selected, -1)
		first = board.hand.table_button
	var outside := first.get_global_rect().get_center()
	if close.has_point(outside):
		outside = _safe.position + Vector2.ONE * 2
	assert_false(sheet.panel.get_global_rect().has_point(outside))
	assert_false(sheet._fly.get_global_rect().has_point(outside))
	assert_false(close.has_point(outside))
	await RealInput.click(get_tree(), sheet.get_viewport(), outside)
	assert_false(sheet.visible, "点暗幕")
	assert_eq(board.hand.selected, -1)


func _check_deck() -> void:
	var board := HdDuelDeckBoard.new()
	add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var spec: DeckDuelSpec = _deck(&"original:person:0")
	if UiScale.factor > UiScale.device_factor and DeckDuelSide.ULTIMATE not in spec.actions:
		spec.actions.append(DeckDuelSide.ULTIMATE)
	board.show_spec(spec)
	await wait_process_frames(5)
	var hand: HdDuelDeckHand = board.hand
	var deck := Rect2(board._origin(), HdDuelDeckBoard.DESIGN * board._k())
	var margin: Vector2 = _safe.size * 0.05 - Vector2.ONE
	assert_true(
		Rect2(_safe.position + margin, _safe.size - margin * 2).encloses(deck), str(deck, _safe)
	)
	hand._snap()
	var tray := board.frame.tray.get_global_rect()
	assert_almost_eq(tray.end.y, _safe.end.y - _safe.size.y * 0.025, 1.1)
	assert_almost_eq(board.frame.upper.y, _safe.position.y + _safe.size.y * 0.025, 1.1)
	assert_lte(_safe.end.y - tray.end.y, _safe.size.y * 0.075 + 1.0)
	assert_lte(board._status.get_global_rect().end.y, tray.position.y)
	var status := board._status.get_global_rect()
	var tell := board._tell.get_global_rect()
	assert_true(board._tell.is_visible_in_tree())
	assert_false(status.grow(4 * UiScale.device_factor).intersects(tell), str(status, tell))
	assert_true(_safe.encloses(status) and _safe.encloses(tell), str(_safe, status, tell))
	for card: HdDuelDeckCard in hand.cards:
		var box: Rect2 = card.get_global_transform() * Rect2(Vector2.ZERO, card.size)
		assert_gte(card.size.x + 0.1, ceilf(48 * UiScale.device_factor))
		assert_gte(card._title.get_theme_font_size(&"font_size"), ceili(12 * UiScale.device_factor))
		if card._stats.visible:
			assert_false(TextFit.overflows(card._stats), card._stats.text)
		if not card._badge.text.is_empty():
			assert_gte(
				card._badge.get_theme_font_size(&"font_size"), ceili(12 * UiScale.device_factor)
			)
			assert_true(Rect2(Vector2.ZERO, card.size).encloses(card._badge.get_rect()))
			assert_false(card._badge.get_rect().intersects(card._title.get_rect()))
			if card._note.visible:
				assert_true(
					Rect2(Vector2.ZERO, card.size).encloses(card._note.get_rect()),
					str(_safe, card._note.get_rect())
				)
				assert_false(
					card._badge.get_rect().intersects(card._note.get_rect()),
					str(_safe, card.title())
				)
		assert_true(_safe.encloses(box), str(box, _safe))
		assert_false(box.intersects(hand.tactics.get_global_rect()))
		assert_true(tray.grow(1).encloses(box), str(tray, box))
	var hits: Array[Rect2] = [_hit(hand.table_button)]
	for disc: HdDuelDeckRound in hand.discs:
		var rect: Rect2 = _hit(disc)
		assert_gte(rect.size.y, 48.0 * UiScale.device_factor - 0.1)
		for other: Rect2 in hits:
			assert_false(rect.intersects(other), str(rect, other))
		hits.append(rect)
		assert_true(disc._has_point(Vector2.ONE))
	await _check_table(board)
	for index: int in [0, hand.cards.size() - 1, hand.cards.size()]:
		hand.selected = index
		hand._refresh()
		hand._snap()
		var ok := _hit(hand.confirm_button)
		var cancel := _hit(hand.cancel_button)
		assert_false(ok.intersects(cancel))
		for other: Rect2 in hits:
			assert_false(
				ok.intersects(other) or cancel.intersects(other), str(_safe, ok, cancel, other)
			)
		for card: HdDuelDeckCard in hand.cards:
			var rect := hand.goal_rect(card)
			assert_true(_safe.grow(1).encloses(rect), str(_safe, rect))
			assert_false(
				rect.intersects(ok) or rect.intersects(cancel), str(_safe, rect, ok, cancel)
			)
			for other: Rect2 in hits:
				assert_false(rect.intersects(other), str(_safe, rect, other))
	assert_true(await click_control(hand.cancel_button))
	assert_eq(hand.selected, -1)
	for phase: int in [HdDuelDeckFrame.REVEAL, HdDuelDeckFrame.SETTLE, HdDuelDeckFrame.PLAY]:
		board._stage(phase)
		var origin := board.frame.lower if phase == HdDuelDeckFrame.PLAY else board._origin()
		assert_almost_eq(hand._origin.y, origin.y, 0.1)
		var rect: Rect2 = HdDuelDeckFrame.STAGE_TRAYS[phase]
		assert_almost_eq(board.frame.tray.position.y, origin.y + rect.position.y * board._k(), 1.0)
	board.free()


func _check(pixels: Vector2i, dpi: float, safe: Rect2i) -> void:
	for percent: int in [80, 100, 125, 150]:
		await _screen(pixels, dpi, safe, percent)
		await _check_hud()
		await _check_deck()


func test_tablets() -> void:
	await _check(Vector2i(3040, 1904), 2.75, Rect2i(0, 0, 3040, 1904))
	await _check(Vector2i(2360, 1640), 2.0, Rect2i(0, 0, 2360, 1600))
	await _check(Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496))
	await _check(Vector2i(2160, 1440), 2.0, Rect2i(54, 0, 2106, 1392))


func test_iphone_and_fold() -> void:
	await _check(Vector2i(2532, 1170), 3.0, Rect2i(141, 0, 2250, 1110))
	await _check(Vector2i(1918, 822), 2.625, Rect2i(0, 0, 1918, 822))


func test_phones() -> void:
	await _check(Vector2i(1280, 720), 2.25, Rect2i(0, 0, 1280, 648))
	await _check(Vector2i(2400, 1080), 3.0, Rect2i(0, 0, 2400, 984))
	await _check(Vector2i(2556, 1179), 3.0, Rect2i(177, 0, 2202, 1116))
	await _check(Vector2i(2868, 1320), 3.0, Rect2i(186, 0, 2496, 1257))
	await _check(Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1320))


func test_enemy_momentum_stays_with_foe() -> void:
	for config: Array in [
		[Vector2i(2400, 1080), 3.0],
		[Vector2i(3088, 1440), 3.75],
		[Vector2i(1280, 720), 2.25],
		[Vector2i(2560, 1600), 2.5],
		[Vector2i(2048, 1536), 2.0],
		[Vector2i(2184, 1968), 2.75],
		[Vector2i(1920, 1080), 1.0],
	]:
		var pixels: Vector2i = config[0]
		var device: float = config[1]
		UiScale.mobile_layout = device > 1.0
		UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
		var safe := Rect2i(Vector2i.ZERO, pixels)
		if pixels.x == 3088:
			safe = Rect2i(100, 0, 2988, 1320)
		await _screen(pixels, device, safe, 100)
		var stage := Hd2dDuelView.new()
		stage.configure(null, HdMenuLayout.art)
		add_child(stage)
		stage.overlay.show()
		stage.board.position = Vector2.ZERO
		stage.board.size = Vector2(pixels)
		stage.stands.assign([-2.3, 2.3])
		stage.debug_prefix.assign(["original:person:2:duel", "original:person:0:duel"])
		stage._load_fighter(0, 2)
		stage._load_fighter(1, 0)
		assert_not_null(stage.sprites[1])
		var board := stage._deck_board()
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var spec := _deck(&"original:person:0", 3)
		for ready: bool in [false, true]:
			spec.momentum[1] = spec.ultimate_need[1] if ready else 0
			board.show_spec(spec)
			await wait_process_frames(5)
			_check_enemy_ribbon(stage, ready)
		spec.enemy_hand_count = 0
		board.show_spec(spec)
		await wait_process_frames(3)
		var empty := board.get_node(^"EnemyEmptyTag") as Control
		assert_true(empty.is_visible_in_tree())
		assert_false(empty.get_global_rect().intersects(board._enemy_momentum.get_global_rect()))
		stage.free()


func _check_enemy_ribbon(stage: Hd2dDuelView, ready: bool) -> void:
	var board := stage.deck
	var ribbon := board._enemy_momentum.get_global_rect()
	var tag := str(screen, " 就绪=", ready, " 气势=", ribbon)
	assert_true(board._enemy_momentum.is_visible_in_tree(), tag)
	assert_eq(HdDuelDeckFoe.enemy_ult_ready(board._spec), ready)
	assert_gte(ribbon.size.x + 0.5, (340 if ready else 220) * board._k(), tag)
	assert_gte(ribbon.position.x, board.get_global_rect().get_center().x, tag)
	assert_gte(ribbon.position.x, screen.x * 0.5, tag)
	assert_true(_safe.encloses(ribbon), tag)
	assert_true(board._tell.is_visible_in_tree())
	assert_gt(board._enemy_backs.get_child_count(), 0)
	for node: Control in [board._tell, board._used_title, board.hand.table_button]:
		assert_false(node.get_global_rect().intersects(ribbon), tag + str(node.get_global_rect()))
	for back: Control in board._enemy_backs.get_children():
		var bounds: Rect2 = back.get_global_transform() * Rect2(Vector2.ZERO, back.size)
		assert_false(bounds.intersects(ribbon), tag + str(bounds))
	var actors := stage._fighter_rects()
	assert_eq(actors.size(), 2)
	for actor: Rect2 in actors:
		assert_true(actor.has_area())
		assert_false(actor.intersects(ribbon), tag + str(actor))
		assert_false(actor.intersects(board.hand.tactics.get_global_rect()), tag)
