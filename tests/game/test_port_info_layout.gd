# 验收：无（港内本港资料的自适应、鼠标与手柄开发自测）
extends HdReleaseTest

var _previous: ArtResolver
var _ui: GameUi
var _ctx: FlowContext
var _hud: GameHud
var _device: float
var _safe: Rect2i
var _mobile: bool


func before_each() -> void:
	await super.before_each()
	_mobile = UiScale.mobile_layout
	GameInputActions.ensure()
	_previous = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	_hud = GameHud.new()
	add_child_autofree(_hud)
	_hud.set_skin(Theme.new(), HdMenuLayout.art)
	_ui = GameUi.new()
	add_child_autofree(_ui)
	_ui.text_service = TextService.load_from("res://content/text")
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	_ctx = FlowContext.new(
		state, data, FacilityInteraction.new(), events, Services.for_state(state, data, events)
	)
	for nation: NationState in state.nations:
		nation.capital_port_id = 1
	state.world.current_port_id = 0
	state.port_locations[0].custom_name = "圣多明各"
	state.port_locations[0].nation_id = 1
	state.port(0).support = [24, 76, 0, 0, 0, 0]
	state.port(0).commerce_investment = 49999
	state.port(0).industry_investment = 50000


func after_each() -> void:
	UiScale.mobile_layout = _mobile
	if _ui.active:
		_ui.release_for_quit()
	HdMenuLayout.art = _previous
	DisplayLayout.reset_safe_area_source()
	await super.after_each()


func _size_for(window: Vector2i) -> void:
	await use_size(window)
	_device = 3.0 if window.x == 2400 else 2.0 if window.x >= 2048 else 1.0
	_safe = Rect2i(112, 20, 2176, 1010) if window.x == 2400 else Rect2i(Vector2i.ZERO, window)
	DisplayLayout.set_safe_area_source(func() -> Array: return [_safe, screen, true])
	if window.x != 3040:
		UiScale.mobile_layout = window.x >= 2048
	UiScale.configure(_device, 100, Vector2(window))
	_hud.set_phase(GameFlow.Phase.PORT)
	await wait_process_frames(2)


func _open() -> InfoCardView:
	var card: PortInfoCard = PortInfoCard.build(_ctx, 0)
	# 合成包不带原版国名，按最长国家名与所属标签占宽。
	card.owner = TextRef.ui("name.value", ["奥斯曼帝国同盟港"])
	card.countries[0].name = TextRef.ui("name.value", ["奥斯曼帝国"])
	for row: PortInfoCard.Country in card.countries.slice(1):
		row.name = TextRef.ui("name.value", ["葡萄牙"])
	var show_card: Callable = func() -> void: await _ui.choose(card)
	show_card.call()
	await wait_process_frames(6)
	return A3Screens.of(_ui).info_card


func test_card_sizes_focus_and_pinned_close() -> void:
	for window: Vector2i in [
		Vector2i(1280, 720),
		Vector2i(1920, 1080),
		Vector2i(2048, 1536),
		Vector2i(3040, 1904),
		Vector2i(2400, 1080)
	]:
		await _size_for(window)
		var view: InfoCardView = await _open()
		var close: Button = view.find_child("Close", true, false) as Button
		var body: ScrollContainer = view.find_child("PortBody", true, false) as ScrollContainer
		var grid: GridContainer = body.get_node(^"PortRows/PortColumns")
		var panel: Control = view.get_node(^"InfoCard")
		var phone: bool = window.x == 2400
		assert_true(Rect2(_safe).grow(1).encloses(panel.get_global_rect()), str(window))
		assert_eq(grid.columns, 2)
		assert_true(close.has_focus(), str(window))
		assert_gte(close.size.y, 48.0 * _device)
		assert_lte(grid.size.x, body.size.x + 1.0)
		assert_lte(grid.size.y, body.size.y + 1.0, str(window))
		for node: Node in grid.find_children("*", "Label", true, false):
			var label: Label = node as Label
			assert_gte(label.get_theme_font_size(&"font_size"), ceili(12 * _device))
			assert_true(
				grid.get_global_rect().grow(1).encloses(label.get_global_rect()), label.text
			)
		if phone:
			var button_rect: Rect2 = close.get_global_rect()
			await RealInput.wheel(
				get_tree(), get_viewport(), body.get_global_rect().get_center(), false
			)
			assert_eq(body.scroll_vertical, 0)
			assert_eq(close.get_global_rect(), button_rect)
		await RealInput.press(self, close)
		assert_false(_ui.active, str(window))


func test_close_by_right_click_and_escape() -> void:
	await _size_for(Vector2i(1280, 720))
	await _open()
	await click(Vector2(640, 360), MOUSE_BUTTON_RIGHT)
	assert_false(_ui.active)
	await _open()
	for down: bool in [true, false]:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.pressed = down
		Input.parse_input_event(key)
		await wait_process_frames(2)
	assert_false(_ui.active)


func test_top_bar_owner_only_on_wide_port_title() -> void:
	for window: Vector2i in [Vector2i(1920, 1080), Vector2i(2160, 1584), Vector2i(2400, 1080)]:
		await _size_for(window)
		_hud.set_status("南湾", ["1522/12/28", "9999"], {}, ["status.port"], ["中立港"])
		var top := _hud.top_bar
		assert_eq(top.left_label.text, "南湾" if UiScale.is_compact() else "南湾 · 中立港")
		assert_gt(top._detail_side, 0.0)
		assert_eq(_hud.port_scene(), "南湾")
		assert_lte(top.port_button.get_rect().end.x, top.port_map_button.position.x)
		assert_lte(top.port_map_button.get_rect().end.x, top.icon_slots()[1].position.x)
		_hud.set_overlay("南湾－酬金设定")
		assert_eq(top.left_label.text, "南湾－酬金设定")
		_hud.set_overlay("")


func test_top_bar_click_long_name_and_sea_guard() -> void:
	await _size_for(Vector2i(2400, 1080))
	var session: GameSession = GameSession.new(_ctx.data, _ctx.ui._interaction, _ctx.events)
	session.ctx = _ctx
	_ctx.state.port_locations[0].custom_name = "长港名".repeat(25)
	HudStatus.update(_hud, session, _ui, HdMenuLayout.art)
	await wait_process_frames(3)
	var top: HdTopBar = _hud.top_bar
	var actions: Array[StringName] = []
	_hud.sidebar_requested.connect(func(action: StringName) -> void: actions.append(action))
	assert_not_null(top.icons[0])
	assert_eq(top.icons[0], UiSkinHd.texture(HdMenuLayout.art, "flag.spain"))
	assert_gte(top.port_button.size.y, 48.0 * _device)
	assert_gte(top.port_button.get_global_rect().position.y, float(_safe.position.y))
	assert_lte(top.port_button.get_global_rect().end.y, _hud.goal_strip.global_position.y + 1.0)
	assert_between(_hud.goal_strip.global_position.y - top.get_global_rect().end.y, 0.0, 16.0)
	assert_lt(top.left_label.get_rect().end.x, top.icon_slots()[1].position.x)
	assert_lt(top.right_labels[0].get_rect().end.x, top.icon_slots()[2].position.x)
	await RealInput.press(self, top.port_button)
	assert_eq(actions, [&"port_info"] as Array[StringName])
	_hud.set_phase(GameFlow.Phase.SEA)
	await wait_process_frames(2)
	assert_false(top.port_button.visible)


func test_pad_pages_without_closing_then_returns() -> void:
	await _size_for(Vector2i(2400, 1080))
	# 默认字号已整屏放下，用高密度保留翻页及沟槽覆盖。
	UiScale.configure(4.0, 100, Vector2(screen))
	var view: InfoCardView = await _open()
	var body: ScrollContainer = view.find_child("PortBody", true, false) as ScrollContainer
	for button: JoyButton in [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_B]:
		for down: bool in [true, false]:
			var event: InputEventJoypadButton = InputEventJoypadButton.new()
			event.button_index = button
			event.pressed = down
			Input.parse_input_event(event)
			await wait_process_frames(2)
		if button == JOY_BUTTON_DPAD_DOWN:
			assert_true(_ui.active)
			assert_gt(body.scroll_vertical, 0)
	assert_false(_ui.active)


func test_phone_investment_tracks_slider_and_stays_in_safe_area() -> void:
	await _size_for(Vector2i(2400, 1080))
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	_ctx.ui = UiPort.new(GameInteraction.new(_ui, box), _ctx.rng)
	var port: PortState = _ctx.state.port(0)
	port.support = [74, 26, 0, 0, 0, 0]
	port.commerce_investment = 0
	port.commerce = 100
	var before: Dictionary = port.to_dict()
	var ask: Callable = func() -> void: await MarketInvestFlow.ask(_ctx, port, false, 50000)
	ask.call()
	await wait_process_frames(6)
	var line: Label = _ui._list.get_node(^"Result")
	var slider: HSlider = _ui._list.find_children("*", "HSlider", true, false)[0]
	assert_gte(line.get_theme_font_size(&"font_size"), ceili(12 * _device))
	for amount: int in [0, 99, 100, 50000, 0]:
		slider.value = amount
		await wait_process_frames(3)
		assert_eq(line.text.contains("将成为同盟港"), amount >= 100)
		var accent: Label = line.get_node(^"Alliance")
		assert_eq(accent.visible, amount >= 100)
		if accent.visible:
			assert_true(line.get_global_rect().grow(2).encloses(accent.get_global_rect()))
		assert_true(Rect2(_safe).grow(1).encloses(_ui._panel.get_global_rect()))
		assert_true(_ui._panel.get_global_rect().grow(1).encloses(line.get_global_rect()))
		assert_eq(port.to_dict(), before)
	_ui.cancel()


func test_phone_bar_clears_both_columns_and_close() -> void:
	await _size_for(Vector2i(2400, 1080))
	# 默认字号已整屏放下，用高密度保留翻页及沟槽覆盖。
	UiScale.configure(4.0, 100, Vector2(screen))
	var view := await _open()
	var body := view.find_child("PortBody", true, false) as ScrollContainer
	var grid := body.get_node(^"PortRows/PortColumns") as GridContainer
	assert_eq(grid.columns, 2)
	assert_eq(grid.modulate.a, 1.0, "高于一屏的双栏不可被当作残行隐藏")
	var bar := body.get_v_scroll_bar()
	assert_true(bar.visible)
	assert_eq(UiGeometry.pair_errors(grid, bar, &"gutter"), PackedStringArray())
	var close := view.find_child("Close", true, false) as Button
	assert_eq(UiGeometry.violations(close, &"square", Rect2(_safe)), PackedStringArray())
	assert_lt(close.get_global_rect().end.y, body.global_position.y)
	assert_false(body.has_node(^"Rivets"))
	await RealInput.press(self, close)
	assert_false(_ui.active)


func test_port_sheet_hides_only_the_mobile_hud_and_restores_it() -> void:
	var mobile: bool = UiScale.mobile_layout
	var box := GameTextBox.new()
	var coordinator := GameUiCoordinator.new()
	add_child_autofree(box)
	add_child_autofree(coordinator)
	var store := AppSettings.new(MemorySaveBackend.new())
	coordinator.platform = DesktopPlatformServices.new()
	coordinator.configure(
		_ui, box, store, store.load_settings(), "user://missing-port-info", HdMenuLayout.art
	)
	coordinator.attach_view(null, GameFlow.Phase.PORT)
	var hud: GameHud = coordinator.hud
	for mode: bool in [true, false]:
		UiScale.mobile_layout = mode
		await _size_for(Vector2i(3040, 1904))
		assert_true(hud.visible)
		var view: InfoCardView = await _open()
		assert_eq(hud.visible, not mode)
		assert_true(view.is_visible_in_tree())
		await RealInput.press(self, view.find_child("Close", true, false) as Button)
		assert_true(hud.visible)
		assert_false(_ui.active)
	UiScale.mobile_layout = true
	var interrupted := await _open()
	_ui.release_for_quit()
	assert_false(interrupted.visible)
	assert_true(hud.visible)
	UiScale.mobile_layout = mobile


func test_mobile_card_margins_and_full_pages() -> void:
	var mobile: bool = UiScale.mobile_layout
	var probe: Callable = UiScale.touch_probe
	UiScale.mobile_layout = true
	UiScale.touch_probe = func() -> bool: return true
	await _mobile_card(Vector2i(3040, 1904), 2.75, Rect2i(0, 0, 3040, 1904))
	await _mobile_card(Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496))
	await _mobile_card(Vector2i(1280, 720), 2.25, Rect2i(0, 0, 1280, 648))
	await _mobile_card(Vector2i(2400, 1080), 3.0, Rect2i(112, 20, 2176, 1010))
	await _mobile_card(Vector2i(2868, 1320), 3.0, Rect2i(186, 0, 2496, 1257))
	await _mobile_card(Vector2i(2532, 1170), 3.0, Rect2i(141, 0, 2250, 1107))
	await _mobile_card(Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1320))
	UiScale.mobile_layout = mobile
	UiScale.touch_probe = probe


func _mobile_card(window: Vector2i, dpi: float, safe: Rect2i) -> void:
	await use_size(window)
	DisplayLayout.set_safe_area_source(func() -> Array: return [safe, window, true])
	var inset: Vector2 = Vector2(safe.size) * 0.05
	var inner: Rect2 = Rect2(Vector2(safe.position) + inset, Vector2(safe.size) - 2 * inset)
	for percent: int in [80, 100, 125, 150]:
		UiScale.configure(dpi, percent, Vector2(window))
		UiScale.announce()
		_hud.set_phase(GameFlow.Phase.PORT)
		var view: InfoCardView = await _open()
		var panel: Control = view.get_node(^"InfoCard")
		var body: ScrollContainer = view.find_child("PortBody", true, false) as ScrollContainer
		var grid: GridContainer = body.get_node(^"PortRows/PortColumns")
		assert_true(inner.encloses(panel.get_global_rect()), str(window, percent))
		assert_lte(grid.size.x, body.size.x + 1.0)
		assert_eq(grid.columns, 2)
		var bar := body.get_v_scroll_bar()
		assert_eq(bar.visible, grid.size.y > body.size.y)
		if percent == 100 and window.x in [2532, 3088, 3040]:
			assert_false(bar.visible, str(window))
		if bar.visible:
			assert_eq(UiGeometry.pair_errors(grid, bar, &"gutter"), PackedStringArray())
			body.scroll_vertical = 100000
			await wait_process_frames(2)
			assert_almost_eq(grid.get_global_rect().end.y, body.get_global_rect().end.y, 1.0)
		_ui.cancel()
		await wait_process_frames(2)


func test_finger_drag_on_body_scrolls_without_closing() -> void:
	for window: Vector2i in [Vector2i(2400, 1080), Vector2i(2048, 1536)]:
		await _size_for(window)
		# 加大密度制造溢出，验证手指拖动。
		UiScale.configure(4.0, 100, Vector2(window))
		var view: InfoCardView = await _open()
		var body: ScrollContainer = view.find_child("PortBody", true, false) as ScrollContainer
		await _swipe(body, -0.72)
		assert_gt(body.scroll_vertical, 0)
		await _swipe(body, 0.9)
		assert_eq(body.scroll_vertical, 0)
		assert_true(_ui.active)
		_ui.cancel()


func _swipe(body: ScrollContainer, fraction: float) -> void:
	var start: int = body.scroll_vertical
	var point: Vector2 = (
		body.get_global_rect().get_center() - Vector2.DOWN * body.size.y * fraction * 0.5
	)
	await RealInput.move(get_tree(), get_viewport(), point)
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.position = point
	touch.pressed = true
	get_viewport().push_input(touch)
	for step: int in 4:
		var drag: InputEventScreenDrag = InputEventScreenDrag.new()
		drag.relative = Vector2.DOWN * body.size.y * fraction / 4.0
		point += drag.relative
		drag.position = point
		get_viewport().push_input(drag)
		await wait_process_frames(1)
		assert_ne(body.scroll_vertical, start)
	touch.position = point
	touch.pressed = false
	get_viewport().push_input(touch)
	await wait_seconds(0.25)
