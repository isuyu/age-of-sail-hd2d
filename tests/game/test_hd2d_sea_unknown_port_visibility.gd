# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# DEC-SEA-PORT-LABEL-NEAR。恩斯特开局的已知未访港与未知港，自动瞭望、换档与重叠区块。
extends HdReleaseTest

var _session: GameSession
var _view: Hd2dSeaView
var _link: SeaQuickLink
var _cards: NoticeCards
var _saved_art: ArtResolver
var _zoom: float


func before_each() -> void:
	await super.before_each()
	_saved_art = HdMenuLayout.art
	_zoom = Hd2dSeaZoom.remembered_scale


func after_each() -> void:
	if is_instance_valid(_view):
		_view.leave()
	HdMenuLayout.art = _saved_art
	Hd2dSeaZoom.remembered_scale = _zoom
	await super.after_each()


func _start() -> bool:
	var directory := OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("需要真实开局数据")
		return false
	var data := GameData.load_from(directory)
	var answers: Array[Dictionary] = [{"expect": "show_text:ui:world.message"}]
	_session = GameSession.new(data, ScriptedInteraction.new(answers, fail_test), EventBus.new())
	assert_true(_session.reset_title())
	var state := _session.ctx.state
	state.player.hero_id = 3
	state.meta.hero = 3
	assert_eq(NewGameFlow.commit(_session).kind, FlowResult.Kind.OK)
	assert_eq(state.world.current_port_id, 33)
	state.world.current_port_id = -1
	state.calendar.tick = 0
	state.voyage.anchored = false
	HdMenuLayout.art = ArtResolver.new()
	Hd2dSeaZoom.remembered_scale = Hd2dSeaZoom.MAX_SCALE
	var host := GameUiCoordinator.new()
	host.session = _session
	host.ui = GameUi.new()
	host.ui.text_service = TextService.load_from(directory.path_join("text"))
	host.text_box = GameTextBox.new()
	add_child_autofree(host.ui)
	add_child_autofree(host.text_box)
	add_child_autofree(host)
	var stage: Node3D = preload("res://game/scenes/hd2d/sea.tscn").instantiate()
	add_child_autofree(stage)
	_view = stage.get_node("View")
	host.view = _view
	_view.configure(_session, HdMenuLayout.art, 1000.0)
	_view.port_labels.labeler = host.ui.label
	_view.idle_steps = false
	_link = SeaQuickLink.attach(host)
	_cards = NoticeCards.new()
	_cards.time_scale = 0
	_cards.set_art(HdMenuLayout.art)
	add_child_autofree(_cards)
	var feed := NoticeFeed.new()
	_session.events.emitted.connect(_link.on_event)
	_session.events.emitted.connect(_view.on_event)
	_session.events.emitted.connect(
		func(event: GameEvent) -> void:
			_cards.push(feed.content(_session.ctx, host.ui.label, event))
	)
	return true


func _position_at(cell: Vector2i) -> void:
	var fleet := _session.ctx.state.player_fleet()
	fleet.world_x = cell.x
	fleet.world_y = cell.y
	var world: WorldService = _session.ctx.services.world
	world.initialize_sea_view()
	_view.enter(_session.ctx.state)
	var deadline := Time.get_ticks_msec() + 30000
	while _view.is_building() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	await wait_process_frames(2)
	assert_false(_view.is_building())


func _check_markers(id: int, known: bool, night: bool) -> void:
	var count := 0
	for lamp: Node3D in _view.ports.night_lights():
		if lamp.get_meta(&"port_id") == id:
			var plaque: Node3D = lamp.get_parent().get_node("Plaque_%d" % id)
			assert_eq(plaque.visible, known)
			assert_eq(lamp.visible, known and night)
			if plaque.is_visible_in_tree():
				assert_true(known)
			if lamp.get_parent() is Node3D and (lamp.get_parent() as Node3D).is_visible_in_tree():
				count += 1
	assert_gt(count, 0, "港 %d 必须确实加载到可见区块" % id)


func test_ernst_max_zoom_hides_unknown_badges_hit_regions_and_stale_tip() -> void:
	if not _start():
		return
	await _position_at(Vector2i(216, 248))
	assert_eq(_view.zoom.scale, 2.2)
	assert_eq(_view.ports.known_ports.size(), 19)
	assert_false(_session.ctx.state.port_locations[32].visited)
	for tick: int in [36, 0]:
		_session.ctx.state.calendar.tick = tick
		_view.refresh()
		_check_markers(32, true, tick == 0)
		for id: int in [35, 38]:
			_check_markers(id, false, tick == 0)
			var port := _session.data.port(id)
			var badge := Vector3(port.world_x + 0.5, 0.4, port.world_y + 0.5)
			var point := _view.stage.camera().unproject_position(badge)
			assert_true(get_viewport().get_visible_rect().has_point(point))
			await RealInput.move(get_tree(), get_viewport(), point)
			assert_eq(Hd2dSeaClick.hovered_port_id(_view, point), -1)
			assert_false(_view.port_labels.plates.has(id))
			assert_eq(_view.port_labels.hit_cell(point), Vector2i(-1, -1))
			_link._way._hovered_port = id
			_link._place_tip()
			assert_eq(_link.tip_port(), -1)
			assert_true(_link._tip == null or not _link._tip.visible)
			assert_eq(_link._port_name(_session.ctx.state, id), "")
			_view.controls.waiting = true
			var cell := _view.pick_cell(point)
			await RealInput.click(get_tree(), get_viewport(), point)
			assert_eq(_view._queued_pick, cell, "无隐形名牌，仍按地图射线点选")
	var antwerp := _view.stage.camera().unproject_position(Vector3(214.5, 0.4, 258.5))
	assert_eq(Hd2dSeaClick.hovered_port_id(_view, antwerp), 32)
	_view.port_labels.hovered_port_id = 32
	_view._update_port_labels()
	assert_true(_view.port_labels.shown_ids().has(32))


func test_discovery_appears_on_same_step_and_old_save_hides_it_again() -> void:
	if not _start():
		return
	for id: int in [35, 100]:
		var port := _session.data.port(id)
		var origin := Vector2i(port.world_x, port.world_y)
		var berth := Vector2i(-1, -1)
		for delta: Vector2i in ArrivalRules.PORT_NEIGHBORS:
			if MoveRules.passable(_session.data.world_map(), origin - delta):
				berth = origin - delta
				break
		assert_gt(berth.x, -1)
		await _position_at(berth)
		var ctx := _session.ctx
		var old := ctx.state.duplicate_state()
		var world: WorldService = ctx.services.world
		_check_markers(id, false, true)
		assert_eq(_link._adjacent_port(), -1)
		var fame := ctx.state.hero_fame[3].adventure
		ctx.events.clear_history()
		ctx.rng.main.set_trace(true)
		assert_eq((await world.run_after_step(ctx)).kind, FlowResult.Kind.OK)
		_check_markers(id, true, true)
		assert_true(_view.port_labels.shown_ids().has(id))
		_link._place_dock()
		assert_true(_link.dock.visible, "缓存空结果的同一格发现后立即可靠港")
		assert_eq(_link._dock_port, id)
		var sign: Hd2dSeaPortLabels.Plate = _view.port_labels.plates[id]
		assert_true(sign.hit.encloses(sign.get_rect()))
		assert_false(sign.hit.intersects(_link.dock.get_global_rect()))
		var touch := sign.hit.get_center()
		assert_eq(_view.port_labels.hit_cell(touch, true), origin)
		_link._way.listed_port = id
		_link._way.sync_now()
		assert_true(sign.lit)
		assert_eq(sign.scale, Vector2.ONE)
		_link._way.listed_port = -1
		assert_false(ctx.state.port_locations[id].visited)
		var reward := 50 if ctx.state.port(id) == null else 25 * ctx.state.port(id).geography_id
		assert_eq(ctx.state.hero_fame[3].adventure, fame + reward)
		assert_eq((await world.run_after_step(ctx)).kind, FlowResult.Kind.OK)
		var discoveries: Array[int] = []
		for event: GameEvent in ctx.events.history():
			if event.type == &"world.port_discovered":
				discoveries.append(event.data["id"])
		assert_eq(discoveries, [id] as Array[int])
		assert_eq(ctx.state.hero_fame[3].adventure, fame + reward)
		assert_eq(ctx.rng.main.trace().size(), 0, "近距不抽签")
		assert_true(_session.adopt(old))
		_view.refresh()
		_check_markers(id, false, true)
		var plate: Control = _view.port_labels.plates[id]
		assert_false(plate.visible)
		assert_false(sign.hit.has_area())
		assert_eq(_view.port_labels.hit_cell(touch, true), Vector2i(-1, -1))
		assert_eq(_link._adjacent_port(), -1)
	var titles: Array[String] = []
	for slot: NoticeCards.Slot in _cards.slots:
		titles.append(slot.content["title"])
	assert_eq(titles.count("发现港口"), 2)


func test_overlapping_chunks_lamp_pool_and_reloaded_copy_follow_known() -> void:
	var layer := Hd2dPortMarkerLayer.new()
	add_child_autofree(layer)
	layer._mobile = true
	layer.resolver = ArtResolver.new()
	layer.configure(Hd2dSceneDesc.new().scene(&"sea"), 1.0, null)
	var chunks: Array[Hd2dSeaChunk] = []
	for x: int in [0, 1]:
		var chunk := Hd2dSeaChunk.new()
		chunk.ports = [{"id": 35, "x": 240, "y": 244, "h": 0.3}]
		chunk.position.x = x * 2160.0
		add_child_autofree(chunk)
		chunks.append(chunk)
		layer.attach_chunk(chunk)
	for known: bool in [false, true, false]:
		var ids: Dictionary[int, bool] = {}
		if known:
			ids[35] = true
		layer.sync_known(ids)
		for amount: float in [1.0, 0.0, 0.005, 1.0]:
			layer.set_night_amount(amount)
			for chunk: Hd2dSeaChunk in chunks:
				var plaque: Node3D = chunk.get_node("Plaque_35")
				var pool: Node3D = chunk.get_node("NightLight_35/LampPool")
				assert_eq(plaque.is_visible_in_tree(), known)
				assert_eq(pool.is_visible_in_tree(), known and amount > 0.005)
			assert_eq(layer.glow_points().size(), 2 if known and amount > 0 else 0)
			assert_eq(layer.lamp_points().size(), 2 if known and amount > 0 else 0)


func test_two_discoveries_in_same_frame_keep_both_cards() -> void:
	if not _start():
		return
	for id: int in [35, 38]:
		_session.events.emit(&"world.lookout_notice", {"port": true, "id": id})
	assert_eq(_cards.slots.size(), 2)
	var names: Array[String] = []
	for slot: NoticeCards.Slot in _cards.slots:
		var detail: Array = slot.content["detail"]
		names.append(detail[1][0])
	for id: int in [35, 38]:
		assert_true(names.has(_link.coordinator.ui.label(TaskUi.port(_session.ctx, id))))


func test_placeholder_hides_unknown_landmarks_and_restores_port_colour() -> void:
	if not _start():
		return
	var terrain := Hd2dSeaPlaceholderTerrain.new()
	add_child_autofree(terrain)
	var world: WorldService = _session.ctx.services.world
	var origin := Vector2i(240, 244)
	var layer := Hd2dPortMarkerLayer.new()
	add_child_autofree(layer)
	for known: bool in [false, true, false]:
		_session.ctx.state.port_locations[35].known = known
		layer.sync_world(world, terrain, layer.get_child_count() == 0)
		var marker: Node3D = layer.get_node("Port_35")
		assert_eq(marker.visible, known)
		assert_eq(world.get_sea_cell_kind(origin), 2)
		terrain.set_focus(origin)
		var chunk: Node3D = terrain._chunks[terrain.chunk_of(origin)]
		var port_tiles := 0
		for mesh: MultiMeshInstance3D in chunk.get_children():
			var material := mesh.material_override as StandardMaterial3D
			if material.albedo_color == terrain.port_color:
				port_tiles += mesh.multimesh.instance_count
		assert_eq(port_tiles, 4 if known else 0)
