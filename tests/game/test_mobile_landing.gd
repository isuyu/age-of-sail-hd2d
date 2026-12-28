# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 062–064 登陆、村落与补水。实测可操作安全区、行高和表尾，保留真实触点输入路径。
extends HdReleaseTest

var _touch: Callable
var _mobile: bool
var _form: int
var _art: ArtResolver
var _host: GameUi
var _view: SeaLandingView
var _safe: Rect2
var _answers: Array[Choice] = []


func before_each() -> void:
	_touch = UiScale.touch_probe
	_mobile = UiScale.mobile_layout
	_form = UiScale.form_override
	_art = HdMenuLayout.art
	await super.before_each()
	UiScale.touch_probe = func() -> bool: return true
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	HdMenuLayout.art = ArtResolver.new()
	_host = GameUi.new()
	add_child_autofree(_host)
	_host.text_service = TextService.load_from("res://content/text")
	_view = _host.sea_landing
	_answers.clear()
	_host.answered.connect(func(answer: Choice) -> void: _answers.append(answer))


func after_each() -> void:
	if _host.active:
		_host.release_for_quit()
	DisplayLayout.reset_safe_area_source()
	HdMenuLayout.art = _art
	UiScale.touch_probe = _touch
	UiScale.mobile_layout = _mobile
	UiScale.form_override = _form
	await super.after_each()


func _set_screen(pixels: Vector2i, safe: Rect2i) -> void:
	DisplayLayout.set_safe_area_source(func() -> Array: return [safe, pixels, true])
	await use_size(pixels)


func _commands(village: bool) -> MenuSpec:
	var cue: GameEvent = GameEvent.new()
	cue.type = SeaLandingCue.MENU
	cue.data = {"village": village, "friendship": 50 if village else 0, "spring": not village}
	_view.on_event(cue)
	var menu: MenuSpec = MenuSpec.make(&"world.village" if village else &"world.land")
	var items: Array[StringName] = [&"sail", &"repair", &"search", &"water", &"wait"]
	if village:
		items.assign([&"search", &"gift", &"plunder", &"sail", &"wait"])
	for i: int in items.size():
		menu.options.append(
			MenuOption.make(i, TextRef.ui("world.landing.command", [items[i]]), i != 0)
		)
	return menu


func _water(count: int) -> MenuSpec:
	var menu: MenuSpec = MenuSpec.make(&"world.water.ship")
	var event: GameEvent = GameEvent.new()
	event.type = SeaLandingCue.WATER
	var rows: Array[Dictionary] = []
	for i: int in count:
		var label: TextRef = TextRef.ui("fleet.ship", ["圣玛丽亚孔塞桑"])
		menu.options.append(MenuOption.make(2000 + i, label))
		rows.append({"uid": 2000 + i, "water": 999, "space": 0 if i == 1 else 999})
	event.data = {"rows": rows}
	_view.on_event(event)
	return menu


func _group(group: Rect2) -> void:
	var margin: Vector2 = Vector2(0.05, 0.07) if UiScale.is_compact() else Vector2(0.08, 0.08)
	var inset: Vector2 = _safe.size * margin
	var bounds: Rect2 = Rect2(_safe.position + inset, _safe.size - inset * 2)
	assert_true(bounds.grow(1).encloses(group), "%s 内的面板 %s" % [bounds, group])
	if UiScale.is_tablet():
		assert_lte(group.get_area(), _safe.get_area() * 0.65)


func _target(control: Control) -> void:
	var hit: Rect2 = control.get_global_rect()
	assert_gte(minf(hit.size.x, hit.size.y), UiScale.device_factor * 44, str(control.name))


func _check_commands(village: bool) -> void:
	_host.choose(_commands(village))
	await wait_process_frames(4)
	var paper: Rect2 = _view.panel.get_global_rect()
	var group: Rect2 = paper.merge(_view.title.get_global_rect())
	if is_instance_valid(_view.gain):
		group = group.merge(_view.gain.get_global_rect())
		assert_false(_view.gain.get_global_rect().intersects(_view.title.get_global_rect()))
	_group(group)
	assert_eq(_view.buttons.size(), 5)
	assert_true(_view.buttons[0].disabled)
	assert_eq(_view.note.visible, village)
	for button: Button in _view.buttons:
		_target(button)
		assert_true(
			paper.grow(1).encloses(button.get_global_rect()), "纸内指令 %s %s" % [screen, button.text]
		)
		assert_false(TextFit.button_overflows(button), button.text)
	if village:
		var note: Rect2 = _view.note.get_global_rect()
		assert_gt(note.position.y, _view.buttons[0].get_global_rect().end.y)
		assert_gte(paper.end.y - note.end.y, 20 * _view._k())
		assert_gte(_view.note.get_theme_font_size(&"font_size"), ceili(12 * UiScale.device_factor))
	_host.submit(Choice.cancel())


func _check_water(count: int) -> void:
	_host.choose(_water(count))
	await wait_process_frames(5)
	var table: SeaWaterTable = _view.water
	var paper: Rect2 = table.get_global_rect()
	_group(paper.merge(table.title.get_global_rect()))
	var body: Rect2 = table._scroll.get_global_rect()
	for button: Button in [table.fill_button, table.confirm_button, table.back_button]:
		_target(button)
		assert_gt(button.get_global_rect().position.y, body.end.y)
		assert_gte(paper.end.y - button.get_global_rect().end.y, 24 * _view._k())
	var step: HdStepper = table.rows[0]["stepper"]
	for control: Control in [step.minus, step.box.get_line_edit(), step.plus]:
		_target(control)
		assert_true(
			body.grow(1).encloses(control.get_global_rect()), "表内调节 %s %s" % [screen, control.name]
		)
	var first: PanelContainer = table.rows[0]["box"]
	var ship_name: Label = first.get_child(0).get_child(0) as Label
	assert_false(TextFit.overflows(ship_name), "船名 %s %s" % [screen, ship_name.size])
	var bar: ScrollBar = table._scroll.get_v_scroll_bar()
	var overflow: bool = bar.max_value > bar.page + 1
	for hint: FacilityScrollHint in table._pages:
		assert_eq(hint.is_visible_in_tree(), overflow, "翻页 %s %s" % [screen, body])
		if overflow:
			_target(hint)
	_host.submit(Choice.cancel())


func _layout(pixels: Vector2i, device: float, safe: Rect2i) -> void:
	await _set_screen(pixels, safe)
	for percent: int in [80, 100, 150]:
		UiScale.configure(device, percent, Vector2(pixels))
		_safe = DisplayLayout.control_safe_rect(Vector2(pixels))
		await _check_commands(false)
		await _check_commands(true)
		await _check_water(2)
		await _check_water(10)


func test_tablets() -> void:
	await _layout(Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496))
	await _layout(Vector2i(2160, 1440), 2.0, Rect2i(54, 0, 2106, 1392))
	await _layout(Vector2i(2360, 1640), 2.0, Rect2i(0, 0, 2360, 1600))
	await _layout(Vector2i(3040, 1904), 2.75, Rect2i(0, 0, 3040, 1904))


func test_phones() -> void:
	await _layout(Vector2i(1280, 720), 2.25, Rect2i(0, 0, 1280, 648))
	await _layout(Vector2i(2400, 1080), 3.0, Rect2i(0, 0, 2400, 984))
	await _layout(Vector2i(2556, 1179), 3.0, Rect2i(177, 0, 2202, 1116))
	await _layout(Vector2i(2868, 1320), 3.0, Rect2i(186, 0, 2496, 1257))
	await _layout(Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1320))


func test_water_paging_and_confirm() -> void:
	await _set_screen(Vector2i(1280, 720), Rect2i(0, 0, 1280, 648))
	UiScale.configure(2.25, 100, Vector2(screen))
	_host.choose(_water(10))
	await wait_process_frames(5)
	var table: SeaWaterTable = _view.water
	var foot: Rect2 = table.confirm_button.get_global_rect()
	var first: HdStepper = table.rows[0]["stepper"]
	await RealInput.press(self, first.plus)
	assert_eq(first.value, 1)
	await RealInput.press(self, first.minus)
	assert_true(table.confirm_button.disabled)
	assert_true(await click_control(first.box.get_line_edit()))
	var pad: PopupPanel = get_tree().get_first_node_in_group(&"touch_number_pad") as PopupPanel
	assert_not_null(pad)
	if pad != null:
		pad.call("_type", "2")
		pad.call("_type", "7")
		pad.call("_apply")
		await wait_process_frames(2)
	assert_eq(first.value, 27)
	await RealInput.press(self, table._pages[1])
	assert_gt(table._scroll.scroll_vertical, 0)
	assert_eq(table.confirm_button.get_global_rect(), foot)
	await RealInput.press(self, table.fill_button)
	assert_eq(table.amounts().size(), 9)
	await RealInput.press(self, table.confirm_button)
	assert_eq(_answers.size(), 1)
	if not _answers.is_empty():
		assert_eq(_answers[0].value, 2000)
		assert_eq(_answers[0].text, "999")


func test_water_back_discards_values() -> void:
	UiScale.configure(2.25, 100, Vector2(screen))
	_host.choose(_water(10))
	await wait_process_frames(5)
	await RealInput.press(self, _view.water.fill_button)
	await RealInput.press(self, _view.water.back_button)
	assert_eq(_answers.size(), 1)
	if not _answers.is_empty():
		assert_true(_answers[0].cancelled)


func _press(action: StringName) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	assert_true(_view.handle_input(event))


func test_gamepad_reaches_last_ship_and_footer() -> void:
	await _set_screen(Vector2i(1280, 720), Rect2i(0, 0, 1280, 648))
	UiScale.configure(2.25, 150, Vector2(screen))
	_host.choose(_water(10))
	await wait_process_frames(5)
	var table: SeaWaterTable = _view.water
	for i: int in 9:
		_press(&"app_down")
	await wait_process_frames(2)
	var last: Control = table.rows[9]["box"]
	assert_true(table._scroll.get_global_rect().grow(1).encloses(last.get_global_rect()))
	_press(&"app_right")
	_press(&"app_down")
	_press(&"app_confirm")
	assert_eq(_answers.size(), 1)
	if not _answers.is_empty():
		assert_eq(_answers[0].value, 2009)
		assert_eq(_answers[0].text, "1")


func test_village_commands_and_long_note() -> void:
	await _set_screen(Vector2i(1280, 720), Rect2i(0, 0, 1280, 648))
	UiScale.configure(2.25, 150, Vector2(screen))
	_host.choose(_commands(true))
	await wait_process_frames(4)
	assert_true(_view.buttons[1].has_focus())
	_view.note.text = _view.note.text.repeat(3)
	await wait_process_frames(4)
	assert_gt(_view.note.get_line_count(), 1)
	assert_true(_view.panel.get_global_rect().encloses(_view.note.get_global_rect()))
	_press(&"app_right")
	await wait_process_frames(4)
	assert_true(_view.buttons[2].has_focus())
	assert_eq(_view.note.get_line_count(), 1)
	await RealInput.press(self, _view.buttons[4])
	assert_eq(_answers.size(), 1)
	if not _answers.is_empty():
		assert_eq(_answers[0].value, 4)


func _at_sea() -> GameUiCoordinator:
	await _set_screen(Vector2i(1280, 720), Rect2i(0, 0, 1280, 648))
	var box := GameTextBox.new()
	var coordinator := GameUiCoordinator.new()
	add_child_autofree(box)
	add_child_autofree(coordinator)
	var store := AppSettings.new(MemorySaveBackend.new())
	coordinator.platform = DesktopPlatformServices.new()
	coordinator.configure(
		_host, box, store, store.load_settings(), "user://missing-mobile-landing", HdMenuLayout.art
	)
	UiScale.configure(2.25, 150, Vector2(screen))
	coordinator.attach_view(null, GameFlow.Phase.SEA)
	coordinator.hud.set_sea_status(["1522年5月17日", "金币 1,000", "水 127"], "晴")
	UiScale.announce()
	await wait_process_frames(2)
	return coordinator


func test_modal_pages_release_hud_without_closing_parent_menu() -> void:
	var coordinator: GameUiCoordinator = await _at_sea()
	var hud: GameHud = coordinator.hud
	assert_true(hud.visible)
	_host.choose(_water(10))
	await wait_process_frames(2)
	assert_false(hud.visible, "舰队条不压住取水表")
	await RealInput.press(self, _view.water.back_button)
	assert_true(hud.visible, "返回后恢复海上界面")
	for phase: int in [GameFlow.Phase.PORT, GameFlow.Phase.SEA]:
		coordinator.attach_view(null, phase)
		if hud.is_sea():
			hud.set_sea_open(true)
		else:
			hud.set_menu_open(true)
		var log_spec := VoyageLogSpec.new()
		log_spec.id = VoyageLogView.MENU
		log_spec.title = TextRef.ui("log.entry")
		_host.choose(log_spec)
		await wait_process_frames(2)
		assert_false(hud.visible, "日志阅读时隐藏命令列")
		assert_true(hud.occupied_rects().is_empty())
		hud.set_phase(phase)
		assert_false(hud.visible, "同阶段更新不抢回画面")
		await RealInput.press(self, _host.voyage_log._back)
		assert_true(hud.visible)
		assert_true(hud.sea_menu.open if hud.is_sea() else hud.city_menu.open, "原菜单展开状态保留")
	_host.choose(_water(2))
	hud.set_suppressed(true)
	_host.cancel()
	assert_false(hud.visible, "其他原因隐藏的 HUD 不被强制恢复")
	hud.set_suppressed(false)
	assert_true(hud.visible)


func test_water_exit_then_discovery_reuses_view() -> void:
	var coordinator: GameUiCoordinator = await _at_sea()
	for interrupted: bool in [false, true]:
		for id: StringName in SeaLandingView.DISCOVERY_CARDS:
			coordinator.attach_view(null, GameFlow.Phase.SEA)
			_host.choose(_water(3))
			await wait_process_frames(2)
			assert_true(_view.water.is_visible_in_tree())
			assert_false(coordinator.hud.visible)
			if interrupted:
				_host.release_for_quit()
			else:
				await RealInput.press(self, _view.water.back_button)
			assert_false(_view.water.visible, "退出补水时同步撤下子表")
			assert_true(coordinator.hud.visible)
			if id == &"pub.waitress.discovery":
				coordinator.attach_view(null, GameFlow.Phase.PORT)
			var discovery := InfoPanelSpec.new()
			discovery.id = id
			discovery.discovery_id = 0 if interrupted else 1
			discovery.title = TextRef.ui("sea.discovery.kicker")
			discovery.fields.append(
				{"key": &"description", "value": TextRef.ui("sea.landing.land")}
			)
			_host.choose(discovery)
			await wait_process_frames(3)
			assert_true(_view.showing_card())
			if interrupted:
				assert_true(_view.reveal.is_visible_in_tree())
				var caption: Rect2 = _view.reveal._column.get_global_rect()
				assert_true(DisplayLayout.control_safe_rect(Vector2(screen)).encloses(caption))
				for used: Rect2 in coordinator.hud.occupied_rects(true):
					assert_false(caption.intersects(used), "名胜字幕 %s 与 HUD %s" % [caption, used])
			else:
				assert_true(_view.card.is_visible_in_tree())
			assert_false(_view.water.is_visible_in_tree(), String(id))
			assert_true(coordinator.hud.visible, String(id))
			_host.submit(Choice.answer(0))


func test_friendship_gain_with_sea_hud() -> void:
	var coordinator: GameUiCoordinator = await _at_sea()
	for pct: int in [80, 100, 150]:
		UiScale.configure(2.25, pct, Vector2(screen))
		UiScale.announce()
		await wait_process_frames(2)
		_safe = DisplayLayout.control_safe_rect(Vector2(screen))
		_view.friendship = 5
		_host.choose(_commands(true))
		await wait_process_frames(4)
		assert_true(is_instance_valid(_view.gain))
		var badge: Rect2 = _view.gain.get_global_rect()
		assert_true(coordinator.hud.sea_menu.button.is_visible_in_tree())
		for used: Rect2 in coordinator.hud.occupied_rects(true):
			assert_false(badge.intersects(used), "友好度 %s 与 HUD %s" % [badge, used])
		assert_false(badge.intersects(_view.title.get_global_rect()))
		_group(badge.merge(_view.panel.get_global_rect()))
		_host.submit(Choice.answer(1))
		_host.choose(_water(3))
		await wait_process_frames(2)
		assert_true(_view.water.is_visible_in_tree())
		assert_false(is_instance_valid(_view.gain), "友好度纸签不能留到补水表")
		_host.cancel()
