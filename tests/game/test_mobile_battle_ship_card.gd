# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 敌船情报纸面不得压顶栏，关闭键随输入源和倍率更新。
extends HdReleaseTest

var _old_mobile: bool
var _old_touch: Callable
var _old_form: int
var _old_safe: Callable
var _ui: GameUi
var _hud: HdBattleHud
var _room: Rect2
var _tag: String
var _closed: int = 0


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
	_hud.ship_card.closed.connect(func() -> void: _closed += 1)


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


func _show(at: Vector2) -> void:
	var state := _state()
	state.menu.held = true
	_hud.show_state(state)
	_hud.hold_row(2)
	_hud.ship_card.show_card(
		at,
		{
			"title": "敌船详情",
			"name": "圣弗朗西斯科·德·阿西斯号",
			"type": "大型西班牙帆船",
			"side": "敌方",
			"role": "提督",
			"admiral": "卡特琳娜·艾兰茨",
			"rows":
			[
				{"label": "耐久", "value": 67, "max": 100},
				{"label": "舵", "value": 9, "max": 48},
				{"label": "帆", "value": 72, "max": 85},
				{"label": "水手", "value": 112, "max": 200}
			]
		}
	)
	await wait_process_frames(4)


func _check() -> void:
	var d := _hud.ship_card
	assert_true(d.open, _tag)
	for panel: Control in [
		_hud.command_panel, _hud.own_panel, _hud.enemy_panel, _hud.message, _hud.hint_strip
	]:
		assert_false(panel.visible, str(_tag, panel.name))
	var paper := d.card.get_global_rect()
	var both := paper.merge(d.title.get_global_rect())
	var inset := _room.size * 0.05
	assert_true(
		Rect2(_room.position + inset, _room.size - 2 * inset).grow(1).encloses(both),
		str(_tag, both)
	)
	assert_false(both.intersects(_hud.top_bar.get_global_rect()), _tag)
	if UiScale.is_tablet():
		assert_false(both.grow(20 * UiScale.device_factor).has_point(_room.get_center()), _tag)
	var button := d.back_button.get_global_rect()
	assert_true(paper.encloses(button), _tag)
	assert_gte(minf(button.size.x, button.size.y), UiScale.target() - 0.01, _tag)
	assert_eq(d.bars.size(), 4)
	for bar: HdProgressBar in d.bars:
		assert_false(button.intersects(bar.get_global_rect()), _tag)
	for node: Node in d.card.find_children("*", "Label", true, false):
		var field := node as Label
		if field.text.is_empty():
			continue
		var info := str(_tag, field.text, field.get_global_rect())
		assert_true(paper.grow(1).encloses(field.get_global_rect()), info)
		assert_false(TextFit.overflows(field), info)
		assert_gte(field.get_theme_font_size(&"font_size"), ceili(12 * UiScale.device_factor), info)
	_hud.hint_strip._input(InputEventJoypadButton.new())
	assert_eq(d.back_button.text, _ui.label(TextRef.ui("battle.ship_card.strip.pad")))
	_hud.hint_strip._input(InputEventScreenTouch.new())
	assert_eq(d.back_button.text, _ui.label(TextRef.ui("battle.ship_card.strip.touch")))


func test_background_tap_and_cancelled_drag() -> void:
	await use_size(Vector2i(2048, 1536))
	UiScale.configure(2.0, 100, Vector2(2048, 1536))
	UiScale.announce()
	await _show(Vector2(250, 600))
	var d := _hud.ship_card
	await RealInput.click(get_tree(), get_viewport(), d.name_label.get_global_rect().get_center())
	assert_true(d.open)
	var at := Vector2(200, 800)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = at
	click.global_position = at
	click.pressed = true
	get_viewport().push_input(click)
	var motion := InputEventMouseMotion.new()
	motion.position = at + Vector2(50, 0)
	motion.global_position = motion.position
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(motion)
	click.pressed = false
	get_viewport().push_input(click)
	assert_eq(_closed, 0)
	await RealInput.click(get_tree(), get_viewport(), at)
	assert_eq(_closed, 1)
	assert_false(d.open)
	assert_true(_hud.command_panel.visible)


func _device(window: Vector2i, dpi: float, safe: Rect2i) -> void:
	DisplayLayout.set_safe_area_source(func() -> Array: return [safe, window, true])
	await use_size(window)
	for pct: int in [150, 80, 100, 125]:
		UiScale.configure(dpi, pct, Vector2(window))
		UiScale.announce()
		_room = DisplayLayout.control_safe_rect(Vector2(window))
		_tag = str(window, "@", pct)
		if not _hud.ship_card.open:
			await _show(_room.get_center())
		else:
			await wait_process_frames(4)
		_check()
	var count := _closed
	await RealInput.press(self, _hud.ship_card.back_button)
	assert_eq(_closed, count + 1, _tag)
	assert_false(_hud.ship_card.open, _tag)
	assert_true(_hud.own_panel.visible, _tag)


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
