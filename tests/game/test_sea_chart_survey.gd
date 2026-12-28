# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT、ACC-X-DEVICE、ACC-X-PORTABLE
# 12.26 反馈第 4 批：实测测绘框与规则位图一致，开关不写存档、不选择格子。
extends HdReleaseTest

const SEA := "res://game/scenes/hd2d/sea.tscn"
const Survey = preload("res://game/ui/hud/sea_chart_survey.gd")
const SIZES := [
	Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1600), Vector2i(2400, 1080)
]
var _ui: GameUi
var _chart: SeaChartView
var _owner: GameUiCoordinator
var _mobile: bool
var _probe: Callable
var _safe: Callable
var _art: ArtResolver
var _answers: Array[Choice] = []


func before_each() -> void:
	await super.before_each()
	_mobile = UiScale.mobile_layout
	_probe = UiScale.touch_probe
	_safe = DisplayLayout._safe_area_source
	_art = HdMenuLayout.art
	UiScale.mobile_layout = false
	HdMenuLayout.art = ArtResolver.new()
	_ui = GameUi.new()
	add_child_autofree(_ui)
	_ui.text_service = TextService.load_from("res://content/text")
	_owner = autofree(GameUiCoordinator.new())
	_owner.session = GameSession.new(
		GameData.load_from(SyntheticData.write_package()),
		ScriptedInteraction.new([], fail_test),
		EventBus.new()
	)
	assert_true(_owner.session.reset_title())
	_ui.navigation.coordinator = _owner
	_chart = _ui.sea_chart
	_answers.clear()


func after_each() -> void:
	if _ui.active:
		_ui.release_for_quit()
	_ui.navigation.coordinator = null
	UiScale.mobile_layout = _mobile
	UiScale.touch_probe = _probe
	DisplayLayout.set_safe_area_source(_safe)
	HdMenuLayout.art = _art
	await super.after_each()


func _spec() -> SeaChartSpec:
	var spec := SeaChartSpec.new()
	spec.id = SeaChartSpec.SELECT
	spec.title = TextRef.ui("hud.chart")
	spec.fleet_position = Vector2i(2159, 1079)
	spec.cell = SeaChartRules.start_cell(spec.fleet_position)
	spec.charted = _owner.session.ctx.state.world.charted_cells.duplicate()
	var tiles := PackedByteArray()
	tiles.resize(2160 * 1080)
	spec.map = WorldMapDef.new(2160, 1080, tiles)
	return spec


func _open() -> void:
	var ask := func() -> void: _answers.append(await _ui.choose(_spec()))
	ask.call()
	await wait_process_frames(3)


func test_coverage_agrees_with_reveal_at_meridians_and_poles() -> void:
	var camera := SeaChartCamera.new()
	var size := Vector2(1800, 900)
	for pos: Vector2i in [
		Vector2i.ZERO,
		Vector2i(2159, 1079),
		Vector2i(1440, 530),
		Vector2i(23, 24),
		Vector2i(24, 24),
		Vector2i(121, 358)
	]:
		var world := WorldState.new()
		world.charted_cells.resize(96 * 45)
		world.charted_cells.fill(false)
		ChartRules.reveal(world, pos)
		var frames := Survey.coverage(pos, camera, size)
		var covered: Array[Vector2i] = []
		var revealed: Array[Vector2i] = []
		for y: int in 45:
			for x: int in 90:
				if world.charted_cells[y * 96 + x]:
					revealed.append(Vector2i(x, y))
				var point := (Vector2(SeaChartView.display_column(x), y) + Vector2.ONE * 0.5) * 20
				for frame: Rect2 in frames:
					if frame.has_point(point):
						covered.append(Vector2i(x, y))
		assert_eq(covered, revealed, str(pos))
		for frame: Rect2 in frames:
			assert_almost_eq(frame.size.x, 60.0, 0.001)
			assert_gte(frame.position.y, -0.001)
			assert_lte(frame.end.y, size.y + 0.001)


func test_shader_region_and_coverage_share_grid_origin_after_pan_and_zoom() -> void:
	await _open()
	var size := _chart._overlay.size
	var camera := _chart.camera
	for zoom: float in [1.0, 2.75, 8.25, 16.0]:
		camera.zoom = zoom
		camera.center = Vector2(0.003, 0.5)
		camera.pan(Vector2(-3.5, 1.25), size)
		_chart._refresh_camera()
		var region: Vector4 = _chart._material.get_shader_parameter(&"region")
		var frames := Survey.coverage(Vector2i(1441, 539), camera, size)
		assert_false(frames.is_empty())
		for frame: Rect2 in frames:
			for point: Vector2 in [frame.position, frame.end]:
				var uv := Vector2(region.x, region.y) + point / size * Vector2(region.z, region.w)
				assert_almost_eq(uv.x * 90, roundf(uv.x * 90), 0.0001)
				assert_almost_eq(uv.y * 45, roundf(uv.y * 45), 0.0001)
			assert_almost_eq(frame.size.x, size.x * zoom / 30, 0.001)


func test_report_uses_counter_even_after_finish_and_never_overflows() -> void:
	var world := _owner.session.ctx.state.world
	world.charted_cells.resize(4320)
	ChartRules.finish(world)
	for count: int in [0, 3299, 3300, 4050]:
		world.total_charted = count
		var before := world.to_dict()
		_chart.present(_spec())
		var tools := _chart._drawer.survey
		assert_eq(tools.total, count)
		assert_string_contains(tools.progress.text, " / 3,300")
		assert_eq(tools.progress.text.ends_with("100%"), count >= 3300)
		assert_lt(tools.progress.get_global_rect().end.x, _chart._title.global_position.x)
		assert_eq(world.to_dict(), before)


func _tap(button: Button) -> void:
	for down: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = button.get_global_rect().get_center()
		event.position.y = button.global_position.y + 2.0  # 牌面外仍在触控热区内
		event.pressed = down
		get_viewport().push_input(event, true)
	await wait_process_frames(2)


func test_safe_layout_and_real_pointer_at_four_sizes() -> void:
	_owner.session.ctx.state.world.total_charted = 4050
	await _open()
	var tools := _chart._drawer.survey
	for pixels: Vector2i in SIZES:
		var mobile := pixels.x >= 2400
		var density := 3.0 if pixels.x == 2400 else (2.5 if mobile else 1.0)
		UiScale.mobile_layout = mobile
		UiScale.touch_probe = func() -> bool: return mobile
		var safe := Rect2i(Vector2i.ZERO, pixels)
		DisplayLayout.set_safe_area_source(func() -> Array: return [safe, pixels, mobile])
		await use_size(pixels)
		UiScale.configure(density, 100, Vector2(pixels))
		UiScale.announce()
		await wait_process_frames(3)
		var paper := (_chart._under.get_node("Paper") as Control).get_global_rect()
		var occupied: Array[Control] = [
			_chart._above.get_node("Title") as Control,
			_chart._overlay,
			_chart._back,
			_chart._drawer.entry,
			_chart._drawer.legend
		]
		occupied.append_array(_chart._zoom_buttons)
		for control: Control in [tools.grid, tools.sea, tools.progress]:
			var rect := control.get_global_rect()
			assert_true(Rect2(safe).encloses(rect), str(pixels, rect))
			assert_true(paper.encloses(rect), str(pixels, paper, rect))
			for other: Control in occupied:
				assert_false(rect.intersects(other.get_global_rect()), str(pixels, other.name))
			occupied.append(control)
		for button: Button in [tools.grid, tools.sea]:
			assert_gte(button.size.y, 48 * density if mobile else 44.0)
			assert_gte(button.size.x, button.size.y)
			if mobile:
				var skin := button.get_theme_stylebox(&"normal") as HdSurface
				var face := skin.face_rect(button.get_global_rect())
				assert_almost_eq(face.size.y, 36.0 * density, 0.01)
				assert_gt(_chart._overlay.global_position.y - face.end.y, 8.0 * density)
				await _tap(button)
			else:
				await click_control(button)
		assert_eq(tools.grid_on, SIZES.find(pixels) % 2 == 0)
		assert_ne(tools.sea_on, tools.grid_on)
		var drawn: bool = _chart._material.get_shader_parameter(&"survey_grid")
		assert_eq(drawn, tools.grid_on)
		assert_true(_answers.is_empty())


func test_g_toggle_not_forwarded_to_lookup_or_detail() -> void:
	await _open()
	var key := InputEventKey.new()
	key.keycode = KEY_G
	key.pressed = true
	get_viewport().push_input(key, true)
	assert_true(_chart._drawer.survey.grid_on)
	await click_control(_chart._drawer.entry)
	assert_true(_chart._drawer.mask.visible)
	get_viewport().push_input(key, true)
	assert_true(_chart._drawer.survey.grid_on)
	var detail := _spec()
	detail.detail = true
	_chart.present(detail)
	assert_false(_chart._drawer.survey.is_visible_in_tree())


func test_sea_texture_is_incremental_and_fades_on_reveal_only() -> void:
	var session := _owner.session
	var world := session.ctx.state.world
	world.charted_cells.resize(4320)
	world.charted_cells.fill(false)
	world.total_charted = 0
	world.charted_cells[92] = true
	var player := session.ctx.state.player_fleet()
	player.world_x = 23
	player.world_y = 48
	ChartRules.reveal(world, Vector2i(23, 48))
	var scene: Node = (load(SEA) as PackedScene).instantiate()
	add_child_autofree(scene)
	var view := scene.get_node("View") as Hd2dSeaView
	_owner.view = view
	view.configure(session, null)
	view.enter(session.ctx.state)
	var layer := view.ground.survey
	layer.set_enabled(view, true)
	await _open()
	var before := world.to_dict()
	await click_control(_chart._drawer.survey.sea)
	assert_null(layer.texture)
	await click_control(_chart._drawer.survey.sea)
	assert_eq(world.to_dict(), before)
	assert_not_null(layer.texture)
	assert_eq(layer.texture.get_size(), Vector2(90, 45))
	assert_eq(layer.texture.get_format(), Image.FORMAT_R8)
	assert_eq(layer._bits.size(), 4050)
	assert_eq(layer._bits.count(255), 9)
	assert_eq(layer._bits[89 + 90], 255)
	assert_false(layer.is_processing())
	var original := layer.texture
	player.world_x = 24
	view.refresh()
	assert_null(layer._fade)
	ChartRules.reveal(world, Vector2i(24, 48))
	var count := world.total_charted
	layer.sync(view)
	assert_same(original, layer.texture)
	assert_eq(layer._pending.size(), 3)
	assert_eq(layer._bits[2 + 90], 1)
	var fade := layer._fade
	layer.sync(view)
	assert_same(fade, layer._fade)
	fade.custom_step(0.25)
	assert_almost_eq(layer._phase, 0.5, 0.001)
	player.world_x = 48
	ChartRules.reveal(world, Vector2i(48, 48))
	view.refresh()
	assert_eq(layer._pending.size(), 6)
	assert_eq(layer._bits[2 + 90], 128)
	layer._fade.custom_step(0.51)
	assert_eq(layer._phase, 1.0)
	assert_eq(world.total_charted, count + 3)
	var replacement := WorldState.new()
	replacement.charted_cells.resize(4320)
	replacement.charted_cells.fill(false)
	replacement.total_charted = world.total_charted
	session.ctx.state.world = replacement
	layer.sync(view)
	assert_eq(layer._bits.count(0), 4050)
	assert_true(layer._pending.is_empty())
	await click_control(_chart._drawer.survey.sea)
	assert_false(layer.enabled)
	assert_eq(layer._world_id, 0)


func test_streamed_water_shares_survey_without_extra_meshes() -> void:
	var session := _owner.session
	var fleet := session.ctx.state.player_fleet()
	fleet.world_x = 1
	fleet.world_y = 10
	var scene: Node = (load(SEA) as PackedScene).instantiate()
	add_child_autofree(scene)
	var view := scene.get_node("View") as Hd2dSeaView
	view.configure(session, HdMenuLayout.art)
	view.enter(session.ctx.state)
	var layer := view.ground.survey
	var deadline := Time.get_ticks_msec() + 20000
	while not view.ground.is_ready_at(view._position) and Time.get_ticks_msec() < deadline:
		await wait_process_frames(1)
	assert_true(view.ground.is_ready_at(view._position))
	var terrain := view.ground.terrain
	var materials := terrain.all_water_materials()
	assert_gte(materials.size(), 2, "大西洋接缝两侧")
	assert_false(layer.enabled)
	assert_null(layer.texture)
	assert_true(layer._bits.is_empty())
	assert_false(layer.is_processing())
	var meshes := terrain.find_children("*", "MeshInstance3D", true, false)
	var world := session.ctx.state.world
	world.charted_cells.resize(4320)
	world.charted_cells.fill(false)
	world.total_charted = 0
	layer.set_enabled(view, true)
	assert_eq(terrain.find_children("*", "MeshInstance3D", true, false), meshes)
	assert_null(terrain.find_child("Survey", true, false))
	for material: ShaderMaterial in materials:
		assert_same(material.shader, Hd2dSeaShared.WATER_SHADER)
		assert_false(material.shader.code.contains("ALPHA"))
		assert_false(material.shader.code.contains("depth_draw_never"))
		var on: bool = material.get_shader_parameter(&"survey_fog_on")
		var bitmap: Texture2D = material.get_shader_parameter(&"survey")
		assert_true(on)
		assert_same(bitmap, layer.texture)
	ChartRules.reveal(world, view._position)
	layer.sync(view)
	layer._fade.pause()
	layer._fade.custom_step(0.25)
	for material: ShaderMaterial in materials:
		var phase: float = material.get_shader_parameter(&"survey_phase")
		assert_almost_eq(phase, 0.5, 0.001)
	# 淡出中途回收区块，后载的水面接上同一进度。
	terrain.suspend()
	terrain.resume()
	deadline = Time.get_ticks_msec() + 20000
	while not terrain.is_ready_at(view._position) and Time.get_ticks_msec() < deadline:
		await wait_process_frames(1)
	var reloaded := terrain.all_water_materials()
	assert_gte(reloaded.size(), 2)
	for material: ShaderMaterial in reloaded:
		assert_false(material in materials)
		var on: bool = material.get_shader_parameter(&"survey_fog_on")
		var bitmap: Texture2D = material.get_shader_parameter(&"survey")
		var phase: float = material.get_shader_parameter(&"survey_phase")
		assert_true(on)
		assert_same(bitmap, layer.texture)
		assert_almost_eq(phase, 0.5, 0.001)
	layer._fade.custom_step(0.25)
	for material: ShaderMaterial in reloaded:
		var phase: float = material.get_shader_parameter(&"survey_phase")
		assert_eq(phase, 1.0)
	layer.set_enabled(view, false)
	assert_null(layer.texture)
	assert_null(layer._fade)
	assert_true(layer._bits.is_empty())
	for material: ShaderMaterial in reloaded:
		var on: bool = material.get_shader_parameter(&"survey_fog_on")
		var bitmap: Texture2D = material.get_shader_parameter(&"survey")
		var phase: float = material.get_shader_parameter(&"survey_phase")
		assert_false(on)
		assert_null(bitmap)
		assert_eq(phase, 1.0)
	scene.free()
	await wait_process_frames(1)


func test_preferences_restore_before_chart_and_reset_at_sea() -> void:
	var backend := MemorySaveBackend.new()
	_owner.settings = AppSettings.new(backend)
	_owner.preferences = _owner.settings.load_settings()
	_owner.preferences["text_speed"] = 4
	var main := GameMain.new()
	autofree(main)
	main.preferences = _owner.preferences.duplicate(true)
	_owner.preferences_changed.connect(main._preferences_changed)
	# 冷启首次进海，未打开海图就应有柔雾。
	var scene: Node = (load(SEA) as PackedScene).instantiate()
	add_child_autofree(scene)
	var view := scene.get_node("View") as Hd2dSeaView
	view.configure(_owner.session, null)
	view.enter(_owner.session.ctx.state)
	main.stage = scene
	main._apply_sea_preferences(view)
	assert_true(view.ground.survey.enabled)
	assert_not_null(view.ground.survey.texture)
	await _open()
	var tools := _chart._drawer.survey
	assert_string_contains(tools.grid.text, "网格 · 关")
	assert_string_contains(tools.sea.text, "迷雾 · 开")
	var hints: Array = _chart._hint_sets()[&"keyboard"]
	assert_true(hints.has(["", "G", "网格"]))
	await click_control(tools.grid)
	await click_control(tools.sea)
	var saved_grid: bool = main.preferences["sea_chart_grid"]
	assert_true(saved_grid)
	var saved_fog: bool = main.preferences["sea_survey_fog"]
	assert_false(saved_fog)
	assert_null(view.ground.survey.texture)
	# 新建偏好后端，确认玩家显式关闭后重新进海仍然关闭。
	_owner.settings = AppSettings.new(backend)
	_owner.preferences = _owner.settings.load_settings()
	main.preferences = _owner.preferences.duplicate(true)
	view.ground.survey.set_enabled(view, true)
	main._apply_sea_preferences(view)
	assert_false(view.ground.survey.enabled)
	assert_null(view.ground.survey.texture)
	tools.grid_on = false
	tools.sea_on = true
	_chart.present(_spec())
	assert_true(tools.grid_on)
	assert_false(tools.sea_on)
	var drawn: bool = _chart._material.get_shader_parameter(&"survey_grid")
	assert_true(drawn)
	_ui.hold.take(_ui, &"preferences")
	var panel := PreferencesPanel.new()
	panel.platform = DesktopPlatformServices.new()
	var modal := CanvasLayer.new()
	modal.layer = 20
	add_child_autofree(modal)
	modal.add_child(panel)
	panel.changed.connect(_owner._save_preferences)
	panel.open(_owner.preferences, _ui.text_service)
	panel.fit_area(get_viewport().get_visible_rect())
	await wait_process_frames(2)
	await RealInput.press(self, panel._tabs[2])
	assert_eq(panel.page, 2)
	var fog: Button = panel._column.get_node(^"SeaSurveyFog")
	var grid: Button = panel._column.get_node(^"SeaChartGrid")
	assert_eq(fog.text, "海上迷雾：关")
	assert_eq(grid.text, "海图网格：开")
	for row: Button in [fog, grid, fog, grid]:
		panel._frame_scroll.reveal(row)
		await wait_process_frames(3)
		var selected: int = row.get_meta(&"selected")
		var option := 1 - selected
		var part: Button = row.get_node("SettingsRow/Value/Option%d" % option)
		await RealInput.press(self, part)
		var fog_on: bool = panel.values["sea_survey_fog"]
		var grid_on: bool = panel.values["sea_chart_grid"]
		assert_eq(fog_on if row == fog else grid_on, option == 1)
		assert_eq(view.ground.survey.texture != null, fog_on)
		assert_eq(tools.sea_on, fog_on)
		assert_eq(tools.grid_on, grid_on)
		drawn = _chart._material.get_shader_parameter(&"survey_grid")
		assert_eq(drawn, grid_on)
		assert_string_contains(tools.sea.text, "迷雾 · 开" if fog_on else "迷雾 · 关")
		assert_string_contains(tools.grid.text, "网格 · 开" if grid_on else "网格 · 关")
	await RealInput.press(self, panel._restore)
	assert_true(panel._restore_prompt.visible)
	await RealInput.press(self, panel._restore_prompt.yes_button())
	assert_false(panel._restore_prompt.visible)
	var updated := AppSettings.new(backend).load_settings()
	var speed: int = updated["text_speed"]
	assert_eq(speed, 4, "画面页不重置游戏页")
	assert_eq(updated, _owner.preferences)
	panel.hide()
	_ui.hold.release(_ui, &"preferences")
	assert_false(tools.grid_on)
	assert_true(tools.sea_on)
	assert_true(view.ground.survey.enabled)
	assert_not_null(view.ground.survey.texture)
	assert_string_contains(tools.sea.text, "迷雾 · 开")
	assert_string_contains(tools.grid.text, "网格 · 关")
	drawn = _chart._material.get_shader_parameter(&"survey_grid")
	assert_false(drawn)
	_chart.present(_spec())
	assert_false(tools.grid_on)
	assert_true(tools.sea_on)
	drawn = _chart._material.get_shader_parameter(&"survey_grid")
	assert_false(drawn)
