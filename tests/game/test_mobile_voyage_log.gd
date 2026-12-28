# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 航海日志整组留白、长句排版、手柄提示及触屏翻页。
extends HdReleaseTest

const LONG: String = "我舰队和神圣罗马帝国皇家护航舰队战斗，但由于天黑与风暴而未分胜负，双方各自撤回圣乔治·达·米纳港。"
var host: GameUi
var view: VoyageLogView
var art: ArtResolver
var touch: Callable
var mobile: bool
var form: int
var device: StringName


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	art = HdMenuLayout.art
	touch = UiScale.touch_probe
	mobile = UiScale.mobile_layout
	form = UiScale.form_override
	device = HdKeyHints.last_device
	HdMenuLayout.art = ArtResolver.new()
	UiScale.touch_probe = func() -> bool: return true
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	HdKeyHints.last_device = &"touch"
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	view = host.voyage_log


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	DisplayLayout.reset_safe_area_source()
	HdMenuLayout.art = art
	UiScale.touch_probe = touch
	UiScale.mobile_layout = mobile
	UiScale.form_override = form
	HdKeyHints.last_device = device
	await super.after_each()


func _open(count: int) -> void:
	var spec: VoyageLogSpec = VoyageLogSpec.new()
	spec.id = VoyageLogView.MENU
	spec.title = TextRef.ui("log.entry")
	for i: int in count:
		spec.entries.append(
			{
				"date": Vector3i(1522, 6, i + 1),
				"value": LONG if i % 3 != 0 else "发现里斯本港。",
				"kind": VoyageLogRules.KIND_ARRIVAL
			}
		)
	await host.choose(spec)


func test_safe_spread_and_footer() -> void:
	await _screen(Vector2i(1280, 720), 2.25, Rect2i(0, 0, 1280, 648))
	await _screen(Vector2i(2400, 1080), 3.0, Rect2i(0, 0, 2400, 984))
	await _screen(Vector2i(2556, 1179), 3.0, Rect2i(177, 0, 2202, 1116))
	await _screen(Vector2i(2868, 1320), 3.0, Rect2i(186, 0, 2496, 1257))
	await _screen(Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1320))
	await _screen(Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496))
	await _screen(Vector2i(2160, 1440), 2.0, Rect2i(54, 0, 2106, 1392))
	await _screen(Vector2i(2360, 1640), 2.0, Rect2i(0, 0, 2360, 1600))
	await _screen(Vector2i(3040, 1904), 2.75, Rect2i(0, 0, 3040, 1904))


func _screen(pixels: Vector2i, dpi: float, area: Rect2i) -> void:
	DisplayLayout.set_safe_area_source(func() -> Array: return [area, pixels, true])
	await use_size(pixels)
	for percent: int in [80, 100, 150]:
		UiScale.configure(dpi, percent, Vector2(pixels))
		if not host.active:
			_open(23)
		else:
			view._relayout()
		await wait_process_frames(2)
		_check_spread(
			DisplayLayout.control_safe_rect(Vector2(pixels)), "%d/%d" % [pixels.x, percent]
		)
		view._hints.set_device(&"controller")
		assert_lte(view._back.get_global_rect().end.y, view._hints.global_position.y, "手柄提示独立成行")
		view._hints.set_device(&"touch")


func _check_spread(safe: Rect2, mark: String) -> void:
	var book: Rect2 = view._at(view._book)
	assert_lte(book.end.x, safe.end.x - PreferenceGear.slot_width() + 1.0, mark + " 设置按钮留白")
	var group: Rect2 = book.merge((view._root.get_node("Title") as Control).get_global_rect())
	var tag: Rect2 = (view._range.get_parent() as Control).get_global_rect()
	var occupied: Array[Rect2] = [book, tag]
	for button: Button in [view._previous, view._next, view._back]:
		var box: Rect2 = button.get_global_rect()
		assert_gte(minf(box.size.x, box.size.y), 44.0 * UiScale.device_factor, mark)
		for other: Rect2 in occupied:
			assert_false(
				box.intersects(other), mark + " 页脚不能相交 %s %s %s" % [button.name, box, other]
			)
		occupied.append(box)
		group = group.merge(box)
	var inset: Vector2 = Vector2(0.05, 0.07) if UiScale.is_compact() else Vector2(0.08, 0.08)
	var gap: Vector2 = safe.size * inset
	assert_true(
		Rect2(safe.position + gap, safe.size - 2 * gap).encloses(group.merge(tag)), mark + " 外侧留白"
	)
	assert_eq(view.shown_range().y, 23, mark + " 最新记录")
	for i: int in view._texts.size():
		var entry: Label = view._texts[i]
		assert_true(book.encloses(entry.get_global_rect()), mark + " 正文留在纸内")
		assert_lte(entry.get_line_count(), entry.max_lines_visible, mark + " 长句不截断")
		assert_gte(
			float(entry.get_theme_font_size(&"font_size")), 12.0 * UiScale.device_factor - 0.5, mark
		)
		if (i + 1) % view._rows != 0:
			assert_lte(
				entry.get_global_rect().end.y,
				view._dates[i + 1].global_position.y,
				mark + " 不遮挡下条日期"
			)


func _swipe(delta: Vector2, canceled: bool = false) -> void:
	var center: Vector2 = view._at(view._book).get_center()
	for down: bool in [true, false]:
		var tap := InputEventScreenTouch.new()
		tap.position = center if down else center + delta
		tap.index = 2
		tap.pressed = down
		tap.canceled = not down and canceled
		get_viewport().push_input(tap, true)
	await wait_process_frames(2)


func test_swipe_and_back() -> void:
	await use_size(Vector2i(2048, 1536))
	UiScale.configure(2.0, 100, Vector2(2048, 1536))
	_open(23)
	await wait_process_frames(2)
	var latest: Vector2i = view.shown_range()
	await _swipe(Vector2(180, 240))
	await _swipe(Vector2(240, 0), true)
	assert_eq(view.shown_range(), latest, "斜滑和系统取消不翻页")
	await _swipe(Vector2(240, 0))
	assert_eq(view.shown_range().y, latest.x, "右滑向前恰好一摊")
	await _swipe(Vector2(-240, 0))
	assert_eq(view.shown_range(), latest, "左滑回来")
	await RealInput.press(self, view._previous)
	assert_lt(view.shown_range().x, latest.x)
	await RealInput.press(self, view._back)
	assert_false(host.active)


func test_empty_spread() -> void:
	await use_size(Vector2i(1280, 720))
	UiScale.configure(2.25, 150, Vector2(1280, 720))
	_open(0)
	await wait_process_frames(2)
	assert_eq(view.shown_range(), Vector2i.ZERO)
	assert_true(view._previous.disabled and view._next.disabled)
	await RealInput.press(self, view._back)
	assert_false(host.active)
