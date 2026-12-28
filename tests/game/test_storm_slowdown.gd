# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 真实海面、偏好分发与快捷键，固定准入抽样，隔离本机设置。
extends UiWalkTest

var _sea: Hd2dSeaView
var _ctx: FlowContext


func _start() -> bool:
	if not ready_to_walk():
		return false
	main.presentation.settings = AppSettings.new(MemorySaveBackend.new())
	_ctx = session.ctx
	var state := _ctx.state
	var fleet: FleetService = _ctx.services.fleet
	var type_id: int = data.table(&"ship_types")[0]["id"]
	var uid := fleet.acquire_ship_at(type_id, 0)
	var inventory := ShipRules.inventory(state, uid)
	inventory.captain_id = state.player.hero_id
	inventory.figurehead = 0
	inventory.food = 60
	inventory.water = 60
	fleet.descriptor(uid).crew = state.ship(uid).crew_capacity
	state.party.person_ids.fill(-1)
	state.person(state.player.hero_id).luck = 0
	state.player_fleet().world_x = 110
	state.player_fleet().world_y = 358
	state.world.current_port_id = -1
	state.settings.sea_delay = 5
	var world: WorldService = _ctx.services.world
	world.initialize_sea_view()
	session.from_port = -1
	session.phase = GameFlow.Phase.SEA
	session.sea_input_ready = true
	main.switch_stage(GameFlow.Phase.SEA)
	_sea = main.presentation.view
	_sea.idle_steps = false
	var end := Time.get_ticks_msec() + 20000
	while _sea.is_building() and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	await wait_process_frames(3)
	assert_false(_sea.is_building())
	return true


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _saved_speed() -> int:
	var rate: int = main.presentation.settings.load_settings()["anim_speed"]
	return rate


func _weather(kind: int) -> void:
	_ctx.state.voyage.anomaly = kind
	_sea.refresh()


func test_admission_and_twelve_targeted_ticks_for_every_preference() -> void:
	if not await _start():
		return
	var world: WorldService = _ctx.services.world
	var control := _ctx.state.voyage
	var button := main.presentation.hud.sea_speed
	var size := button.size
	var mark := Diagnostics.history().size()
	for rate: int in [4, 2, 1, 0]:
		main.presentation.save_animation_speed(rate)
		control.balm_days = 0
		control.wind_speed = 3
		world.weather_sample = Vector2i(128, 64)
		_ctx.rng.main = TestSequenceRng.new([154, 10, 6])
		await WorldWeatherFlow.admit(_ctx, world)
		assert_true(control.announcement_pending)
		assert_eq(world.sea_weather(), &"storm")
		_sea.refresh()
		assert_true(_sea.is_storm_slowed())
		assert_eq(_sea.animation_speed, float(rate))
		assert_eq(_sea.effective_animation_speed(), 0.25)
		assert_eq(_sea.step_duration(), 0.8)
		assert_almost_eq(_sea._pace.auto_duration(_sea, false), 1.3, 0.00001)
		var seconds := 0.0
		var probe: Array[SeaCommand] = []
		var ask := func() -> void: probe.append(await _sea.request_input())
		control.auto_navigation = true
		for tick: int in 12:
			ask.call()
			_sea._idle_elapsed(_sea._idle_token)
			seconds += _sea._pace.tick
		assert_eq(probe.size(), 12)
		assert_almost_eq(seconds, 9.6, 0.00001)
		control.auto_navigation = false
		main.sea_quick._refresh_speed()
		assert_eq(button.text, "0.25×")
		assert_eq(button.size, size)
		assert_ne(button.get_theme_color(&"font_color"), UiSkinHd.CREAM)
		assert_eq(_saved_speed(), rate)
		assert_eq(main.combat_host.speed, float(rate))
		control.announced = false
		assert_eq(WeatherRules.expire(control, 0, TestSequenceRng.new([0])), 360)
		_sea.refresh()
		assert_eq(_sea.effective_animation_speed(), float(rate))
	for entry: Dictionary in Diagnostics.history().slice(mark):
		var code: StringName = entry["code"]
		assert_ne(code, &"text.argument_type")


func test_button_brackets_preferences_and_weather_reset() -> void:
	if not await _start():
		return
	var host := main.presentation
	var button := host.hud.sea_speed
	for rate: int in [0, 1, 2, 4]:
		host.save_animation_speed(rate)
		_weather(1)
		await wait_process_frames(2)
		_key(KEY_BRACKETLEFT)
		assert_true(_sea.is_storm_slowed())
		await RealInput.press(self, button)
		_sea.refresh()
		assert_eq(_sea.effective_animation_speed(), 1.0)
		assert_false(_sea.is_storm_slowed())
		assert_eq(_saved_speed(), rate)
		_weather(0)
		assert_eq(_sea.effective_animation_speed(), float(rate))
		_weather(1)
		_key(KEY_BRACKETRIGHT)
		_sea.refresh()
		assert_eq(_sea.effective_animation_speed(), 1.0)
		assert_eq(_saved_speed(), rate)
		_weather(0)
	_weather(1)
	_key(KEY_BRACKETRIGHT)
	for rate: int in [2, 4, 4]:
		await RealInput.press(self, button)
		assert_eq(_sea.effective_animation_speed(), float(rate))
	assert_true(_sea._pace.tactical)
	_sea.enter(_ctx.state)
	assert_true(_sea.is_storm_slowed(), "暴风档重新进入仍有保护")
	host._save_preferences(host.preferences.merged({"anim_speed": 2}, true))
	_sea.refresh()
	assert_eq(_sea.effective_animation_speed(), 2.0)
	_weather(3)
	_weather(1)
	assert_true(_sea.is_storm_slowed())
	var world: WorldService = _ctx.services.world
	assert_true(world.apply_cure(&"balm", _ctx.rng.main))
	_sea.refresh()
	assert_eq(_sea.effective_animation_speed(), 2.0)
	_weather(1)
	_sea.leave()
	assert_false(_sea.is_storm_slowed())
	_ctx.state.voyage.anomaly = 0
	_sea.enter(_ctx.state)
	assert_eq(_sea.effective_animation_speed(), 2.0)


func test_immediate_interrupt_during_non_arc_storm_tween() -> void:
	if not await _start():
		return
	_weather(1)
	var controls := _sea.controls
	controls.steering.enabled = false
	for action: StringName in [
		&"open", &"menu", &"command", &"cancel", &"port_call", &"landing", &"fleet_command", &"tap"
	]:
		controls._clear_queue()
		controls.waiting = false
		var before := _sea._pace.cuts
		var start := _sea.player.position
		_sea._play_points(start, start + Vector3.RIGHT, 2)
		assert_true(_sea._tween.is_running())
		match action:
			&"open":
				_sea.on_menu_toggled(true)
			&"tap":
				var touch := InputEventScreenTouch.new()
				touch.position = Vector2(400, 400)
				touch.pressed = false
				controls._queue_event(touch, true)
				assert_eq(controls._queued_target, touch.position)
			&"menu", &"command", &"cancel":
				controls.action_pressed(action)
			_:
				controls.queue_command(action, 1)
		assert_false(_sea._tween.is_running(), action)
		assert_eq(_sea._pace.cuts, before + 1)
		assert_eq(_sea.player.position, start)


func test_leave_while_request_waits_for_tween_and_arrival_clears_storm() -> void:
	if not await _start():
		return
	main.presentation.save_animation_speed(4)
	_weather(1)
	var start := _sea.player.position
	_sea._play_points(start, start + Vector3.RIGHT, 2)
	var answers: Array[SeaCommand] = []
	var ask := func() -> void: answers.append(await _sea.request_input())
	ask.call()
	_sea.leave()
	assert_eq(answers.size(), 1)
	assert_true(answers[0].cancelled)
	assert_false(_sea.is_storm_slowed(), "离场唤醒挂起的输入后不能重新开启保护")
	var state := _ctx.state
	state.player_fleet().world_x = 118
	state.player_fleet().world_y = 358
	_sea.enter(state)
	assert_true(_sea.is_storm_slowed())
	var dialog := ScriptedInteraction.new(
		[{"expect": "confirm:ui:voyage.enter_port", "choose": 1}], fail_test
	)
	_ctx.ui = UiPort.new(dialog, _ctx.rng)
	var voyage: VoyageService = _ctx.services.voyage
	assert_eq(await voyage.port_call(_ctx, true), 0)
	assert_eq(state.voyage.anomaly, 0)
	assert_eq(_sea.effective_animation_speed(), 4.0)
