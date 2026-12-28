# 验收：无（RC-387：按键设置页、帮助页右侧有竖滚动条，用户 11-21 定长列表一律翻页铆扣）
# 三处（按键设置、帮助操作页、帮助许可证长文）换翻页铆扣：能滚才亮、真实点击翻一页、上下都不切半行，滚轮照旧。
extends GutTest

var _text: TextService
var _size: Vector2i


func before_all() -> void:
	_text = TextService.load_from("res://content/text")


func before_each() -> void:
	GameInputActions.ensure()
	GameInputBindings.reset()
	_size = get_tree().root.size


func after_each() -> void:
	get_tree().root.size = _size
	UiScale.configure(1.0, 100)


func _fit(pixels: Vector2i) -> void:
	get_tree().root.size = pixels
	UiScale.configure(1.0, 100, Vector2(pixels))


func _keys_page(pixels: Vector2i) -> HdBindingPage:
	_fit(pixels)
	var page: HdBindingPage = HdBindingPage.new()
	add_child_autofree(page)
	page.open({}, _text, Rect2(Vector2.ZERO, Vector2(pixels)))
	await wait_process_frames(6)
	return page


func _help_page(pixels: Vector2i, tab: int) -> HdHelpPage:
	_fit(pixels)
	var help: HdHelpPage = HdHelpPage.new()
	add_child_autofree(help)
	help.open(_text, &"desktop")
	help.fit_area(Rect2(Vector2.ZERO, Vector2(pixels)))
	if tab > 0:
		help.turn_page(tab)
	await wait_process_frames(6)
	return help


## 每一停：首行在顶、末行整个露出，铆扣亮暗与能不能滚一致。
func _check(pager: RivetPager, clip: Control, words: String) -> void:
	var last: Vector2 = pager._units[pager.last_shown()]
	assert_almost_eq(clip.size.y, last.y - pager.offset(), 1.5, words + "：可视区只到最后一条整行")
	assert_lte(clip.size.y, pager._view + 1.0, words + "：不超出正文区")
	assert_eq(pager.up.disabled, not pager.can_back(), words)
	assert_eq(pager.down.disabled, not pager.can_on(), words)


## 用真实点击翻到底再翻回，每一停都查。
## box 现取裁切区：鼠标一动帮助页会按新设备重排，旧节点已释放。
func _walk(pager: RivetPager, box: Callable, words: String) -> void:
	var clip: Control
	assert_true(pager.overflowing(), words + "：放不下")
	assert_true(pager.up.visible and pager.down.visible, words + "：两颗铆扣都在")
	assert_true(pager.up.disabled, words + "：顶上暗")
	var seen: int = pager.last_shown()
	for turn: int in 80:
		clip = box.call()
		_check(pager, clip, words)
		if not pager.can_on():
			break
		var before: int = pager.first
		assert_true(await RealInput.click_control(get_tree(), pager.down), words + "：点得到下沿铆扣")
		assert_gt(pager.first, before, words + "：翻过去了")
		assert_lte(pager.first, seen + 1, words + "：不跳行")
		seen = pager.last_shown()
	assert_eq(seen, pager._units.size() - 1, words + "：翻到底看得到最后一行")
	assert_true(pager.down.disabled, words + "：到底暗")
	for turn: int in 80:
		if not pager.can_back():
			break
		assert_true(await RealInput.click_control(get_tree(), pager.up), words + "：点得到上沿铆扣")
		clip = box.call()
		_check(pager, clip, words)
	assert_eq(pager.first, 0, words + "：翻回顶")


func test_binding_page_uses_rivets() -> void:
	for pixels: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		var page: HdBindingPage = await _keys_page(pixels)
		await _walk(page._pager, func() -> Control: return page._clip, "按键设置 %s" % pixels)
		var held: Vector2i = page._focused_cell()
		assert_between(held.x, page._pager.first, page._pager.last_shown(), "翻页后焦点在露出的行上")
		for row: int in page._cells.size():
			page._focus_cell(row, 0)
			_check(page._pager, page._clip, "焦点第 %d 行" % row)
			var cell: HdKeyCell = page._cells[row][0]
			assert_true(
				page._clip.get_global_rect().grow(1.0).encloses(cell.get_global_rect()), "焦点行整行露出"
			)
		page.queue_free()
		await wait_process_frames(2)


func test_help_scroll_last_line_and_gutter() -> void:
	for pixels: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var help := await _help_page(pixels, 5)
		var bar := help._progress
		assert_true(bar.visible)
		assert_eq(UiGeometry.pair_errors(help._body, bar, &"gutter"), PackedStringArray())
		assert_eq(bar.mouse_filter, Control.MOUSE_FILTER_STOP)
		bar.value = bar.max_value
		await wait_process_frames(2)
		assert_almost_eq(
			help._body.get_global_rect().end.y, help._body_clip.get_global_rect().end.y, 1.0
		)
		help.queue_free()
		await wait_process_frames(2)


func test_license_pages_overlap_one_line() -> void:
	var help := await _help_page(Vector2i(1920, 1080), 5)
	help._page_scroll(1)
	assert_eq(help._progress.value, help._progress.page - UiScale.ui_px(24))
	help._page_scroll(-1)
	assert_eq(help._progress.value, 0.0)
	help.turn_page(-4)
	await wait_process_frames(4)
	assert_eq(help.page, 1)
	assert_eq(help._progress.visible, help._progress.max_value > help._progress.page)


func test_wheel_moves_one_row() -> void:
	var page: HdBindingPage = await _keys_page(Vector2i(1920, 1080))
	for pressed: bool in [true, false]:
		var wheel: InputEventMouseButton = InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
		wheel.pressed = pressed
		wheel.position = Vector2(700, 500)
		get_viewport().push_input(wheel)
	assert_eq(page._pager.first, 1, "滚轮一格一行")
	_check(page._pager, page._clip, "滚轮后")


func _press(code: Key) -> void:
	for pressed: bool in [true, false]:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = pressed
		get_viewport().push_input(key)
	await wait_process_frames(2)


func _trigger(axis: JoyAxis, value: float) -> void:
	var motion: InputEventJoypadMotion = InputEventJoypadMotion.new()
	motion.axis = axis
	motion.axis_value = value
	get_viewport().push_input(motion)
	await wait_process_frames(2)


## Home／End、手柄 LT／RT 跳首末；扳机推住只跳一次，松回来再按才算。
func test_jump_to_both_ends() -> void:
	var help: HdHelpPage = await _help_page(Vector2i(1920, 1080), 5)
	var bar := help._progress
	await _press(KEY_END)
	assert_eq(bar.value, bar.max_value - bar.page)
	await _press(KEY_HOME)
	assert_eq(bar.value, 0.0)
	await _trigger(JOY_AXIS_TRIGGER_RIGHT, 0.9)
	assert_eq(bar.value, bar.max_value - bar.page)
	help._page_scroll(-1)
	await _trigger(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	assert_lt(bar.value, bar.max_value - bar.page)
	await _trigger(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _trigger(JOY_AXIS_TRIGGER_LEFT, 0.9)
	assert_eq(bar.value, 0.0)
	help.queue_free()
	await wait_process_frames(2)
	var page: HdBindingPage = await _keys_page(Vector2i(1920, 1080))
	await _press(KEY_END)
	assert_eq(page._pager.first, page._pager.last_first())
	var held: Vector2i = page._focused_cell()
	assert_between(held.x, page._pager.first, page._pager.last_shown(), "焦点跟过去")


func test_license_progress_clear_of_header() -> void:
	var help := await _help_page(Vector2i(1280, 720), 5)
	assert_false(help._progress.get_global_rect().intersects(help._done.get_global_rect()))
	assert_gt(help._progress.global_position.y, help._tabs[0].get_global_rect().end.y)
	help.queue_free()
	await wait_process_frames(2)
	var page: HdBindingPage = await _keys_page(Vector2i(1280, 720))
	assert_false(page._pager.count.visible)


## 按住下沿铆扣连续翻页，松手不多翻一页。
func test_holding_rivet_keeps_turning() -> void:
	var page := await _keys_page(Vector2i(1280, 720))
	var pager := page._pager
	var at: Vector2 = pager.down.get_global_rect().get_center()
	await RealInput.move(get_tree(), get_viewport(), at)
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.position = at
	event.global_position = at
	event.pressed = true
	get_viewport().push_input(event)
	await wait_seconds(1.0)
	assert_gt(pager.page_number(), 3, "按住连翻")
	var stopped: int = pager.first
	var up: InputEventMouseButton = event.duplicate()
	up.pressed = false
	up.button_mask = 0 as MouseButtonMask
	get_viewport().push_input(up)
	await wait_process_frames(3)
	assert_lte(pager.first - stopped, pager.last_shown() - pager.first + 1, "松手即停")
	var rest: int = pager.first
	await wait_seconds(0.6)
	assert_eq(pager.first, rest, "停住")
