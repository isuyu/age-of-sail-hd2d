# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 海战海图保留中间视野，触屏命令与目标提示不能遮住舰况。
extends HdReleaseTest

var _old_mobile: bool
var _old_touch: Callable
var _old_form: int
var _old_safe: Callable
var _ui: GameUi
var _hud: HdBattleHud
var _room: Rect2
var _tag: String
var _picked: Array[StringName] = []


func before_each() -> void:
	_old_mobile = UiScale.mobile_layout
	_old_touch = UiScale.touch_probe
	_old_form = UiScale.form_override
	_old_safe = DisplayLayout._safe_area_source
	await super.before_each()
	UiScale.mobile_layout = true
	UiScale.touch_probe = func() -> bool: return true
	UiScale.form_override = -1
	_ui = GameUi.new()
	add_child_autofree(_ui)
	_ui.text_service = TextService.load_from("res://content/text")
	_hud = HdBattleHud.new()
	add_child_autofree(_hud)
	_hud.setup(ArtResolver.new(), Theme.new(), _ui.label, 5)
	_hud.command.connect(func(key: StringName, _value: int) -> void: _picked.append(key))


func after_each() -> void:
	UiScale.mobile_layout = _old_mobile
	UiScale.touch_probe = _old_touch
	UiScale.form_override = _old_form
	DisplayLayout.set_safe_area_source(_old_safe)
	await super.after_each()


func _state() -> BattleHudState:
	var state := BattleHudState.new()
	state.round = 5
	state.message = "炮击命中，敌舰耐久 -12"
	state.menu = CombatHudMenu.new()
	state.menu.id = &"combat.command"
	for name_text: String in ["移动", "攻击", "情报", "信号", "命令", "待机", "道具", "撤退"]:
		state.menu.options.append(CombatHudOption.make(name_text, &"move", 0))
	state.own = CombatHudUnit.new()
	state.enemy = CombatHudUnit.new()
	state.own.display_name = "圣玛丽亚号"
	state.enemy.display_name = "黑鹰号"
	state.enemy.captain_name = "若昂·法雷尔"
	for unit: CombatHudUnit in [state.own, state.enemy]:
		unit.crew = 189
		unit.max_crew = 200
		unit.durability = 100
		unit.max_durability = 120
	return state


func _clear(nodes: Array[Control]) -> void:
	var shown: Array[Rect2] = []
	var inset: Vector2 = _room.size * 0.05
	var inner := Rect2(_room.position + inset, _room.size - inset * 2).grow(1)
	for node: Control in nodes:
		if not node.is_visible_in_tree():
			continue
		var rect := node.get_global_rect()
		if node != _hud.message:
			assert_true(inner.encloses(rect), str(_tag, " edge ", rect))
		for other: Rect2 in shown:
			assert_false(rect.intersects(other), str(_tag, " ", rect, " ", other))
		shown.append(rect)


func _targets(controls: Array[Button], panel: Control) -> void:
	var shown: Array[Rect2] = []
	for button: Button in controls:
		var rect := button.get_global_rect()
		assert_gte(
			rect.size.y,
			maxf(UiScale.target(), ceilf(48 * UiScale.device_factor)) - 0.01,
			str(_tag, button.text, rect)
		)
		var phone_button := (
			UiScale.is_compact()
			and (
				(panel == _hud.command_panel and controls.size() == 8)
				or button in [_hud.orders.done_button, _hud.orders.back_button]
			)
		)
		if phone_button:
			assert_gte(rect.size.x, ceilf(48 * UiScale.device_factor), str(_tag, rect))
			assert_lte(panel.size.x, _room.size.x * 0.5, str(_tag, panel.size))
			assert_false(TextFit.button_overflows(button), str(_tag, button.text, rect))
		else:
			assert_gte(rect.size.x, 2.2 * rect.size.y - 0.01, str(_tag, button.text, rect))
		assert_gte(rect.size.x, UiScale.target() - 0.01, str(_tag, rect))
		assert_true(panel.get_global_rect().grow(1).encloses(rect), str(_tag, rect))
		assert_gte(button.get_theme_font_size(&"font_size"), ceili(12 * UiScale.device_factor))
		for other: Rect2 in shown:
			assert_false(rect.intersects(other), _tag)
		shown.append(rect)


func _check() -> void:
	var state := _state()
	_hud.show_state(state)
	await wait_process_frames(4)
	var bar := _hud.top_bar.get_global_rect()
	var host := CombatViewHost.new()
	host.battle_hud = _hud
	var layer := Control.new()
	add_child(layer)
	var button := Button.new()
	layer.add_child(button)
	var gear := PreferenceGear.new(button, ArtResolver.new(), layer)
	gear.apply(true, "", false)
	gear.layout(_room, host, null, null)
	assert_almost_eq(button.global_position.y, bar.position.y, 1.0, _tag)
	assert_almost_eq(
		button.get_global_rect().end.x, _room.end.x - (bar.position.x - _room.position.x), 1.0, _tag
	)
	assert_false(button.get_global_rect().intersects(bar), _tag)
	assert_gte(button.size.y, 48.0 * UiScale.device_factor, _tag)
	host.battle_hud = null
	host.free()
	layer.free()
	for field: Label in [_hud.top_bar.left_label] + _hud.top_bar.right_labels:
		if field.visible:
			assert_true(bar.grow(1).encloses(field.get_global_rect()), _tag)
	assert_lt(bar.end.y, _hud.message.global_position.y, _tag)
	_clear([_hud.message, _hud.own_panel, _hud.enemy_panel, _hud.command_panel])
	_targets(_hud.buttons, _hud.command_panel)
	assert_true((_hud.command_list as GridContainer).columns in [2, 4], _tag)
	for side: HdCombatUnitPanel in [_hud.own_panel, _hud.enemy_panel]:
		for gauge: HdProgressBar in side.bars:
			assert_gte(
				gauge.value_label.get_theme_constant(&"outline_size"),
				ceili(UiScale.device_factor),
				_tag
			)
	var columns := (_hud.command_list as GridContainer).columns
	_hud.buttons[0].grab_focus()
	var down := InputEventAction.new()
	down.action = &"app_down"
	down.pressed = true
	_hud._input(down)
	assert_true(_hud.buttons[columns].has_focus(), _tag)
	_picked.clear()
	await RealInput.press(self, _hud.buttons[0])
	assert_eq(_picked, [&"move"] as Array[StringName], _tag)
	_hud.orders.set_done_text("完成", "返回")
	_hud.orders.show_orders(
		"命令·2号舰",
		[
			PackedStringArray(["策略", "攻击"]),
			PackedStringArray(["战术", "炮击"]),
			PackedStringArray(["对象", "锁定 10号舰"])
		]
	)
	await wait_process_frames(4)
	_clear([_hud.orders.panel, _hud.message, _hud.own_panel, _hud.enemy_panel])
	_clear([_hud.orders.title, _hud.message, _hud.own_panel, _hud.enemy_panel])
	assert_false(
		_hud.orders.title.get_global_rect().intersects(_hud.orders.rows[0].get_global_rect()), _tag
	)
	var commands: Array[Button] = _hud.orders.rows.duplicate()
	commands.append(_hud.orders.done_button)
	commands.append(_hud.orders.back_button)
	_targets(commands, _hud.orders.panel)
	_hud.orders.close()
	for action: int in [0, 1, 2]:
		state.pick_action = action
		state.pick_attacking = true
		state.pick_reason = "此处没有可攻击的目标" if action == 0 else ""
		state.menu.id = &"combat.pick"
		state.menu.grid = true
		state.menu.options = [CombatHudOption.make("取消", &"cancel", 0)]
		_hud.show_state(state)
		await wait_process_frames(3)
		if action != 0:
			_hud.place_target([])
		for device: StringName in [&"touch", &"pad", &"touch"]:
			_hud.hint_strip.device = device
			_hud.hint_strip.show_hint("接舷" if action == 2 else "攻击", state.pick_reason)
			await wait_process_frames(2)
			assert_true(_hud.hint_strip.visible)
			assert_lte(_hud.hint_strip.size.y, _hud.own_panel.size.y, _tag)
			_clear(
				[
					_hud.command_panel,
					_hud.message,
					_hud.own_panel,
					_hud.target_card,
					_hud.hint_strip
				]
			)
			_targets(_hud.buttons, _hud.command_panel)
			assert_true(
				_hud.hint_strip.get_global_rect().grow(1).encloses(
					_hud.hint_strip.label.get_global_rect()
				),
				_tag
			)
		_picked.clear()
		await RealInput.press(self, _hud.buttons[0])
		assert_eq(_picked, [&"cancel"] as Array[StringName], _tag)


func _device(window: Vector2i, dpi: float, safe: Rect2i) -> void:
	DisplayLayout.set_safe_area_source(func() -> Array: return [safe, window, true])
	await use_size(window)
	for pct: int in [150, 80, 100, 125]:
		UiScale.configure(dpi, pct, Vector2(window))
		UiScale.announce()
		_room = DisplayLayout.control_safe_rect(Vector2(window))
		_tag = str(window, "@", pct)
		await _check()


func test_tablets() -> void:
	await _device(Vector2i(3040, 1904), 2.75, Rect2i(0, 0, 3040, 1904))
	await _device(Vector2i(2360, 1640), 2.0, Rect2i(0, 0, 2360, 1600))
	await _device(Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496))
	await _device(Vector2i(2160, 1440), 2.0, Rect2i(54, 0, 2106, 1392))


func test_phones() -> void:
	await _device(Vector2i(1280, 720), 2.25, Rect2i(0, 0, 1280, 648))
	await _device(Vector2i(2400, 1080), 3.0, Rect2i(0, 0, 2400, 984))
	await _device(Vector2i(2556, 1179), 3.0, Rect2i(177, 0, 2202, 1116))
	await _device(Vector2i(2868, 1320), 3.0, Rect2i(186, 0, 2496, 1257))
	await _device(Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1320))
