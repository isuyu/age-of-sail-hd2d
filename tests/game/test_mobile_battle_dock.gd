# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 主菜单作答后 Hd2dBattleView 会清空 _hud_menu，再经选船或道具流程回推 HUD。
extends HdReleaseTest

const TABLETS: Array[Array] = [
	[Vector2i(3040, 1904), 2.75, Rect2i(0, 0, 3040, 1904)],
	[Vector2i(2360, 1640), 2.0, Rect2i(0, 0, 2360, 1600)],
	[Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496)],
	[Vector2i(2160, 1440), 2.0, Rect2i(54, 0, 2106, 1392)],
	[Vector2i(1600, 1200), 2.0, Rect2i(32, 24, 1536, 1136)],
]

var _saved: Array
var _hud: HdBattleHud
var _state: BattleHudState
var _main: CombatHudMenu
var _dock: Rect2
var _enemy: Rect2
var _tag: String


func before_each() -> void:
	_saved = [
		UiScale.mobile_layout,
		UiScale.form_override,
		UiScale.touch_probe,
		DisplayLayout._safe_area_source,
		HdKeyHints.last_device
	]
	await super.before_each()
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return true
	_state = BattleHudState.new()
	_state.own = CombatHudUnit.new()
	_state.enemy = CombatHudUnit.new()
	_state.enemy.display_name = "黑鹰号"
	_state.message = "炮击命中，敌舰耐久 -12"
	_main = CombatHudMenu.new()
	_main.id = &"combat.command"
	var names: Array[String] = ["移动", "攻击", "情报", "信号", "命令", "待机", "道具", "撤退"]
	for i: int in CommandRules.ACTIONS.size():
		_main.options.append(CombatHudOption.make(names[i], CommandRules.ACTIONS[i], i))


func after_each() -> void:
	UiScale.mobile_layout = _saved[0]
	UiScale.form_override = _saved[1]
	UiScale.touch_probe = _saved[2]
	var source: Callable = _saved[3]
	DisplayLayout.set_safe_area_source(source)
	HdKeyHints.last_device = _saved[4]
	await super.after_each()


func _mount() -> void:
	var ui := GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	_hud = HdBattleHud.new()
	add_child_autofree(_hud)
	var art := ArtResolver.new()
	var skin := Theme.new()
	UiSkin.apply(skin, art)
	_hud.setup(art, skin, ui.label, 5)
	_hud.orders.set_done_text("完成", "返回")


func _push(menu: CombatHudMenu) -> void:
	_state.menu = menu
	_hud.show_state(_state)


func _baseline() -> void:
	_push(_main)
	await wait_process_frames(3)
	_dock = _hud.command_panel.get_global_rect()
	_enemy = _hud.enemy_panel.get_global_rect()
	var safe := DisplayLayout.control_safe_rect(Vector2(screen))
	var corner := safe.end - (safe.size * 0.055).ceil()
	assert_true(_dock.end.is_equal_approx(corner), str(_tag, _dock))
	assert_lte(_enemy.end.y, _dock.position.y - ceilf(16 * UiScale.factor / 1.5) + 0.01, _tag)
	assert_gte(_enemy.position.y, safe.position.y + PreferenceGear.bottom(), _tag)
	assert_false(_enemy.intersects(_hud.message.get_global_rect()), _tag)


func _stationary() -> void:
	assert_true(_hud.enemy_panel.is_visible_in_tree(), _tag)
	assert_true(
		_hud.enemy_panel.get_global_rect().is_equal_approx(_enemy),
		str(_tag, _enemy, _hud.enemy_panel.get_global_rect())
	)


func _check_panel(panel: Control, title: Label) -> void:
	_stationary()
	assert_false(_hud.command_panel.visible, _tag)
	assert_true(panel.is_visible_in_tree() and title.is_visible_in_tree(), _tag)
	var box := panel.get_global_rect().merge(title.get_global_rect())
	assert_true(_dock.grow(0.01).encloses(box), str(_tag, box, _dock))
	assert_true(box.end.is_equal_approx(_dock.end), str(_tag, box, _dock))
	assert_almost_eq(box.position.x, _dock.position.x, 0.01, _tag)
	for obstacle: Control in [_hud.message, _hud.own_panel, _hud.enemy_panel]:
		assert_false(box.intersects(obstacle.get_global_rect()), _tag)


func _open_orders() -> void:
	_hud.orders.show_orders(
		"命令·2号舰",
		[
			PackedStringArray(["策略", "攻击"]),
			PackedStringArray(["战术", "炮击"]),
			PackedStringArray(["对象", "锁定 10号舰"])
		]
	)
	_hud.orders.waiting = true


func _open_items(count: int) -> void:
	var entries: Array[Dictionary] = []
	for i: int in count:
		entries.append({"name": "女神的护身符", "count": 99, "enabled": i != 1})
	_hud.items.show_items("道具", entries, "灰色：海战中不能用" if count > 1 else "", "返回")


func _returned() -> void:
	_stationary()
	_push(_main)
	await wait_process_frames(2)
	_stationary()
	assert_true(_hud.command_panel.visible, _tag)
	assert_true(_hud.command_panel.get_global_rect().is_equal_approx(_dock), _tag)


func _check_chart(panel: PanelContainer) -> void:
	var skin := panel.get_theme_stylebox(&"panel") as HdBattleSkin
	assert_not_null(skin, str(panel.name))
	if skin != null:
		assert_not_null(skin.wood, "甲板木托盘")
		assert_not_null(skin.chart, "做旧海图纸")


func _check_mark(button: Button) -> void:
	var idle := button.get_theme_stylebox(&"normal") as StyleBoxTexture
	var focus := button.get_theme_stylebox(&"focus") as StyleBoxFlat
	var down := button.get_theme_stylebox(&"pressed") as StyleBoxFlat
	assert_not_null(idle)
	assert_not_null(focus)
	assert_not_null(down)
	if idle == null or focus == null or down == null:
		return
	assert_lt(idle.modulate_color.a, 0.6, "细框透出纸纹")
	assert_gt(focus.border_width_left, focus.border_width_bottom, "侧线标明焦点")
	assert_lt(focus.bg_color.a, 0.15, "焦点不铺满整块色底")
	assert_gt(down.bg_color.a, focus.bg_color.a, "按下时加深")
	assert_eq(idle.get_minimum_size(), focus.get_minimum_size(), "移焦不挪字")
	assert_eq(idle.get_minimum_size(), down.get_minimum_size(), "按压不改变留白")


func test_battle_chart_and_ink_across_pages() -> void:
	DisplayLayout.reset_safe_area_source()
	await use_size(Vector2i(3040, 1904))
	UiScale.configure(2.75, 100, Vector2(screen))
	_mount()
	await _baseline()
	for panel: PanelContainer in [
		_hud.command_panel,
		_hud.own_panel,
		_hud.enemy_panel,
		_hud.target_card,
		_hud.retreat.bubble,
		_hud.retreat.banner
	]:
		_check_chart(panel)
	assert_true(_hud.top_bar.parchment)
	_check_mark(_hud.buttons[0])
	assert_eq(_hud.buttons[0].get_theme_color(&"font_color"), ParchmentSkin.INK)
	assert_eq(_hud.buttons[0].get_theme_color(&"font_focus_color"), HdBattleSkin.SEAL)
	var strip := _hud.message.get_theme_stylebox(&"normal") as StyleBoxFlat
	assert_not_null(strip)
	if strip != null:
		assert_lt(strip.bg_color.a, 1.0)
		assert_gt(strip.bg_color.r, strip.bg_color.b)
		assert_eq(strip.border_color, HdBattleSkin.BRASS)
	assert_eq(_hud.message.get_theme_color(&"font_color"), UiSkinHd.CREAM)
	var receipt := _hud.signals.toast
	assert_true(receipt.get_theme_stylebox(&"normal") is HdSurface)
	assert_eq(receipt.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(receipt.get_theme_color(&"font_color"), UiSkinHd.CREAM)
	var own := _hud.own_panel.bars
	var enemy := _hud.enemy_panel.bars
	assert_eq(own[0]._fill.modulate_color, HdBattleSkin.GLAZE["green"])
	assert_eq(own[1]._fill.modulate_color, HdBattleSkin.GLAZE["gold"])
	assert_eq(enemy[0]._fill.modulate_color, HdBattleSkin.GLAZE["red"])
	assert_eq(own[0]._track.modulate_color, Color.WHITE, "槽底未染色")
	_push(null)
	_open_orders()
	await wait_process_frames(2)
	_check_chart(_hud.orders.panel)
	_check_mark(_hud.orders.rows[0])
	_hud.orders.close()
	_open_items(2)
	await wait_process_frames(2)
	_check_chart(_hud.items.panel)
	_check_mark(_hud.items.rows[0])
	var off := _hud.items.rows[1].get_child(0).get_child(1) as Label
	assert_eq(off.get_theme_color(&"font_color"), HdBattleSkin.FADED)
	_hud.items.close()
	await _returned()


## 只改局部倍率，不重新 set_art，覆盖选船避让缩卡及相同倍率反复推送。
func test_battle_skin_follows_local_scale_without_rebuilding_cards() -> void:
	DisplayLayout.reset_safe_area_source()
	await use_size(Vector2i(2048, 1536))
	UiScale.configure(2.0, 100, Vector2(screen))
	_mount()
	var unit := _hud.own_panel
	var target := _hud.target_card
	var strip := _hud.hint_strip
	var unit_box := unit.get_theme_stylebox(&"panel") as HdBattleSkin
	var target_box := target.get_theme_stylebox(&"panel") as HdBattleSkin
	var mark := target.action_row.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_not_null(unit_box)
	assert_not_null(target_box)
	assert_not_null(mark)
	if unit_box == null or target_box == null or mark == null:
		return
	for k: float in [0.5, 2.0, 0.5]:
		unit.fit(k)
		target.fit(k)
		assert_same(unit.get_theme_stylebox(&"panel"), unit_box)
		assert_same(target.get_theme_stylebox(&"panel"), target_box)
		assert_same(target.action_row.get_theme_stylebox(&"panel"), mark)
		for box: HdBattleSkin in [unit_box, target_box]:
			assert_almost_eq(box.wood.scale, 0.20 * k, 0.001)
			assert_almost_eq(box.chart.scale, 0.38 * k, 0.001)
		assert_eq(unit_box.content_margin_left, ceilf(16 * k))
		assert_eq(target_box.content_margin_bottom, 22.0 * k)
		assert_eq(mark.border_width_left, maxi(2, roundi(5 * k)))
		assert_eq(mark.content_margin_right, 40.0 * k)
		strip.fit_between(400, 1600, 1200, k)
		var report := strip.get_theme_stylebox(&"panel") as StyleBoxFlat
		assert_not_null(report)
		if report == null:
			return
		assert_eq(report.border_width_top, maxi(1, roundi(1.5 * k)))
		assert_eq(report.content_margin_left, ceilf(6 * UiScale.device_factor))
		strip.fit_between(400, 1600, 1200, k)
		assert_same(strip.get_theme_stylebox(&"panel"), report)
	strip.fit(Rect2(0, 0, 2048, 1536), 2.0)
	var desktop := strip.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_not_null(desktop)
	if desktop != null:
		assert_eq(desktop.border_width_top, 3)
		assert_eq(desktop.content_margin_left, 0.0)


func test_signal_choice_distinct_from_keyboard_focus() -> void:
	DisplayLayout.reset_safe_area_source()
	await use_size(Vector2i(2048, 1536))
	UiScale.configure(2.0, 100, Vector2(screen))
	_mount()
	_push(_main)
	var signals := _hud.signals
	var texts: Array[String] = ["信号", "撤离", "队形", "姿态", "开", "关", "集结", "分散", "攻势", "守势", "对全舰队生效"]
	signals.show_panel(texts, [false, true, false])
	await wait_process_frames(3)
	_check_chart(signals.panel)
	signals.buttons[0].grab_focus()
	_check_mark(signals.buttons[0])
	var selected := signals.buttons[1].get_theme_stylebox(&"normal") as StyleBoxFlat
	assert_not_null(selected)
	if selected != null:
		assert_gt(selected.border_width_bottom, selected.border_width_left, "当前信号保留朱墨底线")
	assert_false(signals.state[0])
	signals.close()


## 同一对按钮在平板停靠、手机侧排与桌面竖排都要保留材质、文字和焦点层次。
func _check_order_actions() -> void:
	var orders := _hud.orders
	for button: Button in [orders.done_button, orders.back_button]:
		var done := button == orders.done_button
		var ink := ParchmentSkin.BODY_INK
		for key: StringName in [
			&"font_color",
			&"font_focus_color",
			&"font_hover_color",
			&"font_pressed_color",
			&"font_hover_pressed_color"
		]:
			assert_eq(button.get_theme_color(key), ink, str(_tag, key))
		var role := &"compact" if UiScale.mobile_layout else (&"primary" if done else &"secondary")
		assert_eq(
			UiGeometry.violations(button, role, DisplayLayout.control_safe_rect(Vector2(screen))),
			PackedStringArray(),
			_tag
		)
		for pair: Array in ParchmentSkin.STATES:
			var state: StringName = pair[0]
			var box := button.get_theme_stylebox(state) as HdSurface
			assert_not_null(box, str(_tag, state))
			if box == null:
				continue
			if state == &"focus":
				assert_false(box.body.draw_center, "焦点不盖住切图")
				assert_not_null(box.inner)
			else:
				assert_eq(box.baked_edge, done, _tag)
				assert_not_null(box.grain, str(_tag, state))
				assert_true(box.body.draw_center, _tag)


func _check_pages() -> void:
	_push(null)
	_stationary()
	_open_orders()
	_push(null)
	await wait_process_frames(3)
	var orders := _hud.orders
	_check_panel(orders.panel, orders.title)
	_check_order_actions()
	assert_false(orders.title.get_global_rect().intersects(orders.rows[0].get_global_rect()), _tag)
	assert_almost_eq(orders.done_button.position.y, orders.back_button.position.y, 0.01, _tag)
	for button: Button in [orders.done_button, orders.back_button]:
		var rect := button.get_global_rect()
		assert_gte(rect.size.y, ceilf(48 * UiScale.device_factor), _tag)
		assert_gte(rect.size.x, 2.2 * rect.size.y - 0.01, _tag)
		assert_true(orders.panel.get_global_rect().grow(0.01).encloses(rect), _tag)
	orders.close()
	await _returned()
	_push(null)
	var items := _hud.items
	for count: int in [14, 1]:
		_open_items(count)
		_push(null)
		await wait_process_frames(3)
		_check_panel(items.panel, items.title)
		assert_false(items.title.get_global_rect().intersects(items.scroll.get_global_rect()), _tag)
		assert_true(
			items.scroll.get_global_rect().grow(1).encloses(items.rows[0].get_global_rect()), _tag
		)
		assert_eq(items.scroll.get_v_scroll_bar().visible, count > 1, _tag)
	items.close()
	await _returned()


func test_tablet_command_pages_hold_ship_and_corner() -> void:
	_mount()
	for device: Array in TABLETS:
		var pixels: Vector2i = device[0]
		var dpi: float = device[1]
		var safe: Rect2i = device[2]
		DisplayLayout.set_safe_area_source(func() -> Array: return [safe, pixels, true])
		await use_size(pixels)
		for percent: int in [150, 80, 100, 125]:
			_tag = str(pixels, "@", percent)
			UiScale.configure(dpi, percent, Vector2(pixels))
			UiScale.announce()
			await _baseline()
			await _check_pages()


func test_command_choices_and_return_with_menu_cleared() -> void:
	DisplayLayout.reset_safe_area_source()
	await use_size(Vector2i(3040, 1904))
	UiScale.configure(2.75, 100, Vector2(screen))
	_mount()
	var actions: Array[StringName] = []
	var answers: Array[int] = []
	_hud.command.connect(func(action: StringName, _value: int) -> void: actions.append(action))
	_hud.orders.picked.connect(func(value: int) -> void: answers.append(value))
	_hud.items.picked.connect(func(value: int) -> void: answers.append(value))
	await _baseline()
	await RealInput.press(self, _hud.buttons[4])
	for pair: Array in [[&"combat.move", 4], [&"combat.turn", 3], [&"combat.pick", 2]]:
		var menu := CombatHudMenu.new()
		menu.id = pair[0]
		var count: int = pair[1]
		for i: int in count:
			menu.options.append(CombatHudOption.make("选择", &"pick", i))
		_push(menu)
		await wait_process_frames(2)
		_stationary()
		assert_true(_hud.command_panel.get_global_rect().end.is_equal_approx(_dock.end))
	_push(null)
	_open_orders()
	await RealInput.press(self, _hud.orders.back_button)
	_hud.orders.close()
	await _returned()
	await RealInput.press(self, _hud.buttons[6])
	_push(null)
	_open_items(12)
	await RealInput.press(self, _hud.items.back_button)
	_hud.items.close()
	await _returned()
	assert_eq(actions, [&"orders", &"item"] as Array[StringName])
	assert_eq(answers, [HdBattleOrders.BACK, HdBattleItems.BACK] as Array[int])


func test_open_orders_reflow_on_compact_and_restore_tablet_dock() -> void:
	DisplayLayout.reset_safe_area_source()
	await use_size(Vector2i(2048, 1536))
	UiScale.configure(2.0, 100, Vector2(screen))
	_mount()
	await _baseline()
	_push(null)
	_open_orders()
	await use_size(Vector2i(1280, 720))
	UiScale.configure(2.25, 150, Vector2(screen))
	UiScale.announce()
	await wait_process_frames(3)
	assert_false(_hud.enemy_panel.visible)
	var safe := DisplayLayout.control_safe_rect(Vector2(screen))
	var box := _hud.orders.panel.get_global_rect().merge(_hud.orders.title.get_global_rect())
	assert_true(safe.encloses(box), str(safe, box))
	assert_false(box.intersects(_hud.own_panel.get_global_rect()))
	var report := _hud.message.get_global_rect()
	assert_true(_hud.message.is_visible_in_tree())
	assert_true(safe.encloses(report), str(safe, report))
	assert_false(box.intersects(report), str(box, report))
	assert_lte(report.end.y + 8.0, box.position.y, str(box, report))
	assert_almost_eq(report.get_center().x, safe.get_center().x, 0.01)
	assert_false(TextFit.overflows(_hud.message))
	for button: Button in _hud.orders.rows + [_hud.orders.done_button, _hud.orders.back_button]:
		assert_gte(button.size.y, ceilf(48 * UiScale.device_factor))
		assert_true(box.grow(0.01).encloses(button.get_global_rect()))
	_hud.orders.close()
	assert_almost_eq(_hud.message.get_rect().get_center().x, safe.get_center().x, 0.01)
	assert_almost_eq(_hud.message.size.x, safe.size.x * 0.56, 0.01)
	_open_orders()
	await wait_process_frames(2)
	assert_true(_hud.message.get_global_rect().is_equal_approx(report))
	await use_size(Vector2i(2048, 1536))
	UiScale.configure(2.0, 100, Vector2(screen))
	UiScale.announce()
	await wait_process_frames(3)
	_check_panel(_hud.orders.panel, _hud.orders.title)
	_hud.orders.close()
	await _returned()


func test_desktop_keeps_original_right_column() -> void:
	UiScale.mobile_layout = false
	UiScale.touch_probe = func() -> bool: return false
	DisplayLayout.reset_safe_area_source()
	await use_size(Vector2i(1920, 1080))
	_mount()
	_push(_main)
	_enemy = _hud.enemy_panel.get_global_rect()
	assert_eq(_enemy.position, Vector2(1392, 784))
	_push(null)
	for panel: Control in [_hud.orders.panel, _hud.items.panel]:
		if panel == _hud.orders.panel:
			_open_orders()
			_check_order_actions()
		else:
			_hud.orders.close()
			_open_items(2)
		assert_eq(panel.position.x, 1564.0)
		assert_almost_eq(panel.position.y, 112.0 + 46.0 * 0.3, 0.01)
		assert_lte(panel.get_rect().end.y, _enemy.position.y - HdBattleHud.GAP + 0.01)
	_stationary()


func test_desktop_order_focus_moves_without_executing() -> void:
	UiScale.mobile_layout = false
	UiScale.touch_probe = func() -> bool: return false
	DisplayLayout.reset_safe_area_source()
	await use_size(Vector2i(1920, 1080))
	_mount()
	_push(null)
	var orders := _hud.orders
	var answers: Array[int] = []
	orders.picked.connect(func(value: int) -> void: answers.append(value))
	_open_orders()
	await wait_process_frames(3)
	var done := orders.done_button.get_global_rect()
	var back := orders.back_button.get_global_rect()
	await RealInput.move(get_tree(), get_viewport(), back.get_center())
	await RealInput.move(get_tree(), get_viewport(), done.get_center())
	assert_true(orders.done_button.has_focus())
	await BattleInput.key(self, KEY_DOWN)
	assert_true(orders.back_button.has_focus())
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = JOY_BUTTON_DPAD_UP
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame
	assert_true(orders.done_button.has_focus())
	assert_true(answers.is_empty())
	assert_eq(orders.done_button.get_global_rect(), done)
	assert_eq(orders.back_button.get_global_rect(), back)
	await BattleInput.key(self, KEY_ENTER)
	assert_eq(answers, [HdBattleOrders.DONE] as Array[int])


func _phone_page(panel: Control, title: Label, safe: Rect2) -> void:
	var box := panel.get_global_rect().merge(title.get_global_rect())
	assert_true(panel.is_visible_in_tree() and title.is_visible_in_tree(), _tag)
	assert_false(_hud.command_panel.visible, _tag)
	assert_true(safe.encloses(box), str(_tag, box))
	assert_lte(box.size.x, safe.size.x * 0.4, str(_tag, box))
	assert_lte(box.size.y, safe.size.y * 0.7, str(_tag, box))
	assert_almost_eq(box.end.x, _dock.end.x, 0.01, _tag)
	assert_almost_eq(box.end.y, safe.end.y - ceilf(safe.size.y * 0.07), 0.01, _tag)
	assert_gte(box.position.y, _hud.message.get_global_rect().end.y + 8, _tag)
	assert_gte(box.position.y, PreferenceGear.bottom() + 8, _tag)
	assert_false(box.intersects(_hud.own_panel.get_global_rect()), _tag)


func test_phone_grid_and_pages_keep_the_battlefield_clear() -> void:
	var pixels := Vector2i(1280, 720)
	var area := Rect2i(0, 0, 1280, 648)
	DisplayLayout.set_safe_area_source(func() -> Array: return [area, pixels, true])
	await use_size(pixels)
	_mount()
	var actions: Array[StringName] = []
	var answers: Array[int] = []
	_hud.command.connect(func(action: StringName, _value: int) -> void: actions.append(action))
	_hud.orders.picked.connect(func(value: int) -> void: answers.append(value))
	_hud.items.picked.connect(func(value: int) -> void: answers.append(value))
	for percent: int in [100, 150, 80, 125]:
		_tag = str("1280@", percent)
		UiScale.configure(2.25, percent, Vector2(pixels))
		UiScale.announce()
		_push(_main)
		await wait_process_frames(3)
		_dock = _hud.command_panel.get_global_rect()
		_enemy = _hud.enemy_panel.get_global_rect()
		var safe := Rect2(area)
		assert_eq((_hud.command_list as GridContainer).columns, 4, _tag)
		assert_lte(_dock.size.x, safe.size.x * 0.5, str(_tag, _dock))
		assert_lte(_dock.size.y, safe.size.y * 0.4, str(_tag, _dock))
		assert_gt(_dock.position.x, safe.get_center().x, _tag)
		assert_lt(_dock.end.y, _enemy.position.y, _tag)
		assert_almost_eq(_enemy.end.y, _hud.own_panel.get_global_rect().end.y, 0.01, _tag)
		assert_true(_hud.own_panel.visible and _hud.enemy_panel.visible, _tag)
		for button: Button in _hud.buttons:
			var skin := button.get_theme_stylebox(&"normal") as StyleBoxTexture
			assert_not_null(skin)
			if skin != null:
				assert_lt(skin.get_expand_margin(SIDE_TOP), 0.0, _tag)
				assert_lt(skin.get_expand_margin(SIDE_BOTTOM), 0.0, _tag)
			assert_gte(minf(button.size.x, button.size.y), 108.0, _tag)
		actions.clear()
		answers.clear()
		# 触摸底纹上方的热区，命令和道具不能误选到相邻行。
		await RealInput.press(self, _hud.buttons[4], Vector2(0.5, 0.03))
		_push(null)
		_open_orders()
		await wait_process_frames(3)
		_phone_page(_hud.orders.panel, _hud.orders.title, safe)
		_check_order_actions()
		assert_lt(
			_hud.orders.rows[0].get_global_rect().end.x, _hud.orders.back_button.global_position.x
		)
		await RealInput.press(self, _hud.orders.back_button)
		_hud.orders.close()
		await _returned()
		await RealInput.press(self, _hud.buttons[6], Vector2(0.5, 0.03))
		_push(null)
		_open_items(5)
		await wait_process_frames(3)
		var items := _hud.items
		_phone_page(items.panel, items.title, safe)
		for i: int in 2:
			assert_true(
				items.scroll.get_global_rect().grow(1).encloses(items.rows[i].get_global_rect()),
				_tag
			)
			assert_gte(items.rows[i].size.y, 108.0, _tag)
		assert_true(items.note.visible and not TextFit.overflows(items.note), _tag)
		assert_false(items.scroll.get_global_rect().intersects(items.note.get_global_rect()), _tag)
		assert_false(
			items.note.get_global_rect().intersects(items.back_button.get_global_rect()), _tag
		)
		await RealInput.press(self, items.back_button)
		items.close()
		await _returned()
		assert_eq(actions, [&"orders", &"item"] as Array[StringName], _tag)
		assert_eq(answers, [HdBattleOrders.BACK, HdBattleItems.BACK] as Array[int], _tag)
