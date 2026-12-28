# K11：只读取已构建内容清单，调用者显式配置目录；不读取原版文件。
class_name StoryCatalog
extends RefCounted

# 内置资源到六个原路线的绑定，不限制新增实体/脚本的数量。
const ORIGINAL_ROUTES: Dictionary[String, int] = {
	"snr0": -1, "snr1": 0, "snr2": 1, "snr3": 2, "snr4": 3, "snr5": 4, "snr6": 5
}


## 标题只保留回想查询所需的目录与版本，不持有清单、剧本或文本表。
class CatalogService:
	extends StoryService
	var directory: String
	var data_version: String

	func _init(root: String, version: String) -> void:
		super()
		directory = root
		data_version = version


static func _hashes(directory: String, version: String) -> Dictionary:
	PackFiles.mount_catalog(directory)
	var manifest: Dictionary = _read(directory.path_join("manifest.json"))
	if manifest.get("data_version") != version or not manifest.get("files") is Array:
		return {}
	var hashes: Dictionary = {}
	for item: Dictionary in manifest["files"]:
		hashes[item["path"]] = item["sha256"]
	return hashes


## 负数保留工具与校验用例的全目录模式；实玩按分派器使用的主角编号筛选原版入口。
static func load_from(directory: String, data: GameData, hero_id: int = -1) -> StoryService:
	if data == null:
		return null
	var service: CatalogService = CatalogService.new(directory, data.data_version())
	var hashes: Dictionary = _hashes(directory, service.data_version)
	var index: Dictionary = _checked(directory, "events/index.json", hashes)
	if not index.get("scripts") is Array:
		return _failed()
	var colony_names: Array = index.get("colony_names", [])
	for row: Dictionary in colony_names:
		var identity: int = row["id"]
		var text_id: String = row["text_id"]
		if service.runner.text_context.colony_names.has(identity):
			return _failed()
		service.runner.text_context.colony_names[identity] = text_id
		var description: String = row.get("description_text_id", "")
		if not description.is_empty():
			service.runner.text_context.colony_descriptions[identity] = description
	# C4：说话人表（tools/story/stage_tables.py）；旧数据目录没有这一项时用空表，按头像认人照常。
	if index.has("stage"):
		if not index["stage"] is String:
			return _failed()
		var stage_path: String = index["stage"]
		var tables: StageTables = StageTables.from_dict(_checked(directory, stage_path, hashes))
		if tables == null:
			return _failed()
		service.stage = StageResolver.new(tables)
		service.runner.stage = service.stage
	if not _load_originals(service, index, hashes, hero_id):
		return _failed()
	# GameData已经完成包依赖拓扑排序，只加载启用包自己的已核清单。
	for pack: Dictionary in data.packs():
		var identifier: String = pack["id"]
		var prefix: String = "packs/%s/" % identifier
		var header: Dictionary = _checked(directory, prefix + "pack.json", hashes)
		if not header.get("files") is Array:
			return _failed()
		for item: Dictionary in header["files"]:
			var relative: String = item["path"]
			if (
				not relative.begins_with("events/")
				or relative == "events/index.json"
				or relative == "events/stage.json"
			):
				continue
			var script: Dictionary = _checked(directory, prefix + relative, hashes)
			if not _valid(script):
				return _failed()
			service.scripts.append({"pack": identifier, "hero_id": -1, "script": script})
	var text_path: String = "text/zh_hant.json"
	if hashes.has(text_path):
		var text: Dictionary = _checked(directory, text_path, hashes)
		if not text.get("entries") is Dictionary:
			return _failed()
		service.runner.text_entries = text["entries"]
		service.runner.text_service = TextService.load_from(directory.path_join("text"))
		service.runner.text_service.add_pack_texts(data.pack_texts())
	return service


## 回想只取指定剧本；实玩保留公共和当前主角。两者都先按索引判定，再读文件、验图。
static func _load_originals(
	service: CatalogService,
	index: Dictionary,
	hashes: Dictionary,
	hero_id: int,
	only_id: String = ""
) -> bool:
	var seen: Dictionary = {}
	for item: Dictionary in index["scripts"]:
		var identifier: String = item["id"]
		if (
			seen.has(identifier)
			or (not item.has("hero_id") and not ORIGINAL_ROUTES.has(identifier))
		):
			return false
		seen[identifier] = true
		var route: int = item.get("hero_id", ORIGINAL_ROUTES.get(identifier, -1))
		if not only_id.is_empty() and identifier != only_id:
			continue
		if hero_id >= 0 and route != -1 and route != hero_id:
			continue
		var path: String = item["path"]
		var script: Dictionary = _checked(service.directory, path, hashes)
		if script.get("script") != identifier or not _valid(script):
			return false
		service.scripts.append({"pack": "original", "hero_id": route, "script": script})
	return true


static func _checked(directory: String, relative: String, hashes: Dictionary) -> Dictionary:
	if (
		not hashes.has(relative)
		or not GameData.is_content_payload(relative)
		or not relative.ends_with(".json")
	):
		return {}
	var path: String = directory.path_join(relative)
	if PackFiles.sha256(path) != hashes[relative]:
		return {}
	return _read(path)


static func _read(path: String) -> Dictionary:
	if not PackFiles.exists(path):
		return {}
	var document: Variant = JSON.parse_string(PackFiles.read_text(path))
	if document is Dictionary:
		return document
	return {}


static func _valid(script: Dictionary) -> bool:
	# 完整Schema在离线编译时校验；运行时另核图引用，拒绝残缺包。
	if (
		script.get("format_version") != 1
		or not script.get("nodes") is Dictionary
		or not script.get("entries") is Array
	):
		return false
	var nodes: Dictionary = script["nodes"]
	var seen: Dictionary = {}
	for entry: Dictionary in script["entries"]:
		if seen.has(entry.get("id")) or not nodes.has(entry.get("start")):
			return false
		seen[entry["id"]] = true
	for key: String in nodes:
		if not nodes[key] is Dictionary:
			return false
		var node: Dictionary = nodes[key]
		if not node.get("successors") is Array:
			return false
		for target: Variant in node["successors"]:
			if not target is String or not nodes.has(target):
				return false
	return true


static func _failed() -> StoryService:
	Diagnostics.error(&"story.catalog_invalid")
	return null


## RC-301：回想按事件键推底图。未载入的路线只在本次查询期间持有剧本，不改会话的分派列表。
static func entry_for(service: StoryService, event_key: String) -> Dictionary:
	var parts: PackedStringArray = event_key.split(":")
	if service == null or parts.size() != 2:
		return {}
	var suffix: String = ":%s.DAT:event:%s" % [parts[0], parts[1]]
	var entry: Dictionary = _find_entry(service, suffix)
	var identifier: String = parts[0].to_lower()
	if not entry.is_empty() or not service is CatalogService or not ORIGINAL_ROUTES.has(identifier):
		return entry
	for descriptor: Dictionary in service.scripts:
		var script: Dictionary = descriptor.get("script", {})
		if script.get("script") == identifier:
			return {}
	var source: CatalogService = service as CatalogService
	var temporary: CatalogService = CatalogService.new(source.directory, source.data_version)
	var hashes: Dictionary = _hashes(source.directory, source.data_version)
	var index: Dictionary = _checked(source.directory, "events/index.json", hashes)
	if (
		not index.get("scripts") is Array
		or not _load_originals(temporary, index, hashes, -1, identifier)
	):
		return {}
	return _find_entry(temporary, suffix)


static func _find_entry(service: StoryService, suffix: String) -> Dictionary:
	for descriptor: Dictionary in service.scripts:
		var script: Dictionary = descriptor.get("script", {})
		var entries: Array = script.get("entries", [])
		for raw: Variant in entries:
			if not raw is Dictionary:
				continue
			var entry: Dictionary = raw
			if str(entry.get("id", "")).ends_with(suffix):
				return entry
	return {}
