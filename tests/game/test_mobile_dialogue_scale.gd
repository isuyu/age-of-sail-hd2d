# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 127 国籍选择时设施对白仍在显示，切换设备倍率要同时放大和缩小下一页触点。
extends HdReleaseTest

var _touch: Callable
var _mobile: bool
var _form: int


func before_each() -> void:
	_touch = UiScale.touch_probe
	_mobile = UiScale.mobile_layout
	_form = UiScale.form_override
	await super.before_each()
	UiScale.touch_probe = func() -> bool: return true
	UiScale.mobile_layout = true
	UiScale.form_override = -1


func after_each() -> void:
	UiScale.touch_probe = _touch
	UiScale.mobile_layout = _mobile
	UiScale.form_override = _form
	await super.after_each()


func test_facility_next_button_resizes_on_same_dialogue() -> void:
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	box.presentation_area = Rect2(40, 360, 1198, 300)
	var message: FormattedText = FormattedText.new()
	message.text = "欢迎光临，请问需要什么？"
	box.present(message)
	box.tick(10.0)
	var next: Button = box._next
	var devices: Array[float] = [2.75, 3.75, 2.0, 2.25]
	var expected: Array[int] = [121, 165, 88, 99]
	for i: int in devices.size():
		UiScale.configure(devices[i], 100, Vector2(screen))
		box._layout()
		await wait_process_frames(3)
		var hit: Rect2 = next.get_global_rect()
		var context: String = "倍率 %.2f，触点 %s" % [devices[i], hit]
		assert_true(next.is_visible_in_tree(), context)
		assert_eq(next.custom_minimum_size, Vector2.ONE * expected[i], context)
		assert_eq(hit.size, Vector2.ONE * expected[i], context)
		assert_true(box.presentation_area.encloses(hit), context)
	box.release_for_quit()
