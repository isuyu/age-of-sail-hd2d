# 验收：无（现代片头属表现层，没有对应的验收编号；local/opening-v2/故事框架方案.md，12-09 定为首个正式版必须项）
# 跳过判定、结束信号、片尾淡出、文件缺失与卡住兜底；用 1 秒小视频夹具在无头下真放一遍（放完、跳过）。
# 成片画面与听感在开窗时核对。
extends GutTest

const SHORT: String = "res://tests/fixtures/video/short.ogv"
## 使用仓库纯原创交响曲作为配乐同步测试夹具（开源仓库不含原版 opening_music.ogg）。
const TEST_MUSIC: String = "res://content/music/remaster/orig_sea_farwater.ogg"


func test_skip_event_accepts_presses_only() -> void:
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	assert_true(OpeningVideo.skip_event(key))
	key.echo = true
	assert_false(OpeningVideo.skip_event(key), "按住重复不算")
	key.echo = false
	key.pressed = false
	assert_false(OpeningVideo.skip_event(key), "松开不算")
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	assert_true(OpeningVideo.skip_event(click))
	click.button_index = MOUSE_BUTTON_WHEEL_DOWN
	assert_false(OpeningVideo.skip_event(click), "滚轮不算")
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.pressed = true
	assert_true(OpeningVideo.skip_event(touch))
	var pad: InputEventJoypadButton = InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	pad.pressed = true
	assert_true(OpeningVideo.skip_event(pad))
	assert_false(OpeningVideo.skip_event(InputEventMouseMotion.new()), "移动鼠标不算")


func test_headless_does_not_play() -> void:
	assert_false(OpeningVideo.available(), "无头运行不放片头")


## 正式片头视频在包里；开源版配乐分轨由本地构建输出到 data/music/remaster/opening_music.ogg。
func test_release_files_present() -> void:
	assert_true(PackFiles.exists(OpeningVideo.PATH), "片头视频在")
	assert_false(MusicPlayer.OPENING_BACKUP.is_empty(), "开源版片头配乐相对路径已配置")


## 文件缺失：启动直接进标题（available 为假），直接调 play 也立刻结束，标题曲从头放。
func test_missing_file_goes_straight_to_title() -> void:
	var missing: String = "res://tests/fixtures/video/missing.ogv"
	assert_false(OpeningVideo.available(missing))
	var opening: OpeningVideo = OpeningVideo.new()
	add_child(opening)
	var position: float = await opening.play(missing)
	assert_eq(position, 0.0, "没放起来：标题曲从头放")
	await wait_process_frames(2)
	assert_false(is_instance_valid(opening), "片头层已移除")


func test_finish_emits_once_and_frees() -> void:
	var opening: OpeningVideo = OpeningVideo.new()
	add_child(opening)
	watch_signals(opening)
	opening._finish(12.5)
	opening._finish(30.0)
	assert_signal_emit_count(opening, "finished", 1)
	assert_signal_emitted_with_parameters(opening, "finished", [12.5])
	await wait_physics_frames(2)
	assert_false(is_instance_valid(opening))


## 真放 1 秒夹具：进入片头（视频在放、配乐分轨同时起播），放完自己结束，返回 -1。
func test_plays_to_end_then_title() -> void:
	var opening: OpeningVideo = OpeningVideo.new()
	add_child(opening)
	var state: Dictionary = {"position": INF}
	var run: Callable = func() -> void:
		state["position"] = await opening.play(
			SHORT, AudioStreamOggVorbis.load_from_buffer(PackFiles.read_bytes(TEST_MUSIC))
		)
	run.call()
	await wait_process_frames(3)
	assert_true(opening.player.is_playing(), "进入片头：视频在放")
	assert_true(opening.music_player.playing, "配乐分轨同时起播")
	await wait_until(func() -> bool: return state["position"] != INF, 5.0)
	var position: float = state["position"]
	assert_eq(position, -1.0, "自然结束")
	assert_false(is_instance_valid(opening), "放完片头层移除，进标题")


## 放到一半按键跳过：立刻结束，返回停下的秒数。
func test_skip_while_playing() -> void:
	var opening: OpeningVideo = OpeningVideo.new()
	add_child(opening)
	var state: Dictionary = {"position": INF}
	var run: Callable = func() -> void:
		state["position"] = await opening.play(
			SHORT, AudioStreamOggVorbis.load_from_buffer(PackFiles.read_bytes(TEST_MUSIC))
		)
	run.call()
	await wait_seconds(0.3)
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	opening._input(key)
	await wait_process_frames(1)
	var position: float = state["position"]
	assert_between(position, 0.0, 0.99, "跳过：返回停下的秒数")
	assert_false(is_instance_valid(opening))


## 关窗问句开着时片头停住：不认跳过键，也不当卡住（RC-384）。
func test_hold_pauses_without_stall() -> void:
	var opening: OpeningVideo = OpeningVideo.new()
	add_child(opening)
	opening._started = true
	opening.watch(OpeningVideo.STALL_SECONDS + 1.0, true)
	assert_false(opening._done, "挡住时不计卡住")
	opening.free()


## 起播后画面根本没在放（解码失败）：当帧就结束，标题曲从头放，不卡死。
func test_failed_playback_finishes() -> void:
	var opening: OpeningVideo = OpeningVideo.new()
	add_child(opening)
	watch_signals(opening)
	opening._started = true
	opening.watch(0.016, false)
	assert_signal_emitted_with_parameters(opening, "finished", [0.0])


func test_ios_no_draw_times_out_even_if_video_clock_advances() -> void:
	var opening: OpeningVideo = OpeningVideo.new()
	add_child(opening)
	var start: Callable = func() -> void: await opening.play(SHORT)
	start.call()
	watch_signals(opening)
	opening._awaiting_draw = true
	opening.watch(OpeningVideo.STALL_SECONDS, true)
	assert_false(opening._done, "暂停期间不计入等待首绘时间")
	opening.watch(OpeningVideo.STALL_SECONDS, false)
	assert_signal_emitted_with_parameters(opening, "finished", [0.0])


func test_ios_draw_waits_for_visible_video_area_after_layout() -> void:
	var opening: OpeningVideo = OpeningVideo.new()
	add_child(opening)
	var start: Callable = func() -> void: await opening.play(SHORT)
	start.call()
	opening._awaiting_draw = true
	opening.player.size = Vector2.ZERO
	opening._on_video_draw()
	assert_true(opening._awaiting_draw)
	opening.watch(OpeningVideo.STALL_SECONDS * 0.9, false)
	opening.player.position = Vector2.ZERO
	opening.player.size = Vector2(32, 18)
	opening._on_video_draw()
	assert_false(opening._awaiting_draw)
	opening.watch(OpeningVideo.STALL_SECONDS * 0.2, false)
	assert_false(opening._done, "重排后正常绘制，取消超时")
	opening._finish(0.0)


func test_music_fades_with_video_clock_and_skip_releases_both_streams() -> void:
	MusicPlayer.ensure_buses()
	var bus: int = AudioServer.get_bus_index(&"Music")
	var muted: bool = AudioServer.is_bus_mute(bus)
	AudioServer.set_bus_mute(bus, true)
	for event: InputEvent in [InputEventMouseButton.new(), InputEventJoypadButton.new()]:
		var opening := OpeningVideo.new()
		add_child(opening)
		var start: Callable = func() -> void: await opening.play(SHORT)
		start.call()
		var audio: AudioStreamPlayer = opening.music_player
		opening._update_music_fade(OpeningVideo.VIDEO_SECONDS - 2.5)
		assert_almost_eq(audio.volume_db, 0.0, 0.001)
		opening._update_music_fade(OpeningVideo.VIDEO_SECONDS - 1.25)
		assert_almost_eq(db_to_linear(audio.volume_db), 0.5, 0.001)
		opening.hold = func() -> bool: return true
		opening._process(1.0)
		assert_almost_eq(db_to_linear(audio.volume_db), 0.5, 0.001, "暂停期间不继续淡出")
		opening.hold = Callable()
		opening._update_music_fade(OpeningVideo.VIDEO_SECONDS)
		assert_lte(audio.volume_db, -79.0)
		assert_true(AudioServer.is_bus_mute(bus))
		if event is InputEventMouseButton:
			(event as InputEventMouseButton).button_index = MOUSE_BUTTON_LEFT
			(event as InputEventMouseButton).pressed = true
		else:
			(event as InputEventJoypadButton).button_index = JOY_BUTTON_A
			(event as InputEventJoypadButton).pressed = true
		opening._input(event)
		assert_false(audio.playing)
		assert_null(audio.stream)
		assert_null(opening.player.stream)
		assert_false(opening.sync_music())
		await wait_process_frames(2)
		assert_false(is_instance_valid(opening))
	AudioServer.set_bus_mute(bus, muted)


## 两条声轨各走设置里对应的音量总线。
func test_audio_buses_follow_settings() -> void:
	var opening: OpeningVideo = OpeningVideo.new()
	add_child_autofree(opening)
	assert_eq(opening.player.bus, &"Sfx", "视频自带的环境声与音效跟音效音量")
	assert_eq(opening.music_player.bus, &"Music", "配乐分轨跟音乐音量")


## 配乐与画面差过阈值就对到画面位置；差在阈值内不动（不会每帧跳）。
func test_music_follows_video_position() -> void:
	var opening: OpeningVideo = OpeningVideo.new()
	add_child(opening)
	var state: Dictionary = {"position": INF}
	var run: Callable = func() -> void:
		state["position"] = await opening.play(
			SHORT, AudioStreamOggVorbis.load_from_buffer(PackFiles.read_bytes(TEST_MUSIC))
		)
	run.call()
	await wait_seconds(0.3)
	assert_false(opening.sync_music(), "刚起播两轨对齐，不用对")
	opening.music_player.seek(8.0)
	assert_true(opening.sync_music(), "差了几秒：对到画面位置")
	opening._finish(0.0)
