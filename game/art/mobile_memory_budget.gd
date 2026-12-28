# 各平台共用只读索引，各 ArtResolver 在自己的锁内管理绘景与立绘。
class_name MobileMemoryBudget
extends RefCounted

## 约两张 1080p 绘景。小头像另限条数，避免长流程累积大量小项。
const MAX_BYTES: int = 16 * 1024 * 1024
const MAX_ITEMS: int = 32
const PAINTING_EDGE: int = 2048
const PORTRAIT_EDGE: int = 1024
## 只缩调色后的城市漫反射副本，保留原模型 UV、原图和 CPU 取样来源。
const GRADED_EDGE: int = 1536
const PAINTINGS: Array[String] = [
	"facilities",
	"story",
	"endings",
	"title",
	"discoveries",
	"sea_events",
	"ship_cards",
	"ship_profiles"
]

## 只共享内置只读索引。自定义美术根、临时文件、图片和模型仍由各解析器独立管理。
const INDEX_PATHS: Array[String] = [
	"res://content/art/shared/index.json",
	"res://content/art/hd2d/index.json",
	"res://content/art/shared/ui_hd2d/manifest.json"
]
static var _indexes: Dictionary[String, Dictionary] = {}
static var _generation: int = -1
static var _index_lock: Mutex = Mutex.new()

## 缓存键按最近访问顺序排列。超额时只撤掉解析器强引用，控件仍持有的图可按同一内容键复用。
var _formats: Dictionary[int, Image.Format] = {}
var _recent: Dictionary[String, int] = {}
var _live: Dictionary[String, WeakRef] = {}
var _bytes: int = 0


## 解析器在各自的锁内调用。这里不回调解析器实例，也不持有资源，避免跨线程锁顺序反转。
static func index_document(path: String, parse_object: Callable) -> Dictionary:
	if path not in INDEX_PATHS:
		return parse_object.call(path)
	_index_lock.lock()
	if _generation != PackFiles.generation:
		_generation = PackFiles.generation
		_indexes.clear()
	if not _indexes.has(path):
		var parsed: Dictionary = parse_object.call(path)
		# 只读索引不接受某个实例增删键。帧描述和 UI 行的调用方照旧先深复制再改。
		var assets: Variant = parsed.get("assets")
		if assets is Dictionary:
			var entries: Dictionary = assets
			entries.make_read_only()
		parsed.make_read_only()
		_indexes[path] = parsed
	var result: Dictionary = _indexes[path]
	_index_lock.unlock()
	return result


## 只匹配美术根下的独立画面。九宫格、图集、LUT、精灵和按像素取行色的海岸图不得改变尺寸。
static func edge_for(relative: String) -> int:
	if (
		relative.begins_with("hd2d/city/precincts/")
		or (relative.begins_with("hd2d/city/") and relative.ends_with("/ground.png"))
	):
		return PAINTING_EDGE
	if not relative.begins_with("shared/"):
		return 0
	var category: String = relative.get_slice("/", 1)
	if category == "portraits":
		return PORTRAIT_EDGE
	if category in PAINTINGS or relative.begins_with("shared/ui_hd2d/duel_ult/"):
		return PAINTING_EDGE
	return 0


## 返回该图是否纳入共享绘景预算。城市场景另按港口回收。
static func cap_path(image: Image, path: String, root: String) -> bool:
	if not UiScale.mobile_layout:
		return false
	var relative: String = path.trim_prefix(root + "/")
	# 标题卷轴只参加换舞台回收，保留源尺寸和长宽比（决定牌匾布局）。
	if relative.begins_with("shared/ui_hd2d/logo_title_"):
		return true
	var edge: int = edge_for(relative)
	cap_image(image, edge, true)
	return edge > 0 and relative.begins_with("shared/")


## 仅在上传前处理自有解码图，不修改缓存或搭城线程正在共用的 Image。
static func cap_image(image: Image, edge: int, mobile: bool) -> void:
	if not mobile or edge <= 0 or image == null or image.is_empty() or image.is_compressed():
		return
	var size: Vector2i = image.get_size()
	var longest: int = maxi(size.x, size.y)
	if longest <= edge:
		return
	var ratio: float = float(edge) / longest
	image.resize(
		maxi(1, roundi(size.x * ratio)), maxi(1, roundi(size.y * ratio)), Image.INTERPOLATE_BILINEAR
	)


func lookup(key: String, cache: Dictionary) -> Texture2D:
	var texture: Texture2D = cache.get(key)
	if texture == null and _live.has(key):
		texture = _live[key].get_ref()
		if texture == null:
			_live.erase(key)
		else:
			cache[key] = texture
			remember(key, texture, cache)
	elif _recent.has(key):
		var cost: int = _recent[key]
		_recent.erase(key)
		_recent[key] = cost
	return texture


func remember(key: String, texture: Texture2D, cache: Dictionary) -> void:
	_live.erase(key)
	forget(key)
	var cost: int = texture.get_meta(&"astc_bytes", texture.get_width() * texture.get_height() * 4)
	_recent[key] = cost
	_bytes += cost
	while _bytes > MAX_BYTES or _recent.size() > MAX_ITEMS:
		var oldest: String = _recent.keys()[0]
		_demote(oldest, cache)


## 画廊和独立剧情结束时只撤强引用，重播、其他控件仍在显示的图下次仍能命中。
func trim(cache: Dictionary, paths: Dictionary) -> int:
	var dropped: int = _recent.size()
	for key: String in _recent.keys():
		_demote(key, cache)
	prune(paths, cache, "", {}, false)
	return dropped


func trim_facilities(cache: Dictionary, paths: Dictionary, keep: Texture2D) -> void:
	for key: String in _recent.keys():
		if key.contains("/facilities/") and cache[key] != keep:
			_demote(key, cache)
	prune(paths, cache, "", {}, false)


func _demote(key: String, cache: Dictionary) -> void:
	_live[key] = weakref(cache[key])
	cache.erase(key)
	forget(key)


func forget(key: String) -> void:
	if _recent.has(key):
		_bytes -= _recent[key]
		_recent.erase(key)


## 换舞台或显式淘汰后同步清理弱索引，避免跨挂载表或快照复用。
func prune(
	paths: Dictionary, cache: Dictionary, part: String, mark: Dictionary, explicit: bool = true
) -> void:
	for key: String in _live.keys():
		var drop: bool = explicit and (part.is_empty() or key.contains(part)) and not mark.has(key)
		if drop or _live[key].get_ref() == null:
			_live.erase(key)
	for path: String in paths.keys():
		if not cache.has(paths[path]) and not _live.has(paths[path]):
			paths.erase(path)


## RC-409 诊断按贴图实例去重，供所有平台核对线程像素占用。
static func kept_pixel_bytes(cache: Dictionary) -> int:
	var total: int = 0
	var seen: Dictionary = {}
	for value: Variant in cache.values():
		if not value is Texture2D:
			continue
		var texture: Texture2D = value
		if seen.has(texture.get_instance_id()):
			continue
		seen[texture.get_instance_id()] = true
		var kept: Image = WorkerSyncGuard.kept_pixels(texture)
		if kept != null:
			total += kept.get_data_size()
	return total


## 在主线程构造解析器时探测一次。搭城线程只读取结果，不能向 RenderingDevice 同步查询。
func probe_astc(mobile: bool) -> void:
	if (
		not mobile
		or WorkerSyncGuard.off_main()
		or RenderingServer.get_current_rendering_method() != "mobile"
	):
		return
	var device: RenderingDevice = RenderingServer.get_rendering_device()
	if device == null:
		return
	for block: int in [4, 6, 8]:
		# 4.7.2 的 RD 虽有 6×6，Image 和 Texture2DRD 却都不支持它。
		var format_name: String = "FORMAT_ASTC_%dx%d" % [block, block]
		if not ClassDB.class_has_integer_constant(&"Image", format_name):
			continue
		var prefix: String = "DATA_" + format_name
		var linear: int = ClassDB.class_get_integer_constant(
			&"RenderingDevice", prefix + "_UNORM_BLOCK"
		)
		var srgb: int = ClassDB.class_get_integer_constant(
			&"RenderingDevice", prefix + "_SRGB_BLOCK"
		)
		var sampling: int = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
		if (
			device.texture_is_format_supported_for_usage(
				linear as RenderingDevice.DataFormat,
				sampling | RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT
			)
			and device.texture_is_format_supported_for_usage(
				srgb as RenderingDevice.DataFormat, sampling
			)
		):
			_formats[block] = (
				ClassDB.class_get_integer_constant(&"Image", format_name) as Image.Format
			)


## 按内容键命中时不用再读 WebP。补丁覆盖原图、取像素或经典清单验签时仍用原路径。
func painting_astc(path: String, root: String, cache: Dictionary, paths: Dictionary) -> Texture2D:
	if _formats.is_empty() or not path.begins_with(root + "/") or PackFiles.is_packed(path):
		return null
	var relative: String = path.trim_prefix(root + "/")
	var sidecar: String = root.path_join("mobile_astc").path_join(relative)
	if not PackFiles.is_packed(sidecar):
		return null
	var key: String = path + ":" + PackFiles.sha256(sidecar)
	var texture: Texture2D = lookup(key, cache)
	if texture == null:
		texture = texture_astc(sidecar)
		if texture == null:
			return null
		cache[key] = texture
		if relative.begins_with("shared/"):
			remember(key, texture, cache)
	paths[path] = key
	return texture


func texture_astc(path: String) -> Texture2D:
	if _formats.is_empty() or not PackFiles.is_packed(path):
		return null
	var data: PackedByteArray = PackFiles.read_bytes(path)
	var image: Image = _astc_image(data, _formats)
	if image == null:
		return null
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	if texture != null:
		texture.set_meta(&"astc_bytes", image.get_data_size())
		if OS.is_debug_build():
			print(
				(
					"NK2_ASTC %s block=%d size=%s bytes=%d"
					% [path, data[12], image.get_size(), image.get_data_size()]
				)
			)
	return texture


## 多材质模型保留 GLTFDocument 的贴图过滤、透明及其它槽，只替换命中的漫反射贴图。
func replace_albedos(state: GLTFState, path: String) -> void:
	if _formats.is_empty():
		return
	var images: Array[Texture2D] = state.get_images()
	var materials: Array[Material] = state.get_materials()
	for i: int in images.size():
		if images[i] == null:
			continue
		var replacement: Texture2D = texture_astc(path.path_join(str(i)))
		if replacement == null:
			continue
		for raw: Material in materials:
			var mat: BaseMaterial3D = raw as BaseMaterial3D
			if mat != null and mat.albedo_texture == images[i]:
				mat.albedo_texture = replacement
		images[i] = replacement
	state.set_images(images)


## NK2ASTC1 只接受完整块链或单级；NPOT 每一级向上取整块数，末级至少一个块。
static func _astc_image(data: PackedByteArray, formats: Dictionary[int, Image.Format]) -> Image:
	if data.size() < 16 or data.slice(0, 8) != "NK2ASTC1".to_ascii_buffer():
		return null
	var width: int = data.decode_u16(8)
	var height: int = data.decode_u16(10)
	var block: int = data[12]
	var levels: int = data[13]
	if (
		not formats.has(block)
		or data.decode_u16(14) != 1
		or mini(width, height) <= 0
		or maxi(width, height) > 8192
	):
		return null
	var w: int = width
	var h: int = height
	var expected: int = 16
	var count: int = 0
	while true:
		expected += ceili(float(w) / block) * ceili(float(h) / block) * 16
		count += 1
		if levels == 1 or maxi(w, h) == 1:
			break
		w = maxi(1, w >> 1)
		h = maxi(1, h >> 1)
	if count != levels or expected != data.size():
		return null
	return Image.create_from_data(width, height, levels > 1, formats[block], data.slice(16))
