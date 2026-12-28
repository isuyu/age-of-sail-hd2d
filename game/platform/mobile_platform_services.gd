# Android/iOS共用；运行时只通过平台接口选择，不依赖原生插件。
class_name MobilePlatformServices
extends PlatformServices

## device_tier编码（CONTRACT 19）：与hd2d.md §7画质档位一一对应。
const TIER_LOW: int = 0
const TIER_MEDIUM: int = 1
const TIER_HIGH: int = 2
const GIB: int = 1024 * 1024 * 1024
const MEMINFO_PATH: String = "/proc/meminfo"
# 保守阈值：3 GiB以下的机型只给低档；6 GiB以上且GPU属已知高端系列才给高档。
const LOW_MEMORY_BYTES: int = 3 * GIB
const HIGH_MEMORY_BYTES: int = 6 * GIB
# 小写匹配；名单只用于降档或升档的保守判断，未知GPU一律按中档。
const LOW_GPU_PATTERNS: PackedStringArray = [
	"mali-4",
	"mali-t",
	"mali-g31",
	"mali-g51",
	"mali-g52",
	"mali-g57",
	"adreno (tm) 3",
	"adreno (tm) 4",
	"adreno (tm) 50",
	"adreno (tm) 51",
	"adreno (tm) 61",
	"powervr",
	"swiftshader",
	"llvmpipe",
]
const HIGH_GPU_PATTERNS: PackedStringArray = [
	"adreno (tm) 7",
	"adreno (tm) 8",
	"adreno (tm) 66",
	"adreno (tm) 69",
	"immortalis",
	"mali-g71",
	"mali-g72",
	"mali-g76",
	"mali-g77",
	"mali-g78",
	"mali-g710",
	"mali-g715",
	"mali-g720",
	"mali-g925",
	"xclipse",
	"apple",
]

## -1 尚未探测，0 已探测但不可用。失败也缓存，避免调试浮窗每半秒重复访问系统。
static var _cached_physical: int = -1

## 覆盖层挂载点；未注入时挂到场景树根。
var overlay_host: Node
## 以下依赖可注入，无头测试据此模拟有软键盘的设备。
var keyboard_available: Callable = func() -> bool:
	return DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD)
var keyboard_show: Callable = DisplayServer.virtual_keyboard_show
var keyboard_hide: Callable = DisplayServer.virtual_keyboard_hide
var memory_info: Callable = OS.get_memory_info
var android_memory_reader: Callable = _read_android_activity_memory
var meminfo_reader: Callable = _read_meminfo
var adapter_name: Callable = RenderingServer.get_video_adapter_name
var rendering_method: Callable = RenderingServer.get_current_rendering_method
var _text_input: MobileTextInput


## 高刷新率真机避免在菜单和轻场景空跑 120 帧。桌面模拟触屏与无头测试不改变全局帧率。
func _init() -> void:
	_apply_frame_cap(OS.has_feature("mobile"), DisplayServer.get_name() == "headless")


static func _apply_frame_cap(mobile: bool, headless: bool) -> void:
	if mobile and not headless:
		Engine.max_fps = 60


func storage() -> SaveBackend:
	return UserDirSaveBackend.new()


func supports_quit() -> bool:
	return false


func button_layout() -> StringName:
	# 移动端外接手柄时按手柄标识提示，否则为触屏。
	var pad: StringName = connected_pad_layout()
	return &"touch" if pad.is_empty() else pad


## 分档和调试浮窗共用同一套探测顺序，系统已给出内存时不打开 proc 文件。
func physical_memory_bytes() -> int:
	# 任一内存探针被替换时，只使用本实例的探针，不读写进程缓存。
	if (
		memory_info != OS.get_memory_info
		or android_memory_reader != _read_android_activity_memory
		or meminfo_reader != _read_meminfo
	):
		return _probe_physical_memory(false)
	if _cached_physical < 0:
		_cached_physical = maxi(0, _probe_physical_memory(true))
	return _cached_physical if _cached_physical > 0 else -1


func _probe_physical_memory(report: bool) -> int:
	var memory: Dictionary = memory_info.call()
	var physical: int = memory.get("physical", -1)
	if physical > 0:
		return physical
	var activity_memory: int = android_memory_reader.call()
	var proc_memory: int = -1
	if activity_memory <= 0:
		var text: String = meminfo_reader.call()
		proc_memory = parse_meminfo_total_bytes(text)
	if report:
		print(
			(
				"NK2_RAM_PROBE os=%d android_am=%d meminfo=%d"
				% [physical, activity_memory, proc_memory]
			)
		)
	return activity_memory if activity_memory > 0 else proc_memory


func device_tier() -> int:
	var adapter: String = adapter_name.call()
	var method: String = rendering_method.call()
	return tier_for(physical_memory_bytes(), adapter, method)


## AndroidRuntime 提供当前活动。内部类的构造方法保留外部类名和 $，不能按普通脚本类实例化。
static func _read_android_activity_memory() -> int:
	if (
		not OS.has_feature("android")
		or not Engine.has_singleton("AndroidRuntime")
		or not Engine.has_singleton("JavaClassWrapper")
	):
		return -1
	var runtime: Object = Engine.get_singleton("AndroidRuntime")
	var wrapper: Object = Engine.get_singleton("JavaClassWrapper")
	var activity: Object = runtime.call("getActivity")
	if activity == null:
		return -1
	var manager: Object = activity.call("getSystemService", "activity")
	var klass: Object = wrapper.call("wrap", "android.app.ActivityManager$MemoryInfo")
	if manager == null or klass == null:
		return -1
	var info: Object = klass.call("ActivityManager$MemoryInfo")
	if info == null:
		return -1
	manager.call("getMemoryInfo", info)
	if wrapper.call("get_exception") != null:
		return -1
	return _total_memory_field(info, wrapper)


## JavaObject 不直接暴露实例字段，通过公开字段的 getLong 读取 64 位字节数。
static func _total_memory_field(info: Object, wrapper: Object) -> int:
	var cls: Object = info.call("getClass")
	if cls == null:
		return -1
	var field: Object = cls.call("getField", "totalMem")
	if field == null:
		return -1
	var total: Variant = field.call("getLong", info)
	if wrapper.call("get_exception") != null or not total is int:
		return -1
	var bytes: int = total
	return bytes


## Android 导出包的 FileAccess 可能无法打开 proc，优先用 Java 字符流读取。
static func _read_meminfo() -> String:
	if not OS.has_feature("android"):
		return ""
	if Engine.has_singleton("JavaClassWrapper"):
		var row: String = _java_meminfo(Engine.get_singleton("JavaClassWrapper"))
		if not row.is_empty():
			return row
	var file: FileAccess = FileAccess.open(MEMINFO_PATH, FileAccess.READ)
	if file == null:
		return ""
	var line: String = _meminfo_total_line(
		file.get_line, func() -> bool: return file.eof_reached() or file.get_error() != OK
	)
	file.close()
	return line if not line.is_empty() else FileAccess.get_file_as_string(MEMINFO_PATH)


static func _java_meminfo(wrapper: Object) -> String:
	var reader_class: Object = wrapper.call("wrap", "java.io.FileReader")
	var buffer_class: Object = wrapper.call("wrap", "java.io.BufferedReader")
	if reader_class == null or buffer_class == null:
		return ""
	var reader: Object = reader_class.call("FileReader", MEMINFO_PATH)
	if reader == null:
		return ""
	var buffer: Object = buffer_class.call("BufferedReader", reader)
	if buffer == null:
		reader.call("close")
		return ""
	var result: String = _meminfo_total_line(func() -> Variant: return buffer.call("readLine"))
	buffer.call("close")
	return result


## Java 流结束时返回 null。FileAccess 首读前就可能报告 EOF，先看行再检查流状态。
static func _meminfo_total_line(read_line: Callable, at_end: Callable = Callable()) -> String:
	for _index: int in 128:
		var row: Variant = read_line.call()
		if not row is String:
			break
		var line: String = row
		if line.begins_with("MemTotal:"):
			return line
		if at_end.is_valid() and at_end.call():
			break
	return ""


## 内核的 kB 表示 KiB。只接受完整字段，乘法溢出时仍按内存未知处理。
static func parse_meminfo_total_bytes(text: String) -> int:
	for line: String in text.split("\n"):
		var fields: PackedStringArray = line.strip_edges().replace("\t", " ").split(" ", false)
		if fields.size() != 3 or fields[0] != "MemTotal:" or fields[2] != "kB":
			continue
		if not fields[1].is_valid_int() or fields[1].length() > 16:
			return -1
		var kib: int = fields[1].to_int()
		return kib * 1024 if kib > 0 and kib <= (0x7fffffffffffffff >> 10) else -1
	return -1


## 纯函数：physical为字节数（未知为-1），adapter为GPU名，method为当前渲染方式。
static func tier_for(physical: int, adapter: String, method: String) -> int:
	var gpu: String = adapter.to_lower()
	# Compatibility渲染器下HD-2D按低档跑（忠实2D已退役，移动版上线前重议），效果不应默认开启。
	if method == "gl_compatibility" or physical <= 0 or physical < LOW_MEMORY_BYTES:
		return TIER_LOW
	if _matches(gpu, LOW_GPU_PATTERNS):
		return TIER_LOW
	if physical >= HIGH_MEMORY_BYTES and _matches(gpu, HIGH_GPU_PATTERNS):
		return TIER_HIGH
	return TIER_MEDIUM


func supports_text_input() -> bool:
	var available: bool = keyboard_available.call()
	return available


func show_text_input(
	initial: String, max_chars: int = 0, captions: PackedStringArray = PackedStringArray()
) -> String:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var host: Node = overlay_host
	if not is_instance_valid(host) and tree != null:
		host = tree.root
	if not supports_text_input() or host == null:
		if tree != null:
			await tree.process_frame
		return ""
	var overlay := MobileTextInput.new()
	attach_input(overlay)
	overlay.open(initial, max_chars, captions)
	var text: String = await overlay.finished
	if _text_input == overlay:
		_text_input = null
	return text


func attach_input(overlay: MobileTextInput) -> void:
	if is_instance_valid(_text_input):
		_text_input.cancel()
	overlay.keyboard_show = keyboard_show
	overlay.keyboard_hide = keyboard_hide
	_text_input = overlay
	var host: Node = (
		overlay_host
		if is_instance_valid(overlay_host)
		else (Engine.get_main_loop() as SceneTree).root
	)
	host.add_child(overlay)
	overlay.finished.connect(
		func(_text: String) -> void:
			if _text_input == overlay:
				_text_input = null,
		CONNECT_ONE_SHOT
	)


## 只读：当前打开的软键盘覆盖层，供宿主退出与测试使用。
func active_text_input() -> MobileTextInput:
	return _text_input if is_instance_valid(_text_input) else null


static func _matches(gpu: String, patterns: PackedStringArray) -> bool:
	for pattern: String in patterns:
		if gpu.contains(pattern):
			return true
	return false
