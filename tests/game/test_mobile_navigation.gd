# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 海陆入口在同一落点，停船独立；海战命令、舰况与战报互不截获触摸。
extends HdReleaseTest

const SCREENS: Array[Array] = [
	[3040, 1904, 2.75, Rect2i(0, 0, 3040, 1904)],
	[2360, 1640, 2.0, Rect2i(0, 0, 2360, 1600)],
	[2048, 1536, 2.0, Rect2i(0, 0, 2048, 1496)],
	[2160, 1440, 2.0, Rect2i(54, 0, 2106, 1392)],
	[1280, 720, 2.25, Rect2i(0, 0, 1280, 648)],
	[2400, 1080, 3.0, Rect2i(0, 0, 2400, 984)],
	[2556, 1179, 3.0, Rect2i(177, 0, 2202, 1116)],
	[2868, 1320, 3.0, Rect2i(186, 0, 2496, 1257)],
	[3088, 1440, 3.75, Rect2i(100, 0, 2988, 1320)]
]

var _saved: Array
var _hud: GameHud
var _battle: HdBattleHud
var _actions: Array[StringName] = []
var _tag: String


func before_each() -> void:
	_saved = [
		UiScale.mobile_layout,
		UiScale.form_override,
		UiScale.touch_probe,
		DisplayLayout._safe_area_source,
		HdMenuLayout.port_title
	]
	await super.before_each()
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return true
	var art := ArtResolver.new()
	var ui := GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	_hud = GameHud.new()
	add_child_autofree(_hud)
	_hud.set_skin(Theme.new(), art)
	_hud.set_labels(["情报", "人事", "舰队", "指令", "随身物", "系统"], true, "菜单")
	_hud._label = ui.label
	_hud.set_device(&"touch")
	_hud.sidebar_requested.connect(func(key: StringName) -> void: _actions.append(key))
	_battle = HdBattleHud.new()
	add_child_autofree(_battle)
	_battle.setup(art, Theme.new(), ui.label, 5)
	_battle.command.connect(func(key: StringName, _value: int) -> void: _actions.append(key))
	_actions.clear()


func after_each() -> void:
	UiScale.mobile_layout = _saved[0]
	UiScale.form_override = _saved[1]
	UiScale.touch_probe = _saved[2]
	var source: Callable = _saved[3]
	DisplayLayout.set_safe_area_source(source)
	HdMenuLayout.port_title = _saved[4]
	await super.after_each()


func _command_state() -> BattleHudState:
	var result := BattleHudState.new()
	result.own = CombatHudUnit.new()
	result.own.display_name = "圣玛丽亚号"
	result.enemy = CombatHudUnit.new()
	result.enemy.display_name = "黑鹰号"
	result.message = "炮击命中，敌舰耐久 -12"
	result.menu = CombatHudMenu.new()
	result.menu.id = &"combat.command"
	for key: StringName in CommandRules.ACTIONS:
		result.menu.options.append(CombatHudOption.make("指令", key, result.menu.options.size()))
	return result


func _target(button: Button, room: Rect2, avoid: Array[Rect2], icon: bool = false) -> void:
	var rect := button.get_global_rect()
	assert_true(button.is_visible_in_tree(), _tag)
	assert_true(room.grow(1).encloses(rect), str(_tag, room, rect))
	assert_gte(rect.size.y, ceilf(48 * UiScale.device_factor), str(_tag, rect))
	var compact_command := UiScale.is_compact() and button.get_parent() == _battle.command_list
	assert_gte(
		rect.size.x, rect.size.y * (1.0 if icon or compact_command else 2.2) - 0.01, str(_tag, rect)
	)
	for other: Rect2 in avoid:
		assert_false(other.intersects(rect), str(_tag, rect, other))
	avoid.append(rect)


func _navigation(room: Rect2) -> void:
	_hud.set_phase(GameFlow.Phase.PORT)
	var anchor := _hud.city_menu.button.get_global_rect()
	var city_skin := _hud.city_menu.button.get_theme_stylebox(&"normal") as StyleBoxTexture
	_target(_hud.city_menu.button, room, [], true)
	assert_gt(anchor.get_center().x, room.get_center().x, _tag)
	assert_gt(anchor.get_center().y, room.get_center().y, _tag)
	_hud.set_phase(GameFlow.Phase.SEA)
	var entry := _hud.sea_menu.button
	var sea_skin := entry.get_theme_stylebox(&"normal") as StyleBoxTexture
	assert_eq(entry.get_global_rect(), anchor, _tag)
	assert_not_null(city_skin)
	assert_not_null(sea_skin)
	if city_skin != null and sea_skin != null:
		assert_same(city_skin.texture, sea_skin.texture, _tag)
	assert_false(_hud.sea_menu.arrow.visible)
	_hud.set_sea_open(true)
	assert_ne(entry.get_theme_stylebox(&"normal"), sea_skin, _tag)
	var avoid: Array[Rect2] = [
		anchor, _hud.top_bar.get_global_rect(), _hud.fleet_bar.get_global_rect()
	]
	for i: int in _hud.action_count():
		_target(_hud.command_buttons[i], room, avoid)
	_target(_hud.anchor_button, room, avoid)
	_hud.set_sea_open(false)
	assert_same(entry.get_theme_stylebox(&"normal"), sea_skin)
	_hud.set_phase(-1)


func _commands(room: Rect2) -> void:
	_battle.show_state(_command_state())
	await wait_process_frames(3)
	assert_true(_battle.command_list is GridContainer, _tag)
	assert_eq(_battle.buttons.size(), 8, _tag)
	var panel := _battle.command_panel.get_global_rect()
	assert_almost_eq(panel.end.x, room.end.x, 1.0, _tag)
	if UiScale.is_tablet():
		assert_almost_eq(panel.end.y, room.end.y, 1.0, _tag)
	else:
		assert_eq((_battle.command_list as GridContainer).columns, 4, _tag)
		assert_lte(
			panel.size.x, DisplayLayout.control_safe_rect(Vector2(screen)).size.x * 0.5, _tag
		)
		assert_lt(panel.end.y, _battle.enemy_panel.get_global_rect().position.y, _tag)
		assert_almost_eq(_battle.enemy_panel.get_global_rect().end.y, room.end.y, 1.0, _tag)
	for obstacle: Control in [_battle.own_panel, _battle.enemy_panel, _battle.message]:
		assert_false(panel.intersects(obstacle.get_global_rect()), str(_tag, panel, obstacle.name))
	var used: Array[Rect2] = []
	for button: Button in _battle.buttons:
		_target(button, panel, used)
	_battle.show_state(null)


func test_nine_mobile_layouts() -> void:
	for config: Array in SCREENS:
		var width: int = config[0]
		var height: int = config[1]
		var device: float = config[2]
		var pixels := Vector2i(width, height)
		var safe: Rect2i = config[3]
		DisplayLayout.set_safe_area_source(func() -> Array: return [safe, pixels, true])
		await use_size(pixels)
		for percent: int in [80, 100, 125, 150]:
			_tag = str(pixels, " @", percent)
			UiScale.configure(device, percent, Vector2(pixels))
			UiScale.announce()
			var area := DisplayLayout.control_safe_rect(Vector2(pixels))
			var pad := (area.size * 0.055).ceil()
			var room := Rect2(area.position + pad, area.size - pad * 2)
			# 铜锚和海上命令格的右下边距跟随顶栏，海战面板仍保留原来的四边留白。
			var inset := (GameHud.TOP_BAR.position * (UiScale.factor / 1.5)).ceil()
			_navigation(Rect2(area.position + pad, area.size - pad - inset))
			await _commands(room)


func test_desktop_eight_commands_keep_original_column_and_ship_positions() -> void:
	UiScale.mobile_layout = false
	UiScale.touch_probe = func() -> bool: return false
	DisplayLayout.reset_safe_area_source()
	await use_size(Vector2i(1920, 1080))
	var desktop := HdBattleHud.new()
	add_child_autofree(desktop)
	var skin := Theme.new()
	UiSkin.apply(skin, _battle.art)
	desktop.setup(_battle.art, skin, _battle.labeler, 5)
	desktop.show_state(_command_state())
	await wait_process_frames(2)
	# 与桌面定稿对照，齿轮下方起排，八项行距 68，两舰栏仍分居下方两角。
	assert_true(desktop.command_list is VBoxContainer)
	assert_eq(desktop.buttons.size(), 8)
	assert_eq(desktop.command_panel.get_rect(), Rect2(1662, 112, 250, 652))
	assert_eq(desktop.own_panel.position, Vector2(16, 784))
	assert_eq(desktop.enemy_panel.position, Vector2(1392, 784))
	for i: int in range(1, desktop.buttons.size()):
		assert_eq(desktop.buttons[i].position - desktop.buttons[i - 1].position, Vector2(0, 68))
	# 旧 HUD 仍在树上时切到移动版式，重排不能把 VBox 当作网格或上移敌舰。
	UiScale.mobile_layout = true
	desktop.refresh()
	await wait_process_frames(2)
	assert_true(desktop.command_list is VBoxContainer)
	assert_eq(desktop.enemy_panel.get_rect().end.y, desktop.own_panel.get_rect().end.y)
	assert_lt(desktop.command_panel.position.y, desktop.enemy_panel.position.y)


func test_mobile_grid_returns_to_one_column_in_desktop_layout() -> void:
	await use_size(Vector2i(1920, 1080))
	_battle.show_state(_command_state())
	await wait_process_frames(2)
	var grid := _battle.command_list as GridContainer
	assert_not_null(grid)
	if grid == null:
		return
	assert_gt(grid.columns, 1)
	UiScale.mobile_layout = false
	_battle.refresh()
	await wait_process_frames(2)
	assert_eq(grid.columns, 1)
	assert_eq(_battle.command_panel.get_rect(), Rect2(1662, 112, 250, 652))
	assert_eq(_battle.enemy_panel.position, Vector2(1392, 784))


func test_anchor_and_stop_have_separate_actions() -> void:
	await use_size(Vector2i(2048, 1536))
	UiScale.configure(2.0, 100, Vector2(screen))
	_hud.set_phase(GameFlow.Phase.PORT)
	await RealInput.press(self, _hud.city_menu.button)
	assert_true(_hud.city_menu.open)
	_hud.set_phase(GameFlow.Phase.SEA)
	await RealInput.press(self, _hud.sea_menu.button)
	assert_true(_hud.sea_menu.open)
	assert_true(_actions.is_empty())
	await RealInput.press(self, _hud.anchor_button)
	assert_eq(_actions, [&"stop"] as Array[StringName])
	assert_false(_hud.sea_menu.open)


## 海战确认与完成沿用黄铜面，取消与返回沿用象牙面。聚焦时两者共用焦点环。
func _check_battle_pair(primary: Button, secondary: Button) -> void:
	for button: Button in [primary, secondary]:
		assert_eq(button.get_theme_color(&"font_color"), ParchmentSkin.BODY_INK)
		assert_true(button.get_theme_stylebox(&"focus") is HdSurface)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		var brass := primary.get_theme_stylebox(state) as HdSurface
		var ivory := secondary.get_theme_stylebox(state) as HdSurface
		assert_not_null(brass, str(state))
		assert_not_null(ivory, str(state))
		if brass == null or ivory == null:
			continue
		var key := "pressed" if state == &"hover_pressed" else String(state)
		assert_same(brass.grain.texture, ParchmentSkin.box(_battle.art, "primary." + key).texture)
		assert_same(ivory.grain.texture, ParchmentSkin.box(_battle.art, "field").texture)
		assert_ne(brass.body.bg_color, ivory.body.bg_color, str(state))


func test_battle_actions_keep_semantic_colours_and_results() -> void:
	await use_size(Vector2i(2048, 1536))
	UiScale.configure(2.0, 100, Vector2(screen))
	_hud.set_phase(-1)
	var state := _command_state()
	state.menu.id = &"combat.move"
	state.menu.options = [
		CombatHudOption.make("确定", &"commit", 0), CombatHudOption.make("取消", &"leave", 0)
	]
	_battle.show_state(state)
	await wait_process_frames(3)
	_check_battle_pair(_battle.buttons[0], _battle.buttons[1])
	await RealInput.press(self, _battle.buttons[1])
	assert_eq(_actions, [&"leave"] as Array[StringName])
	_battle.show_state(_command_state())
	await wait_process_frames(3)
	var position := _battle.command_panel.position
	var orders := _battle.orders
	orders.set_done_text("完成", "返回")
	orders.show_orders("命令", [PackedStringArray(["对象", "旗舰"])])
	await wait_process_frames(3)
	assert_false(_battle.command_panel.visible)
	_check_battle_pair(orders.done_button, orders.back_button)
	orders.close()
	assert_true(_battle.command_panel.visible)
	assert_eq(_battle.command_panel.position, position)
