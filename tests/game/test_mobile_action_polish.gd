# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 触屏主副按钮、补给船名与留骰失焦后的真实作答。
extends HdReleaseTest

const BagFixture = preload("res://tests/game/test_a2_item_bag.gd")
const SupplyFixture = preload("res://tests/game/test_a3_supply_table.gd")

var _saved: Array
var _host: GameUi
var _answers: Array[Choice] = []


func before_each() -> void:
	_saved = [
		UiScale.mobile_layout,
		UiScale.form_override,
		UiScale.touch_probe,
		HdMenuLayout.art,
		HdMenuLayout.anchor,
		HdMenuLayout.bottom_align,
		DisplayLayout._safe_area_source,
		HdKeyHints.last_device,
		MenuPress.Haptics._sink,
		MenuPress.Haptics._enabled,
		MenuPress.Haptics._paused,
		MenuPress.Haptics._last_ms
	]
	await super.before_each()
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return true
	HdMenuLayout.art = ArtResolver.new()
	HdMenuLayout.anchor = Rect2(1200, 128, 360, 800)
	HdMenuLayout.bottom_align = true
	HdKeyHints.last_device = &"touch"
	_host = GameUi.new()
	add_child_autofree(_host)
	_host.text_service = TextService.load_from("res://content/text")
	_answers.clear()
	_host.answered.connect(func(choice: Choice) -> void: _answers.append(choice))
	await _device(Vector2i(1280, 720), 2.25, 648)


func after_each() -> void:
	_host.release_for_quit()
	UiScale.mobile_layout = _saved[0]
	UiScale.form_override = _saved[1]
	UiScale.touch_probe = _saved[2]
	HdMenuLayout.art = _saved[3]
	HdMenuLayout.anchor = _saved[4]
	HdMenuLayout.bottom_align = _saved[5]
	var source: Callable = _saved[6]
	DisplayLayout.set_safe_area_source(source)
	HdKeyHints.last_device = _saved[7]
	MenuPress.Haptics.configure(false)
	MenuPress.Haptics._sink = _saved[8]
	var enabled: bool = _saved[9]
	var paused: bool = _saved[10]
	MenuPress.Haptics.set_paused(paused)
	MenuPress.Haptics.configure(enabled)
	MenuPress.Haptics._last_ms = _saved[11]
	await super.after_each()


func _device(pixels: Vector2i, dpi: float, height: int) -> void:
	var safe := Rect2i(0, 0, pixels.x, height)
	DisplayLayout.set_safe_area_source(func() -> Array: return [safe, pixels, true])
	await use_size(pixels)
	UiScale.configure(dpi, 150, Vector2(pixels))
	UiScale.announce()


func _button(button: Button, paper: bool) -> void:
	var ink := ParchmentSkin.INK if paper else ParchmentSkin.WOOD_TEXT
	for part: StringName in [&"font_color", &"font_focus_color", &"font_pressed_color"]:
		assert_eq(button.get_theme_color(part), ink)
	for state: StringName in [&"normal", &"focus", &"pressed", &"disabled"]:
		assert_true(button.get_theme_stylebox(state) is StyleBoxTexture)
	_check_size(button, false)


func _check_size(button: Button, compact_order: bool) -> void:
	var rect := button.get_global_rect()
	assert_gte(rect.size.y, ceilf(48 * UiScale.device_factor), str(rect))
	if compact_order:
		assert_eq(rect.size.x, ceilf(2.2 * rect.size.y), str(rect))
		assert_false(TextFit.button_overflows(button))
	else:
		assert_gte(rect.size.x + 0.01, 2.2 * rect.size.y, str(rect))


func test_bag_select_actions_and_back() -> void:
	var fixture := BagFixture.new()
	var bag := _host.item_bag
	_host.choose(fixture._pick())
	await wait_process_frames(4)
	_button(bag._select, true)
	_button(bag.find_child("Back", true, false) as Button, false)
	await RealInput.press(self, bag._select)
	assert_eq(_answers.size(), 1)
	var action := fixture._action()
	action.options[0].enabled = false
	_host.choose(action)
	await wait_process_frames(4)
	for button: Button in bag._buttons.get_children():
		_button(button, button.name != &"Back")
		assert_true(bag._panel.get_global_rect().encloses(button.get_global_rect()))
	assert_true((bag.find_child("Action_0", true, false) as Button).disabled)
	await RealInput.press(self, bag.find_child("Back", true, false) as Button)
	assert_true(_answers[-1].cancelled)
	fixture.free()


func test_orders_keep_button_roles_after_relayout() -> void:
	var orders := HdBattleOrders.new()
	add_child_autofree(orders)
	var picked: Array[int] = []
	orders.picked.connect(func(value: int) -> void: picked.append(value))
	for percent: int in [100, 150]:
		UiScale.configure(2.25, percent, Vector2(screen))
		orders.set_art(HdMenuLayout.art, UiScale.factor / 1.5)
		orders.set_done_text("完成", "返回")
		orders.show_orders("命令", [PackedStringArray(["策略", "攻击"])])
		orders.waiting = true
		await wait_process_frames(3)
		for button: Button in [orders.done_button, orders.back_button]:
			_check_size(button, UiScale.is_compact())
			for part: StringName in [&"font_color", &"font_focus_color", &"font_pressed_color"]:
				assert_eq(button.get_theme_color(part), ParchmentSkin.BODY_INK)
			assert_true(button.get_theme_stylebox(&"focus") is HdSurface)
			assert_true(button.get_theme_stylebox(&"disabled") is HdSurface)
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
			var done := orders.done_button.get_theme_stylebox(state) as HdSurface
			var back := orders.back_button.get_theme_stylebox(state) as HdSurface
			assert_not_null(done)
			assert_not_null(back)
			if done != null and back != null:
				assert_ne(done.grain.texture, back.grain.texture, "重排后黄铜和象牙仍可区分")
				assert_ne(done.body.bg_color, back.body.bg_color, str(state))
				assert_true(done.baked_edge)
				assert_false(back.baked_edge)
		assert_false(
			orders.done_button.get_global_rect().intersects(orders.back_button.get_global_rect())
		)
		await RealInput.press(self, orders.done_button if percent == 100 else orders.back_button)
		orders.close()
	assert_eq(picked, [HdBattleOrders.DONE, HdBattleOrders.BACK] as Array[int])


func test_supply_names_keep_all_digits_and_long_chinese_names() -> void:
	var fixture := SupplyFixture.new()
	_host.reference_resolver = func(ref: TextRef) -> TextRef:
		if ref.id == &"ui:ship.name" and ref.args[0] == 2001:
			return TextRef.ui("ship.name", ["圣玛利亚远航号"])
		return ref
	var facility := _host.facility_view
	for width: int in [1280, 2400]:
		if width == 2400:
			await _device(Vector2i(2400, 1080), 3.0, 984)
		assert_true(facility.open_facility(HdMenuLayout.art, &"harbor", 0, "伦敦", "码头", "", 100))
		_host.choose(fixture._spec())
		await wait_process_frames(4)
		var table := A3Screens.of(_host).supply_table
		for uid: int in [2000, 2001]:
			var row := table.find_child("Ship%d" % uid, true, false) as Control
			var label := row.find_child("Name", true, false) as Label
			assert_eq(label.text, "2000" if uid == 2000 else "圣玛利亚远航号")
			assert_false(TextFit.overflows(label), str(width, label.text, label.size))
			assert_lte(label.get_global_rect().end.x, table.cells()[0].get_global_rect().position.x)
		_host.cancel()
		facility.close_facility()
	fixture.free()


func _touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = at
	event.pressed = pressed
	get_viewport().push_input(event, true)


func test_dice_focus_loss_drops_pending_tap_and_haptics_follow_answers() -> void:
	var pulses: Array[int] = []
	MenuPress.Haptics._sink = func(ms: int, _strength: float) -> void: pulses.append(ms)
	MenuPress.Haptics.set_paused(false)
	MenuPress.Haptics.configure(true)
	MenuPress.Haptics._last_ms = -MenuPress.Haptics.COOLDOWN_MS
	var facility := _host.facility_view
	assert_true(facility.open_facility(HdMenuLayout.art, &"pub", 0, "里斯本", "酒馆", "1522", 1000))
	var table := facility.gamble
	table.labeler = _host.label
	table.observe(TextRef.ui("pub.dice.bet_prompt", [0]))
	var flags: Array[int] = [2, 0, 0, 0, 0]
	table.observe(TextRef.ui("pub.dice.hand", [2, [0, 1, 3, 3, 5], flags, 500]))
	var state := GameState.new()
	state.rng = RngSet.new()
	state.rng.main = GameRng.create_main(0)
	var ctx := FlowContext.new(state, null, GameInteraction.new(_host, null), EventBus.new(), null)
	DiceHandFlow.hold(ctx, flags)
	await wait_process_frames(4)
	var view := A3Screens.of(_host).dice_hold
	var at := view.buttons[2].get_global_rect().get_center()
	await move(at)
	for lost: int in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_touch(at, true)
		assert_eq(view._finger, 0)
		view.notification(lost)
		_touch(at, false)
		assert_eq(view._finger, -1)
		assert_eq(view._pressed, -1)
	_touch(at, true)
	var drag := InputEventScreenDrag.new()
	drag.position = view.buttons[3].get_global_rect().get_center()
	get_viewport().push_input(drag, true)
	_touch(at, false)
	await wait_process_frames(2)
	assert_true(_answers.is_empty())
	assert_true(pulses.is_empty())
	_touch(at, true)
	_touch(at, false)
	await wait_process_frames(2)
	assert_eq(flags[2], 1)
	assert_eq(pulses, [MenuPress.Haptics.LIGHT_MS] as Array[int])
	MenuPress.Haptics._last_ms = -MenuPress.Haptics.COOLDOWN_MS
	await RealInput.press(self, view.buttons[DiceHoldView.DONE])
	assert_eq(_answers.size(), 2)
	assert_eq(_answers[-1].value, DiceHoldView.DONE)
	assert_eq(pulses, [MenuPress.Haptics.LIGHT_MS, MenuPress.Haptics.MEDIUM_MS] as Array[int])
	MenuPress.Haptics._last_ms = -MenuPress.Haptics.COOLDOWN_MS
	DiceHandFlow.hold(ctx, flags)
	await wait_process_frames(3)
	var back := view.buttons[DiceHoldView.BACK].get_global_rect().get_center()
	_touch(back, true)
	_touch(back, false)
	await wait_process_frames(2)
	assert_true(_answers[-1].cancelled)
	assert_eq(pulses.size(), 2)
