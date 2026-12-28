# REQ-M13-PRESENT / DEC-SEA-PORT-LABEL-A：港签的排版、反馈与靠港热区。
extends GutTest


func test_width_steps_use_measured_advance_and_never_shrink_text() -> void:
	for px: int in [16, 21, 24, 27, 38, 45]:
		for count: int in range(1, 9):
			var step := 3.5 if count <= 3 else (5.5 if count <= 5 else 8.5)
			assert_eq(Hd2dSeaPortLabels.step_width(count * px, px), ceili(step * px))
	assert_eq(Hd2dSeaPortLabels.step_width(48.25, 16), 88)
	assert_eq(Hd2dSeaPortLabels.step_width(129, 16), 0)


func test_hard_budgets_and_return_hysteresis() -> void:
	var sign := Hd2dSeaPortLabels.Plate.new()
	add_child_autofree(sign)
	var label: Label = sign.get_child(0)
	label.text = "阿姆斯特丹"
	sign.badge = Rect2(0, 0, 28, 23)
	sign.measure(16, Vector2(1600, 900))
	assert_true(sign.wood)
	assert_eq(sign.size, Vector2(88, 26))
	label.text = "安特卫普"
	sign.measure(16, Vector2(1600, 900))
	assert_eq(sign.size, Vector2(88, 26))
	for limit: Vector3 in [Vector3(25, 30, 900), Vector3(28, 18, 900), Vector3(28, 23, 450)]:
		sign.badge.size = Vector2(limit.x, limit.y)
		sign.measure(16, Vector2(1600, limit.z))
		assert_false(sign.wood)
		assert_eq(label.get_theme_constant(&"outline_size"), 1)
		assert_eq(sign.size, Vector2(66, 26))
		sign.badge.size = Vector2(26, 25)
		sign.measure(16, Vector2(1600, 900))
		assert_false(sign.wood, "仅刚刚放得下，保持海图字")
		sign.badge.size = Vector2(28, 23)
		sign.measure(16, Vector2(1600, 900))
		assert_true(sign.wood)
		assert_eq(label.get_theme_constant(&"outline_size"), 0)


func test_font_floor_zoom_and_three_boxes() -> void:
	var probe := UiScale.touch_probe
	var mobile := UiScale.mobile_layout
	var device := UiScale.device_factor
	var user := UiScale.user_factor
	var viewport := UiScale.viewport_factor
	var labels := Hd2dSeaPortLabels.new()
	add_child_autofree(labels)
	UiScale.mobile_layout = true
	UiScale.touch_probe = func() -> bool: return true
	UiScale.device_factor = 2.25
	UiScale.user_factor = 1.5
	UiScale.viewport_factor = 1.0
	assert_eq(labels._map_font(22.7, 720), 27)
	var rect := Rect2(250, 240, 58, 44)
	for side: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.RIGHT, Vector2i.LEFT]:
		var hit := Hd2dSeaPortLabels.touch_rect(rect, side)
		assert_true(hit.encloses(rect))
		assert_gte(hit.size.x, 99.0)
		assert_gte(hit.size.y, 99.0)
		assert_gt((hit.get_center() - rect.get_center()).dot(Vector2(side)), 0.0)
		var placement := Hd2dSeaWayfinding.quick_anchor(hit, Vector2(1280, 720), side)
		var corner: Vector2 = placement["corner"]
		assert_false(Rect2(corner, Hd2dSeaWayfinding.quick_size()).intersects(hit))
	UiScale.mobile_layout = false
	UiScale.touch_probe = func() -> bool: return false
	UiScale.device_factor = 1.0
	UiScale.viewport_factor = 1.5
	UiScale.user_factor = 1.0
	assert_eq(labels._map_font(75, 1080), 24)
	assert_eq(labels._map_font(34, 1080), 16)
	assert_eq(Hd2dSeaPortLabels.touch_rect(rect, Vector2i.UP), rect)
	UiScale.touch_probe = probe
	UiScale.mobile_layout = mobile
	UiScale.device_factor = device
	UiScale.user_factor = user
	UiScale.viewport_factor = viewport


func test_touch_extension_never_beats_visual_or_hidden_port() -> void:
	var labels := Hd2dSeaPortLabels.new()
	add_child_autofree(labels)
	labels.fade_seconds = 0
	labels._cells = {1: Vector2i(11, 22), 2: Vector2i(21, 32)}
	labels.show_ports([1, 2] as Array[int], {1: "伦敦", 2: "汉堡"}, {1: Vector3.ZERO, 2: Vector3.ONE})
	for id: int in [1, 2]:
		var sign: Hd2dSeaPortLabels.Plate = labels.plates[id]
		sign.position = Vector2(200, 100 + 40 * id)
		sign.measure(16, Vector2(1280, 720))
		sign.hit = Rect2(180, 125, 100, 125)
	var point := Vector2(209, 148)
	assert_eq(labels.hit_cell(point, true), Vector2i(11, 22))
	assert_eq(labels.hit_cell(Vector2(199, 145)), Vector2i(-1, -1))
	assert_eq(labels.hit_cell(Vector2(199, 145), true), Vector2i(11, 22))
	labels.hide()
	assert_eq(labels.hit_cell(point, true), Vector2i(-1, -1))
