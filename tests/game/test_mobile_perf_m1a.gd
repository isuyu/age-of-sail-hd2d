# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT、ACC-X-DEVICE
# M1-A：移动端全屏遮挡、绘景回收和每拍更新次数。音乐用空流，不播放。
extends HdReleaseTest

# GUT 切换 user:// 后，渲染器仍按启动时的目录结构写缓存。只在测试目录补空目录。
static var _shader_cache := OS.get_user_data_dir().path_join("shader_cache")
var _mobile: bool


class Tracks:
	extends MusicPlayer

	func read_stream(_relative: String) -> AudioStreamOggVorbis:
		return AudioStreamOggVorbis.new()


func before_all() -> void:
	if DisplayServer.get_name() != "headless":
		_mirror_directories(_shader_cache, OS.get_user_data_dir().path_join("shader_cache"))


func _mirror_directories(source: String, target: String) -> void:
	if source == target or not DirAccess.dir_exists_absolute(source):
		return
	DirAccess.make_dir_recursive_absolute(target)
	for child: String in DirAccess.get_directories_at(source):
		_mirror_directories(source.path_join(child), target.path_join(child))


func before_each() -> void:
	_mobile = UiScale.mobile_layout
	await super.before_each()
	UiScale.mobile_layout = true


func after_each() -> void:
	UiScale.mobile_layout = _mobile
	await super.after_each()


func _boot() -> GameMain:
	var packed: PackedScene = load("res://game/main.tscn")
	var main := packed.instantiate() as GameMain
	main.injected_data = GameData.load_from(SyntheticData.write_package())
	main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		fail_test
	)
	add_child_autofree(main)
	await wait_process_frames(3)
	return main


func test_shared_ui_art_and_mobile_cover_lifecycle() -> void:
	var main := await _boot()
	var coordinator := main.presentation
	var art := coordinator.resolver
	for other: ArtResolver in [
		main.interaction.portraits.resolver,
		main.autosave_badge._art,
		main.notice_cards._art,
		main.major_cards._art,
		main.map_panel.art,
		(main.story.presenter as StoryOverlay).resolver,
		main.replay._art
	]:
		assert_same(art, other)
	assert_ne(art, main._stage_resolver())
	var viewport := get_viewport()
	main.switch_stage(GameFlow.Phase.PORT)
	main._curtain.cover()
	coordinator.loading.show()
	coordinator._sync_3d()
	assert_false(viewport.disable_3d, "加载预热需要真实绘制")
	coordinator.loading.hide()
	main._curtain.hide()
	var facility := main.ui.facility_view
	assert_true(facility.open_facility(art, &"bank", 0, "里斯本", "银行", "1", 10))
	assert_true(viewport.disable_3d)
	assert_null(facility.gamble._background.texture)
	var first := facility.background.texture
	facility.close_facility()
	assert_false(viewport.disable_3d)
	assert_null(facility.background.texture)
	assert_true(facility.open_facility(art, &"bank", 0, "里斯本", "银行", "1", 10))
	assert_same(first, facility.background.texture)
	assert_true(viewport.disable_3d, "复用同尺寸背景仍立即停绘")
	facility.gamble._begin(&"blackjack")
	assert_not_null(facility.gamble._background.texture)
	facility.gamble.end()
	assert_null(facility.gamble._background.texture)
	facility.close_facility()
	assert_false(viewport.disable_3d)
	var backdrop := FacilityStoryBackdrop.of(coordinator)
	backdrop.picture.texture = first
	backdrop.picture.show()
	assert_true(viewport.disable_3d)
	backdrop.picture.size.x *= 0.5
	coordinator._sync_3d()
	assert_false(viewport.disable_3d, "半屏底图保留街景")
	backdrop.picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.picture.modulate.a = .5
	coordinator._sync_3d()
	assert_false(viewport.disable_3d)
	backdrop.picture.modulate.a = 1.
	coordinator._sync_3d()
	assert_true(viewport.disable_3d)
	coordinator._notification(NOTIFICATION_WM_CLOSE_REQUEST)
	assert_false(viewport.disable_3d)
	coordinator._sync_3d()
	main.switch_stage(GameFlow.Phase.SEA)
	assert_false(viewport.disable_3d)
	backdrop.picture.hide()
	await wait_process_frames(2)


func _open_harbor(main: GameMain) -> void:
	main.switch_stage(GameFlow.Phase.PORT)
	main.presentation.loading.hide()
	main._curtain.hide()
	var facility := main.ui.facility_view
	var art := main.presentation.resolver
	assert_true(facility.open_facility(art, &"harbor", 0, "里斯本", "码头", "1", 10))
	assert_true(main.presentation._paused_3d)
	assert_true(get_viewport().disable_3d)


func test_harbor_departure_reveals_sea_after_loading_pulse() -> void:
	var main := await _boot()
	_open_harbor(main)
	main.session.ctx.state.world.current_port_id = -1
	main.session.ctx.events.emit(&"app.phase_changed", {"phase": GameFlow.Phase.SEA})
	var sea := main.interaction.sea_view as Hd2dSeaView
	assert_gt(LoadingPulse.frames, 0)
	assert_false(LoadingPulse.active())
	assert_false(main.presentation._paused_3d)
	assert_false(get_viewport().disable_3d, "切海后主视口立即恢复绘制")
	# enter 先于 attach_view，下一拍由海面重新检查叠层。
	for frame: int in GameMain.LOADING_FRAME_CAP:
		await get_tree().process_frame
		if not main.presentation.loading.visible and (sea._covered or not sea.cover.visible):
			break
	assert_false(sea._covered, "无战斗叠层时不得挂起海面")
	assert_false(sea.cover.visible, "海面区块就绪后揭幕")
	assert_false(main._curtain.visible)
	assert_false(main.presentation.loading.visible)


func test_harbor_pulse_restores_title_and_port() -> void:
	var main := await _boot()
	var coordinator := main.presentation
	var viewport := get_viewport()
	for phase: int in [GameFlow.Phase.TITLE, GameFlow.Phase.PORT]:
		_open_harbor(main)
		main._show_loading()
		LoadingPulse.start(coordinator.loading)
		assert_true(coordinator._paused_3d, "补画不能提前改写设施停绘状态")
		main.switch_stage(phase)
		LoadingPulse.stop()
		assert_false(viewport.disable_3d, "返标题或读档进城时恢复绘制")
		main.ui.facility_view.close_facility()


func test_harbor_pulse_keeps_explicit_restore_and_battle_changes() -> void:
	var main := await _boot()
	_open_harbor(main)
	var coordinator := main.presentation
	var viewport := get_viewport()
	main._show_loading()
	var restore := func() -> void: coordinator._sync_3d(true)
	RenderingServer.frame_pre_draw.connect(restore, CONNECT_ONE_SHOT)
	LoadingPulse.start(coordinator.loading)
	LoadingPulse.stop()
	assert_false(viewport.disable_3d, "补画结束不能撤销中途的显式恢复")
	var battle := Hd2dOverlayViewport.new()
	battle.hide()
	add_child_autofree(battle)
	RenderingServer.frame_pre_draw.connect(battle.show, CONNECT_ONE_SHOT)
	LoadingPulse.start(coordinator.loading)
	LoadingPulse.stop()
	assert_true(viewport.disable_3d, "补画结束不能覆盖新开的战斗叠层")
	coordinator._sync_3d(true)
	assert_true(viewport.disable_3d, "战斗叠层仍须停绘主视口")
	battle.hide()
	assert_false(viewport.disable_3d)
	viewport.disable_3d = true
	coordinator._sync_3d()
	assert_false(viewport.disable_3d, "缓存未变也要纠正视口失步")


func test_thumbnail_interval_and_stage_reset() -> void:
	var thumb := SaveThumbnail.new()
	thumb.capture(null)
	thumb.capture(null)
	assert_eq(thumb.grabs, 1)
	assert_eq(thumb.skipped, 1)
	thumb._captured_at -= SaveThumbnail.MOBILE_INTERVAL
	thumb.capture(null)
	assert_eq(thumb.grabs, 2)
	thumb.enter_stage(GameFlow.Phase.SEA, null)
	await wait_process_frames(2)
	thumb.capture(null)
	assert_eq(thumb.grabs, 3)


func test_music_lru_keeps_playing_and_recent() -> void:
	var player := Tracks.new()
	add_child_autofree(player)
	var first := player._cached_stream("a")
	player.stream_player.stream = first
	var second := player._cached_stream("b")
	player._cached_stream("c")
	assert_same(second, player._cached_stream("b"))
	player._cached_stream("d")
	assert_eq(player._streams.size(), 3)
	assert_false(player._streams.has("c"))
	assert_same(first, player.stream_player.stream)
	var playing: AudioStreamOggVorbis = player._streams["a"]
	assert_same(first, playing)


func test_hud_batch_and_sea_pair() -> void:
	var main := await _boot()
	var state := main.session.ctx.state
	var world: WorldService = main.session.ctx.services.world
	state.world.current_port_id = -1
	world.sea_origin = Vector2i(3, 2)
	main.switch_stage(GameFlow.Phase.SEA)
	var hud := main.presentation.hud
	main.presentation.story_flash._until = 1
	main.presentation._hud_stale = false
	main.presentation._process(0.0)
	assert_false(main.presentation._hud_stale, "港内过期的目标闪现不应在海上每帧触发刷新")
	var fleet := hud.fleet_bar
	var top := hud.top_bar
	var art := main.presentation.resolver
	HudStatus.update(hud, main.session, main.ui, art)
	fleet.arrangements = 0
	top.arrangements = 0
	HudStatus.update(hud, main.session, main.ui, art)
	assert_eq(fleet.arrangements, 0)
	assert_eq(top.arrangements, 0)
	assert_true(hud._label.is_valid(), "从标题直接进入海面也要有菜单文案")
	state.calendar.tick += 1
	state.voyage.wind_speed = (state.voyage.wind_speed + 1) % 8
	HudStatus.update(hud, main.session, main.ui, art)
	assert_eq(fleet.arrangements, 1)
	assert_eq(top.arrangements, 1)
	var view := main.interaction.sea_view as Hd2dSeaView
	var moved := GameEvent.new()
	moved.type = &"voyage.moved"
	var window := GameEvent.new()
	window.type = &"world.sea_view"
	var count := view._pace.refreshes
	view.on_event(moved)
	assert_eq(view._pace.refreshes, count + 1)
	world.sea_origin += Vector2i.RIGHT
	state.voyage.anomaly = 3
	view.on_event(window)
	assert_eq(view._pace.refreshes, count + 1)
	assert_eq(view.origin, world.sea_origin)
	assert_eq(view._weather, &"fog")
	await wait_process_frames(1)
	view.on_event(window)
	view.on_event(moved)
	assert_eq(view._pace.refreshes, count + 2)


func test_port_catalog_reused_and_weather_stays_clean() -> void:
	var data := GameData.load_from(SyntheticData.write_package())
	var entries := Hd2dSeaPortLabels.catalog(data)
	assert_false(entries.is_empty())
	assert_true(is_same(entries, Hd2dSeaPortLabels.catalog(data)))
	var second := GameData.load_from(SyntheticData.write_package())
	assert_false(is_same(entries, Hd2dSeaPortLabels.catalog(second)))
	var surface := Hd2dSeaSurface.new()
	add_child_autofree(surface)
	surface.set_weather(&"clear", 1, 3)
	surface._dirty = false
	surface.set_weather(&"clear", 1, 3)
	assert_false(surface._dirty)
	surface.set_weather(&"clear", 2, 3)
	assert_true(surface._dirty)


func test_same_cell_labels_reflect_discovery_and_renaming() -> void:
	var data := GameData.load_from(SyntheticData.write_package())
	var first: Dictionary = Hd2dSeaPortLabels.catalog(data)[0]
	var cell: Vector2i = first["cell"]
	var location := PortLocation.new()
	location.id = first["id"]
	var labels := Hd2dSeaPortLabels.new()
	add_child_autofree(labels)
	labels.fade_seconds = 0.0
	var window := Rect2i(cell, Vector2i(24, 24))
	labels.update(data, [location], window, cell, cell, true, false, 1.0)
	assert_false(labels.plates.has(location.id))
	location.known = true
	location.custom_name = "新港"
	labels.update(data, [location], window, cell, cell, true, false, 1.0)
	var plate: PanelContainer = labels.plates[location.id]
	var caption := plate.get_child(0) as Label
	assert_eq(caption.text, "新港")
	location.custom_name = "改名港"
	labels.update(data, [location], window, cell, cell, true, false, 1.0)
	assert_eq(caption.text, "改名港")


func test_villages_same_count_different_discoveries() -> void:
	var state := GameState.new()
	var first := DiscoveryState.new()
	var second := DiscoveryState.new()
	second.id = 1
	state.discoveries = [first, second]
	var layer := Hd2dSeaVillageLayer.new()
	var marker := Node3D.new()
	add_child_autofree(marker)
	marker.set_meta(&"discovery_id", first.id)
	layer._nodes.append(marker)
	first.rumor = true
	layer.sync_state(state)
	assert_true(marker.visible)
	var nodes := layer._nodes
	layer.sync_state(state)
	assert_true(is_same(nodes, layer._nodes))
	first.excluded = true
	second.discovered = true
	layer.sync_state(state)
	assert_false(marker.visible)


func test_scaled_icons_reuse_each_size_and_preserve_source() -> void:
	var image := Image.create(20, 20, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var source := ImageTexture.create_from_image(image)
	var small := UiSkin.scaled_to(source, Vector2i(10, 10), true)
	assert_same(small, UiSkin.scaled_to(source, Vector2i(10, 10), true))
	assert_ne(small, UiSkin.scaled_to(source, Vector2i(12, 12), true))
	assert_eq(source.get_image().get_size(), Vector2i(20, 20))
	assert_same(HdNumberInput.disabled_texture(small), HdNumberInput.disabled_texture(small))
