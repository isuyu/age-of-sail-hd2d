# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
# 玩家反馈 12.26：观察只改变表现，真实输入经视口分发。
extends HdReleaseTest

var host: CombatViewHost
var view: Hd2dBattleView
var hud: HdBattleHud
var combat: CombatService
var owner_unit: BattleUnit
var enemy: BattleUnit
var answers: Array[BattleCommand] = []
var old_mobile: bool
var old_safe: Callable


func before_each() -> void:
	answers.clear()
	old_mobile = UiScale.mobile_layout
	old_safe = DisplayLayout._safe_area_source
	await super.before_each()


func after_each() -> void:
	if host != null:
		host.clear()
	UiScale.mobile_layout = old_mobile
	DisplayLayout.set_safe_area_source(old_safe)
	await super.after_each()


func _start(art: ArtResolver = null) -> void:
	var fixture := CombatFixture.session([], fail_test)
	combat = fixture.services.combat
	combat._battle = fixture.battle
	owner_unit = fixture.battle.sides[0].units[0]
	enemy = fixture.battle.sides[1].units[0]
	var session := GameSession.new(
		fixture.ctx.data, ScriptedInteraction.new([], fail_test), fixture.ctx.events
	)
	session.ctx = fixture.ctx
	var ui := GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	host = CombatViewHost.new()
	add_child_autofree(host)
	host.configure(session, GameInteraction.new(ui, null), ui, art)
	host.speed = 0
	var message := GameEvent.new()
	message.type = &"combat.started"
	host.on_event(message)
	view = host.battle as Hd2dBattleView
	hud = host.battle_hud
	await view.drain_events()


func _ask(id: StringName = &"combat.command") -> void:
	var spec := BattleInputSpec.new()
	spec.id = id
	spec.unit_uid = owner_unit.id()
	if id == &"combat.command":
		for index: int in CommandRules.ACTIONS.size():
			spec.options.append(MenuOption.make(index, TextRef.ui("common.yes"), true))
	var callback := func() -> void: answers.append(await view.request_input(spec))
	callback.call()
	await wait_process_frames(3)


func _pad() -> void:
	for pressed: bool in [true, false]:
		var button := InputEventJoypadButton.new()
		button.button_index = JOY_BUTTON_B
		button.pressed = pressed
		Input.parse_input_event(button)
		await get_tree().process_frame
	await get_tree().process_frame


func test_contacts_are_detached_and_scoped_to_active_ships() -> void:
	var service := CombatService.new()
	assert_true(service.list_all_active_units().is_empty())
	var state := BattleState.new()
	service._battle = state
	state.sides[1].is_player = true
	for side: BattleSide in state.sides:
		for index: int in 10:
			var unit := BattleUnit.new()
			unit.ordinal = index
			unit.side = side.index
			unit.fleet_ship_uid = side.index * 10 + index
			unit.durability = 50
			unit.position = Vector2i(42 + index, 44 + side.index)
			side.units.append(unit)
	var all := service.list_all_active_units()
	assert_eq(all.size(), 40)
	assert_true(service.list_visible_units().is_empty())
	var roles: Array[StringName] = [&"enemy", &"own", &"enemy_ally", &"ally"]
	var palette: Array[Color] = [Color("e8534a"), Color("4fa3ff"), Color("f2c14e"), Color("5fd08a")]
	for i: int in all.size():
		var entry := all[i]
		var group := floori(i / 10.0)
		assert_eq(entry.uid, i)
		assert_eq(entry.camp, roles[group])
		assert_eq(entry.flagship, i % 10 == 0)
		assert_eq(HdBattleMinimap.COLORS[entry.camp], palette[group])
	assert_eq(HdBattleMinimap.GOLD, Color("f5cc5a"))
	all[0].position = Vector2i.ZERO
	assert_eq(state.sides[0].units[0].position, Vector2i(42, 44))
	state.sides[1].units[1].durability = 0
	state.sides[2].units[3].orders = 0x42
	assert_eq(service.list_all_active_units().size(), 38)


func test_minimap_pan_read_card_and_return_without_answer() -> void:
	await _start()
	var before := view.battle_state().viewport
	var seed := host.session.ctx.rng.main.seed_state
	enemy.position = Vector2i(39, 31)
	await _ask()
	var map := hud.minimap
	assert_true(view.unit_layer.has_unit(enemy.id()))
	assert_false(combat.list_visible_units().has(enemy))
	assert_true(view.unit_layer.halo.visible)
	var first := view.board.stage.rig.focus
	var at := (
		map.global_position
		+ map.chart.position
		+ map.chart.size * (Vector2(enemy.position) + Vector2(0.5, 0.5)) / HdBattleMinimap.FIELD
	)
	await click(at)
	await wait_seconds(0.6)
	assert_true(hud.inspecting)
	assert_false(hud.own_panel.visible)
	assert_true(map.footprint.has_point(Vector2(enemy.position)))
	assert_eq(view.battle_state().viewport, before)
	await BattleInput.click_cell(self, view, enemy.position)
	assert_true(hud.ship_card.open)
	assert_eq(hud.ship_card.bars.size(), 4)
	await BattleInput.key(self, KEY_ESCAPE)
	assert_false(hud.ship_card.open)
	assert_true(hud.inspecting)
	await click_control(hud.home)
	await wait_seconds(0.6)
	assert_false(hud.inspecting)
	assert_almost_eq(view.board.stage.rig.focus, first, Vector3.ONE * 0.02)
	assert_eq(host.session.ctx.rng.main.seed_state, seed)
	assert_true(answers.is_empty())
	await BattleInput.press_action(self, hud, &"wait")
	assert_false(view.unit_layer.halo.visible)
	assert_eq(answers.size(), 1)


func test_root_card_outside_click_escape_pad_and_flagship() -> void:
	await _start()
	await _ask()
	await BattleInput.click_cell(self, view, enemy.position)
	assert_true(hud.ship_card.open)
	var outside := Vector2(190, 340)
	assert_false(hud.ship_card.card.get_global_rect().has_point(outside))
	await click(outside)
	assert_false(hud.ship_card.open)
	assert_false(hud.inspecting)
	await BattleInput.key(self, KEY_ESCAPE)
	assert_true(hud.inspecting)
	await BattleInput.click_cell(self, view, owner_unit.position)
	assert_false(hud.inspecting)
	await _pad()
	assert_true(hud.inspecting)
	await _pad()
	assert_false(hud.inspecting)
	assert_true(answers.is_empty())


func test_cancel_move_and_target_never_starts_inspection() -> void:
	await _start()
	await _ask(&"combat.move")
	await click(Vector2(660, 430), MOUSE_BUTTON_RIGHT)
	assert_eq(answers.size(), 1)
	assert_false(hud.inspecting)
	for i: int in 3:
		var pick := MapPickSpec.new()
		pick.id = &"combat.attack"
		pick.options = [MenuOption.make(enemy.id(), TextRef.ui("common.yes"))]
		var choices: Array[Choice] = []
		var callback := func() -> void: choices.append(await view.pick_on_map(pick))
		callback.call()
		await wait_process_frames(2)
		if i == 0:
			await click(Vector2(620, 410), MOUSE_BUTTON_RIGHT)
		elif i == 1:
			await BattleInput.key(self, KEY_ESCAPE)
		else:
			await _pad()
		assert_eq(choices.size(), 1)
		assert_true(not choices.is_empty() and choices[0].cancelled)
		assert_false(hud.inspecting)


func _check_map() -> void:
	var box := hud.minimap.get_global_rect()
	if UiScale.mobile_layout:
		assert_gte(hud.minimap.header.size.y, 44 * UiScale.device_factor)
	assert_true(DisplayLayout.control_safe_rect(Vector2(screen)).encloses(box))
	for panel: Control in [hud.top_bar, hud.message, hud.own_panel, hud.command_panel]:
		assert_false(box.intersects(panel.get_global_rect()), str(box, panel.get_global_rect()))
	assert_true(hud.focus_keepouts().has(box))
	assert_true(hud.arrow_keepouts().has(box))
	assert_true(hud.visible_keepouts().has(box))
	assert_true(box.encloses(view.wind_vane.get_global_rect()))


func _layout(size: Vector2i, dpi: float, compact: bool) -> void:
	UiScale.mobile_layout = dpi > 1
	var area := Rect2i(80, 0, 2240, 984) if compact else Rect2i(Vector2i.ZERO, size)
	DisplayLayout.set_safe_area_source(func() -> Array: return [area, size, UiScale.mobile_layout])
	await use_size(size)
	UiScale.configure(dpi, 100, Vector2(size))
	await _start(ArtResolver.new())
	await _ask()
	assert_eq(hud.minimap.expanded, not compact)
	_check_map()
	await click(hud.minimap.global_position + hud.minimap.header.get_center())
	assert_eq(hud.minimap.expanded, compact)
	_check_map()


func test_return_button_after_hud_state_cleared() -> void:
	await _start()
	await _ask()
	await BattleInput.key(self, KEY_ESCAPE)
	assert_true(hud.inspecting)
	var normal := hud.home.get_theme_stylebox(&"normal") as HdSurface
	var hover := hud.home.get_theme_stylebox(&"hover") as HdSurface
	var pressed := hud.home.get_theme_stylebox(&"pressed") as HdSurface
	assert_ne(normal.body.bg_color, hover.body.bg_color)
	assert_ne(hover.body.bg_color, pressed.body.bg_color)
	hud.show_state(null)
	hud.home.transition(false)
	assert_false(hud.inspecting)
	assert_false(hud.home.visible)


func test_desktop_layout() -> void:
	await _layout(Vector2i(1280, 720), 1.0, false)


func test_tablet_layout() -> void:
	await _layout(Vector2i(2560, 1600), 2.0, false)


func test_compact_layout() -> void:
	await _layout(Vector2i(2400, 1080), 3.0, true)
	await BattleInput.key(self, KEY_ESCAPE)
	assert_true(hud.home.visible)
	hud.home.grab_focus()
	assert_true(hud.home.has_focus())
	var hit := hud.home.get_global_rect()
	assert_gte(hit.size.y, maxf(48 * UiScale.device_factor, UiScale.target()))
	for pair: Array in ParchmentSkin.STATES:
		var state: StringName = pair[0]
		var surface := hud.home.get_theme_stylebox(state) as HdSurface
		var face := surface.face_rect(hit)
		assert_eq(face.size.y, 38 * UiScale.ui_unit())
		assert_eq(face.position, face.position.round())
		assert_between(face.size.x / face.size.y, 2.8, 3.6)
		if state == &"focus":
			assert_false(surface.body.draw_center)
			assert_not_null(surface.inner)
		else:
			assert_not_null(surface.grain.texture)
			assert_same(
				surface.grain.texture, ParchmentSkin.box(hud.art, "step." + str(pair[1])).texture
			)
	await click(hit.position + Vector2(hit.size.x / 2, 2))
	assert_false(hud.inspecting, "木牌上方的透明热区也能返回旗舰")


func test_touch_drag_and_joystick_clamp_near_corners() -> void:
	await _start()
	await _ask()
	var origin := Vector2(570, 344)
	for pressed: bool in [true, false]:
		_touch(origin, pressed)
	assert_true(hud.inspecting)
	var start := view.board.stage.rig.focus
	_touch(origin, true)
	var drag := InputEventScreenDrag.new()
	drag.position = origin - Vector2(183, 99)
	get_viewport().push_input(drag)
	_touch(drag.position, false)
	assert_gt(view.board.stage.rig.focus.x, start.x)
	assert_gt(view.board.stage.rig.focus.z, start.z)
	assert_false(hud.ship_card.open)
	var old := view.board.stage.rig.focus
	for amount: float in [0.95, 0.0]:
		var axis := InputEventJoypadMotion.new()
		axis.axis = JOY_AXIS_LEFT_X
		axis.axis_value = amount
		Input.parse_input_event(axis)
		await wait_process_frames(5)
	assert_gt(view.board.stage.rig.focus.x, old.x)
	var legal := Rect2(Vector2.ZERO, HdBattleMinimap.FIELD)
	var sea := Rect2(-Vector2(BattleTerrain.MARGIN), legal.size + 2 * Vector2(BattleTerrain.MARGIN))
	for point: Vector2 in [Vector2(-80, -80), Vector2(80, 80), Vector2(80, -80), Vector2(-80, 80)]:
		view.inspection.navigate(point, false)
		view.inspection._process(1.0)
		var focus := view.inspection._focus()
		assert_true(legal.grow(0.001).has_point(focus))
		assert_true(sea.encloses(hud.minimap.footprint))
	assert_true(answers.is_empty())


func _touch(at: Vector2, pressed: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.position = at
	touch.pressed = pressed
	get_viewport().push_input(touch)


func test_every_other_camp_opens_the_same_four_readings() -> void:
	await _start(ArtResolver.new())
	var battle := view.battle_state()
	var ships: Array[BattleUnit] = [enemy]
	for i: int in [0, 2, 3]:
		var unit := BattleUnit.new()
		unit.ship_uid = enemy.ship_uid
		unit.fleet_ship_uid = 10000 + i
		unit.ordinal = 1 if i == 0 else 0
		unit.side = i
		unit.position = Vector2i(17 + i, 26)
		unit.durability = 40
		unit.max_durability = 100
		battle.sides[i].admiral_id = battle.sides[1].admiral_id
		battle.sides[i].units.append(unit)
		ships.append(unit)
	await _ask()
	await BattleInput.key(self, KEY_ESCAPE)
	await wait_seconds(0.18)
	for ship: BattleUnit in ships:
		await BattleInput.click_cell(self, view, ship.position)
		assert_true(hud.ship_card.open, str(ship.side))
		assert_eq(hud.ship_card.bars.size(), 4)
		var tag_kind := &"paper" if ship.side in [0, 2] else &"paper_warn"
		var tag := hud.ship_card.card.find_child("HdTag", true, false) as PanelContainer
		var paper := tag.get_theme_stylebox(&"panel") as StyleBoxTexture
		assert_not_null(paper.texture)
		assert_same(paper.texture, UiSkin.box(hud.art, "hd2d.tag." + tag_kind).texture)
		await click(Vector2(370, 200), MOUSE_BUTTON_RIGHT)
		assert_true(hud.inspecting)
		assert_false(hud.ship_card.open)
	assert_true(answers.is_empty())
