# M0-4：移动调试包专用。只让开关接收触摸，收起时停止采样。
class_name MobileDiagnostics
extends CanvasLayer

const INTERVAL_USEC: int = 500000

var _platform: PlatformServices
var _toggle: Button = Button.new()
var _stats: Label = Label.new()
var _start: int
var _frames: int


func _init(platform: PlatformServices) -> void:
	_platform = platform


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_toggle.text = "FPS"
	_toggle.focus_mode = Control.FOCUS_NONE
	_toggle.toggle_mode = true
	_toggle.toggled.connect(_set_open)
	add_child(_toggle)
	_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stats.add_theme_color_override(&"font_color", Color.WHITE)
	var panel: StyleBoxFlat = StyleBoxFlat.new()
	panel.bg_color = Color(0.025, 0.035, 0.05, 0.84)
	_stats.add_theme_stylebox_override(&"normal", panel)
	add_child(_stats)
	_set_open(false)
	_layout()
	get_viewport().size_changed.connect(_layout)


func _layout() -> void:
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	var scale_factor: float = maxf(1.0, UiScale.detected_device())
	var font_size: int = ceili(13.0 * scale_factor)
	_toggle.add_theme_font_size_override(&"font_size", font_size)
	_toggle.size = Vector2.ONE * ceilf(44.0 * scale_factor)
	_toggle.position = safe.position + Vector2(0, safe.size.y * 0.25)
	_stats.add_theme_font_size_override(&"font_size", font_size)
	_stats.position = safe.position


func _set_open(open: bool) -> void:
	_stats.visible = open
	set_process(open)
	_start = Time.get_ticks_usec()
	_frames = 0
	if open:
		_refresh(0.0)


func _process(_delta: float) -> void:
	_frames += 1
	var now: int = Time.get_ticks_usec()
	var elapsed: int = now - _start
	if elapsed >= INTERVAL_USEC:
		# 用墙钟计算窗口内平均帧间隔，避免引擎截断 delta 掩盖长帧。
		_refresh(float(elapsed) / (1000.0 * _frames))
		_frames = 0
		_start = now


func _refresh(frame_ms: float) -> void:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var safe: Rect2 = DisplayLayout.safe_rect(view)
	var physical: int = (
		(_platform as MobilePlatformServices).physical_memory_bytes()
		if _platform is MobilePlatformServices
		else OS.get_memory_info().get("physical", -1)
	)
	var video: int = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_VIDEO_MEM_USED
	)
	var lines: PackedStringArray = [
		(
			"%d FPS   %.1f ms avg   tier %d"
			% [Engine.get_frames_per_second(), frame_ms, _platform.device_tier()]
		),
		"RAM %s   VRAM %s" % [_mib(physical), _mib(video)],
		(
			"Static %s   peak %s"
			% [_mib(OS.get_static_memory_usage()), _mib(OS.get_static_memory_peak_usage())]
		),
		"Viewport %s   Safe %s %s" % [Vector2i(view), Vector2i(safe.position), Vector2i(safe.size)],
		RenderingServer.get_video_adapter_name(),
	]
	_stats.text = "\n".join(lines)
	_stats.reset_size()
	_layout()
	print("NK2_MOBILE t=%d %s" % [Time.get_ticks_msec(), " | ".join(lines)])


static func _mib(bytes: int) -> String:
	return "%.1f MiB" % (bytes / 1048576.0) if bytes > 0 else "N/A"
