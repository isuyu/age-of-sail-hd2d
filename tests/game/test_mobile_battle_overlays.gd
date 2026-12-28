# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 海战子面板只占操作所需空间。触屏可关闭，长列表能触到末项。
extends HdReleaseTest

var _old_mobile: bool
var _old_touch: Callable
var _old_form: int
var _old_safe: Callable
var _ui: GameUi
var _hud: HdBattleHud
var _room: Rect2
var _tag: String
var _picked: Array[int] = []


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
	_hud.fleet_list.picked.connect(func(value: int) -> void: _picked.append(value))
	_hud.items.picked.connect(func(value: int) -> void: _picked.append(value))
	_hud.signals.picked.connect(func(value: int) -> void: _picked.append(value))
	_hud.retreat.answered.connect(func(value: bool) -> void: _picked.append(int(value)))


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


func _target(button: Button, panel: Control) -> void:
	var rect := button.get_global_rect()
	assert_true(panel.get_global_rect().grow(1).encloses(rect), str(_tag, button.name, rect))
	assert_gte(minf(rect.size.x, rect.size.y), UiScale.target() - 0.01, str(_tag, rect))


func _check() -> void:
	var state := _state()
	state.menu.held = true
	_hud.show_state(state)
	await wait_process_frames(3)
	var signals := _hud.signals
	var texts: Array[String] = ["信号", "撤离", "队形", "姿态", "开", "关", "集结", "分散", "攻势", "守势", "对全舰队生效"]
	signals.show_panel(texts, [false, true, false])
	await wait_process_frames(3)
	assert_false(_hud.command_panel.visible)
	assert_false(_hud.own_panel.visible)
	_clear([signals.panel, _hud.message])
	_clear([signals.title, _hud.message])
	for b: Button in signals.buttons:
		_target(b, signals.panel)
	_target(signals.back_button, signals.panel)
	_picked.clear()
	await RealInput.press(self, signals.buttons[3])
	signals.show_toast("已下达信号：分散")
	assert_false(_hud.message.visible)
	assert_gt(signals.toast.position.y, _hud.top_bar.get_rect().end.y)
	await RealInput.press(self, signals.back_button)
	assert_eq(_picked, [1, -1] as Array[int], _tag)
	signals.close()
	signals.toast.hide()
	assert_true(_hud.message.visible)
	assert_true(_hud.own_panel.visible)
	await _check_items()
	await _check_fleets()
	await _check_retreat()
	assert_true(_hud.command_panel.visible)
	assert_true(_hud.enemy_panel.visible)
	assert_true(_hud.own_panel.visible)


func _check_items() -> void:
	var items := _hud.items
	var entries: Array[Dictionary] = []
	for i: int in 14:
		entries.append({"name": "女神的护身符", "count": 99, "enabled": i != 1})
	for count: int in [2, 14]:
		items.show_items("道具", entries.slice(0, count), "灰色：海战中不能用", "返回")
		await wait_process_frames(4)
		assert_true(items.rows[1].disabled)
		_clear([items.panel, _hud.message, _hud.enemy_panel, _hud.own_panel])
		_clear([items.title, _hud.message])
		_target(items.back_button, items.panel)
		_target(items.rows[0], items.scroll)
		assert_false(items.scroll.get_global_rect().intersects(items.note.get_global_rect()))
		assert_false(items.note.get_global_rect().intersects(items.back_button.get_global_rect()))
		if count > 2:
			_picked.clear()
			_swipe(items.scroll, Vector2.UP * 100 * UiScale.device_factor)
			assert_gt(items.scroll.scroll_vertical, 0, _tag)
			assert_true(_picked.is_empty(), _tag)
			var last: Button = items.rows.back()
			last.grab_focus()
			await wait_process_frames(3)
			_target(last, items.scroll)
			_picked.clear()
			await RealInput.press(self, last)
			await RealInput.press(self, items.back_button)
			assert_eq(_picked, [count - 1, -1] as Array[int], _tag)
		items.close()


func _check_fleets() -> void:
	var fleet := _hud.fleet_list
	var entries: Array[Dictionary] = []
	for i: int in 6:
		entries.append({"name": "卡特琳娜·艾兰茨", "count": "10 艘", "side": "友军", "ally": true})
	fleet.current = 0
	fleet.set_prompt("点选舰船查看详情　　关闭")
	fleet.show_list("敌舰队", entries)
	await wait_process_frames(4)
	_clear([fleet.strip, _hud.message])
	_clear([fleet.title, _hud.message])
	_target(fleet.cards[1], fleet._scroll)
	_target(fleet.back_button, fleet.strip)
	_picked.clear()
	await RealInput.press(self, fleet.cards[1])
	assert_eq(fleet.current, 1, _tag)
	assert_true(_picked.is_empty(), _tag)
	await RealInput.press(self, fleet.cards[1])
	_swipe(fleet._scroll, Vector2.LEFT * fleet.cards[0].size.x)
	assert_gt(fleet._scroll.scroll_horizontal, 0, _tag)
	assert_eq(fleet.current, 1, _tag)
	assert_eq(_picked, [1] as Array[int], _tag)
	fleet._select(5)
	fleet._reveal()
	await wait_process_frames(2)
	_target(fleet.cards[5], fleet._scroll)
	for prompt: String in ["十字键选舰队　　Ⓐ 看详情　　Ⓑ 关闭", "点选舰船查看详情　　关闭"]:
		fleet.set_prompt(prompt)
		await wait_process_frames(2)
		_target(fleet.back_button, fleet.strip)
		assert_false(fleet.prompt.get_global_rect().intersects(fleet.back_button.get_global_rect()))
	await RealInput.press(self, fleet.back_button)
	assert_eq(_picked, [1, -1] as Array[int], _tag)
	fleet.close()


func _swipe(list: ScrollContainer, delta: Vector2) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = 1
	touch.pressed = true
	touch.position = list.get_global_rect().get_center()
	var viewport := list.get_viewport()
	viewport.push_input(touch, true)
	var drag := InputEventScreenDrag.new()
	drag.index = touch.index
	drag.position = touch.position + delta
	drag.relative = delta
	viewport.push_input(drag, true)
	touch.pressed = false
	touch.position = drag.position
	viewport.push_input(touch, true)
	assert_eq(_hud._finger, -1)


func _check_retreat() -> void:
	var retreat := _hud.retreat
	var center := _room.get_center()
	_picked.clear()
	for point: Vector2 in [
		center, Vector2(_room.position.x + 55, center.y), Vector2(_room.end.x - 55, center.y)
	]:
		var ship := Rect2(point - Vector2(40, 60), Vector2(80, 100))
		retreat.ask(
			point,
			ship,
			[],
			_hud.rects() + _hud.focus_keepouts(),
			Vector2.LEFT,
			"不攻击，结束行动？",
			"是",
			"否"
		)
		await wait_process_frames(3)
		_clear([retreat.bubble, _hud.message, _hud.own_panel, _hud.enemy_panel])
		_target(retreat.yes_button, retreat.bubble)
		_target(retreat.no_button, retreat.bubble)
		assert_false(retreat.bubble.get_global_rect().intersects(ship), _tag)
		await RealInput.press(self, retreat.no_button)
	assert_eq(_picked, [0, 0, 0] as Array[int], _tag)
	retreat.show_banner("2号舰 撤出战场", "点击跳过")
	await wait_process_frames(2)
	_clear([retreat.banner, _hud.message, _hud.own_panel, _hud.enemy_panel])
	retreat.hide_banner()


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
