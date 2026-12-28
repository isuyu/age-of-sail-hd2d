# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 移动端高分屏预算、选人贴图生命周期、轻点容差与片头提示。
extends HdReleaseTest

const SHORT: String = "res://tests/fixtures/video/short.ogv"
const CAPS: Dictionary[Vector2, float] = {
	Vector2(2160, 1584): 0.6186868687,
	Vector2(3088, 1440): 0.5690643170,
	Vector2(2868, 1320): 0.6167436788,
	Vector2(2556, 1179): 0.6912639661,
	Vector2(2400, 1080): 0.7453559925,
	Vector2(1334, 750): 1.0000000000,
	Vector2(1600, 720): 1.0000000000,
	Vector2(3040, 1904): 0.5500000000,
	Vector2(1600, 1440): 0.6805555556,
}
var _mobile: bool
var _form: int
var _safe_source: Callable


class PortraitArt:
	extends ArtResolver

	var requests: Array[StringName] = []
	var standard: Texture2D = GradientTexture2D.new()
	var large: Texture2D = GradientTexture2D.new()
	var bust: Texture2D = GradientTexture2D.new()

	func resolve(id: StringName, art_set: StringName = &"classic") -> Resource:
		match id:
			&"title:hero_joao", &"title:hero_joao:2560":
				requests.append(id)
				return large if String(id).ends_with(":2560") else standard
			&"original:person:1:bust":
				return bust
		return super.resolve(id, art_set)


func before_each() -> void:
	_mobile = UiScale.mobile_layout
	_form = UiScale.form_override
	_safe_source = DisplayLayout._safe_area_source
	UiScale.mobile_layout = false
	UiScale.form_override = -1
	await super.before_each()


func after_each() -> void:
	UiScale.mobile_layout = _mobile
	UiScale.form_override = _form
	DisplayLayout.set_safe_area_source(_safe_source)
	await super.after_each()


func test_mobile_pixel_budget_preserves_lower_tiers_and_invalid_sizes() -> void:
	for size: Vector2 in CAPS:
		for base: float in [0.6, 0.8, 1.0]:
			var scale: float = Hd2dStage.mobile_scale_cap(size, base)
			assert_almost_eq(scale, minf(base, CAPS[size]), 0.000001, str(size, " × ", base))
	for size: Vector2 in [Vector2.ZERO, Vector2(-1, 720), Vector2(2000, 0), Vector2(INF, 1)]:
		assert_eq(Hd2dStage.mobile_scale_cap(size, 0.8), 0.8)


func test_shadow_and_antialias_by_renderer_and_post() -> void:
	var viewport: SubViewport = SubViewport.new()
	add_child_autofree(viewport)
	for mobile: bool in [false, true]:
		for level: int in 3:
			var side: int = 1024 if level == 0 else (1536 if mobile else 2048)
			assert_eq(Hd2dStage._shadow_atlas_size(level, mobile), side)
			for post: Dictionary in [{}, {"antialias": "msaa"}, {"antialias": "fxaa"}]:
				Hd2dStage._apply_antialias(viewport, level, mobile, post)
				var fxaa: bool = level == 2 and (mobile or post.get("antialias") == "fxaa")
				assert_eq(
					viewport.msaa_3d,
					Viewport.MSAA_2X if level == 2 and not fxaa else Viewport.MSAA_DISABLED
				)
				assert_eq(
					viewport.screen_space_aa,
					Viewport.SCREEN_SPACE_AA_FXAA if fxaa else Viewport.SCREEN_SPACE_AA_DISABLED
				)


func test_stage_applies_renderer_budget_before_sprite_floor() -> void:
	var viewport: SubViewport = SubViewport.new()
	add_child_autofree(viewport)
	var stage: Hd2dStage = Hd2dStage.new()
	viewport.add_child(stage)
	var mobile: bool = RenderingServer.get_current_rendering_method() == "mobile"
	for size: Vector2 in CAPS:
		viewport.size = Vector2i(size)
		for level: int in 3:
			stage.set_tier(level)
			var base: float = [0.6, 0.8, 1.0][level]
			var expected: float = minf(base, CAPS[size]) if mobile else base
			assert_almost_eq(viewport.scaling_3d_scale, expected, 0.000001, str(size))
		assert_eq(viewport.msaa_3d, Viewport.MSAA_DISABLED if mobile else Viewport.MSAA_2X)
	viewport.size = Vector2i(3088, 1440)
	stage.configure({"camera": {"sprite_pixels_per_meter": 10000.0}})
	assert_eq(stage.render_scale(), 1.0, "人物密度优先，最高为原生分辨率")


func test_mobile_portraits_release_and_rebind_even_on_direct_show() -> void:
	await use_size(Vector2i(3088, 1440))
	UiScale.mobile_layout = true
	UiScale.configure(3.75, 100, Vector2(screen))
	var art: PortraitArt = PortraitArt.new()
	var backdrop: Texture2D = GradientTexture2D.new()
	var view: HeroSelectView = HeroSelectView.new()
	add_child_autofree(view)
	view.set_art(art, backdrop)
	var hero: HeroProfile = HeroProfile.new()
	hero.id = 0
	hero.key = "joao"
	var extra: HeroProfile = HeroProfile.new()
	extra.id = 1
	view.set_profiles([hero, extra])
	var menu: MenuSpec = MenuSpec.make(HeroSelectView.MENU)
	for index: int in 2:
		menu.options.append(MenuOption.make(index, TextRef.ui("hero.%d" % index)))
	assert_true(view.present(menu))
	assert_eq(view._background.texture, art.standard)
	view.hide()
	assert_null(view._background.texture)
	view.show()
	assert_eq(view._background.texture, art.standard)
	view._cells[1].grab_focus()
	assert_eq(view._background.texture, backdrop)
	assert_eq(view._bust.texture, art.bust)
	view.hide()
	assert_null(view._background.texture)
	assert_null(view._bust.texture)
	assert_true(view.present(menu))
	assert_eq(view._background.texture, backdrop)
	assert_eq(view._bust.texture, art.bust)
	view._cells[0].grab_focus()
	assert_eq(view._background.texture, art.standard)
	assert_null(view._bust.texture)
	assert_false(art.requests.has(&"title:hero_joao:2560"))
	UiScale.mobile_layout = false
	assert_eq(view._illustration(hero), art.large, "桌面高分屏仍优先取大图")


func test_rivet_deadzone_preserves_desktop_and_larger_overrides() -> void:
	UiScale.configure(3.75)
	for mobile: bool in [false, true]:
		UiScale.mobile_layout = mobile
		for initial: int in [0, 32]:
			var scroll: ScrollContainer = ScrollContainer.new()
			scroll.scroll_deadzone = initial
			RivetScroll.attach(scroll, null, initial > 0)
			assert_eq(scroll.scroll_deadzone, maxi(initial, 23) if mobile else initial)
			scroll.free()


func _play_hint(caption: String) -> OpeningVideo:
	var opening: OpeningVideo = OpeningVideo.new()
	opening.skip_hint_text = caption
	add_child(opening)
	var start: Callable = func() -> void: await opening.play(SHORT)
	start.call()
	return opening


func test_skip_hint_stays_in_safe_area_fades_and_does_not_capture_touch() -> void:
	await use_size(Vector2i(3088, 1440))
	UiScale.mobile_layout = true
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [Rect2i(96, 0, 2896, 1440), Vector2i(3088, 1440), true]
	)
	UiScale.configure(3.75, 100, Vector2(screen))
	var text: TextService = TextService.load_from("res://content/text")
	var opening: OpeningVideo = _play_hint(text.plain(TextRef.ui("story.skip")))
	await wait_process_frames(2)
	var hint: Label = opening._skip_hint
	assert_not_null(hint)
	var safe: Rect2 = DisplayLayout.control_safe_rect(Vector2(screen))
	assert_true(safe.encloses(hint.get_global_rect()), str(hint.get_global_rect()))
	assert_true(hint.position.x > safe.get_center().x and hint.position.y > safe.get_center().y)
	assert_eq(hint.text, "跳过", "仅本地化短文案")
	assert_eq(hint.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	opening._update_skip_hint(4.75)
	assert_almost_eq(hint.modulate.a, 0.5, 0.001)
	opening._update_skip_hint(5.0)
	await wait_process_frames(1)
	assert_false(is_instance_valid(hint))
	assert_false(opening._done)
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = safe.get_center()
	get_viewport().push_input(touch)
	assert_true(opening._done)
	await wait_process_frames(2)
	assert_false(is_instance_valid(opening))


func test_skip_hint_cleanup_on_early_finish_and_no_desktop_hint() -> void:
	for mobile: bool in [false, true]:
		UiScale.mobile_layout = mobile
		for caption: String in ["", "跳過"]:
			var opening: OpeningVideo = _play_hint(caption)
			var hint: Label = opening._skip_hint
			assert_eq(hint != null, mobile and not caption.is_empty())
			opening._finish(0.0)
			await wait_process_frames(2)
			assert_false(is_instance_valid(opening))
			assert_false(is_instance_valid(hint))
