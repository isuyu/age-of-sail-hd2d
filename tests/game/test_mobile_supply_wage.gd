# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 补给表区分已付金额、当前报价与尚未确认的数字盘草稿。酬金名单与调薪分别取消。
extends HdReleaseTest

const Table = preload("res://tests/game/test_a3_supply_table.gd")
const Wage = preload("res://tests/game/test_a3_fleet_wage_board.gd")
const Pad = preload("res://game/ui/widgets/touch_number_pad.gd")

var _saved: Array
var _host: GameUi
var _answers: Array[Choice] = []


func before_each() -> void:
	_saved = [
		UiScale.mobile_layout,
		UiScale.form_override,
		UiScale.touch_probe,
		DisplayLayout._safe_area_source,
		HdMenuLayout.art,
		HdKeyHints.last_device,
		HdNumberInput.initial
	]
	await super.before_each()
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
	HdMenuLayout.art = ArtResolver.new()
	HdKeyHints.last_device = &"touch"
	await use_size(Vector2i(2048, 1536))
	UiScale.configure(2.0, 100, Vector2(screen))
	_host = GameUi.new()
	add_child_autofree(_host)
	_host.text_service = TextService.load_from("res://content/text")
	_host._list.sort_children.connect(HdMenuLayout.settle.bind(_host))
	_host.answered.connect(func(answer: Choice) -> void: _answers.append(answer))
	_answers.clear()


func after_each() -> void:
	_host.release_for_quit()
	UiScale.mobile_layout = _saved[0]
	UiScale.form_override = _saved[1]
	UiScale.touch_probe = _saved[2]
	var source: Callable = _saved[3]
	DisplayLayout.set_safe_area_source(source)
	HdMenuLayout.art = _saved[4]
	HdKeyHints.last_device = _saved[5]
	HdNumberInput.initial = _saved[6]
	await super.after_each()


func _quantity(index: int = 1, dumping: bool = false, maximum: int = 5) -> SupplyTableView:
	_answers.clear()
	var fixture := Table.new()
	var spec := fixture._spec(dumping)
	fixture.free()
	spec.cells[index]["max_count"] = maximum
	if not _host.facility_view.visible:
		assert_true(
			_host.facility_view.open_facility(HdMenuLayout.art, &"harbor", 0, "伦敦", "码头", "", 100)
		)
	_host.choose(spec)
	await wait_process_frames(4)
	var table := A3Screens.of(_host).supply_table
	_check_bill(table, 120, false, true)
	await RealInput.press(self, table.cells()[index])
	assert_eq(_answers.size(), 1)
	if not _answers.is_empty():
		assert_eq(_answers[0].value, index)
	_answers.clear()
	HdNumberInput.initial = 3
	var kind: StringName = spec.cells[index]["kind"]
	_host.input_number(TextRef.ui("supply." + String(kind)), 0, maximum)
	await wait_process_frames(5)
	return table


func _check_bill(table: SupplyTableView, amount: int, short_cash: bool, paid: bool = false) -> void:
	var spent := table.find_child("Spent", true, false) as Label
	var cash := table.find_child("Cash", true, false) as Label
	var expected := _host.label(TextRef.ui("harbor.table.spent", [amount]))
	if not paid:
		expected = (
			_host.label(TextRef.ui("trade.total"))
			+ " "
			+ _host.label(TextRef.ui("harbor.quick.gold", [amount]))
		)
	assert_eq(spent.text, expected)
	assert_eq(cash.text, _host.label(TextRef.ui("harbor.table.cash", [DisplayFormat.purse(100)])))
	for line: Label in [spent, cash]:
		assert_eq(
			line.get_theme_color(&"font_color"),
			SupplyTableView.PAPER_ALERT if short_cash else ParchmentSkin.INK
		)
	assert_eq(table.spec().money, 100)
	assert_eq(table.spec().spent, 120)


func _key(pad: Pad, caption: String) -> void:
	for node: Node in pad.find_children("*", "Button", true, false):
		var key := node as Button
		if key.text == caption:
			await click(Vector2(pad.position) + key.get_global_rect().get_center())
			return
	fail_test(caption)


func _check_binding(table: SupplyTableView, box: SpinBox, bound: bool) -> void:
	assert_eq(box.value_changed.is_connected(table._quote_value), bound)
	assert_eq(box.child_entered_tree.is_connected(table._quote_pad), bound)
	assert_eq(box.tree_exiting.is_connected(table._unbind_quote), bound)
	if bound:
		assert_same(table._quote_box, box)
	else:
		assert_null(table._quote_box)


func test_cancel_resize_does_not_rebind_the_previous_quantity() -> void:
	for size_px: Vector2i in [Vector2i(1600, 1200), Vector2i(2048, 1536)]:
		var table := await _quantity()
		var box := _host._number
		_host._layout()
		_host._layout()
		_check_binding(table, box, true)
		HdNumberInput.adjust(box, 4)
		_check_bill(table, 80, false)
		_host.cancel()
		_check_binding(table, box, false)
		_host.facility_view.close_facility()
		await use_size(size_px)
		UiScale.configure(2.0, 100, Vector2(size_px))
		UiScale.announce()
		await wait_process_frames(3)
		_check_binding(table, box, false)
		HdNumberInput.adjust(box, 5)
		_check_bill(table, 120, false, true)
		assert_eq(_answers.size(), 1)
		if not _answers.is_empty():
			assert_true(_answers[0].cancelled)


func test_pad_preview_restores_paid_bill_and_never_commits() -> void:
	var table := await _quantity()
	_check_bill(table, 60, false)
	for accept: bool in [false, true]:
		await click(_host._number.get_line_edit().get_global_rect().get_center())
		await wait_process_frames(3)
		var pad := get_tree().get_first_node_in_group(Pad.GROUP) as Pad
		assert_not_null(pad)
		if pad == null:
			return
		assert_same(table._draft_pad, pad)
		await _key(pad, "6")
		_check_bill(table, 120, true)
		assert_true(pad._accept.disabled)
		assert_eq(_host._number.value, 3.0)
		if accept:
			await _key(pad, "←")
			assert_true(pad._accept.disabled)
			_check_bill(table, 60, false)
			await _key(pad, "5")
			_check_bill(table, 100, false)
			assert_false(pad._accept.disabled)
		await _key(pad, _host.label(TextRef.ui("common.confirm" if accept else "common.back")))
		await wait_process_frames(3)
		assert_null(table._draft_pad)
		assert_eq(_host._number.value, 5.0 if accept else 3.0)
		_check_bill(table, 100 if accept else 60, false)
		assert_true(_answers.is_empty())
	_host.cancel()
	assert_eq(_answers.size(), 1)
	_check_bill(table, 120, false, true)


func test_shortage_depends_on_cost_not_storage_or_paid_history() -> void:
	var table := await _quantity(1, false, 3)
	# 移动数量卡不会自动聚焦。先等 SpinBox 进入编辑并回填初值，再在真实输入框中全选键入。
	var box := _host._number
	var edit := box.get_line_edit()
	NameText.focus(edit)
	await wait_process_frames(2)
	assert_true(edit.has_focus())
	assert_eq(edit.text, "3")
	await RealInput.type_digits(box, "4")
	assert_eq(edit.text, "4")
	assert_eq(box.value, 3.0)
	_check_bill(table, 80, false)
	await RealInput.type_digits(box, "6")
	assert_eq(edit.text, "6")
	assert_eq(box.value, 3.0)
	_check_bill(table, 120, true)
	assert_true(_answers.is_empty())
	HdNumberInput.adjust(_host._number, 2)
	_check_bill(table, 40, false)
	_host.cancel()
	table = await _quantity(0)
	_check_bill(table, 0, false)
	_host.cancel()
	table = await _quantity(1, true)
	_check_bill(table, 120, false, true)


func _people() -> FleetPanelSpec:
	var fixture := Wage.new()
	var people := fixture._people()
	fixture.free()
	people.title = TextRef.ui("name.value", ["酬金设定"])
	return people


func _check_wage(wage: FleetWageBoard, editing: bool) -> Button:
	var card := wage.stack.top()
	var back := card.close_button
	var done := wage.shell.done_button()
	assert_eq(wage.stack.depth(), 2 if editing else 1)
	assert_eq(back.accessibility_name, _host.label(TextRef.ui("common.back")))
	assert_eq(
		done.text, _host.label(TextRef.ui("fleet.panel.confirm" if editing else "fleet.panel.done"))
	)
	assert_true(card.get_global_rect().encloses(back.get_global_rect()))
	assert_true(card.get_global_rect().encloses(done.get_global_rect()))
	assert_gte(back.size.y, UiScale.target())
	assert_eq(back.size.x, back.size.y)
	assert_gte(done.size.y, HdNumberInput.touch_side())
	var face: Rect2 = UiGeometry.rects(done).face
	assert_between(face.size.x / face.size.y, 2.8, 3.6)
	assert_true(done.get_global_rect().encloses(face))
	assert_false(done.get_global_rect().intersects(card.scroll.get_global_rect()))
	return back


func test_wage_back_cancels_only_the_current_question() -> void:
	var people := _people()
	_host.choose(people)
	await wait_process_frames(4)
	var wage := A3Screens.of(_host).fleet_wage
	_check_wage(wage, false)
	await RealInput.press(self, wage.rows()[0])
	assert_eq(_answers.size(), 1)
	_answers.clear()
	_host.choose(FleetNumberSpec.make_number(people.title, 0, 2000, 300))
	await wait_process_frames(4)
	var back := _check_wage(wage, true)
	var steps := wage.stack.top().find_child("Steps", true, false)
	await RealInput.press(self, steps.get_node("Step+10") as Button)
	assert_eq(wage.value(), 310)
	await RealInput.press(self, back)
	await RealInput.press(self, back)
	assert_eq(_answers.size(), 1)
	if not _answers.is_empty():
		assert_true(_answers[0].cancelled)
	_answers.clear()
	_host.choose(people)
	await wait_process_frames(4)
	assert_eq(wage.totals(), Vector2i(830, 830))
	await RealInput.press(self, _check_wage(wage, false))
	assert_false(wage.visible)
	assert_eq(_answers.size(), 1)
	if not _answers.is_empty():
		assert_true(_answers[0].cancelled)


func test_wage_paper_clears_port_header_and_anchor() -> void:
	var hud := GameHud.new()
	add_child_autofree(hud)
	hud.set_skin(Theme.new(), HdMenuLayout.art)
	hud.set_status("里斯本", ["1522年5月17日 08:00", "1000 金币"])
	hud.set_goal(_host.label, TextRef.ui("archive.total", [130]))
	for config: Array in [
		[Vector2i(1280, 720), Rect2i(0, 0, 1280, 648), 2.25],
		[Vector2i(3040, 1904), Rect2i(0, 0, 3040, 1904), 2.75]
	]:
		var pixels: Vector2i = config[0]
		var area: Rect2i = config[1]
		var dpi: float = config[2]
		DisplayLayout.set_safe_area_source(func() -> Array: return [area, pixels, true])
		await use_size(pixels)
		for percent: int in [80, 100, 150]:
			UiScale.configure(dpi, percent, Vector2(pixels))
			hud.set_phase(GameFlow.Phase.PORT)
			UiScale.announce()
			_host.choose(_people())
			await wait_process_frames(5)
			var wage := A3Screens.of(_host).fleet_wage
			_check_wage(wage, false)
			var paper := wage.shell._panel.get_global_rect()
			assert_true(Rect2(area).encloses(paper))
			assert_true(wage.stack.veil.visible)
			assert_true(wage.stack.veil.get_global_rect().encloses(paper))
			assert_false(hud.goal_strip.is_visible_in_tree())
			_host.cancel()


func test_desktop_done_leaves_overview() -> void:
	UiScale.mobile_layout = false
	UiScale.configure(1.0, 100, Vector2(screen))
	_host.choose(_people())
	await wait_process_frames(4)
	var wage := A3Screens.of(_host).fleet_wage
	assert_false(wage.shell.body().has_node("WageBack"))
	assert_eq(wage.shell.done_button().text, _host.label(TextRef.ui("fleet.panel.done")))
	await RealInput.press(self, wage.shell.done_button())
	assert_eq(_answers.size(), 1)
	if not _answers.is_empty():
		assert_true(_answers[0].cancelled)


func _drawn_size(button: Button) -> Vector2:
	var face: Rect2 = UiGeometry.rects(button).face
	return face.size


func _check_short_board(wage: FleetWageBoard, editing: bool) -> void:
	var card := wage.stack.top()
	var paper := card.get_global_rect()
	assert_true(Rect2(0, 0, 1280, 648).grow(1).encloses(paper))
	var back := _check_wage(wage, editing)
	var done := wage.shell.done_button()
	var hits: Array[Rect2] = [back.get_global_rect(), done.get_global_rect()]
	if not editing:
		for row in wage.rows():
			var face := row.find_child("Face", true, false) as Control
			assert_gte(face.size.x, float(UiScale.ui_px(42)))
			assert_true(row.get_global_rect().grow(1).encloses(face.get_global_rect()))
			assert_gte(row.size.y, UiScale.target())
		return
	var amount := (card.find_child("Amount", true, false) as Control).get_global_rect()
	assert_gte(amount.size.y, 108.0)
	assert_true(paper.encloses(amount))
	hits.append(amount)
	var face := card.find_child("Face", true, false) as Control
	assert_gte(face.size.x, float(UiScale.ui_px(68)))
	for key: String in ["Ask", "Name", "Post"]:
		var label := card.find_child(key, true, false) as Label
		assert_true(label.is_visible_in_tree())
		assert_false(TextFit.overflows(label), label.text)
	for step in wage._steps:
		var target := step.get_global_rect()
		assert_true(paper.encloses(target))
		assert_gte(target.size.x, 108.0)
		assert_gte(target.size.y, 108.0)
		assert_eq(UiGeometry.violations(step, &"square", paper), PackedStringArray())
		assert_eq(_drawn_size(step).x, _drawn_size(step).y)
		for other: Rect2 in hits:
			assert_false(target.intersects(other), str(step.name))
		hits.append(target)


func test_short_phone_wage_hit_areas_extend_beyond_artwork() -> void:
	var pixels := Vector2i(1280, 720)
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [Rect2i(0, 0, 1280, 648), pixels, true]
	)
	await use_size(pixels)
	for percent: int in [80, 100, 150]:
		UiScale.configure(2.25, percent, Vector2(pixels))
		UiScale.announce()
		var people := _people()
		_answers.clear()
		_host.choose(people)
		await wait_process_frames(5)
		var wage := A3Screens.of(_host).fleet_wage
		_check_short_board(wage, false)
		await RealInput.press(self, wage.rows()[0])
		assert_eq(_answers.size(), 1)
		_answers.clear()
		var number := FleetNumberSpec.make_number(people.title, 0, 2000, 300)
		number.spoken = "恩斯特的薪水定为多少？"
		_host.choose(number)
		await wait_process_frames(5)
		_check_short_board(wage, true)
		var steps := wage.stack.top().find_child("Steps", true, false)
		# 在方钮左侧、返回牌下方的透明部分点按，验证实际命中与相邻按钮隔开。
		await RealInput.press(self, steps.get_node("Step+10") as Button, Vector2(0.08, 0.5))
		assert_eq(wage.value(), 310)
		assert_eq(wage.totals(), Vector2i(830, 840))
		assert_true(_answers.is_empty())
		var cancel := percent == 80
		var back := wage.stack.top().close_button
		await RealInput.press(self, back if cancel else wage.shell.done_button(), Vector2(0.5, 0.9))
		assert_eq(_answers.size(), 1)
		if not _answers.is_empty():
			assert_eq(_answers[0].cancelled, cancel)
			if not cancel:
				assert_eq(_answers[0].value, 310)


func _check_wage_text(wage: FleetWageBoard, current: int, shown: int) -> void:
	var detail := wage.stack.top()
	var change := detail.find_child("Change", true, false) as Label
	var bounds := detail.find_child("Range", true, false) as Label
	assert_eq(change.text, _host.label(TextRef.ui("fleet.wage.change", [current, shown])))
	assert_eq(bounds.text, _host.label(TextRef.ui("fleet.wage.range", [current, 2000])))
	for label: Label in [change, bounds]:
		assert_true(label.is_visible_in_tree())
		assert_true(detail.get_global_rect().encloses(label.get_global_rect()))
		assert_gte(label.get_theme_font_size(&"font_size"), 16)
		assert_false(TextFit.overflows(label), label.text)
		assert_eq(label.text_overrun_behavior, TextServer.OVERRUN_NO_TRIMMING, label.text)


func test_short_wage_uses_final_font_for_both_locales_and_thousands() -> void:
	var pixels := Vector2i(1280, 720)
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [Rect2i(0, 0, 1280, 648), pixels, true]
	)
	await use_size(pixels)
	UiScale.configure(2.25, 150, Vector2(pixels))
	UiScale.announce()
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		_host.text_service.set_locale(locale)
		var people := _people()
		people.rows[1]["wage"] = 1950
		_host.choose(people)
		await wait_process_frames(5)
		var wage := A3Screens.of(_host).fleet_wage
		await RealInput.move(
			get_tree(), get_viewport(), wage.rows()[0].get_global_rect().get_center()
		)
		assert_string_contains(
			(wage.rows()[0].find_child("Wage", true, false) as Label).text, "300"
		)
		await RealInput.press(self, wage.rows()[1])
		assert_eq(wage.stack.depth(), 1)
		_host.choose(FleetNumberSpec.make_number(people.title, 0, 2000, 1950))
		await wait_process_frames(5)
		_check_wage_text(wage, 1950, 1950)
		var steps := wage.stack.top().find_child("Steps", true, false)
		await RealInput.press(self, steps.get_node("Step+50") as Button)
		assert_eq(wage.value(), 2000)
		_check_wage_text(wage, 1950, 2000)
		await RealInput.press(self, _check_wage(wage, true))


func test_wide_phone_wage_shows_six_people_and_tracks_grid_focus() -> void:
	var hud := GameHud.new()
	add_child_autofree(hud)
	hud.set_skin(Theme.new(), HdMenuLayout.art)
	hud.set_status("里斯本", ["1522年5月17日 08:00", "1000 金币"])
	for config: Array in [
		[Vector2i(2556, 1179), Rect2i(177, 0, 2202, 1116), 3.0],
		[Vector2i(2400, 1080), Rect2i(0, 0, 2400, 984), 3.0],
		[Vector2i(3088, 1440), Rect2i(100, 0, 2988, 1320), 3.75],
	]:
		var pixels: Vector2i = config[0]
		var area: Rect2i = config[1]
		DisplayLayout.set_safe_area_source(func() -> Array: return [area, pixels, true])
		await use_size(pixels)
		var dpi: float = config[2]
		UiScale.configure(dpi, 100, Vector2(pixels))
		hud.set_phase(GameFlow.Phase.PORT)
		UiScale.announce()
		var people := _people()
		for i: int in range(3, 11):
			people.options.append(MenuOption.make(10 + i, TextRef.ui("fleet.hero")))
			people.rows.append(people.rows[0].duplicate())
		_host.choose(people)
		await wait_process_frames(5)
		var wage := A3Screens.of(_host).fleet_wage
		var card := wage.overview
		assert_true(card.paired)
		assert_true(wage.stack._area(card).grow(1).encloses(card.get_global_rect()))
		for i: int in 6:
			var row := wage._rows[i]
			assert_true(card.scroll.get_global_rect().grow(1).encloses(row.get_global_rect()))
			assert_gte(row.size.y, UiScale.target())
		assert_eq(wage._rows[0].position.y, wage._rows[1].position.y)
		var key := InputEventAction.new()
		key.pressed = true
		key.action = &"app_right"
		assert_true(wage._directions(key))
		assert_eq(wage._focus, 1)
		key.action = &"app_down"
		for i: int in 3:
			assert_true(wage._directions(key))
		await wait_process_frames(3)
		assert_eq(wage._focus, 7)
		assert_true(card.scroll.get_global_rect().grow(1).encloses(wage._rows[7].get_global_rect()))
		_host.cancel()
