# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# Sprint 3A：选人油画在手机、平板与两档桌面原生尺寸下的构图。
extends HdReleaseTest

const DEVICES: Dictionary[Vector2i, float] = {
	Vector2i(2532, 1170): 3.0,
	Vector2i(3088, 1440): 3.75,
	Vector2i(3040, 1904): 2.5,
	Vector2i(2048, 1536): 2.0,
	Vector2i(1920, 1080): 1.0,
	Vector2i(2560, 1440): 1.0,
}
## 1920 稿上含头发、帽子与下巴的保守包围框，2560 稿构图相同。
const HEADS: Dictionary[String, Rect2] = {
	"joao": Rect2(1050, 42, 380, 320),
	"catalina": Rect2(1140, 24, 390, 320),
	"otto": Rect2(400, 95, 235, 270),
	"ernst": Rect2(480, 44, 340, 280),
	"pietro": Rect2(880, 30, 320, 335),
	"ali": Rect2(1060, 6, 310, 310),
}
var _mobile: bool
var _form: int
var _safe_source: Callable


func before_each() -> void:
	_mobile = UiScale.mobile_layout
	_form = UiScale.form_override
	_safe_source = DisplayLayout._safe_area_source
	UiScale.form_override = -1
	await super.before_each()


func after_each() -> void:
	UiScale.mobile_layout = _mobile
	UiScale.form_override = _form
	DisplayLayout.set_safe_area_source(_safe_source)
	await super.after_each()


func test_paintings_fill_viewport_and_keep_heads_clear_of_card() -> void:
	var art: ArtResolver = ArtResolver.new()
	var backdrop: Texture2D = art.resolve(HdTitleScreen.BACKGROUND, &"shared") as Texture2D
	assert_not_null(backdrop)
	var view: HeroSelectView = HeroSelectView.new()
	add_child_autofree(view)
	view.set_art(art, backdrop)
	var profiles: Array[HeroProfile] = []
	var menu: MenuSpec = MenuSpec.make(HeroSelectView.MENU)
	for index: int in HEADS.size():
		profiles.append(HeroProfile.read(null, index, index, view._text))
		menu.options.append(MenuOption.make(index, TextRef.ui("hero.%d" % index)))
	# 用已有半身像模拟只有立绘、没有油画键的扩展主角。
	var extra: HeroProfile = HeroProfile.new()
	extra.id = 0
	extra.value = profiles.size()
	profiles.append(extra)
	menu.options.append(MenuOption.make(extra.value, TextRef.ui("hero.extra")))
	view.set_profiles(profiles)
	for size_px: Vector2i in DEVICES:
		var device: float = DEVICES[size_px]
		UiScale.mobile_layout = device > 1.0
		var safe: Rect2i = Rect2i(Vector2i.ZERO, size_px)
		if size_px.x == 2532:
			safe = Rect2i(141, 0, 2250, 1107)
		elif size_px.x == 3088:
			safe = Rect2i(100, 0, 2988, 1440)
		DisplayLayout.set_safe_area_source(func() -> Array: return [safe, size_px, true])
		await use_size(size_px)
		UiScale.configure(device, 100, Vector2(size_px))
		assert_true(view.present(menu))
		for index: int in HEADS.size():
			view._select(index)
			_check_painting(view, profiles[index], Vector2(size_px))
		view._select(extra.value)
		assert_eq(view._background.texture, backdrop)
		assert_eq(view._background.stretch_mode, TextureRect.STRETCH_KEEP_ASPECT_COVERED)
		assert_eq(view._background.get_rect(), Rect2(Vector2.ZERO, Vector2(size_px)))
		assert_true(view._dim.visible and view._bust.visible)
		assert_not_null(view._bust.texture)
		assert_eq(view._bust.stretch_mode, TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		assert_gte(view._bust.get_rect().end.y, float(size_px.y) - 0.01, "半身像下缘不露截断线")
		view.hide()


func _check_painting(view: HeroSelectView, profile: HeroProfile, viewport: Vector2) -> void:
	var tag: String = "%s %s" % [profile.key, viewport]
	var painting: TextureRect = view._background
	assert_false(view._bust.visible or view._dim.visible, tag)
	assert_not_null(painting.texture, tag)
	if painting.texture == null:
		return
	var source: Vector2 = painting.texture.get_size()
	var large: bool = viewport == Vector2(2560, 1440)
	assert_eq(source, Vector2(2560, 1440) if large else Vector2(1920, 1080), tag)
	var rect: Rect2 = painting.get_rect()
	var frame: Rect2 = Rect2(Vector2.ZERO, viewport)
	assert_true(rect.encloses(frame), tag)
	assert_almost_eq(rect.size.x / source.x, rect.size.y / source.y, 0.00001, tag)
	assert_almost_eq(minf(rect.size.x - viewport.x, rect.size.y - viewport.y), 0.0, 0.001, tag)
	assert_eq(rect.position.y, 0.0, tag)
	var scale: float = rect.size.x / 1920.0
	var head: Rect2 = HEADS[profile.key]
	var shown: Rect2 = Rect2(rect.position + head.position * scale, head.size * scale)
	assert_true(frame.encloses(shown), tag)
	assert_false(view._info_panel.get_rect().intersects(shown), tag)
	if viewport.aspect() == source.aspect():
		assert_eq(rect, frame, tag)
		assert_eq(painting.stretch_mode, TextureRect.STRETCH_KEEP_ASPECT_COVERED, tag)
	elif viewport.aspect() < source.aspect():
		var outer: float = -rect.position.x if profile.figure_left else rect.end.x - viewport.x
		assert_lte(outer / scale, 160.001, tag)
		if viewport.x == 3040:
			assert_almost_eq(rect.get_center().x, frame.get_center().x, 0.001, tag)
