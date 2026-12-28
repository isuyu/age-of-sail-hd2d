# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 070 水手比例和 086 粮食分配分别采用页眉返回和页脚返回，两种面板都按实际控件复核行中心和净空。
extends HdReleaseTest

var _touch: Callable
var _mobile: bool
var _form: int
var _art: ArtResolver
var _host: GameUi
var _hud: GameHud
var _device: StringName


func before_each() -> void:
	_device = HdKeyHints.last_device
	_touch = UiScale.touch_probe
	_mobile = UiScale.mobile_layout
	_form = UiScale.form_override
	_art = HdMenuLayout.art
	await super.before_each()
	HdKeyHints.last_device = &"touch"
	UiScale.touch_probe = func() -> bool: return true
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	HdMenuLayout.art = ArtResolver.new()
	_host = GameUi.new()
	add_child_autofree(_host)
	_host.text_service = TextService.load_from(
		(
			"res://data/text"
			if FileAccess.file_exists("res://data/text/index.json")
			else "res://content/text"
		)
	)


func after_each() -> void:
	if _host.active:
		_host.release_for_quit()
	DisplayLayout.reset_safe_area_source()
	HdMenuLayout.art = _art
	HdKeyHints.last_device = _device
	UiScale.touch_probe = _touch
	UiScale.mobile_layout = _mobile
	UiScale.form_override = _form
	await super.after_each()


func _layout(pixels: Vector2i, device: float, inset: Rect2i = Rect2i()) -> void:
	var safe: Rect2i = inset if inset.has_area() else Rect2i(Vector2i.ZERO, pixels)
	DisplayLayout.set_safe_area_source(func() -> Array: return [safe, pixels, true])
	await use_size(pixels)
	for percent: int in [80, 100, 150]:
		UiScale.configure(device, percent, Vector2(pixels))
		if is_instance_valid(_hud):
			_hud.set_phase(GameFlow.Phase.PORT)
			await wait_process_frames(1)
		await _open_sheets(pixels)


func _open_sheets(pixels: Vector2i) -> void:
	var room: Rect2 = DisplayLayout.control_safe_rect(Vector2(pixels))
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var ship: FleetShip = state.player_fleet().ships[0]
	ship.crew = 999
	for spec: InfoPanelSpec in [
		CrewAssignFlow.ratio_panel(state, ship, []), RationFlow.panel(state)
	]:
		if spec.id == HdDutyView.CREW:
			spec.context["ship_name"] = "圣玛丽亚孔塞桑"
			HdKeyHints.last_device = &"touch"
		else:
			HdKeyHints.last_device = &"controller"
			if not FileAccess.file_exists("res://data/text/index.json"):
				spec.fields[0]["label"] = TextRef.ui("supply.water")
				spec.fields[1]["label"] = TextRef.ui("supply.food")
		var prior: String = ""
		if is_instance_valid(_hud):
			prior = "" if spec.id == HdDutyView.CREW else "原有舰队标题"
			_hud.set_overlay(prior)
		var ask: Callable = func() -> void: await _host.choose(spec)
		ask.call()
		await wait_process_frames(3)
		var duty: HdDutyView = A3Screens.of(_host).duty
		_sheet(duty.sheet, room)
		_rows(duty, spec)
		var gamepad: bool = spec.id == HdDutyView.RATIONS
		_hints(duty.sheet, room, gamepad)
		var initial: Rect2 = duty.sheet.paper.get_global_rect()
		HdKeyHints.last_device = &"touch" if gamepad else &"controller"
		duty.sheet.hints.set_device(HdKeyHints.last_device)
		await wait_process_frames(2)
		_hints(duty.sheet, room, not gamepad)
		assert_eq(duty.sheet.paper.get_global_rect(), initial)
		if is_instance_valid(_hud):
			_hud.set_suppressed(true)
			await wait_process_frames(2)
			_sheet(duty.sheet, room)
			_hud.set_suppressed(false)
			await wait_process_frames(2)
			_sheet(duty.sheet, room)
		_host.cancel()
		await wait_process_frames(1)
		if is_instance_valid(_hud):
			assert_eq(_hud.overlay_title, prior)
			assert_eq(_hud.goal_strip.is_visible_in_tree(), prior.is_empty())
			_hud.set_overlay("")


func _hints(sheet: HdArchiveSheet, room: Rect2, gamepad: bool) -> void:
	if sheet.has_node("CrewHeading") and UiScale.is_compact():
		assert_false(sheet.hints.is_visible_in_tree())
		return
	assert_eq(sheet.hints.is_visible_in_tree(), gamepad, str(sheet.hints.device))
	if gamepad:
		var hint: Rect2 = sheet.hints.get_global_rect()
		assert_true(room.encloses(hint))
		assert_lt(sheet.paper.get_global_rect().end.y, hint.position.y)


func _sheet(sheet: HdArchiveSheet, room: Rect2) -> void:
	var paper: Rect2 = sheet.paper.get_global_rect()
	var crew := sheet.has_node("CrewHeading")
	var group := paper
	if not crew:
		group = paper.merge((sheet.get_node(^"HdTitle") as Control).get_global_rect())
	var ratio: Vector2 = group.size / room.size
	if is_instance_valid(_hud) and _hud.top_bar.is_visible_in_tree():
		assert_gt(group.position.y, _hud.top_bar.get_global_rect().end.y)
		assert_false(_hud.goal_strip.is_visible_in_tree())
		assert_false(group.intersects(_hud.city_menu.button.get_global_rect()))
		assert_gte(group.position.x - room.position.x, room.size.x * 0.05)
	else:
		assert_lt(group.get_center().distance_to(room.get_center()), 2.0)
	var gear: float = UiScale.target(PreferenceGear.GEAR.x)
	var left: float = room.end.x - UiScale.px(16) - gear
	if group.position.y < room.position.y + PreferenceGear.bottom():
		assert_lt(group.end.x, left)
	var inset: float = 0.07 if UiScale.is_compact() else 0.08
	if crew and UiScale.is_compact():
		inset = 0.01
	assert_gte(group.position.y - room.position.y, room.size.y * inset)
	assert_gte(room.end.y - group.end.y, room.size.y * inset)
	for node: Node in sheet.find_children("*", "Label", true, false):
		var label: Label = node as Label
		if not label.is_visible_in_tree() or label.text.is_empty():
			continue
		assert_gte(
			label.get_theme_font_size(&"font_size"), ceili(12 * UiScale.device_factor), label.text
		)
		assert_false(TextFit.overflows(label), label.text)
	assert_lte(ratio.x, 0.9 if UiScale.is_compact() else 0.84)
	assert_lte(
		ratio.y, 0.92 if crew and UiScale.is_compact() else (0.86 if UiScale.is_compact() else 0.84)
	)
	if UiScale.is_tablet():
		assert_lte(ratio.x * ratio.y, 0.65)
	var back: Rect2 = sheet.back.get_global_rect()
	if crew:
		var heading := (sheet.get_node("CrewHeading") as Control).get_global_rect()
		var balance := (sheet.get_node("Balance") as Control).get_global_rect()
		assert_lt(heading.end.x, balance.position.x)
		assert_lt(balance.end.x, back.position.x)
		assert_lt(
			back.end.y, (sheet.get_node("DutyLabel0") as Control).get_global_rect().position.y
		)
		assert_eq(sheet.back.name, &"Close")
	else:
		var rule: Rect2 = (sheet.get_node(^"HdRule") as Control).get_global_rect()
		assert_gte(back.position.y - rule.end.y, sheet.k * 18)
		assert_gte(paper.end.y - back.end.y, sheet.k * 32)
		assert_almost_eq(back.end.x, rule.end.x, 2.0)
	var targets: Array[Rect2] = []
	for node: Node in sheet.find_children("*", "Control", true, false):
		var control: Control = node as Control
		if not (node is Button or node is HSlider) or not control.is_visible_in_tree():
			continue
		var hit: Rect2 = control.get_global_rect()
		assert_true(paper.encloses(hit), str(control.name))
		assert_gte(minf(hit.size.x, hit.size.y), 44 * UiScale.device_factor - 0.01)
		for other: Rect2 in targets:
			assert_false(hit.intersects(other), "%s 和 %s" % [hit, other])
		targets.append(hit)


func _rows(duty: HdDutyView, spec: InfoPanelSpec) -> void:
	var sheet: HdArchiveSheet = duty.sheet
	for i: int in spec.fields.size():
		var field: Dictionary = spec.fields[i]
		var crew: bool = spec.id == HdDutyView.CREW
		var key: String = "RatioStepper_%d" % i if crew else "Stepper_%d" % field["set"]
		var stepper: HdStepper = sheet.find_child(key, true, false) as HdStepper
		var names: Array[String] = ["minus_%d" % field["minus"], "plus_%d" % field["plus"]]
		if crew:
			names.append_array(["DutyLabel%d" % i, "DutyPercent%d" % i, "DutyCount%d" % i])
		else:
			names.append("RowIcon%d" % i)
			for preset: int in field["presets"]:
				names.append("preset_%d" % (field["set"] + preset))
		duty._focus(i)
		var highlight: Rect2 = duty._selected.get_global_rect()
		var controls: Array[Control] = [stepper.slider]
		for key_name: String in names:
			controls.append(sheet.get_node(key_name) as Control)
		for node: Control in controls:
			var rect: Rect2 = node.get_global_rect()
			assert_true(highlight.encloses(rect), str(node.name))
			assert_almost_eq(rect.get_center().y, highlight.get_center().y, 2.0, str(node.name))


func test_tablets() -> void:
	await _layout(Vector2i(2048, 1536), 2.0)
	await _layout(Vector2i(3040, 1904), 2.75)


func test_phones() -> void:
	await _layout(Vector2i(1280, 720), 2.25)
	await _layout(Vector2i(2400, 1080), 3.0)
	await _layout(Vector2i(2556, 1179), 3.0, Rect2i(177, 0, 2202, 1116))


func test_duty_with_port_hud() -> void:
	_hud = GameHud.new()
	add_child_autofree(_hud)
	_hud.set_skin(Theme.new(), HdMenuLayout.art)
	_hud.set_status("里斯本", ["1522年5月17日 08:00", "1000 金币"])
	_hud.set_goal(_host.label, TextRef.ui("archive.total", [130]))
	await _layout(Vector2i(1280, 720), 2.25, Rect2i(0, 0, 1280, 648))
	await _layout(Vector2i(2400, 1080), 3.0, Rect2i(0, 0, 2400, 984))
	await _layout(Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1320))
	await _layout(Vector2i(2868, 1320), 3.0, Rect2i(186, 0, 2496, 1257))


func test_duty_leaves_sea_and_replaced_overlay_intact() -> void:
	await use_size(Vector2i(2400, 1080))
	UiScale.configure(3.0, 100, Vector2(screen))
	_hud = GameHud.new()
	add_child_autofree(_hud)
	_hud.set_skin(Theme.new(), HdMenuLayout.art)
	_hud.set_status("里斯本", ["1000 金币"])
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	for phase: int in [GameFlow.Phase.SEA, GameFlow.Phase.PORT]:
		_hud.set_phase(phase)
		var ask: Callable = func() -> void: await _host.choose(RationFlow.panel(state))
		ask.call()
		await wait_process_frames(2)
		assert_eq(_hud.overlay_title, "" if phase == GameFlow.Phase.SEA else _hud.port_scene())
		_hud.set_overlay("其他界面")
		_host.cancel()
		await wait_process_frames(1)
		assert_eq(_hud.overlay_title, "其他界面")
		_hud.set_overlay("")
