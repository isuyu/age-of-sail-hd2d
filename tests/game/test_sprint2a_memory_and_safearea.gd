# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# Sprint 2A：移动端绘景预算、城市离场与横屏安全边界。
extends HdReleaseTest

const CITY_MAT: StringName = &"hd2d:city:south_europe:mat:timber"
const PAVEMENT: StringName = &"hd2d:city:lisbon:plan:pavement"
var _mobile: bool


func before_each() -> void:
	_mobile = UiScale.mobile_layout
	UiScale.mobile_layout = true
	await super.before_each()


func after_each() -> void:
	UiScale.mobile_layout = _mobile
	await super.after_each()


func test_image_limits_preserve_aspect_and_exclude_pixel_addressed_art() -> void:
	var painting: int = MobileMemoryBudget.edge_for("shared/story/large.png")
	var portrait: int = MobileMemoryBudget.edge_for("shared/portraits/a/bust.png")
	assert_eq(painting, 2048)
	assert_eq(portrait, 1024)
	var wide: Image = Image.create(4096, 32, false, Image.FORMAT_RGBA8)
	MobileMemoryBudget.cap_image(wide, painting, false)
	assert_eq(wide.get_size(), Vector2i(4096, 32))
	for path: String in [
		"shared/ui_hd2d/frame.png",
		"hd2d/light/lut.png",
		"hd2d/battle/coast/north.png",
		"hd2d/characters/hero/frame_000.png",
		"hd2d/city/region/flora/tree.png"
	]:
		MobileMemoryBudget.cap_image(wide, MobileMemoryBudget.edge_for(path), true)
		assert_eq(wide.get_size(), Vector2i(4096, 32), path)
	MobileMemoryBudget.cap_image(wide, painting, true)
	assert_eq(wide.get_size(), Vector2i(2048, 16))
	MobileMemoryBudget.cap_image(wide, painting, true)
	assert_eq(wide.get_size(), Vector2i(2048, 16))
	var thin: Image = Image.create(1, 4096, false, Image.FORMAT_RGBA8)
	MobileMemoryBudget.cap_image(thin, portrait, true)
	assert_eq(thin.get_size(), Vector2i(1, 1024))
	var small: Image = Image.create(16, 12, false, Image.FORMAT_RGB8)
	MobileMemoryBudget.cap_image(small, portrait, true)
	assert_eq(small.get_size(), Vector2i(16, 12))


func test_real_pavement_and_uncached_painting_use_mobile_limits() -> void:
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var ground: Texture2D = art.resolve(PAVEMENT, &"hd2d") as Texture2D
	assert_eq(ground.get_size(), Vector2(2048, 1536))
	assert_null(WorkerSyncGuard.kept_pixels(ground))
	var preview: Image = art.load_image(&"title:hero_joao:2560", &"shared")
	assert_eq(preview.get_size(), Vector2i(2048, 1152))
	assert_eq(art.cache_mark().size(), 1)
	UiScale.mobile_layout = false
	assert_eq(art.load_image(PAVEMENT).get_size(), Vector2i(3072, 2304))


func test_mobile_cache_budget_reuses_displayed_images_and_forgets_explicit_evictions() -> void:
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var held: Texture2D = art.resolve(&"story:ev1_0", &"shared") as Texture2D
	var hot: Texture2D = art.resolve(&"story:ev1_1", &"shared") as Texture2D
	var cold: WeakRef = weakref(art.resolve(&"story:ev1_3", &"shared"))
	assert_same(art.resolve(&"story:ev1_1", &"shared"), hot)
	art.resolve(&"story:ev1_4", &"shared")
	assert_eq(art.cache_mark().size(), 2, "16 MiB 只留两张 1080p 强引用")
	assert_eq(held.get_width(), 1920)
	assert_same(art.resolve(&"story:ev1_0", &"shared"), held, "屏幕仍引用的图不重复上传")
	var cold_ref: Object = cold.get_ref()
	assert_null(cold_ref, "命中更新顺序，最旧的闲置图随淘汰释放")
	assert_lte(art._budget._bytes, MobileMemoryBudget.MAX_BYTES)
	assert_eq(art.evict_stage_leftovers(true), 2)
	assert_true(art.cache_mark().is_empty())
	assert_same(art.resolve(&"story:ev1_1", &"shared"), hot)
	assert_eq(art.evict_folder("story"), 1)
	assert_eq(art._budget._bytes, 0)
	assert_not_same(art.resolve(&"story:ev1_0", &"shared"), held)


func test_small_pictures_are_also_count_bounded() -> void:
	var budget: MobileMemoryBudget = MobileMemoryBudget.new()
	var cache: Dictionary = {}
	var pixel: Image = Image.create(1, 1, false, Image.FORMAT_RGBA8)
	for i: int in MobileMemoryBudget.MAX_ITEMS + 1:
		var texture: ImageTexture = ImageTexture.create_from_image(pixel)
		cache[str(i)] = texture
		budget.remember(str(i), texture, cache)
	assert_eq(cache.size(), MobileMemoryBudget.MAX_ITEMS)
	assert_false(cache.has("0"))
	assert_eq(budget._bytes, MobileMemoryBudget.MAX_ITEMS * 4)


func test_city_leave_releases_stage_pixels_without_stripping_live_worker_image() -> void:
	var stage: ArtResolver = ArtResolver.new("user://missing-data")
	var view: Hd2dCityView = Hd2dCityView.new()
	view.resolver = stage
	var texture: Texture2D = stage.resolve_keeping_pixels(CITY_MAT) as Texture2D
	var pixels: WeakRef = weakref(WorkerSyncGuard.kept_pixels(texture))
	assert_gt(stage.kept_pixel_bytes(), 0)
	UiScale.mobile_layout = false
	view.leave()
	assert_gt(stage.kept_pixel_bytes(), 0, "桌面延续原来的缓存策略")
	UiScale.mobile_layout = true
	view.leave()
	assert_eq(stage.kept_pixel_bytes(), 0)
	var live_pixels: Image = pixels.get_ref()
	assert_same(WorkerSyncGuard.kept_pixels(texture), live_pixels)
	live_pixels = null
	texture = null
	var released_pixels: Object = pixels.get_ref()
	assert_null(released_pixels)
	view.free()


func test_graded_copy_keeps_original_pixels_for_workers() -> void:
	var source: Image = Image.create(2048, 16, false, Image.FORMAT_RGB8)
	var texture: ImageTexture = ImageTexture.create_from_image(source)
	WorkerSyncGuard.attach_pixels(texture, source)
	var grade: Vector4 = Vector4(0.95, 1.075, 1.07, 0)
	var copy: Texture2D = Hd2dCityHouseModels._graded(texture, grade)
	assert_eq(copy.get_size(), Vector2(1536, 12))
	assert_eq(WorkerSyncGuard.kept_pixels(texture).get_size(), Vector2i(2048, 16))
	UiScale.mobile_layout = false
	assert_eq(Hd2dCityHouseModels._graded(texture, grade).get_size(), Vector2(2048, 16))


func test_story_drops_portrait_at_end_and_illustration_only_after_fade() -> void:
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var overlay: StoryOverlay = StoryOverlay.new()
	add_child_autofree(overlay)
	overlay.configure(art, null)
	overlay.begin_event("SNR1:00000032", StoryPresenterBase.TIER_A, true)
	# 移动端「跳过」已加载共用按钮九宫格，退场只回收随后载入的立绘和插画。
	var ui_cache: Dictionary = art.cache_mark()
	overlay.show_portrait(1, 19)
	overlay.show_illustration(&"story:xa1_1", &"cut", 0.0)
	var portrait: TextureRect = overlay._stands[StoryPresenterBase.STAND_RIGHT]
	assert_not_null(portrait.texture)
	assert_eq(art.cache_mark().size(), ui_cache.size() + 2, "立绘和插画均已入缓存")
	overlay.end_event()
	assert_null(portrait.texture)
	assert_not_null(overlay._illustration.texture)
	assert_eq(art._budget._bytes, 0, "插画淡出期间仅由控件持有，绘景预算已归还")
	overlay.finish_transitions()
	assert_null(overlay._illustration.texture)
	assert_eq(art.cache_mark(), ui_cache, "淡出后缓存应恢复到加载剧情图片前的状态")


func test_landscape_flip_preserves_notch_and_home_indicator() -> void:
	var physical: Vector2i = Vector2i(2556, 1179)
	var view: Vector2 = Vector2(physical)
	for x: int in [59, 0]:
		var display: Rect2i = Rect2i(x, 0, 2497, 1158)
		var safe: Rect2 = DisplayLayout.safe_rect_from(view, display, physical, true)
		assert_eq(safe, Rect2(x, 0, 2497, 1158))
		assert_eq(DisplayLayout.control_safe_rect_from(view, safe, 3.0, true, true), safe)
		var half: Vector2 = view * 0.5
		var one: Rect2i = Rect2i(x, 0, 2497, 1178)
		var scaled: Rect2 = DisplayLayout.safe_rect_from(half, one, physical, true)
		assert_eq(scaled, Rect2(x * 0.5, 0, 1248.5, half.y - 1.0))
		assert_eq(DisplayLayout.control_safe_rect_from(half, scaled, 1.5, true, true), scaled)


func test_android_gesture_fallback_is_idempotent_on_either_side() -> void:
	var view: Vector2 = Vector2(3088, 1440)
	for x: int in [0, 59]:
		var safe: Rect2 = Rect2(x, 12, 3029, 1428)
		var expected: Rect2 = Rect2(x, 12, 3029, 1308)
		assert_eq(DisplayLayout.control_safe_rect_from(view, safe, 3.75, true, true), expected)
		assert_eq(DisplayLayout.control_safe_rect_from(view, expected, 3.75, true, true), expected)
		safe.size.y -= 0.5
		assert_eq(DisplayLayout.control_safe_rect_from(view, safe, 3.75, true, true), expected)
		safe.size.y -= 0.5
		assert_eq(DisplayLayout.control_safe_rect_from(view, safe, 3.75, true, true), safe)
