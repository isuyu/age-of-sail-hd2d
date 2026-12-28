# 验收：ACC-X-DEVICE、ACC-X-PORTABLE、ACC-M13-PRESENT
# 港图用里斯本门位检查画面与手势，另走一次真实会话，确认选门后街景接管寻路。
extends HdReleaseTest

const DEVICES: Array[Array] = [
	[3088, 1440, 3.75, 100, 1440],
	[1334, 750, 2.0, 0, 708],
	[3040, 1904, 2.75, 0, 1904],
	[1280, 720, 1.0, 0, 720],
]
const LISBON: Array[Dictionary] = [
	{"cell": Vector2i(41, 59), "text": "交易所"},
	{"cell": Vector2i(54, 34), "text": "酒馆"},
	{"cell": Vector2i(79, 64), "text": "造船厂"},
	{"cell": Vector2i(54, 67), "text": "港务所"},
	{"cell": Vector2i(36, 46), "text": "旅馆"},
	{"cell": Vector2i(48, 7), "text": "王宫"},
	{"cell": Vector2i(38, 35), "text": "公会"},
	{"cell": Vector2i(69, 49), "text": "府邸", "goal": true},
	{"cell": Vector2i(31, 59), "text": "银行"},
	{"cell": Vector2i(14, 47), "text": "道具店"},
	{"cell": Vector2i(12, 62), "text": "教堂"}
]

var _old: Array
var _safe: Rect2
var _picked: Array = []
var _busy: bool = false


func before_each() -> void:
	_old = [
		UiScale.mobile_layout,
		UiScale.touch_probe,
		UiScale.form_override,
		HdMenuLayout.art,
		HdKeyHints.last_device
	]
	await super.before_each()
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
	HdMenuLayout.art = ArtResolver.new()


func after_each() -> void:
	UiScale.mobile_layout = _old[0]
	UiScale.touch_probe = _old[1]
	UiScale.form_override = _old[2]
	HdMenuLayout.art = _old[3]
	HdKeyHints.last_device = _old[4]
	DisplayLayout.reset_safe_area_source()
	await super.after_each()


func _screen(config: Array) -> void:
	var width: int = config[0]
	var height: int = config[1]
	var density: float = config[2]
	var left: int = config[3]
	var bottom: int = config[4]
	var pixels := Vector2i(width, height)
	var area := Rect2i(left, 0, width - left, bottom)
	UiScale.mobile_layout = density > 1
	HdKeyHints.last_device = &"touch" if UiScale.mobile_layout else &"mouse"
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [area, pixels, UiScale.mobile_layout]
	)
	await use_size(pixels)
	UiScale.configure(density, 100, Vector2(pixels))
	_safe = DisplayLayout.control_safe_rect(Vector2(pixels))


func _touch(point: Vector2, down: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.position = point
	touch.pressed = down
	get_viewport().push_input(touch)


func _tap(point: Vector2) -> void:
	if UiScale.mobile_layout:
		_touch(point, true)
		_touch(point, false)
	else:
		await click(point)


func _open(panel: MapPanel) -> void:
	var city := CityMapDef.new()
	city.width = 96
	city.height = 96
	panel.open_city(city, null, Vector2i(48, 72), LISBON)
	panel._accept_at = 0
	_picked.clear()


func _check_plates(panel: MapPanel) -> void:
	var boxes: Array[Rect2] = panel._label_boxes
	assert_eq(boxes.size(), LISBON.size())
	var gap: float = maxf(4, UiScale.px(4))
	for index: int in boxes.size():
		var box := boxes[index]
		assert_true(panel._map.get_rect().encloses(box))
		assert_false(box.intersects(panel._close_button.get_rect()))
		assert_eq(panel._hit_zone(box.get_center()), MapPanel.FIRST_LABEL + index)
		assert_eq(panel._hit_zone(panel._pins[index]), MapPanel.FIRST_LABEL + index)
		for other: int in index:
			var note := str(screen, LISBON[index]["text"], LISBON[other]["text"])
			assert_false(box.grow(gap).intersects(boxes[other]), note)
	assert_true(panel._flags[7].has_area())
	assert_eq(panel._hit_zone(panel._flags[7].get_center()), MapPanel.FIRST_LABEL + 7)


func test_lisbon_labels_and_gestures() -> void:
	for config: Array in DEVICES:
		await _screen(config)
		var panel := MapPanel.new()
		panel.time_scale = 0
		panel.art = HdMenuLayout.art
		panel.title = "海港地图"
		panel.footer = "轻点右上角或地图外关闭"
		add_child(panel)
		panel.destination_picked.connect(
			func(cell: Vector2i, text: String) -> void:
				assert_false(panel.is_open() or panel.visible)
				_picked.append([cell, text])
		)
		_open(panel)
		_check_plates(panel)
		var bank := panel._label_boxes[8].get_center()
		await _tap(panel._map.position + Vector2.ONE * UiScale.px(10))
		assert_true(panel.is_open(), "空白不关")
		_touch(bank, true)
		var drag := InputEventScreenDrag.new()
		drag.position = bank + Vector2.RIGHT * 16 * UiScale.device_factor
		get_viewport().push_input(drag)
		_touch(bank, false)
		assert_true(panel.is_open(), "拖出再回来也不能提交")
		assert_true(_picked.is_empty())
		_touch(bank, true)
		assert_true(panel.is_open(), "松手才生效")
		_touch(bank, false)
		assert_eq(_picked, [[Vector2i(31, 59), "银行"]])
		_open(panel)
		await _tap(panel._label_boxes[0].get_center())
		assert_eq(_picked, [[Vector2i(41, 59), "交易所"]])
		_open(panel)
		await _tap(panel._pins[2] + Vector2.RIGHT * 19 * UiScale.device_factor)
		assert_eq(_picked, [[Vector2i(79, 64), "造船厂"]])
		for badge: bool in [true, false]:
			_open(panel)
			await _tap(
				(
					panel._close_button.get_global_rect().get_center()
					if badge
					else _safe.position + Vector2.ONE
				)
			)
			assert_false(panel.is_open())
			assert_true(_picked.is_empty())
		panel.free()


func test_port_map_shortcut_and_gear() -> void:
	for config: Array in DEVICES:
		await _screen(config)
		var hud := GameHud.new()
		add_child(hud)
		hud.set_skin(Theme.new(), HdMenuLayout.art)
		hud.city_menu.busy = func() -> bool: return _busy
		hud.goal_strip.set_goal("目标", "前往府邸")
		hud.set_phase(GameFlow.Phase.PORT)
		hud.set_status(
			"里斯本",
			["1522年12月22日 18:40", "2,345 金币"],
			{},
			["flag.spain", "status.date", "status.gold"]
		)
		var host := Control.new()
		add_child(host)
		var button := Button.new()
		host.add_child(button)
		var gear := PreferenceGear.new(button, HdMenuLayout.art, host)
		gear.apply(true, "显示偏好")
		gear.layout(_safe, null, hud, null)
		await wait_process_frames(2)
		var top := hud.top_bar
		var hit := top.port_map_button.get_global_rect()
		var plate := button.get_global_rect()
		if UiScale.mobile_layout:
			plate.size.y -= gear._trim
		assert_lte(
			absf(roundf(plate.get_center().y) - roundf(top.get_global_rect().get_center().y)),
			1.0,
			str(screen)
		)
		assert_true(_safe.encloses(hit))
		assert_gte(hit.size.y, 44 * UiScale.device_factor)
		assert_gte(hit.size.x, 44 * UiScale.device_factor)
		assert_false(hit.intersects(top.port_button.get_global_rect()))
		var goal := hud.goal_strip.get_global_rect()
		assert_false(hit.intersects(goal), str(screen, " 港图热区 ", hit, " 目标条 ", goal))
		assert_false(hit.intersects(button.get_global_rect()))
		assert_same(top._map_icon, UiSkinHd.icon(HdMenuLayout.art, "info.port_map"))
		var commands: Array[StringName] = []
		hud.sidebar_requested.connect(func(id: StringName) -> void: commands.append(id))
		await RealInput.press(self, top.port_map_button)
		assert_eq(commands, [&"harbor_map"] as Array[StringName])
		_busy = true
		await wait_process_frames(2)
		assert_false(top.port_map_button.is_visible_in_tree())
		await click(hit.get_center())
		_busy = false
		hud.set_suppressed(true)
		await wait_process_frames(2)
		assert_false(top.port_map_button.is_visible_in_tree())
		await click(hit.get_center())
		hud.set_suppressed(false)
		hud.set_phase(GameFlow.Phase.SEA)
		await wait_process_frames(2)
		assert_false(top.port_map_button.is_visible_in_tree())
		await click(hit.get_center())
		assert_eq(commands, [&"harbor_map"] as Array[StringName])
		host.free()
		hud.free()


class TestHarborWalk:
	extends UiWalkTest

	func test_shortcut_and_information_return_to_walk() -> void:
		if not ready_to_walk():
			return
		var ctx: FlowContext = session.ctx
		var city := ctx.services.city
		ctx.state.world.current_port_id = 0
		ctx.city_guide = Callable()
		city._walk = CityWalkRules.enter(data.city_map(0), 0)
		session.phase = GameFlow.Phase.PORT
		main.switch_stage(session.phase)
		var view := main.interaction.city_view as Hd2dCityView
		view.continuous_walk = true
		view.controls.continuous = true
		view.idle_frames = false
		var hud := main.presentation.hud
		var panel := main.map_panel
		city.run_walk(ctx, 0)
		await wait_process_frames(12)
		for from_menu: bool in [false, true]:
			panel.time_scale = 0.1 if from_menu else 0.0
			if from_menu:
				view.request_sidebar(&"info")
				await wait_process_frames(3)
				assert_eq(main.ui.menu_id, &"fleet.information")
				main.ui.submit(Choice.answer(InfoMenuFlow.HARBOR_MAP))
			else:
				await RealInput.press(self, hud.top_bar.port_map_button)
			assert_true(panel.is_open())
			if not panel.is_open():
				return
			panel._accept_at = 0
			var door: Vector2i = panel.labels[0]["cell"]
			await RealInput.click(get_tree(), get_viewport(), panel._label_boxes[0].get_center())
			if not panel.is_open() and panel.visible:
				await panel.closed
				await get_tree().process_frame
			assert_false(panel.is_open() or main.ui.active or hud.city_menu.open)
			assert_true(view.controls.waiting)
			assert_eq(view._goal, door)
			assert_true(view.walker.follower.active())
			for frame: int in 4:
				view._walk_frame(1.0 / 60.0)
			assert_almost_eq(view.walker.body.velocity.length(), Hd2dCityWalker.RUN_SPEED, 0.01)
			assert_eq(view.hero.animator.state, Hd2dSpriteAnimator.RUN)
			if from_menu:
				for frame: int in 400:
					if not view.walker.follower.active():
						break
					view._walk_frame(1.0 / 60.0)
				assert_eq(city._walk.position(), door)
				assert_false(view.controls.waiting, "进门已退出城市行走循环")
			else:
				# 轻推摇杆接管，档位只看手动输入，松手不再续跑。
				var stick := InputEventJoypadMotion.new()
				stick.axis = JOY_AXIS_LEFT_X
				stick.axis_value = 0.4
				get_viewport().push_input(stick)
				view._walk_frame(1.0 / 60.0)
				var walk_speed: float = Hd2dCityWalker.RUN_SPEED * Hd2dCityWalker.WALK_PACE
				assert_almost_eq(view.walker.body.velocity.length(), walk_speed, 0.01)
				assert_eq(view.hero.animator.state, Hd2dSpriteAnimator.WALK)
				stick.axis_value = 0.0
				get_viewport().push_input(stick)
			view._walk_frame(1.0 / 60.0)
			assert_false(view.walker.follower.active())
			assert_false(view.walker.path_run)
			assert_eq(view.walker.body.velocity, Vector2.ZERO)
			assert_eq(view.hero.animator.state, Hd2dSpriteAnimator.IDLE)
