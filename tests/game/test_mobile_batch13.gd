# 验收：ACC-X-DEVICE、ACC-X-PORTABLE、ACC-M02-TEXT
extends HdReleaseTest

const MIB: float = 1048576.0
const PHONES: Array[Array] = [
	[Vector2i(1334, 750), 2.0, Rect2i(0, 0, 1334, 708)],
	[Vector2i(1600, 720), 2.0, Rect2i(48, 0, 1552, 720)],
	[Vector2i(2340, 1080), 3.0, Rect2i(141, 0, 2199, 1017)],
	[Vector2i(2400, 1080), 3.0, Rect2i(88, 0, 2312, 1080)],
	[Vector2i(2556, 1179), 3.0, Rect2i(177, 0, 2379, 1116)],
]
const TABLETS: Array[Array] = [
	[Vector2i(3040, 1904), 2.75, Rect2i(0, 0, 3040, 1904)],
	[Vector2i(2360, 1640), 2.0, Rect2i(0, 0, 2360, 1600)],
	[Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496)],
	[Vector2i(2160, 1440), 2.0, Rect2i(54, 0, 2106, 1392)],
]
const DESKTOP: Array = [Vector2i(1920, 1080), 1.0, Rect2i(0, 0, 1920, 1080)]
var _host: GameUi
var _room: Rect2
var _touch: Callable
var _mobile: bool
var _form: int
var _art: ArtResolver
var _safe_source: Callable


func before_each() -> void:
	_touch = UiScale.touch_probe
	_mobile = UiScale.mobile_layout
	_form = UiScale.form_override
	_art = HdMenuLayout.art
	_safe_source = DisplayLayout._safe_area_source
	await super.before_each()
	UiScale.touch_probe = func() -> bool: return true
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	HdMenuLayout.art = ArtResolver.new()


func after_each() -> void:
	HdMenuLayout.art = _art
	UiScale.mobile_layout = _mobile
	UiScale.form_override = _form
	UiScale.touch_probe = _touch
	DisplayLayout.set_safe_area_source(_safe_source)
	await super.after_each()


func test_lazy_locale_pack_switch_and_original() -> void:
	var service: TextService = TextService.load_from(
		"res://tests/fixtures/nkp/text_data/text", true
	)
	assert_eq(service._packages.keys(), ["zh_Hans"])
	assert_true(service._fallbacks.is_empty())
	assert_eq(service.plain(TextRef.ui("test.ok")), "确定")
	assert_eq(service.plain(TextRef.of(&"only_original")), "原版")
	service.add_pack_texts({"zh_Hant": {"ext:item": "舊"}, "zh_Hans": {"ext:item": "简"}})
	service.add_pack_texts({"zh_Hant": {"ext:item": "新"}})
	service.set_locale(&"zh_Hant")
	assert_eq(service._packages.keys(), ["zh_Hant"])
	assert_true(service._fallbacks.is_empty())
	assert_eq(service.plain(TextRef.of(&"ext:item")), "新")
	assert_eq(service.plain(TextRef.ui("test.ok")), "確定")
	assert_eq(service.plain(TextRef.of(&"only_original")), "原版")
	service.set_locale(&"zh_Hans")
	assert_eq(service.plain(TextRef.of(&"ext:item")), "简")
	assert_eq(service.plain(TextRef.of(&"story:test.title")), "序章")


func test_locale_static_memory() -> void:
	var directory: String = "res://data/text"
	if not PackFiles.exists(directory.path_join("zh_hant_original.json")):
		pending("未安装完整语言数据")
		return
	var base: int = OS.get_static_memory_usage()
	var eager: TextService = TextService.load_from(directory, false)
	var full: int = OS.get_static_memory_usage() - base
	var previous: String = eager.self_name(&"zh_Hant")
	var simplified: Dictionary = eager._packages["zh_Hans"]
	var traditional: Dictionary = eager._packages["zh_Hant"]
	var simplified_count: int = simplified.size()
	var traditional_count: int = traditional.size()
	simplified = {}
	traditional = {}
	eager = null
	base = OS.get_static_memory_usage()
	var service: TextService = TextService.load_from(directory, true)
	var current: int = OS.get_static_memory_usage() - base
	print(
		(
			"B13 文本 Static MiB 全量 %.2f 当前 %.2f 节省 %.2f"
			% [full / MIB, current / MIB, (full - current) / MIB]
		)
	)
	assert_lt(current, full)
	simplified = service._packages["zh_Hans"]
	assert_eq(simplified.size(), simplified_count)
	simplified = {}
	assert_eq(service.self_name(&"zh_Hant"), previous)
	assert_eq(service._packages.keys(), ["zh_Hans"])
	assert_true(service._fallbacks.is_empty())
	service.set_locale(&"zh_Hant")
	assert_eq(service._packages.keys(), ["zh_Hant"])
	traditional = service._packages["zh_Hant"]
	assert_eq(traditional.size(), traditional_count)
	assert_eq(service.plain(TextRef.ui("locale.self_name")), previous)
	var initial: TextService = TextService.load_from(directory, true, "zh_hant")
	assert_eq(initial._packages.keys(), ["zh_Hant"])
	assert_true(initial._fallbacks.is_empty())


func _textures(art: ArtResolver, ids: Array, sampling: Dictionary) -> Vector3i:
	var textures: Dictionary = {}
	var bytes: int = 0
	var unique: int = 0
	for id: String in ids:
		var scene: PackedScene = Hd2dCityHouseModels._scene(art, id)
		assert_not_null(scene, id)
		var root: Node = scene.instantiate()
		var parts: Array = []
		Hd2dCityHouseModels._collect(root, Transform3D.IDENTITY, parts)
		var mesh: MeshInstance3D = parts[0][0]
		var mat: BaseMaterial3D = mesh.get_active_material(0) as BaseMaterial3D
		var flags: Array = [mat.texture_repeat, mat.texture_filter, mat.albedo_color]
		if sampling.has(id):
			var baseline: Array = sampling[id]
			assert_eq(flags, baseline, id)
		else:
			sampling[id] = flags
		var texture: Texture2D = mat.albedo_texture
		assert_not_null(texture, id)
		if texture != null:
			var cost: int = texture.get_width() * texture.get_height() * 4
			bytes += cost
			assert_true(texture.has_meta(ModelCpuData.ENCODED))
			if not textures.has(texture):
				textures[texture] = true
				unique += cost
		root.free()
	return Vector3i(textures.size(), bytes, unique)


func test_lisbon_textures_and_port_release() -> void:
	var art: ArtResolver = HdMenuLayout.art
	var models: Dictionary = Hd2dSceneDesc.new().read("city_prewarm.json").get("models", {})
	var ids: Array = models["0"]
	Hd2dCityHouseModels.warm(art, {}, -1, &"")
	var sampling: Dictionary = {}
	UiScale.mobile_layout = false
	var base: int = OS.get_static_memory_usage()
	Hd2dCityHouseModels.warm(art, {}, 0, &"")
	var full: int = OS.get_static_memory_usage() - base
	assert_eq(_textures(art, ids, sampling).x, ids.size())
	UiScale.mobile_layout = true
	Hd2dCityHouseModels.warm(art, {}, -1, &"")
	base = OS.get_static_memory_usage()
	Hd2dCityHouseModels.warm(art, {}, 0, &"")
	var used: int = OS.get_static_memory_usage() - base
	var tally: Vector3i = _textures(art, ids, sampling)
	print(
		(
			"B13 里斯本 %d 模型 %d 贴图 RGBA8 %.1f → %.1f MiB，Static +%.2f MiB"
			% [ids.size(), tally.x, tally.y / MIB, tally.z / MIB, used / MIB]
		)
	)
	print("B13 模型 Static 全量 %.2f MiB，节省 %.2f MiB" % [full / MIB, (full - used) / MIB])
	assert_eq(tally.x, 4)
	assert_lt(tally.z, tally.y)
	var next: Array = models["3"]
	var shared: String = ""
	var retired: String = ""
	for id: String in ids:
		if id in next:
			shared = id
		else:
			retired = id
	var keep: WeakRef = weakref(Hd2dCityHouseModels._scene(art, shared))
	var lease: PackedScene = Hd2dCityHouseModels._scene(art, retired)
	var old: WeakRef = weakref(lease)
	Hd2dCityHouseModels.warm(art, {}, 3, &"")
	assert_eq(Hd2dCityHouseModels.warmed_count(), next.size())
	assert_true(is_same(keep.get_ref(), Hd2dCityHouseModels._scene(art, shared)))
	assert_true(lease.can_instantiate())
	lease = null
	assert_true(old.get_ref() == null)
	Hd2dCityHouseModels.warm(art, {}, -1, &"")
	assert_eq(Hd2dCityHouseModels.warmed_count(), 0)
	assert_true(keep.get_ref() == null)
	print("B13 释放后 Static 增量 %.2f MiB" % ((OS.get_static_memory_usage() - base) / MIB))


func _open(spec: MenuSpec) -> void:
	if _host.active:
		_host.cancel()
		await wait_process_frames(1)
	var ask: Callable = func() -> void: await _host.choose(spec)
	ask.call()
	await wait_process_frames(3)


func _find(view: Control, key: String) -> Control:
	return view.find_child(key, true, false) as Control


func _row(kind: StringName, goods: int, amount: int) -> LootDeskRow:
	return LootDeskRow.of(ShipCargoAmount.new(kind, goods, amount))


func _ship(uid: int, capacity: int, used: int) -> LootDeskShip:
	var ship: LootDeskShip = LootDeskShip.new()
	ship.uid = uid
	ship.name = TextRef.ui("combat.loot.fleet")
	ship.capacity = capacity
	ship.used = used
	return ship


func _desk(stage: StringName) -> LootDeskSpec:
	var desk: LootDeskSpec = LootDeskSpec.start()
	desk.stage = stage
	desk.money = 1240
	desk.rows = [_row(&"food", -1, 30), _row(&"water", -1, 25), _row(&"goods", 0, 12)]
	desk.ships = [_ship(1, 100, 94), _ship(2, 100, 40)]
	desk.ship = 1
	var target: LootDeskTarget = LootDeskTarget.new()
	target.id = 77
	target.name = TextRef.ui("combat.loot.fleet")
	target.durability = 42
	target.max_durability = 80
	target.crew = 18
	desk.targets = [target]
	desk.capture_left = 1
	return desk


func _cabin() -> CabinSpec:
	var spec: CabinSpec = CabinSpec.make_cabins(TextRef.ui("shipyard.cabins.title"))
	spec.ship_name = TextRef.ui("common.yes")
	spec.crew_min = 15
	spec.crew_max = 90
	spec.gun_slots = 30
	spec.crew = 60
	spec.guns = 16
	spec.charge = true
	spec.preview = func(crew: int, guns: int) -> Dictionary:
		return {
			"valid": true,
			"cargo_capacity": 450 - crew - guns,
			"overload": false,
			"guns_removed": maxi(0, 16 - guns),
			"fee": 3200,
			"cash_after": 4580 - (3200),
		}
	return spec


func _device(profile: Array, percent: int) -> void:
	var pixels: Vector2i = profile[0]
	var factor: float = profile[1]
	var safe: Rect2i = profile[2]
	UiScale.mobile_layout = profile != DESKTOP
	DisplayLayout.set_safe_area_source(func() -> Array: return [safe, pixels, true])
	await use_size(pixels)
	UiScale.configure(factor, percent, Vector2(pixels))
	_room = DisplayLayout.control_safe_rect(Vector2(pixels))
	_host = GameUi.new()
	add_child(_host)
	_host.text_service = TextService.load_from("res://content/text", true)


func _hot(button: Control) -> void:
	var area: Rect2 = button.get_global_rect()
	assert_true(_room.grow(0.1).encloses(area), str(screen, button.name, area))
	if UiScale.mobile_layout:
		assert_gte(
			minf(area.size.x, area.size.y), UiScale.target() - 0.1, str(screen, button.name, area)
		)


func _margins(rect: Rect2) -> void:
	assert_true(_room.grow(0.1).encloses(rect), str(screen, rect))
	if UiScale.is_compact():
		assert_gte(rect.position.x - _room.position.x, _room.size.x * 0.05 - 0.1, str(screen, rect))
		assert_gte(_room.end.x - rect.end.x, _room.size.x * 0.05 - 0.1, str(screen, rect))
		assert_gte(rect.position.y - _room.position.y, _room.size.y * 0.07 - 0.1, str(screen, rect))
		assert_gte(_room.end.y - rect.end.y, _room.size.y * 0.07 - 0.1, str(screen, rect))


func _sheets() -> void:
	await _open(_cabin())
	var cabin: CabinView = A3Screens.of(_host).cabins
	var bench: Rect2 = _find(cabin, "Bench").get_global_rect()
	var group: Rect2 = bench.merge(_find(cabin, "HdTitle").get_global_rect())
	assert_true(_room.grow(1).encloses(group))
	assert_eq(UiGeometry.violations(cabin.ok_button(), &"primary", _room), PackedStringArray())
	for step: HdStepper in cabin.steppers():
		for part: Control in [step.minus, step.plus, step.slider, step.box]:
			_hot(part)
		assert_eq(UiGeometry.violations(step.plus, &"square", _room), PackedStringArray())
		assert_eq(UiGeometry.violations(step.minus, &"square", _room), PackedStringArray())
		assert_almost_eq(step.size.x, step.slider.size.x, 1.0)
	var capture: LootDeskSpec = _desk(&"capture")
	for i: int in 5:
		capture.rows.append(_row(&"goods", i + 1, 3))
	for i: int in 2:
		capture.ships.append(_ship(i + 3, 100, 50))
	for i: int in 4:
		capture.targets.append(capture.targets[0])
	await _open(capture)
	var view: LootDeskView = _host.loot_desk
	var sheet := _find(view, "LootCapture").get_global_rect()
	assert_true(_room.grow(1).encloses(sheet))
	assert_null(_find(view, "LootSheet"))
	_hot(_find(view, "LootCaptureFinish"))
	_hot(_find(view, "Close"))
	var scroll := view.stack.top().scroll
	var clip := scroll.get_global_rect()
	if UiScale.is_compact():
		for page: int in 2:
			var shown := 0
			for node: Node in view.stack.top().content_root.get_children():
				var card := (node as Control).get_global_rect()
				if clip.intersects(card):
					assert_true(clip.grow(1).encloses(card), str(screen, card, clip))
					shown += 1
			assert_eq(shown, 2, str(screen, page))
			scroll.scroll_vertical = 10000
			await wait_process_frames(2)
	print("B13 ", screen, " 舱室 ", group, " 俘获 ", sheet)
	_host.cancel()
	await wait_process_frames(2)


func _tutorial() -> void:
	var board: HdDuelDeckBoard = HdDuelDeckBoard.new()
	add_child(board)
	var table: DeckDuelFlow.Table = DeckDuelTutorial.arranged_table(DeckDuelTutorial.load_script())
	var spec: DeckDuelSpec = DeckDuelFlow.turn_spec(table, &"")
	spec.tutorial = DeckDuelTutorial.step_info(1, 11, "教学", DeckDuelTutorial.BUBBLE, "教学", ["rail"])
	board.show_spec(spec)
	await wait_process_frames(4)
	var lesson: HdDuelDeckTutorial = board.tutorial
	_hot(lesson._skip)
	if UiScale.is_compact():
		assert_gte(_room.end.x - lesson._skip.get_global_rect().end.x, _room.size.x * 0.05 - 0.1)
	spec.tutorial = DeckDuelTutorial.step_info(11, 11, "", DeckDuelTutorial.END, "", [])
	board.show_spec(spec)
	await wait_process_frames(6)
	_hot(lesson._start)
	_hot(lesson._again)
	_margins(lesson._rings[0].get_global_rect())
	if UiScale.is_compact():
		var seen: Dictionary = {}
		var bar: VScrollBar = lesson._end_scroll.get_v_scroll_bar()
		for part: Control in lesson._chart.get_children() + [lesson._rules]:
			if part.has_meta(&"page_gap"):
				continue
			lesson._end_scroll.ensure_control_visible(part)
			await wait_process_frames(2)
			var clip := lesson._end_scroll.get_global_rect()
			assert_true(clip.grow(1).encloses(part.get_global_rect()), str(screen, part, clip))
			seen[part] = true
		assert_eq(seen.size(), HdDuelDeckTutorial.CHART_ORDER.size() + 2, str(screen))
		print("B13 ", screen, " 速查页高 ", bar.page, " 总高 ", bar.max_value)
	board.queue_free()
	await wait_process_frames(2)


func _battle(percent: int) -> void:
	var hud: HdBattleHud = HdBattleHud.new()
	add_child(hud)
	hud.setup(HdMenuLayout.art, Theme.new(), _host.label, 1)
	var state: BattleHudState = BattleHudState.new()
	state.menu = CombatHudMenu.new()
	state.menu.id = &"combat.command"
	state.message = "战报"
	for index: int in 8:
		state.menu.options.append(CombatHudOption.make("指令", &"move", index))
	state.own = CombatHudUnit.new()
	state.enemy = CombatHudUnit.new()
	hud.show_state(state)
	await wait_process_frames(4)
	var commands: Rect2 = hud.command_panel.get_global_rect()
	var gear: Rect2 = Rect2(
		_room.end.x - PreferenceGear.slot_width(),
		_room.position.y,
		PreferenceGear.slot_width(),
		PreferenceGear.bottom()
	)
	assert_true(_room.encloses(commands), str(screen, commands))
	assert_eq(hud.buttons.size(), 8)
	for button: Button in hud.buttons:
		_hot(button)
	for obstacle: Rect2 in [
		hud.own_panel.get_global_rect(),
		hud.enemy_panel.get_global_rect(),
		gear,
		hud.message.get_global_rect()
	]:
		assert_false(commands.intersects(obstacle), str(screen, percent, commands, obstacle))
	if UiScale.mobile_layout:
		assert_gte(_room.end.x - commands.end.x, _room.size.x * 0.01)
	hud.orders.set_done_text("完成", "返回")
	hud.orders.show_orders("命令", [PackedStringArray(["目标", "旗舰"])])
	await wait_process_frames(4)
	var panel: Rect2 = hud.orders.panel.get_global_rect().merge(hud.orders.title.get_global_rect())
	for row: Button in hud.orders.rows + [hud.orders.done_button, hud.orders.back_button]:
		_hot(row)
	assert_true(_room.grow(0.1).encloses(panel))
	if UiScale.mobile_layout:
		assert_false(hud.command_panel.visible)
		if hud.enemy_panel.is_visible_in_tree():
			assert_false(panel.intersects(hud.enemy_panel.get_global_rect()), str(screen, panel))
		assert_gte(_room.end.x - panel.end.x, _room.size.x * 0.05 - 0.1)
		if UiScale.is_tablet():
			assert_almost_eq(panel.end.y, commands.end.y, 0.01)
			assert_almost_eq(_room.end.y - panel.end.y, ceilf(_room.size.y * 0.055), 0.01)
		else:
			assert_gte(_room.end.y - panel.end.y, _room.size.y * 0.07 - 0.1)
		for obstacle: Rect2 in [
			gear, hud.message.get_global_rect(), hud.own_panel.get_global_rect()
		]:
			assert_false(panel.intersects(obstacle), str(screen, percent, panel, obstacle))
	hud.orders.close()
	assert_true(hud.enemy_panel.visible)
	assert_true(hud.command_panel.visible)
	print("B13 ", screen, " 倍率 ", percent, " 指令 ", commands, " 命令 ", panel)
	hud.queue_free()
	await wait_process_frames(2)


func test_phone_tablet_and_touch_desktop() -> void:
	for profile: Array in PHONES + TABLETS + [DESKTOP]:
		await _device(profile, 100)
		if profile in PHONES or profile == TABLETS[0] or profile == DESKTOP:
			await _sheets()
			await _tutorial()
		await _battle(100)
		_host.queue_free()
		await wait_process_frames(2)
		if profile in TABLETS:
			await _device(profile, 150)
			await _battle(150)
			_host.queue_free()
			await wait_process_frames(2)
