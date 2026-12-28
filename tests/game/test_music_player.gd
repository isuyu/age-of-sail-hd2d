# 需求：REQ-M13-AUDIO、REQ-M01-MUSIC   验收：ACC-M13-AUDIO、ACC-M01-MUSIC
# 人工440Hz半秒OGG；不是原版素材。
extends GutTest


func test_verified_bytes_reject_tamper_and_load_loop_metadata() -> void:
	var root: String = "user://test_music_player"
	DirAccess.make_dir_recursive_absolute(root.path_join("music"))
	var payload: PackedByteArray = PackFiles.read_bytes("res://tests/fixtures/audio/sine_440.ogg")
	var file: FileAccess = FileAccess.open(root.path_join("music/test.ogg"), FileAccess.WRITE)
	file.store_buffer(payload)
	file.close()
	_write(
		root.path_join("music/index.json"),
		{
			"requests": [{"request_ID": 0, "resource_row": 0}],
			"tracks":
			[
				{
					"file": "music/unavailable_fm.ogg",
					"remaster":
					{
						"file": "music/test.ogg",
						"frames": 24000,
						"loop_available": true,
						"loop_start_frame": 4800,
						"loop_end_frame": 24000
					}
				}
			]
		}
	)
	var files: Array = []
	for relative: String in ["music/index.json", "music/test.ogg"]:
		files.append({"path": relative, "sha256": PackFiles.sha256(root.path_join(relative))})
	_write(root.path_join("manifest.json"), {"files": files})
	var player: MusicPlayer = MusicPlayer.new()
	player.data_root = root
	add_child_autofree(player)
	assert_not_null(player.read_stream("music/test.ogg"))
	assert_true(player.read_verified("../outside").is_empty())
	player.play_request(0, true)
	assert_not_null(player.stream_player.stream)
	var stream: AudioStreamOggVorbis = player.stream_player.stream as AudioStreamOggVorbis
	assert_true(stream.loop)
	assert_almost_eq(stream.loop_offset, 0.1, 0.00001)
	player.execute([{"kind": "restart_off"}])
	assert_false(stream.loop)
	player.play_request(0, true)
	assert_true(stream.loop)
	player.play_request(0, false)
	assert_false(stream.loop)
	player.set_paused(true)
	assert_true(player.stream_player.stream_paused)
	player.set_paused(false)
	assert_false(player.stream_player.stream_paused)
	player.stop()
	assert_false(player.stream_player.playing)
	file = FileAccess.open(root.path_join("music/test.ogg"), FileAccess.WRITE)
	file.store_buffer(PackedByteArray([1, 2, 3]))
	file.close()
	assert_null(player.read_stream("music/test.ogg"))
	player.load_index()
	player.play_request(0, true)
	assert_false(player.stream_player.playing)
	assert_true(player._warned.has(&"audio.assets_missing"))


## G8：校验通过的stream按路径缓存，同曲再次请求不重读文件、不重算SHA。
func test_verified_stream_is_cached_per_path() -> void:
	var root: String = "user://test_music_cache"
	DirAccess.make_dir_recursive_absolute(root.path_join("music"))
	var payload: PackedByteArray = PackFiles.read_bytes("res://tests/fixtures/audio/sine_440.ogg")
	var file: FileAccess = FileAccess.open(root.path_join("music/test.ogg"), FileAccess.WRITE)
	file.store_buffer(payload)
	file.close()
	_write(
		root.path_join("music/index.json"),
		{
			"requests": [{"request_id": 0, "resource_row": 0}],
			"tracks":
			[
				{
					"file": "music/unavailable_fm.ogg",
					"remaster":
					{
						"file": "music/test.ogg",
						"frames": 24000,
						"loop_available": false,
						"loop_start_frame": null,
						"loop_end_frame": null
					}
				}
			]
		}
	)
	var files: Array = []
	for relative: String in ["music/index.json", "music/test.ogg"]:
		files.append({"path": relative, "sha256": PackFiles.sha256(root.path_join(relative))})
	_write(root.path_join("manifest.json"), {"files": files})
	var player: MusicPlayer = MusicPlayer.new()
	player.data_root = root
	add_child_autofree(player)
	player.play_request(0, true)
	var first: AudioStream = player.stream_player.stream
	assert_not_null(first)
	# 改写文件后：缓存命中说明未重读；直接校验入口仍拒绝篡改字节。
	file = FileAccess.open(root.path_join("music/test.ogg"), FileAccess.WRITE)
	file.store_buffer(PackedByteArray([1, 2, 3]))
	file.close()
	player.play_request(0, true)
	assert_same(player.stream_player.stream, first)
	assert_null(player.read_stream("music/test.ogg"))
	player.stop()


func test_missing_assets_and_volume_buses_are_nonblocking() -> void:
	var player: MusicPlayer = MusicPlayer.new()
	player.data_root = "user://missing_music_data"
	add_child_autofree(player)
	player.protocol.enabled = true
	player.execute(player.protocol.request(3))
	MusicPlayer.set_volumes(0.8, 0.0, 0.4)
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Music")))
	assert_false(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Sfx")))
	MusicPlayer.set_volumes(1.0, 1.0, 1.0)


func test_completed_fade_releases_tween_before_focus_resume() -> void:
	var player: MusicPlayer = _playing_fixture()
	player.execute([{"kind": "fade", "count": 5}])
	var fade: Tween = player._fade
	assert_true(fade.is_valid())
	await wait_seconds(0.25)
	assert_null(player._fade, "完成的淡出应清除引用")
	player.set_paused(true)
	player.set_paused(false)
	assert_false(player.stream_player.playing)


func test_killed_fade_releases_tween_before_focus_resume() -> void:
	var player: MusicPlayer = _playing_fixture()
	player.execute([{"kind": "fade", "count": 20}])
	var fade: Tween = player._fade
	player.stop()
	assert_false(fade.is_valid())
	assert_null(player._fade, "stop终止淡出应清除引用")
	player.set_paused(true)
	player.set_paused(false)
	assert_false(player.stream_player.playing)


func _playing_fixture() -> MusicPlayer:
	var player: MusicPlayer = MusicPlayer.new()
	player.data_root = "user://missing_music_data"
	add_child_autofree(player)
	player.stream_player.stream = load("res://tests/fixtures/audio/sine_440.ogg")
	player.stream_player.play()
	return player


func _write(path: String, value: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()


## 交响版资源缺失：缺少改编版时停止旧曲，不回退FM。
func test_missing_remaster_stops_existing_playback() -> void:
	var player: MusicPlayer = _playing_fixture()
	player._tracks = [{"file": "tests/fixtures/audio/sine_440.ogg"}]
	player._requests = {0: {"resource_row": 0}}
	player.play_request(0, true)
	assert_false(player.stream_player.playing)
	assert_true(player._warned.has(&"audio.assets_missing"))


## 交响版请求映射：固定原请求表覆盖22首和2个no-op。
func test_all_requests_select_remaster_row_and_native_loop() -> void:
	var root: String = "user://music_all_remaster"
	DirAccess.make_dir_recursive_absolute(root.path_join("music/remaster"))
	var payload: PackedByteArray = PackFiles.read_bytes("res://tests/fixtures/audio/sine_440.ogg")
	var tracks: Array[Dictionary] = []
	var files: Array[Dictionary] = []
	for number: int in range(22):
		var relative: String = "music/remaster/track_%02d.ogg" % number
		var file: FileAccess = FileAccess.open(root.path_join(relative), FileAccess.WRITE)
		file.store_buffer(payload)
		file.close()
		files.append({"path": relative, "sha256": PackFiles.sha256(root.path_join(relative))})
		tracks.append(
			{
				"file": "music/unavailable_fm.ogg",
				"remaster":
				{
					"file": relative,
					"frames": 24000,
					"loop_available": number != 11,
					"loop_start_frame": 4800 if number != 11 else null,
					"loop_end_frame": 24000 if number != 11 else null
				}
			}
		)
	var mapping: Array[int] = [
		20, 18, 21, 17, 1, 2, 3, 6, 5, 4, 10, 8, 7, 9, 0, 12, 13, 14, 15, 19, 16, 11
	]
	var requests: Array[Dictionary] = []
	for request: int in range(24):
		requests.append(
			{
				"request_ID": request,
				"resource_row": mapping[request] if request < 22 else null,
				"no_op": request >= 22
			}
		)
	_write(root.path_join("music/index.json"), {"tracks": tracks, "requests": requests})
	files.append(
		{"path": "music/index.json", "sha256": PackFiles.sha256(root.path_join("music/index.json"))}
	)
	_write(root.path_join("manifest.json"), {"files": files})
	var player: MusicPlayer = MusicPlayer.new()
	player.data_root = root
	add_child_autofree(player)
	for request: int in range(22):
		player.play_request(request, true)
		assert_eq(
			str(player._track.get("file", "")), "music/remaster/track_%02d.ogg" % mapping[request]
		)
		var stream: AudioStreamOggVorbis = player.stream_player.stream as AudioStreamOggVorbis
		assert_not_null(stream)
		if stream != null:
			assert_eq(stream.loop, mapping[request] != 11)
			assert_almost_eq(stream.loop_offset, 0.1 if mapping[request] != 11 else 0.0, 0.00001)
	var protocol: MusicRequestState = MusicRequestState.new()
	protocol.enabled = true
	for request: int in [22, 23]:
		var commands: Array[Dictionary] = protocol.request(request)
		assert_eq(commands, [{"kind": "noop", "request": request, "restart": true}])
	player.stop()


## 两库按稳定 ID 查找，索引顺序刻意与原版行号不同。缺可选曲库时也能用夹具验证选曲。
func _pack_fixture(real_music: bool = false) -> MusicPlayer:
	var root: String = "user://music_pack"
	var payload: PackedByteArray = PackFiles.read_bytes("res://tests/fixtures/audio/sine_440.ogg")
	var files: Array[Dictionary] = []
	var tracks: Array[Dictionary] = []
	for pack: String in ["remaster", "neon_remix"]:
		var folder: String = "music/" + pack + "/"
		DirAccess.make_dir_recursive_absolute(root.path_join(folder))
		var rows: Array[Dictionary] = []
		for name: String in ["story_joao_opening.ogg", "track_17.ogg", "track_20.ogg"]:
			var relative: String = folder + name
			var file := FileAccess.open(root.path_join(relative), FileAccess.WRITE)
			if real_music and name.begins_with("track"):
				file.store_buffer(
					PackFiles.read_bytes("res://content/music/remaster/orig_sea_farwater.ogg")
				)
			else:
				file.store_buffer(payload)
			file.close()
			files.append({"path": relative, "sha256": PackFiles.sha256(root.path_join(relative))})
			var row: Dictionary = {
				"file": name,
				"id":
				(
					"STORY:joao_opening"
					if name.begins_with("story")
					else "MOD01:DOS-CH:D2.MML:ROW:" + name.get_basename().trim_prefix("track_")
				),
				"loop_available": true,
				"loop_start_frame": 4800 if pack == "remaster" else 0,
			}
			rows.append(row)
			if relative == "music/remaster/track_17.ogg":
				tracks.append({"id": row["id"], "remaster": row.merged({"file": relative}, true)})
		_write(root.path_join(folder + "index.json"), {"format": "music-pack-v1", "tracks": rows})
	_write(
		root.path_join("music/index.json"),
		{"tracks": tracks, "requests": [{"request_id": 3, "resource_row": 0}]}
	)
	for index: String in ["music/index.json", MusicPlayer.REMASTER_INDEX, MusicPlayer.NEON_INDEX]:
		files.append({"path": index, "sha256": PackFiles.sha256(root.path_join(index))})
	_write(root.path_join("manifest.json"), {"files": files})
	var player := MusicPlayer.new()
	player.data_root = root
	add_child_autofree(player)
	player.protocol.enabled = true
	return player


func test_missing_neon_pack_keeps_current_stream() -> void:
	var player := _pack_fixture()
	var root := player.data_root
	assert_eq(DirAccess.remove_absolute(root.path_join(MusicPlayer.NEON_INDEX)), OK)
	player.load_index()
	player.execute(player.protocol.request(3))
	var first := player.stream_player.stream
	player.set_music_pack("neon_remix")
	assert_eq(player.music_pack, "remaster")
	assert_null(player._fade)
	assert_not_null(first)
	assert_same(player.stream_player.stream, first)
	assert_true(player.stream_player.playing)
	assert_true(player._warned.is_empty())
	player.stop()


func test_music_pack_switch_keeps_protocol_and_cue() -> void:
	var player: MusicPlayer = _pack_fixture()
	player.execute(player.protocol.request(3))
	player.protocol.dirty = true
	player.set_music_pack("neon_remix")
	assert_not_null(player._fade)
	assert_eq(str(player._track["file"]), "music/remaster/track_17.ogg")
	await wait_seconds(0.22)
	assert_eq(str(player._track["file"]), "music/neon_remix/track_17.ogg")
	assert_true(player.stream_player.playing)
	assert_eq(player.protocol.current, 3)
	assert_true(player.protocol.dirty)
	player.play_cue(&"story.joao_opening")
	await wait_seconds(0.42)
	assert_eq(str(player._track["file"]), "music/neon_remix/story_joao_opening.ogg")
	player.set_music_pack("remaster")
	await wait_seconds(0.22)
	assert_true(player.cue_active)
	assert_eq(str(player._track["file"]), "music/remaster/story_joao_opening.ogg")
	assert_eq(player.protocol.current, 3)
	assert_true(player.protocol.dirty)
	player.stop()


func test_music_pack_fallback_keeps_same_stream_and_rejects_tampering() -> void:
	var player: MusicPlayer = _pack_fixture()
	player.execute(player.protocol.request(3))
	var first: AudioStream = player.stream_player.stream
	player._hashes["music/neon_remix/track_17.ogg"] = "bad"
	player.set_music_pack("neon_remix")
	assert_null(player._fade)
	assert_same(player.stream_player.stream, first)
	player.play_request(3, true)
	assert_eq(str(player._track["file"]), "music/remaster/track_17.ogg")
	player._neon_rows.erase("MOD01:DOS-CH:D2.MML:ROW:17")
	player.play_request(3, true)
	assert_eq(str(player._track["file"]), "music/remaster/track_17.ogg")
	player.stop()
	var path: String = player.data_root.path_join("music/neon_remix/story_joao_opening.ogg")
	assert_eq(DirAccess.remove_absolute(path), OK)
	player.play_cue(&"story.joao_opening")
	assert_eq(str(player._track["file"]), "music/remaster/story_joao_opening.ogg")
	assert_true(player.stream_player.playing)
	assert_false(player._warned.has(&"audio.assets_missing"))
	player.stop()


func test_opening_uses_pack_then_starts_selected_title_from_zero() -> void:
	for pack: String in ["remaster", "neon_remix"]:
		for skip: bool in [false, true]:
			await _check_opening_handoff(pack, skip)


func _check_opening_handoff(pack: String, skip: bool) -> void:
	var player: MusicPlayer = _pack_fixture(true)
	var events := EventBus.new()
	player.bind_events(events)
	player.set_music_pack(pack)
	var current: int = player.protocol.current
	var dirty: bool = player.protocol.dirty
	var resolved: Dictionary = player.resolve_opening_music()
	var stream: AudioStream = resolved.get("stream")
	assert_eq(str(resolved.get("file")), "music/" + pack + "/track_20.ogg")
	assert_eq(player.protocol.current, current)
	assert_eq(player.protocol.dirty, dirty)
	assert_true(player._picked.is_empty())
	var opening := OpeningVideo.new()
	add_child(opening)
	var audio: AudioStreamPlayer = opening.music_player
	var run: Callable = func() -> void:
		await opening.play("res://tests/fixtures/video/short.ogv", stream)
		assert_false(audio.playing, "标题曲起播前，片头配乐已停止")
		assert_null(audio.stream)
		events.emit(&"audio.music", {"track": 3})
		assert_almost_eq(player.stream_player.get_playback_position(), 0.0, 0.05)
	run.call()
	assert_same(audio.stream, stream)
	assert_true(audio.playing)
	assert_eq(audio.bus, &"Music")
	assert_false(player.stream_player.playing, "片头期间标题曲不抢播")
	await wait_seconds(0.25)
	assert_gt(audio.get_playback_position(), 0.0)
	if skip:
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.pressed = true
		opening._input(key)
		assert_true(player.stream_player.playing, "跳过当帧交还标题曲")
	await wait_until(func() -> bool: return player.stream_player.playing, 3.0)
	await wait_process_frames(2)
	assert_false(is_instance_valid(opening))
	assert_eq(player.protocol.current, 3)
	assert_eq(str(player._track.get("file")), "music/" + pack + "/track_17.ogg")
	assert_true(player.stream_player.playing)
	var start: float = player.stream_player.get_playback_position()
	await wait_seconds(0.15)
	assert_gt(player.stream_player.get_playback_position(), start)
	player.stop()


func test_opening_missing_or_corrupt_remix_falls_back_silently() -> void:
	var player: MusicPlayer = _pack_fixture()
	player.set_music_pack("neon_remix")
	var neon: String = "music/neon_remix/track_20.ogg"
	var remaster: String = "music/remaster/track_20.ogg"
	var path: String = player.data_root.path_join(neon)
	var corrupt := FileAccess.open(path, FileAccess.WRITE)
	corrupt.store_string("broken")
	corrupt.close()
	assert_eq(str(player.resolve_opening_music().get("file")), remaster, "校验失败")
	assert_eq(DirAccess.remove_absolute(path), OK)
	assert_eq(str(player.resolve_opening_music().get("file")), remaster, "缺单曲")
	assert_eq(DirAccess.remove_absolute(player.data_root.path_join(MusicPlayer.NEON_INDEX)), OK)
	player.load_index()
	assert_eq(str(player.resolve_opening_music().get("file")), remaster, "未安装 Remix")
	assert_true(player._warned.is_empty())
	assert_eq(player.music_pack, "neon_remix")


## 两库都不可用时，只有清单中校验通过的本地分轨可以播放。
func test_opening_without_either_track_plays_raw_backup() -> void:
	var player: MusicPlayer = _pack_fixture()
	player.set_music_pack("neon_remix")
	player._hashes["music/neon_remix/track_20.ogg"] = "bad"
	player._hashes["music/remaster/track_20.ogg"] = "bad"
	var resolved: Dictionary = player.resolve_opening_music()
	var stream: AudioStream = resolved.get("stream")
	assert_true(resolved.is_empty())
	assert_true(player._warned.is_empty())
	var raw: String = player.data_root.path_join(MusicPlayer.OPENING_BACKUP)
	assert_eq(
		DirAccess.copy_absolute("res://content/music/remaster/orig_sea_farwater.ogg", raw), OK
	)
	assert_true(player.resolve_opening_music().is_empty(), "未登记的旧文件不参与回退")
	player._hashes[MusicPlayer.OPENING_BACKUP] = PackFiles.sha256(raw)
	resolved = player.resolve_opening_music()
	assert_eq(str(resolved.get("file")), MusicPlayer.OPENING_BACKUP)
	stream = resolved.get("stream")
	assert_not_null(stream)
	var opening := OpeningVideo.new()
	add_child(opening)
	var run: Callable = func() -> void:
		await opening.play("res://tests/fixtures/video/short.ogv", stream)
	run.call()
	assert_true(opening.music_player.playing)
	assert_same(opening.music_player.stream, stream)
	opening._finish(0.0)
	await wait_process_frames(2)
	assert_false(is_instance_valid(opening))


func test_byog_without_remix_or_local_music_keeps_video_playing() -> void:
	var player := _pack_fixture()
	assert_eq(DirAccess.remove_absolute(player.data_root.path_join(MusicPlayer.NEON_INDEX)), OK)
	player.load_index()
	player.set_music_pack("neon_remix")
	player._remaster_rows.clear()
	player._tracks[0]["remaster"] = {}
	var resolved := player.resolve_opening_music()
	var stream: AudioStream = resolved.get("stream")
	assert_true(resolved.is_empty())
	assert_true(player._warned.is_empty())
	var opening := OpeningVideo.new()
	add_child(opening)
	var run: Callable = func() -> void:
		await opening.play("res://tests/fixtures/video/short.ogv", stream)
	run.call()
	assert_true(opening.player.is_playing())
	assert_null(opening.music_player.stream)
	assert_false(opening.music_player.playing)
	var position: float = await opening.finished
	assert_eq(position, -1.0)
	await wait_process_frames(2)
	assert_false(is_instance_valid(opening))
	player.play_request(3, true)
	assert_false(player.stream_player.playing)
	assert_true(player._warned.is_empty(), "未合成标题曲时静默")
