# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 齿轮的可见框、图标与触点分别按正式皮肤和视口坐标检查。
extends HdReleaseTest

const SAFE := Rect2i(0, 0, 1280, 648)
const PHONE := Vector2i(1280, 720)

var _saved: Array
var _canvas: SubViewport
var _host: Control
var _button: Button
var _gear: PreferenceGear
var _actions: Array[StringName] = []


func before_each() -> void:
	_saved = [
		UiScale.mobile_layout,
		UiScale.touch_probe,
		UiScale.form_override,
		DisplayLayout._safe_area_source,
		HdMenuLayout.art
	]
	await super.before_each()
	UiScale.mobile_layout = true
	UiScale.touch_probe = func() -> bool: return true
	UiScale.form_override = -1
	DisplayLayout.set_safe_area_source(func() -> Array: return [SAFE, PHONE, true])
	_canvas = SubViewport.new()
	_canvas.size = PHONE
	add_child_autofree(_canvas)


func after_each() -> void:
	UiScale.mobile_layout = _saved[0]
	UiScale.touch_probe = _saved[1]
	UiScale.form_override = _saved[2]
	var source: Callable = _saved[3]
	DisplayLayout.set_safe_area_source(source)
	HdMenuLayout.art = _saved[4]
	await super.after_each()


func _mount(percent: int) -> void:
	UiScale.configure(2.25, percent, Vector2(PHONE))
	var art := ArtResolver.new()
	_host = Control.new()
	_host.size = Vector2(PHONE)
	_host.theme = Theme.new()
	UiSkin.apply(_host.theme, art)
	_canvas.add_child(_host)
	_button = Button.new()
	_button.theme_type_variation = &"HdFramedButton"
	_host.add_child(_button)
	_gear = PreferenceGear.new(_button, art, _host)
	_gear.set_title(false, "显示偏好")
	_button.pressed.connect(func() -> void: _actions.append(&"gear"))


func _check_plate(side: float) -> void:
	var hit := _button.get_global_rect()
	assert_true(Rect2(SAFE).encloses(hit))
	assert_eq(hit.size, Vector2(108, 108), "保留 48 点触控，也不越过预留格")
	assert_not_null(_button.icon)
	for state: StringName in [
		&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"
	]:
		var box := _button.get_theme_stylebox(state) as StyleBoxTexture
		assert_not_null(box)
		if box == null:
			continue
		var frame := hit.grow_individual(
			box.get_expand_margin(SIDE_LEFT),
			box.get_expand_margin(SIDE_TOP),
			box.get_expand_margin(SIDE_RIGHT),
			box.get_expand_margin(SIDE_BOTTOM)
		)
		assert_eq(frame, Rect2(hit.end.x - side, hit.position.y, side, side), str(state))
		var icon := hit.grow_individual(
			-box.get_content_margin(SIDE_LEFT),
			-box.get_content_margin(SIDE_TOP),
			-box.get_content_margin(SIDE_RIGHT),
			-box.get_content_margin(SIDE_BOTTOM)
		)
		assert_true(frame.encloses(icon))
		assert_eq(icon.get_center(), frame.get_center())
		assert_gte(minf(icon.size.x, icon.size.y), side * 0.75)


func test_phone_without_header_keeps_outer_taps_in_its_slot() -> void:
	for percent: int in [80, 100, 125, 150]:
		_mount(percent)
		_gear.layout(Rect2(SAFE), null, null, null)
		var hit := _button.get_global_rect()
		var left := SAFE.end.x - PreferenceGear.slot_width()
		var below := PreferenceGear.bottom()
		assert_gte(hit.position.x, left)
		assert_lte(hit.end.y, below)
		var neighbor := Button.new()
		neighbor.position = Vector2(left, below)
		neighbor.size = Vector2(108, 108)
		_host.add_child(neighbor)
		neighbor.pressed.connect(func() -> void: _actions.append(&"neighbor"))
		await wait_process_frames(2)
		_check_plate(50.0)
		assert_false(_button.get_global_rect().intersects(neighbor.get_global_rect()))
		_actions.clear()
		await RealInput.click(get_tree(), _canvas, hit.position + Vector2(83, 25))
		await RealInput.click(get_tree(), _canvas, hit.position + Vector2(2, 106))
		await RealInput.click(get_tree(), _canvas, neighbor.position + Vector2(2, 2))
		neighbor.position = Vector2(left - 108, hit.position.y)
		assert_false(_button.get_global_rect().intersects(neighbor.get_global_rect()))
		await RealInput.click(get_tree(), _canvas, neighbor.position + Vector2(106, 2))
		assert_eq(
			_actions,
			[&"gear", &"gear", &"neighbor", &"neighbor"] as Array[StringName],
			str(percent)
		)
		_host.free()


func test_phone_battle_plate_tracks_header_without_stealing_commands() -> void:
	var ui := GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	for percent: int in [100, 150]:
		_mount(percent)
		var battle := HdBattleHud.new()
		_canvas.add_child(battle)
		battle.setup(HdMenuLayout.art, _host.theme, ui.label, 5)
		var state := BattleHudState.new()
		state.menu = CombatHudMenu.new()
		state.menu.id = &"combat.command"
		for key: StringName in CommandRules.ACTIONS:
			state.menu.options.append(CombatHudOption.make("指令", key, state.menu.options.size()))
		state.own = CombatHudUnit.new()
		state.enemy = CombatHudUnit.new()
		state.message = "炮击命中，敌舰耐久 -12"
		battle.show_state(state)
		await wait_process_frames(3)
		var combat := CombatViewHost.new()
		combat.battle_hud = battle
		_gear.layout(Rect2(SAFE), combat, null, null)
		var bar := battle.top_bar.get_global_rect()
		var hit := _button.get_global_rect()
		assert_lte(bar.size.y, 51.0)
		_check_plate(bar.size.y)
		assert_eq(hit.position.y, bar.position.y)
		assert_false(hit.intersects(bar))
		assert_false(hit.intersects(battle.command_panel.get_global_rect()))
		assert_eq(battle.buttons.size(), 8)
		for command: Button in battle.buttons:
			assert_false(hit.intersects(command.get_global_rect()))
		_gear.layout(Rect2(SAFE), null, null, null)
		_check_plate(50.0)
		combat.battle_hud = null
		combat.free()
		battle.free()
		_host.free()


func test_sea_speed_and_gear_share_the_header_but_not_their_hit_boxes() -> void:
	var ui := GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	for percent: int in [80, 100, 150]:
		_mount(percent)
		var hud := GameHud.new()
		_host.add_child(hud)
		hud.set_skin(_host.theme, HdMenuLayout.art)
		hud.set_phase(GameFlow.Phase.SEA)
		hud.top_bar.show()
		var speed := hud.sea_speed
		speed.show()
		speed.pressed.connect(func() -> void: _actions.append(&"speed"))
		hud._layout_sea_bar(Rect2(SAFE), UiScale.factor / 1.5)
		speed.refresh(true, 4, ui.label)
		_gear.layout(Rect2(SAFE), null, hud, null)
		await wait_process_frames(2)
		var hit := speed.get_global_rect()
		var bar := hud.top_bar.get_global_rect()
		var gear := _button.get_global_rect()
		assert_true(Rect2(SAFE).encloses(hit))
		assert_gte(minf(hit.size.x, hit.size.y), 48.0 * UiScale.device_factor)
		assert_false(hit.intersects(gear))
		assert_false(hit.intersects(bar))
		for state: StringName in [&"normal", &"hover", &"pressed", &"disabled"]:
			var frame := _frame(speed, state)
			var cog := _frame(_button, state)
			assert_almost_eq(frame.position.y, bar.position.y, 0.01)
			assert_almost_eq(frame.size.y, bar.size.y, 0.01)
			assert_almost_eq(cog.position.y, bar.position.y, 0.01)
			assert_almost_eq(cog.size.y, bar.size.y, 0.01)
			assert_almost_eq(cog.position.x - frame.end.x, ceilf(10.0 * UiScale.factor / 1.5), 0.01)
		_actions.clear()
		await RealInput.click(get_tree(), _canvas, hit.end - Vector2(3, 3))
		await RealInput.click(get_tree(), _canvas, gear.end - Vector2(3, 3))
		assert_eq(_actions, [&"speed", &"gear"] as Array[StringName])
		_gear.layout(Rect2(SAFE), null, null, null)
		_check_plate(50.0)
		_host.free()


func _frame(button: Button, state: StringName) -> Rect2:
	var box := button.get_theme_stylebox(state) as StyleBoxTexture
	assert_not_null(box)
	if box == null:
		return Rect2()
	return button.get_global_rect().grow_individual(
		box.expand_margin_left,
		box.expand_margin_top,
		box.expand_margin_right,
		box.expand_margin_bottom
	)
