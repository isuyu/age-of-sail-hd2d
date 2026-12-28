@tool
extends EditorExportPlugin
# H1 #229：按 content/art/export_manifest.json 把现代美术原样打进包。
# ArtResolver 运行时直接读 PNG 原字节，所以这里跳过引擎导入的纹理，按清单逐个验 SHA 后加入。
# 发布导出另加 art_release 特性，运行时据此打开 ArtResolver 严格模式。
const ART_ROOT := "res://content/art/"
const MANIFEST_PATH := "res://content/art/export_manifest.json"
const RELEASE_FEATURE := "art_release"
## 分包导出（与 PackMount.FEATURE 相同）：美术不进基础包。
const SPLIT_FEATURE := "split_packs"


func _get_name() -> String:
	return "ModernArtExport"


func _get_export_features(_platform: EditorExportPlatform, debug: bool) -> PackedStringArray:
	return PackedStringArray() if debug else PackedStringArray([RELEASE_FEATURE])


func _export_begin(features: PackedStringArray, is_debug: bool, _path: String, _flags: int) -> void:
	if features.has(SPLIT_FEATURE):
		# 资源打包设计 §5.3：美术由 tools/export/pack_tool.gd 另打 art.pck，基础包不带。
		get_export_platform().add_message(
			EditorExportPlatform.EXPORT_MESSAGE_INFO, "ModernArtExport", "split_packs: art.pck"
		)
		return
	var rows: Array = load_rows(MANIFEST_PATH)
	if rows.is_empty():
		_fail("缺少或无效的美术导出清单，先运行 tools/art/art_manifest.py")
		return
	var added: int = 0
	var mobile: bool = features.has("mobile_webp")
	var cache: String = OS.get_environment("NK2_MOBILE_WEBP_DIR") if mobile else ""
	var models: String = OS.get_environment("NK2_MOBILE_MODELS") if mobile else ""
	var table: Dictionary = {}
	var paintings: PackedStringArray = []
	if not cache.is_empty() and OS.has_environment("NK2_MOBILE_PAINTINGS"):
		paintings = FileAccess.get_file_as_string(OS.get_environment("NK2_MOBILE_PAINTINGS")).split(
			"\n", false
		)
	var saved: int = 0
	if not models.is_empty():
		add_file(ART_ROOT + "mobile_models.nkp", FileAccess.get_file_as_bytes(models), false)
	for raw: Variant in rows:
		var error: String = check_row(raw)
		if not error.is_empty():
			_fail(error)
			continue
		var row: Dictionary = raw
		var source: String = ART_ROOT + String(row["path"])
		added += 1
		if not models.is_empty() and source.ends_with(".glb"):
			continue
		var data: PackedByteArray = FileAccess.get_file_as_bytes(source)
		if not cache.is_empty() and source.ends_with(".png"):
			var sha: String = row["sha256"]
			var record: Dictionary = {}
			var file: String = sha + ".webp"
			var webp: PackedByteArray = _encode(
				data, cache, file, paintings.has(row["path"]), record
			)
			if not webp.is_empty():
				saved += data.size() - webp.size()
				var digest: HashingContext = HashingContext.new()
				digest.start(HashingContext.HASH_SHA256)
				digest.update(webp)
				record["size"] = webp.size()
				record["source_sha256"] = sha
				record["sha256"] = digest.finish().hex_encode()
				table[row["path"]] = record
				data = webp
		add_file(source, data, false)
	if not cache.is_empty():
		var record: Dictionary = {"schema_version": 1, "files": table, "omitted": []}
		add_file(ART_ROOT + "export_transcode.json", JSON.stringify(record).to_utf8_buffer(), false)
		print("NK2_MOBILE_ART webp=%d saved=%d" % [table.size(), saved])
	add_file(MANIFEST_PATH, FileAccess.get_file_as_bytes(MANIFEST_PATH), false)
	var message: String = "mode=%s art_files=%d" % ["debug" if is_debug else "release", added]
	get_export_platform().add_message(
		EditorExportPlatform.EXPORT_MESSAGE_INFO, "ModernArtExport", message
	)


## 只对清单里的不透明绘景尝试高质量 WebP，其余必须像素完全相同。缓存命中也用引擎验。
static func _encode(
	png: PackedByteArray, cache: String, file: String, painting: bool, record: Dictionary
) -> PackedByteArray:
	var source: Image = Image.new()
	if source.load_png_from_buffer(png) != OK:
		return PackedByteArray()
	var grades: Array[int] = [0]
	if painting and source.get_format() == Image.FORMAT_RGB8:
		grades = [90, 96, 0]
	for grade: int in grades:
		var folder: String = cache if grade == 0 else cache + str(grade)
		var webp: PackedByteArray = FileAccess.get_file_as_bytes(folder.path_join(file))
		if webp.is_empty() or webp.size() >= png.size():
			continue
		var back: Image = Image.new()
		if back.load_webp_from_buffer(webp) != OK:
			continue
		if source.get_format() != back.get_format() or source.get_size() != back.get_size():
			continue
		if grade == 0:
			if source.get_data() != back.get_data():
				continue
			record["codec"] = "webp_lossless"
		else:
			# 与桌面 SplitPacks.psnr 同口径。Q90 低于 37 dB 就提升到 Q96，
			# Q96 仍低于桌面下限 36 dB 时只接受无损。透明通道不参与 RGB 均方误差。
			var metrics: Dictionary = source.compute_image_metrics(back, false)
			var mse: float = float(metrics["mean_squared"]) * 4.0 / 3.0
			var psnr: float = 10.0 * log(65025.0 / maxf(mse, 1.0e-10)) / log(10.0)
			if psnr < (37.0 if grade == 90 else 36.0):
				continue
			record["codec"] = "webp_lossy_q%d" % grade
			record["psnr"] = psnr
		return webp
	return PackedByteArray()


func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	# 引擎导入的纹理与原 JSON 都由 _export_begin 按清单原样带入，避免重复和转换。
	if path.begins_with(ART_ROOT):
		skip()


## 读清单的 files 数组；文件缺失或格式无效时返回空数组。
static func load_rows(manifest_path: String) -> Array:
	if not FileAccess.file_exists(manifest_path):
		return []
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	if not raw is Dictionary:
		return []
	var files: Variant = (raw as Dictionary).get("files", [])
	return files if files is Array else []


## 校验单行：路径安全、文件存在、SHA 一致；通过返回空串，否则返回错误说明。
static func check_row(raw: Variant, root: String = ART_ROOT) -> String:
	if not raw is Dictionary:
		return "美术清单条目格式无效"
	var row: Dictionary = raw
	var relative: Variant = row.get("path")
	var expected: Variant = row.get("sha256")
	if not relative is String or not expected is String:
		return "美术清单条目缺少 path 或 sha256"
	if not safe_path(relative):
		return "美术路径不安全：" + String(relative)
	var source: String = root + String(relative)
	if not FileAccess.file_exists(source):
		return "美术文件缺失：" + String(relative)
	if FileAccess.get_sha256(source) != expected:
		return "美术 SHA 不符：" + String(relative)
	return ""


## P5：小写 ASCII、相对路径、不含 . 或 .. 段与反斜杠。
static func safe_path(value: String) -> bool:
	if value.is_empty() or value.is_absolute_path() or "\\" in value or "//" in value:
		return false
	if value != value.to_lower():
		return false
	for part: String in value.split("/"):
		if part.is_empty() or part == "." or part == ".." or part.validate_filename() != part:
			return false
	for index: int in value.length():
		if value.unicode_at(index) > 127:
			return false
	return true


func _fail(message: String) -> void:
	get_export_platform().add_message(
		EditorExportPlatform.EXPORT_MESSAGE_ERROR, "ModernArtExport", message
	)
