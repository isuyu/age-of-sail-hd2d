# 验收：无（Sprint 3A PR-3A4：标题与实玩剧情目录的内存约束、回想按需查询）
extends GutTest

const GALLERY_KEY: String = "SNR3:0000043A"
const GALLERY_ENTRY: String = "dos-zh:SNR3.DAT:event:0000043A"


func test_title_gallery_and_new_game_keep_only_the_active_route() -> void:
	var session: GameSession = _session()
	assert_true(session.reset_title())
	var title: StoryService = session.ctx.services.story
	_assert_empty(title)
	assert_eq(str(StoryCatalog.entry_for(title, GALLERY_KEY).get("id", "")), GALLERY_ENTRY)
	_assert_empty(title)
	for site: DiscoveryState in session.ctx.state.discoveries:
		site.content = 0
	assert_eq(NewGameFlow.commit(session).value, 1)
	var story: StoryService = session.ctx.services.story
	assert_ne(story, title)
	assert_eq(_ids(story), ["snr0", "snr1"])
	assert_false(story.stage.tables.is_empty())
	assert_same(story.runner.stage, story.stage)
	assert_true(story.runner.text_entries.has("test:line"))
	assert_not_null(story.runner.text_service)
	assert_true(story.runner.text_service.has(&"test:line"))
	assert_eq(str(StoryCatalog.entry_for(story, GALLERY_KEY).get("id", "")), GALLERY_ENTRY)
	# 同一个键再次查询必须重新核对文件，不能从其他路线的常驻缓存取到旧数据。
	PackFixture._write(session.content_directory.path_join("events/snr3.json"), {})
	assert_true(StoryCatalog.entry_for(story, GALLERY_KEY).is_empty())
	assert_eq(_ids(story), ["snr0", "snr1"])
	assert_true(session.reset_title())
	_assert_empty(session.ctx.services.story)


func test_title_load_uses_saved_hero_and_failed_switch_keeps_live_context() -> void:
	var session: GameSession = _session()
	# GameData 核过清单后破坏另一条路线：标题、跨线回想和本次读档都不该解析它。
	PackFixture._write(session.content_directory.path_join("events/snr6.json"), {})
	assert_true(session.reset_title())
	var title: StoryService = session.ctx.services.story
	assert_eq(str(StoryCatalog.entry_for(title, GALLERY_KEY).get("id", "")), GALLERY_ENTRY)
	assert_true(StoryCatalog.entry_for(title, "SNR6:0000043A").is_empty())
	_assert_empty(title)
	assert_true(SaveEntryFlow.adopt_loaded(session, _save(session, 3)))
	var active: FlowContext = session.ctx
	var owner: GameState = active.state
	assert_eq(_ids(active.services.story), ["snr0", "snr4"])
	assert_false(SaveEntryFlow.adopt_loaded(session, _save(session, 5)))
	assert_same(session.ctx, active)
	assert_same(active.state, owner)
	assert_eq(_ids(active.services.story), ["snr0", "snr4"])
	assert_null(StoryCatalog.load_from(session.content_directory, session.data))


func test_default_catalog_loads_every_route_and_packs_stay_after_originals() -> void:
	var session: GameSession = _session(true)
	var full: StoryService = StoryCatalog.load_from(session.content_directory, session.data)
	assert_eq(
		_ids(full), ["snr0", "snr1", "snr2", "snr3", "snr4", "snr5", "snr6", "ext_demo:arrival"]
	)
	assert_true(session.reset_title())
	_assert_empty(session.ctx.services.story)
	assert_true(session.adopt(session.ctx.state))
	assert_eq(_ids(session.ctx.services.story), ["snr0", "snr1", "ext_demo:arrival"])
	assert_true(session.adopt(_save(session, 1000).state))
	assert_eq(_ids(session.ctx.services.story), ["snr0", "ext_demo:arrival"])


func _assert_empty(story: StoryService) -> void:
	assert_true(story.scripts.is_empty())
	assert_true(story.runner.text_entries.is_empty())
	assert_null(story.runner.text_service)
	assert_true(story.stage.tables.is_empty())


func _ids(story: StoryService) -> Array[String]:
	var ids: Array[String] = []
	for descriptor: Dictionary in story.scripts:
		var script: Dictionary = descriptor["script"]
		var identifier: String = script["script"]
		ids.append(identifier)
	return ids


func _save(session: GameSession, hero_id: int) -> SaveLoadResult:
	var loaded: SaveLoadResult = SaveLoadResult.new()
	loaded.state = GameState.template_state(session.data)
	loaded.state.player.hero_id = hero_id
	loaded.state.meta.hero = hero_id
	var hero: Person = loaded.state.person(hero_id)
	hero.fleet_link = Person.FleetLink.FLEET
	hero.fleet_uid = 1000
	loaded.data = SaveData.capture(loaded.state, 1)
	return loaded


## 七份微型剧本复用正式清单、哈希和图校验，旧索引的 snr0、snr1 不带 hero_id。
func _session(with_pack: bool = false) -> GameSession:
	var root: String = PackFixture.write_package() if with_pack else SyntheticData.write_package()
	var manifest: Dictionary = GameData._read_object(root.path_join("manifest.json"))
	var files: Array = manifest["files"]
	var scripts: Array[Dictionary] = []
	for number: int in 7:
		var identifier: String = "snr%d" % number
		var path: String = "events/%s.json" % identifier
		var item: Dictionary = {"id": identifier, "path": path}
		if number >= 2:
			item["hero_id"] = number - 1
		scripts.append(item)
		var script: Dictionary = {
			"format_version": 1,
			"script": identifier,
			"entries": [{"id": "dos-zh:SNR%d.DAT:event:0000043A" % number, "start": "end"}],
			"nodes": {"end": {"op": "end", "successors": []}}
		}
		_add_file(root, files, path, script)
	var stage: Dictionary = {
		"format_version": 1, "events": {GALLERY_KEY: []}, "defaults": {}, "overrides": {}
	}
	_add_file(root, files, "events/stage.json", stage)
	_add_file(root, files, "events/index.json", {"scripts": scripts, "stage": "events/stage.json"})
	var lines: Dictionary = {"test:line": {"text": "台词", "controls": []}}
	_add_file(root, files, "text/zh_hant.json", {"locale": "zh_Hant", "entries": lines})
	PackFixture._write(root.path_join("manifest.json"), manifest)
	var enabled: PackedStringArray = PackedStringArray()
	if with_pack:
		enabled.append("ext_demo")
	var data: GameData = GameData.load_from(root, enabled)
	return GameSession.new(data, ScriptedInteraction.new([], fail_test), EventBus.new(), root)


func _add_file(root: String, files: Array, relative: String, document: Dictionary) -> void:
	var path: String = root.path_join(relative)
	PackFixture._write(path, document)
	files.append({"path": relative, "sha256": PackFiles.sha256(path)})
