# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# Sprint 3A：移动端只读资源占用、片头和标题的交接。实际内存峰值另在真机采样。
extends HdReleaseTest

const SHORT: String = "res://tests/fixtures/video/short.ogv"
const TEST_MUSIC: String = "res://content/music/remaster/orig_sea_farwater.ogg"
var _mobile: bool


func before_each() -> void:
	_mobile = UiScale.mobile_layout
	UiScale.mobile_layout = true
	await super.before_each()


func after_each() -> void:
	UiScale.mobile_layout = _mobile
	await super.after_each()


func test_strict_mobile_defers_classic_but_keeps_verified_reads_and_fallback() -> void:
	var root: String = "user://sprint3a_art"
	DirAccess.make_dir_recursive_absolute(root.path_join("images"))
	var index: String = root.path_join("images/index.json")
	var file: FileAccess = FileAccess.open(index, FileAccess.WRITE)
	file.store_string(JSON.stringify({"assets": [{"id": "sample", "file": "images/test.png"}]}))
	file.close()
	var entry: Dictionary = {"path": "images/index.json", "sha256": PackFiles.sha256(index)}
	file = FileAccess.open(root.path_join("manifest.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"files": [entry]}))
	file.close()
	var start: int = ArtResolver.parsed_documents
	var art: ArtResolver = ArtResolver.new(root)
	assert_eq(ArtResolver.parsed_documents, start)
	assert_true(art._manifest.is_empty())
	assert_false(art._sets.has(&"classic"))
	assert_true(art.read_verified_json("images/index.json") is Dictionary)
	assert_eq(ArtResolver.parsed_documents, start + 1)
	assert_true(art._classic_rows.is_empty())
	art.strict = false
	art.resolve_indexed(&"sample")
	assert_true(art._classic_rows.has("sample"))
	file = FileAccess.open(index, FileAccess.WRITE)
	file.store_string("{}")
	file.close()
	assert_true(art.read_verified_json("images/index.json") == null, "校验表仍阻止已改写的内容")
	UiScale.mobile_layout = false
	var desktop: ArtResolver = ArtResolver.new(root)
	assert_false(desktop._sets.has(&"classic"))
	assert_true(desktop._manifest.is_empty())
	assert_true(desktop.read_verified_json("images/index.json") == null)
	assert_false(desktop._manifest.is_empty())


func test_mobile_shares_only_bundled_indexes_until_remount() -> void:
	var first: ArtResolver = ArtResolver.new()
	var second: ArtResolver = ArtResolver.new()
	var path: String = ART_ROOT.path_join(UiSkin.HD_MANIFEST)
	var original: Dictionary = first.document(path)
	var menu: String = first.asset_path(HdTitleScreen.BACKGROUND, &"shared")
	assert_false(menu.is_empty())
	var count: int = ArtResolver.parsed_documents
	assert_eq(second.asset_path(HdTitleScreen.BACKGROUND, &"shared"), menu)
	assert_true(is_same(first._sets[&"shared"], second._sets[&"shared"]))
	assert_true(is_same(original, second.document(path)))
	assert_eq(ArtResolver.parsed_documents, count)
	assert_false(is_same(first._cache, second._cache))
	var old: Dictionary = first._sets[&"shared"]
	assert_true(old.is_read_only())
	PackFiles.generation += 1
	assert_false(is_same(original, first.document(path)))
	assert_eq(first.asset_path(HdTitleScreen.BACKGROUND, &"shared"), menu)
	assert_false(is_same(old, first._sets[&"shared"]))
	UiScale.mobile_layout = false
	var desktop: ArtResolver = ArtResolver.new("user://sprint3a_no_data")
	assert_true(is_same(first.document(path), desktop.document(path)))
	assert_true(desktop.document(path).is_read_only())
	assert_false(is_same(first._cache, desktop._cache))


func test_compact_cities_preserve_tile_values_and_return_independent_maps() -> void:
	var root: String = CityFixture.package()
	var path: String = root.path_join("maps/city/000.json")
	var source: Dictionary = JSON.parse_string(PackFiles.read_text(path))
	var tiles: Array = source["tiles"]
	for index: int in tiles.size():
		tiles[index] = index % 256
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(source))
	file.close()
	var manifest_path: String = root.path_join("manifest.json")
	var manifest: Dictionary = JSON.parse_string(PackFiles.read_text(manifest_path))
	for row: Dictionary in manifest["files"]:
		if row["path"] == "maps/city/000.json":
			row["sha256"] = PackFiles.sha256(path)
	file = FileAccess.open(manifest_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(manifest))
	file.close()
	var normal: GameData = GameData.load_installed(root)
	var compact: GameData = GameData.load_installed(root, true)
	assert_not_null(normal)
	assert_not_null(compact)
	assert_true(normal._city_maps[0]["tiles"] is Array)
	assert_true(compact._city_maps[0]["tiles"] is PackedByteArray)
	var expected: CityMapDef = normal.city_map(0)
	var city: CityMapDef = compact.city_map(0)
	assert_eq(city.tiles, expected.tiles)
	assert_eq(city.collision_meta, expected.collision_meta)
	assert_eq(city.doors, expected.doors)
	city.tiles[0] = 99
	city.doors[0]["x"] = 1
	var again: CityMapDef = compact.city_map(0)
	assert_eq(again.tiles, expected.tiles)
	assert_eq(again.doors, expected.doors)


func test_opening_releases_both_streams_before_resuming_boot() -> void:
	for mobile: bool in [false, true]:
		UiScale.mobile_layout = mobile
		await _check_opening()


func _check_opening() -> void:
	var opening: OpeningVideo = OpeningVideo.new()
	add_child(opening)
	var start: Callable = func() -> void: await opening.play(SHORT, TEST_MUSIC)
	start.call()
	assert_not_null(opening.player.stream)
	assert_not_null(opening.music_player.stream)
	var observed: Array[float] = []
	opening.finished.connect(
		func(position: float) -> void:
			assert_null(opening.player.stream)
			assert_null(opening.music_player.stream)
			observed.append(position)
	)
	opening._finish(0.25)
	opening._finish(-1.0)
	assert_eq(observed, [0.25] as Array[float])
	await wait_process_frames(2)
	assert_false(is_instance_valid(opening))


func test_mobile_title_releases_logo_at_stage_change_and_restores_layout() -> void:
	var title: HdTitleScreen = HdTitleScreen.new()
	add_child_autofree(title)
	var art: ArtResolver = ArtResolver.new()
	title.set_art(art)
	assert_null(title.logo.texture)
	title.show()
	assert_true(HdTitleScreen.is_scroll_logo(title.logo.texture))
	var original: WeakRef = weakref(title.logo.texture)
	var zone: Rect2 = title.dialog_zone()
	art.evict_stage_leftovers()
	title.hide()
	title.set_art(art)
	assert_null(title.logo.texture)
	await wait_process_frames(2)
	var kept: Object = original.get_ref()
	assert_null(kept)
	assert_not_null(title.background.texture, "扩展主角仍可借标题背景")
	title.show()
	assert_true(HdTitleScreen.is_scroll_logo(title.logo.texture))
	assert_eq(title.dialog_zone(), zone)


## 只记录引擎分配器差值，不作真机 PSS。桌面无头运行不会启用 StoryCatalog 内的移动懒加载。
func test_installed_maps_and_static_memory_probe() -> void:
	var root: String = OS.get_environment("NEWKOUKAI2_DATA")
	if root.is_empty():
		root = "res://data"
	if not PackFiles.exists(root.path_join("manifest.json")):
		pending("全港核对与静态内存探针需要完整运行数据")
		return
	PackFiles.mount_catalog(root)
	var start: int = OS.get_static_memory_usage()
	var normal: GameData = GameData.load_installed(root)
	var before: int = OS.get_static_memory_usage() - start
	assert_not_null(normal)
	start = OS.get_static_memory_usage()
	var compact: GameData = GameData.load_installed(root, true)
	var after: int = OS.get_static_memory_usage() - start
	assert_not_null(compact)
	if normal == null or compact == null:
		return
	assert_false(compact._city_maps.is_empty())
	for id: int in normal._city_maps:
		var original: CityMapDef = normal.city_map(id)
		var actual: CityMapDef = compact.city_map(id)
		assert_not_null(original)
		assert_not_null(actual)
		if original == null or actual == null:
			return
		assert_eq(actual.tiles, original.tiles, str(id))
		assert_eq(actual.collision_meta, original.collision_meta, str(id))
		assert_eq(actual.doors, original.doors, str(id))
	normal = null
	start = OS.get_static_memory_usage()
	var catalog: StoryService = StoryCatalog.load_from(root, compact)
	var story_bytes: int = OS.get_static_memory_usage() - start
	assert_not_null(catalog)
	print(
		(
			"NK2_SPRINT3A static_bytes normal=%d compact=%d story=%d mobile=%s"
			% [before, after, story_bytes, OS.has_feature("mobile")]
		)
	)
