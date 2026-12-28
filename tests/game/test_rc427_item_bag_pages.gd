# 验收：无（RC-427 回归：港内随身物超过三行时卡格溢出纸框、盖住底边说明，滚轮/PageDown/End 翻不过去）
# FB4C：整行滚动停稳后不露半格，滚轮、翻屏、首末与实际点击仍可达所有槽。
extends HdReleaseTest

## 五列四行，另加一整行覆盖翻页。
const SLOTS: int = 25

var host: GameUi
var saved: Array = []
var answers: Array[Choice] = []


func before_each() -> void:
	await super.before_each()
	saved = [
		HdMenuLayout.art,
		HdMenuLayout.anchor,
		HdMenuLayout.bottom_align,
		UiScale.factor,
		UiScale.viewport_factor,
		UiScale.user_factor,
		UiScale.device_factor
	]
	HdMenuLayout.art = ArtResolver.new()
	HdMenuLayout.bottom_align = true
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	answers.clear()


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = saved[0]
	HdMenuLayout.anchor = saved[1]
	HdMenuLayout.bottom_align = saved[2]
	UiScale.factor = saved[3]
	UiScale.viewport_factor = saved[4]
	UiScale.user_factor = saved[5]
	UiScale.device_factor = saved[6]
	await super.after_each()


func test_full_bag_pages_at_1920() -> void:
	await _check(Vector2i(1920, 1080))


func test_full_bag_pages_at_1280() -> void:
	await _check(Vector2i(1280, 720))


## 放得下时不显示铜条。
func test_fitting_bag_has_no_scroll_bar() -> void:
	get_window().size = Vector2i(1920, 1080)
	await wait_process_frames(3)
	HdMenuLayout.anchor = Rect2(Vector2(1200, 128), Vector2(360, 800))
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	var task: Callable = func() -> void: answers.append(await host.choose(_full(6)))
	task.call()
	await wait_process_frames(4)
	var bag: ItemBagView = host.item_bag
	assert_false(bag._clip.get_v_scroll_bar().visible)
	_whole(bag)


func _check(size: Vector2i) -> void:
	get_window().size = size
	await wait_process_frames(3)
	var k: float = size.y / 1080.0
	# 港内命令列位置（同 test_a2_item_bag 的 1920 设计值，按窗口缩放）。
	HdMenuLayout.anchor = Rect2(Vector2(1200, 128) * k, Vector2(360, 800) * k)
	UiScale.configure(1.0, 100, Vector2(size))
	var task: Callable = func() -> void: answers.append(await host.choose(_full()))
	task.call()
	await wait_process_frames(4)
	var bag: ItemBagView = host.item_bag
	assert_true(bag.visible, "港内随身物用卡片面板")
	assert_eq(bag._cards.size(), SLOTS, "25 种道具各一张卡")
	assert_eq(_whole(bag), 20)
	var last := bag._cards[-1]
	var bar := bag._clip.get_v_scroll_bar()
	assert_true(bar.visible)
	assert_false(bag._clip.get_global_rect().encloses(last.get_global_rect()))
	var grid_at := bag._cards[0].get_global_rect().get_center()
	await RealInput.wheel(get_tree(), get_viewport(), grid_at, false)
	assert_eq(bag._clip.scroll_vertical, bag._pitch)
	_whole(bag)
	await RealInput.wheel(get_tree(), get_viewport(), grid_at, true)
	assert_eq(bag._clip.scroll_vertical, 0)
	await _key(KEY_PAGEDOWN)
	assert_gt(bag._clip.scroll_vertical, 0)
	assert_eq(_whole(bag), 20)
	await _key(KEY_PAGEUP)
	assert_eq(bag._clip.scroll_vertical, 0)
	await _key(KEY_END)
	assert_eq(bag._clip.scroll_vertical, roundi(bar.max_value - bar.page))
	assert_true(bag._clip.get_global_rect().encloses(last.get_global_rect()))
	assert_eq(bag._page.text, "第 2 / 2 页")
	await _key(KEY_HOME)
	assert_eq(bag._clip.scroll_vertical, 0)
	await _key(KEY_END)
	await RealInput.press(self, last)
	assert_eq(answers.size(), 1)
	if not answers.is_empty():
		assert_eq(answers[0].value, SLOTS - 1)


func _whole(bag: ItemBagView) -> int:
	var clip := bag._clip.get_global_rect()
	var paper := bag._panel.get_global_rect()
	var footer := bag._panel.get_node(^"Footer") as Label
	assert_true(paper.encloses(clip))
	assert_false(clip.intersects(footer.get_global_rect()))
	var count := 0
	for card: Button in bag._cards:
		if clip.intersects(card.get_global_rect()):
			assert_true(clip.encloses(card.get_global_rect()))
			assert_true(card.get_parent_control().modulate.a > 0)
			count += 1
	return count


## 25 种不同道具填满随身物。
func _full(count: int = SLOTS) -> ItemMenuSpec:
	var spec: ItemMenuSpec = ItemMenuSpec.new()
	spec.id = &"item.pick"
	spec.title = TextRef.ui("item.inventory")
	spec.empty_text = TextRef.ui("item.none")
	for slot: int in count:
		spec.options.append(MenuOption.make(slot, TextRef.ui("common.yes")))
		spec.cells.append(
			[TextRef.ui("common.yes"), TextRef.ui("common.no"), TextRef.ui("item.empty")]
		)
		spec.row_metadata.append({"item_id": slot, "slot": slot, "image_selector": 0})
	return spec


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		get_viewport().push_input(event)
		await get_tree().process_frame
	await get_tree().process_frame
