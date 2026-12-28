# 现代片头「一张未完成的世界地图」（用户 11-30 定稿 v10b，local/opening-v2/故事框架方案.md；12-09 定为首个正式版必须项）。
# 启动读完数据、进标题菜单之前满屏放一次（首次启动也一样）；鼠标、键盘、手柄任一键按下即跳过（滚轮不算）。
# 人物名字幕与片尾标志已烧进画面（简体）；片长 65.2 秒。
# 视频自带环境声与音效走 Sfx 总线；片头曲 track_20 跟随配乐偏好，独立走 Music 总线。
# 文件缺失、解码失败或画面卡住不动时直接进标题，不卡死。
class_name OpeningVideo
extends CanvasLayer

## 供启动日志记录：自然结束为 -1，跳过时为视频秒数，播放失败为 0。
signal finished(position: float)

const PATH: String = "res://content/art/shared/title/opening.ogv"
## 按 opening.ogv 成片时长淡出，不能取完整曲目的长度。
const VIDEO_SECONDS: float = 65.2
const MUSIC_FADE_SECONDS: float = 2.5
## 配乐分轨与画面差超过这么多秒就把配乐对到画面位置（画面卡顿时视频时钟会落后于真实时间，
## 独立的配乐不跟着慢；12-09 实测窗口改尺寸时 10 秒差出约 0.18 秒，渲染很慢时差得更多）。
const MUSIC_SYNC: float = 0.15
## 没被挡住时画面这么久不前进，当作播放失败，直接进标题。
const STALL_SECONDS: float = 3.0
## 在界面（10）之上，盖住启动时的标题画面；在模态层（20）之下，关窗问句要看得见（RC-384）。
const LAYER: int = 19
const ASPECT: float = 16.0 / 9.0
const HINT_SECONDS: float = 4.5
const HINT_FADE: float = 0.5

var player: VideoStreamPlayer
var music_player: AudioStreamPlayer
var skip_hint_text: String = ""
## 返回真时片头停住、不认跳过键（关窗问句开着），由宿主注入。
var hold: Callable
var _done: bool = false
var _started: bool = false
var _last_position: float = -1.0
var _stalled: float = 0.0
var _awaiting_draw: bool = false
var _skip_hint: Label


## 无头运行（测试、冒烟）不放；视频文件不在时也跳过，直接进标题。
static func available(path: String = PATH) -> bool:
	return DisplayServer.get_name() != "headless" and PackFiles.exists(path)


func _ready() -> void:
	layer = LAYER
	var back: ColorRect = ColorRect.new()
	back.color = Color.BLACK
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	# 窗口不是 16:9 时按比例缩放、上下或左右留黑边。
	var frame: AspectRatioContainer = AspectRatioContainer.new()
	frame.ratio = ASPECT
	frame.stretch_mode = AspectRatioContainer.STRETCH_FIT
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	player = VideoStreamPlayer.new()
	player.expand = true
	player.bus = &"Sfx"
	player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	player.finished.connect(_finish.bind(-1.0))
	frame.add_child(player)
	music_player = AudioStreamPlayer.new()
	music_player.bus = &"Music"
	add_child(music_player)


## 开始播放并等到放完、被跳过或放不起来，返回停下的位置（同 finished）。
func play(path: String = PATH, soundtrack: AudioStream = null) -> float:
	LoadTrace.stage("boot.opening_begin")  # RC-480/482：片头前后各一行，启动耗时与片头分得开
	if not PackFiles.exists(path):
		_finish.call_deferred(0.0)
	else:
		var stream: VideoStreamTheora = VideoStreamTheora.new()
		stream.file = path
		player.stream = stream
		music_player.stream = soundtrack
		if OS.get_name() == "iOS":
			_awaiting_draw = true
			player.draw.connect(_on_video_draw)
		player.play()
		if music_player.stream != null:
			music_player.play()
		_started = true
		if UiScale.mobile_layout and not skip_hint_text.is_empty():
			_show_skip_hint()
	var position: float = await finished
	LoadTrace.stage("boot.opening_end position=%.1f" % position)
	return position


func _process(delta: float) -> void:
	var held: bool = _held()
	player.paused = held
	music_player.stream_paused = held
	watch(delta, held)
	if not held:
		sync_music()
		if _skip_hint != null:
			_update_skip_hint(player.stream_position)


## 轻提示不接管触摸，整屏仍由 _input 处理跳过。
func _show_skip_hint() -> void:
	_skip_hint = Label.new()
	_skip_hint.name = "SkipHint"
	_skip_hint.text = skip_hint_text
	_skip_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skip_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skip_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_skip_hint)
	UiScale.listen(_layout_skip_hint)
	_layout_skip_hint()


func _layout_skip_hint() -> void:
	var safe: Rect2 = DisplayLayout.control_safe_rect(get_viewport().get_visible_rect().size)
	var font_size: int = UiScale.font_size(20)
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = Color("141318b8")
	box.border_color = Color("e6bd775c")
	box.set_border_width_all(maxi(1, roundi(UiScale.factor)))
	box.set_content_margin_all(ceilf(font_size * 0.3))
	box.content_margin_left = font_size
	box.content_margin_right = font_size
	box.set_corner_radius_all(font_size)
	ParchmentSkin.text(_skip_hint, Color("f4d69a"), font_size)
	_skip_hint.add_theme_stylebox_override(&"normal", box)
	_skip_hint.reset_size()
	_skip_hint.position = (safe.end - _skip_hint.size - Vector2.ONE * UiScale.px(18)).floor()


## 跟随视频时钟，关窗问句暂停播放时也暂停淡出。
func _update_skip_hint(seconds: float) -> void:
	if seconds >= HINT_SECONDS + HINT_FADE:
		_clear_skip_hint()
	elif seconds > HINT_SECONDS:
		_skip_hint.modulate.a = 1.0 - smoothstep(HINT_SECONDS, HINT_SECONDS + HINT_FADE, seconds)


func _clear_skip_hint() -> void:
	if _skip_hint != null:
		UiScale.unlisten(_layout_skip_hint)
		_skip_hint.queue_free()
		_skip_hint = null


func _exit_tree() -> void:
	_clear_skip_hint()


## 配乐以画面为准：差超过 MUSIC_SYNC 就跳到画面位置；配乐提前放完而画面没完时从画面位置补放。
## 返回这一帧有没有对过（测试用）。
func sync_music() -> bool:
	if _done or not _started or music_player.stream == null:
		return false
	var video: float = player.stream_position
	_update_music_fade(video)
	if video >= music_player.stream.get_length() - MUSIC_SYNC:
		return false
	if not music_player.playing:
		music_player.play(video)
		return true
	var music: float = music_player.get_playback_position() + AudioServer.get_time_since_last_mix()
	if absf(music - video) <= MUSIC_SYNC:
		return false
	music_player.seek(video)
	return true


## 按视频时钟线性衰减振幅；暂停时冻结，跳过时无需取消定时器，也不改变总线音量。
func _update_music_fade(seconds: float) -> void:
	var remaining: float = VIDEO_SECONDS - seconds
	if remaining < MUSIC_FADE_SECONDS:
		music_player.volume_db = linear_to_db(maxf(remaining / MUSIC_FADE_SECONDS, 0.0001))


## Theora 的时钟可独立前进，空纹理也会提前分配。首个有效绘制请求只能证明布局和纹理就绪，
## 不能证明 Metal 已呈现画面。初次布局尺寸为零时继续等容器重排后的绘制。
func _on_video_draw() -> void:
	if not _awaiting_draw or _done:
		return
	var texture: Texture2D = player.get_video_texture()
	if texture == null or texture.get_width() <= 0 or texture.get_height() <= 0:
		return
	var viewport_rect: Rect2 = get_viewport().get_visible_rect()
	if not player.get_global_rect().intersection(viewport_rect).has_area():
		return
	_awaiting_draw = false
	LoadTrace.stage(
		(
			"boot.opening_draw texture=%s player=%s viewport=%s"
			% [texture.get_size(), player.size, viewport_rect.size]
		)
	)


## 未起播、一直没有有效绘制请求或时钟卡住，直接结束（标题曲从头放）。
func watch(delta: float, held: bool) -> void:
	if _done or not _started:
		return
	if held:
		_stalled = 0.0
		return
	if not player.is_playing():
		_finish(0.0)
		return
	var position: float = player.stream_position
	if not _awaiting_draw and position > _last_position + 0.001:
		_last_position = position
		_stalled = 0.0
		return
	_stalled += delta
	if _stalled >= STALL_SECONDS:
		if _awaiting_draw:
			LoadTrace.stage("boot.opening_draw_timeout position=%.2f" % position)
		_finish(0.0)


func _held() -> bool:
	if not hold.is_valid():
		return false
	var held: bool = hold.call()
	return held


func _input(event: InputEvent) -> void:
	if _done or _held() or not skip_event(event):
		return
	get_viewport().set_input_as_handled()
	_finish(player.stream_position)


## 跳过键：任意键盘键、手柄键、鼠标键或触屏按下（不含按住重复、松开与滚轮）。
static func skip_event(event: InputEvent) -> bool:
	if not event.is_pressed() or event.is_echo():
		return false
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null:
		return (
			click.button_index
			not in [
				MOUSE_BUTTON_WHEEL_UP,
				MOUSE_BUTTON_WHEEL_DOWN,
				MOUSE_BUTTON_WHEEL_LEFT,
				MOUSE_BUTTON_WHEEL_RIGHT,
			]
		)
	return (
		event is InputEventKey or event is InputEventJoypadButton or event is InputEventScreenTouch
	)


func _finish(position: float) -> void:
	if _done:
		return
	_done = true
	_clear_skip_hint()
	if player != null:
		player.stop()
	if music_player != null:
		music_player.stop()
	# finished 会同步恢复启动协程，等到帧末才销毁会让解码器与剧情目录的解析峰值重叠。
	if player != null:
		player.stream = null
	if music_player != null:
		music_player.stream = null
	finished.emit(position)
	queue_free()
