# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 自动航行停在块界后不能依赖下一拍解锁。用可控的在途请求重放文件、树与构建超时。
extends GutTest

const TARGET := Vector2i(1, 2)
const OLD := Vector2i(5, 2)


class DelayedTrees:
	extends Hd2dSeaShared

	func collect_tree(_tree_name: String, _wait: bool = false) -> bool:
		return false


class DelayedTerrain:
	extends Hd2dSeaTerrain
	var requests: Array[Vector2i] = []

	func _request(k: Vector2i) -> void:
		requests.append(k)

	func _file_status(_path: String) -> ResourceLoader.ThreadLoadStatus:
		return ResourceLoader.THREAD_LOAD_IN_PROGRESS


func _terrain() -> DelayedTerrain:
	var terrain := DelayedTerrain.new()
	add_child_autofree(terrain)
	terrain.set_process(false)
	terrain.tier = Hd2dSeaQuality.LOW
	terrain.source = Hd2dSeaChunkSource.new("res://content/art/hd2d/sea/chunks")
	terrain.shared = DelayedTrees.new(terrain.source)
	terrain.focus = Vector2(360, 337)
	return terrain


func _ready_chunk(terrain: Hd2dSeaTerrain, k: Vector2i) -> void:
	var chunk := Hd2dSeaChunk.new()
	chunk.chunk = k
	chunk.water_mat = ShaderMaterial.new()
	chunk.core = Rect2(k.x * 240, k.y * 135, 240, 135)
	chunk.rect = chunk.core.grow(40).intersection(Rect2(0, 0, 2160, 1080))
	terrain.add_child(chunk)
	terrain._chunks[k] = {"state": "ready", "node": chunk}


func test_auto_west_and_north_at_max_zoom_never_cover() -> void:
	for edge: Vector2 in [Vector2(240, 337), Vector2(427, 135), Vector2(188, 270)]:
		var terrain := _terrain()
		var axis := Vector2i.RIGHT if edge.x == 240 else Vector2i.DOWN
		var pace := Hd2dSeaStepPace.new()
		var cell: Vector2i
		for distance: float in [0.75, 0.25, -0.25, -0.75]:
			var center := edge + Vector2(axis) * distance
			cell = Vector2i((center - Vector2.ONE * 0.5).floor())
			var goal := pace.goal_for(Vector3(center.x, 0, center.y))
			terrain.set_focus_point(Vector2(goal.x, goal.z))
		assert_eq(terrain.focus, edge)
		var current := Hd2dSeaChunkSource.chunk_of(edge)
		_ready_chunk(terrain, current)
		_ready_chunk(terrain, current - axis)
		terrain.view_half_width = 34.0 * Hd2dSeaZoom.MAX_SCALE * 0.52
		terrain._schedule()
		var cover := Hd2dSeaLoadingCover.new()
		add_child_autofree(cover)
		cover.step(not terrain.is_ready_at(cell), false)
		assert_false(cover.visible, "焦点 %s、规则格 %s，两块均就绪" % [edge, cell])
		assert_eq(terrain.visible_chunks().size(), 1, "重叠区不叠画")
		terrain.focus = edge - Vector2(axis) * 3.0
		terrain._chunks.erase(current - axis)
		assert_false(terrain.is_ready_at(cell), "当前可见块已盖不住镜头，必须等待")


func _pending(trees: bool = false) -> Dictionary:
	var names: Array[String] = []
	if trees:
		names.append("slow")
	return {
		"state": "loading",
		"task": -1,
		"node": null,
		"t0": Time.get_ticks_msec(),
		"res": Resource.new() if trees else null,
		"trees": names
	}


func test_current_bypasses_old_prefetch_and_file_or_tree_timeout() -> void:
	for trees: bool in [false, true]:
		var terrain := _terrain()
		var info := _pending(trees)
		terrain._chunks[OLD] = info
		terrain._poll()
		assert_string_contains(terrain.describe(), "loading:trees" if trees else "loading:file")
		terrain._schedule()
		assert_has(terrain.requests, TARGET, "旧预取还没超时也能派当前块")
		info["t0"] = -9000
		terrain._poll()
		assert_false(terrain._chunks.has(OLD))
		var failures: int = terrain._failures.get(OLD, 0)
		assert_eq(failures, 1)
		terrain._chunks.clear()


func test_transient_failures_recover_and_success_resets_streak() -> void:
	var terrain := _terrain()
	for i: int in 3:
		terrain._note_failure(TARGET, "模拟暂态失败")
	var entry: Dictionary = terrain._chunks.get(TARGET, {})
	assert_ne(str(entry.get("state", "")), "missing")
	terrain._schedule()
	assert_true(terrain.requests.is_empty(), "短暂冷却中")
	terrain._retry_at[TARGET] = Time.get_ticks_msec() - 1
	terrain._schedule()
	assert_eq(terrain.requests, [TARGET], "冷却结束，自动重新申请")
	var info := _pending()
	var chunk := Hd2dSeaChunk.new()
	chunk.tier = terrain.tier
	info["node"] = chunk
	info["task"] = WorkerThreadPool.add_task(Hd2dSeaTerrain._built)
	terrain._chunks[TARGET] = info
	var task: int = info["task"]
	for i: int in 100:
		if WorkerThreadPool.is_task_completed(task):
			break
		await wait_process_frames(1)
	terrain._poll()
	assert_eq(terrain.chunk_node(TARGET), chunk)
	assert_false(terrain._failures.has(TARGET))


func test_late_build_is_reaped_without_replacing_new_chunk() -> void:
	var terrain := _terrain()
	var gate := Semaphore.new()
	var late := Hd2dSeaChunk.new()
	var info := _pending()
	info["t0"] = -9000
	info["node"] = late
	info["task"] = WorkerThreadPool.add_task(gate.wait)
	terrain._chunks[TARGET] = info
	terrain._poll()
	assert_eq(terrain._stale.size(), 1)
	terrain._schedule()
	assert_eq(terrain.requests, [TARGET])
	_ready_chunk(terrain, TARGET)
	var replacement := terrain.chunk_node(TARGET)
	gate.post()
	for i: int in 100:
		terrain._poll()
		if terrain._stale.is_empty():
			break
		await wait_process_frames(1)
	assert_false(is_instance_valid(late))
	assert_eq(terrain.chunk_node(TARGET), replacement)


func test_limit_includes_retired_requests_and_reserves_seam_slot() -> void:
	var terrain := _terrain()
	terrain.focus = Vector2(5, 337)
	_ready_chunk(terrain, Vector2i(0, 2))
	terrain._chunks[OLD] = _pending()
	for i: int in Hd2dSeaTerrain.MAX_IN_FLIGHT - 1:
		terrain._retired.append(["slow_%d" % i])
	terrain._schedule()
	assert_true(terrain.requests.is_empty())
	terrain._retired.pop_back()
	terrain._schedule()
	assert_eq(terrain.requests, [Vector2i(8, 2)], "接缝伙伴可以越过旧预取")
	terrain._retired.clear()
	terrain._chunks.erase(OLD)


func test_shared_build_timeout_keeps_old_object_until_reaped() -> void:
	var terrain := _terrain()
	var gate := Semaphore.new()
	var original := terrain.shared
	terrain._shared_task = WorkerThreadPool.add_task(gate.wait)
	terrain._shared_started = -9000
	assert_false(terrain._shared_ready())
	assert_eq(terrain._stale.size(), 1)
	assert_ne(terrain.shared, original)
	gate.post()
	terrain.wait_idle()
	assert_true(terrain._stale.is_empty())


func test_missing_file_stays_distinct_from_transient_errors() -> void:
	var terrain := Hd2dSeaTerrain.new()
	autofree(terrain)
	terrain.source = Hd2dSeaChunkSource.new("res://tests/absent-sea")
	terrain.focus = Vector2(360, 337)
	terrain.tier = Hd2dSeaQuality.LOW
	terrain._schedule()
	var entry: Dictionary = terrain._chunks[TARGET]
	assert_eq(str(entry["state"]), "missing")
	assert_false(terrain._failures.has(TARGET))


func test_poles_clip_camera_bounds_but_seam_still_requires_partner() -> void:
	var terrain := _terrain()
	terrain.view_half_width = 38.896
	_ready_chunk(terrain, Vector2i(1, 0))
	_ready_chunk(terrain, Vector2i(1, 7))
	for y: int in [0, 1079]:
		terrain.focus = Vector2(350, y)
		assert_true(terrain.is_ready_at(Vector2i(350, y)))
	_ready_chunk(terrain, Vector2i(0, 0))
	terrain.focus = Vector2(38.75, 3)
	assert_false(terrain.is_ready_at(Vector2i(40, 3)), "镜头先靠近大西洋缝，不能提前揭罩")


func test_tween_crossing_switches_before_the_next_process_frame() -> void:
	var terrain := _terrain()
	var east := Vector2i(3, 0)
	var west := Vector2i(2, 0)
	_ready_chunk(terrain, east)
	_ready_chunk(terrain, west)
	terrain.view_half_width = 38.896
	terrain.set_focus_point(Vector2(720, 36.75))
	terrain._schedule()
	assert_eq(terrain.current_chunk(), east)
	assert_has(terrain.water_materials(), terrain.chunk_node(west).water_mat, "换块前同步下一块的浪与航迹")
	# 720 格分区的额外进位，真实透视镜头左上角投到 x=679.95，旧块只画到 x=680。
	terrain.set_focus_point(Vector2(719.25, 36.75))
	assert_eq(terrain.current_chunk(), west)
	assert_false(terrain.chunk_node(east).visible)
	assert_true(terrain.chunk_node(west).visible)
