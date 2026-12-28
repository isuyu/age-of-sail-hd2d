# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 码头补给按未成交报价提示现金，只有明确点确认才向流程交回答案。
extends HdReleaseTest

const Table = preload("res://tests/game/test_a3_supply_table.gd")
const Cargo = preload("res://tests/game/test_a3_fleet_cargo_board.gd")
const Wage = preload("res://tests/game/test_a3_fleet_wage_board.gd")
const Formation = preload("res://tests/game/test_mobile_formation.gd")

var _saved: Array
var _host: GameUi
var _answers: Array[Choice] = []


func before_each() -> void:
	_saved = [
		UiScale.touch_probe,
		UiScale.mobile_layout,
		UiScale.form_override,
		HdMenuLayout.art,
		HdKeyHints.last_device
	]
	await super.before_each()
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return true
	HdKeyHints.last_device = &"touch"
	HdMenuLayout.art = ArtResolver.new()
	await use_size(Vector2i(2048, 1536))
	UiScale.configure(2.0, 100, Vector2(screen))
	_host = GameUi.new()
	add_child_autofree(_host)
	_host.text_service = TextService.load_from("res://content/text")
	_host.reference_resolver = func(ref: TextRef) -> TextRef:
		if ref.id == FormationFlow.message(218).id:
			return TextRef.ui("fleet.ship", ["选哪条船为９号舰？"])
		if ref.id == FormationFlow.message(219).id:
			return TextRef.ui("fleet.ship", ["可以吗？"])
		return ModernUiRefs.resolve(ref, null, null)
	_host.answered.connect(func(answer: Choice) -> void: _answers.append(answer))
	_answers.clear()


func after_each() -> void:
	_host.release_for_quit()
	DisplayLayout.reset_safe_area_source()
	UiScale.touch_probe = _saved[0]
	UiScale.mobile_layout = _saved[1]
	UiScale.form_override = _saved[2]
	HdMenuLayout.art = _saved[3]
	HdKeyHints.last_device = _saved[4]
	await super.after_each()


func _supply(cash: int) -> FleetSupplyView:
	var plan := FleetSupplyPlan.new()
	plan.money = cash
	plan.price = 20
	plan.crew = 20
	plan.daily_water = 10
	plan.daily_food = 10
	plan.free = 200
	plan._water_room = 200
	plan._food_room = 200
	plan._both_room = 200
	plan.ships.append(
		{
			"uid": 2000,
			"type": 1,
			"crew": 20,
			"free": 200,
			"water": 0,
			"food": 0,
			"water_room": 200,
			"food_room": 200,
			"daily_water": 10,
			"daily_food": 10
		}
	)
	_host.choose(FleetSupplySpec.create(plan))
	await wait_process_frames(4)
	return A3Screens.of(_host).fleet_supply


func test_cash_fill_updates_quote_without_submitting() -> void:
	var view := await _supply(250)
	assert_eq(view._days, 30)
	assert_eq(view._cost.text, view._word("gold", [620]))
	assert_eq(view._cost.get_theme_color(&"font_color"), SupplyTableView.PAPER_ALERT)
	assert_eq(view._values[5].get_theme_color(&"font_color"), SupplyTableView.PAPER_ALERT)
	assert_true(view._ok.disabled)
	assert_true(view._details_button.disabled)
	assert_eq(view._presets[-1].text, view._word("affordable"))
	await RealInput.press(self, view._presets[-1])
	assert_eq(view._days_box.value, 11.0)
	assert_eq(view._slider.value, 11.0)
	assert_eq(view._cost.text, view._word("gold", [240]))
	assert_eq(view._cost.get_theme_color(&"font_color"), FleetSupplyView.RED)
	assert_false(view._ok.disabled)
	assert_false(view._details_button.disabled)
	assert_eq(view._plan.money, 250)
	assert_true(_answers.is_empty())
	await RealInput.press(self, view._ok)
	assert_eq(_answers.size(), 1)
	assert_eq(_answers[0].value, FleetSupplySpec.answer(FleetSupplyPlan.Mode.BOTH, 11))


func test_empty_purse_still_allows_free_water() -> void:
	var view := await _supply(0)
	assert_true(view._ok.disabled)
	assert_true(view._presets[-1].disabled)
	await RealInput.press(self, view.find_child("Mode1", true, false) as Button)
	assert_eq(view._mode, FleetSupplyPlan.Mode.WATER)
	assert_false(view._ok.disabled)
	assert_eq(view._cost.text, view._word("gold", [0]))
	assert_eq(view._presets[-1].text, view._word("max"))
	assert_true(_answers.is_empty())


func test_hold_capacity_keeps_a_hard_limit() -> void:
	var view := await _supply(10000)
	assert_eq(view._days_box.max_value, 99.0)
	await RealInput.press(self, view._presets[-1])
	assert_eq(view._days, 99)
	assert_false(view._ok.disabled)
	assert_true(_answers.is_empty())


func test_wage_disabled_step_and_cargo_edit_use_paper() -> void:
	var people := Wage.new()
	_host.choose(people._people())
	people.free()
	await wait_process_frames(4)
	var wage := A3Screens.of(_host).fleet_wage
	await RealInput.press(self, wage.rows()[0])
	_host.choose(FleetNumberSpec.make_number(TextRef.ui("fleet.hero"), 0, 2000, 300))
	await wait_process_frames(4)
	var steps := wage.stack.top().find_child("Steps", true, false)
	var minus := steps.get_child(0) as Button
	assert_true(minus.disabled)
	var paper := minus.get_theme_stylebox(&"disabled") as HdSurface
	assert_not_null(paper)
	assert_ne(paper.body.bg_color, (minus.get_theme_stylebox(&"normal") as HdSurface).body.bg_color)
	_host.cancel()
	await wait_process_frames(2)
	var cargo := Cargo.new()
	_host.choose(cargo._spec())
	cargo.free()
	await wait_process_frames(4)
	var board := A3Screens.of(_host).fleet_cargo
	await RealInput.press(self, board.rows()[0])
	await wait_process_frames(3)
	var amount := board.stack.top().find_child("Amount", true, false) as PanelContainer
	var surface := amount.get_theme_stylebox("panel") as HdSurface
	assert_not_null(surface)
	assert_ne(surface.body.bg_color, Color.WHITE)


func test_confirmation_names_the_formation() -> void:
	var formation := Formation.new()
	var menu := formation._panel(8)
	formation.free()
	_host.choose(menu)
	await wait_process_frames(3)
	await RealInput.press(self, A3Screens.of(_host).fleet_formation.done_button())
	await wait_process_frames(3)
	var board := A3Screens.of(_host).fleet_formation
	var question := board.stack.top().heading
	assert_eq(question.text, _host.label(TextRef.ui("fleet.formation.confirm")))
	assert_eq(question.get_line_count(), 1)
	assert_eq(board.stack.depth(), 2)
	assert_almost_eq(
		board.stack.top().get_global_rect().get_center(),
		board.stack._area().get_center(),
		Vector2.ONE
	)


func test_paid_total_is_not_compared_to_the_balance() -> void:
	var table := Table.new()
	var spec := table._spec()
	table.free()
	spec.money = 10
	spec.spent = 120
	_host.choose(spec)
	await wait_process_frames(3)
	var view := A3Screens.of(_host).supply_table
	var spent := view.find_child("Spent", true, false) as Label
	var food := view.find_child("Head_food", true, false).get_node("Price") as Label
	var water := view.find_child("Head_water", true, false).get_node("Price") as Label
	assert_eq(spent.get_theme_color(&"font_color"), ParchmentSkin.INK)
	assert_eq(food.get_theme_color(&"font_color"), SupplyTableView.ALERT_INK)
	assert_eq(water.get_theme_color(&"font_color"), SupplyTableView.PRICE_INK)


func _check_quick(pixels: Vector2i, device: float, safe: Rect2i) -> void:
	DisplayLayout.set_safe_area_source(func() -> Array: return [safe, pixels, true])
	await use_size(pixels)
	UiScale.configure(device, 100, Vector2(pixels))
	var facility := _host.facility_view
	assert_true(facility.open_facility(HdMenuLayout.art, &"harbor", 0, "伦敦", "码头", "", 250))
	var view := await _supply(250)
	for percent: int in [80, 100, 125, 150]:
		UiScale.configure(device, percent, Vector2(pixels))
		facility.fit_area()
		UiScale.announce()
		await wait_process_frames(3)
		var area := DisplayLayout.control_safe_rect(Vector2(pixels))
		var paper := (view.get_node("Bench") as Control).get_global_rect()
		assert_true(area.encloses(paper), str(pixels, percent, paper))
		assert_true(facility.hd_bar.is_visible_in_tree())
		assert_gte(paper.position.y, facility.hd_bar.get_global_rect().end.y)
		assert_eq(view._presets[0].global_position.y, view._presets[-1].global_position.y)
		var controls := view._body.get_node("Controls") as Control
		var bill := view._body.get_node("Bill") as Control
		assert_lt(controls.get_global_rect().end.x, bill.global_position.x)
		assert_true(bill.get_global_rect().encloses(view._ok.get_global_rect()))
		assert_true(controls.get_global_rect().encloses(view._slider.get_global_rect()))
		assert_eq(view._values.size(), 6)
		assert_true(view._values[0].text.contains("→"))
		assert_false(view._body.has_node("SummaryHeader"))
		var occupied: Array[Rect2] = []
		for key: String in [
			"Mode0",
			"Mode1",
			"Mode2",
			"Details",
			"Days",
			"Less",
			"More",
			"DaySlider",
			"Days10",
			"Days30",
			"Days60",
			"Days90",
			"Days0",
			"Back",
			"ConfirmSupply"
		]:
			var node := view.find_child(key, true, false) as Control
			var rect := node.get_global_rect()
			var message := str(pixels, percent, key, rect)
			assert_true((area if key == "Back" else paper).encloses(rect), message)
			assert_gte(minf(rect.size.x, rect.size.y) + 0.01, ceilf(48 * device), message)
			if node is Button:
				var role := &"tab"
				if key == "Back":
					role = &"back"
				if key in ["Less", "More"]:
					role = &"square"
				if key == "ConfirmSupply":
					role = &"single"
				if key.begins_with("Days") or key == "Details":
					var boxes := UiGeometry.rects(node)
					var face: Rect2 = boxes.face
					var clip: Rect2 = boxes.clip
					assert_true(clip.encloses(rect) and rect.encloses(face), message)
					assert_between(face.size.y / device, 27.9, 32.3, message)
				else:
					assert_eq(UiGeometry.violations(node, role, area), PackedStringArray(), message)
			for other: Rect2 in occupied:
				assert_false(rect.intersects(other), message + str(other))
			occupied.append(rect)
		for label: Label in [view._cost, view._note, view._balance, view._space]:
			for other: Rect2 in occupied:
				assert_false(
					other.intersects(label.get_global_rect()),
					str(pixels, percent, label.text, label.get_global_rect(), other)
				)
	_host.cancel()
	facility.close_facility()


func test_quick_targets_and_checkout_do_not_overlap() -> void:
	await _check_quick(Vector2i(3040, 1904), 2.75, Rect2i(0, 0, 3040, 1904))
	await _check_quick(Vector2i(2360, 1640), 2.0, Rect2i(0, 0, 2360, 1600))
	await _check_quick(Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496))
	await _check_quick(Vector2i(2160, 1440), 2.0, Rect2i(54, 0, 2106, 1392))
	await _check_quick(Vector2i(1280, 720), 2.25, Rect2i(0, 0, 1280, 648))
	await _check_quick(Vector2i(2400, 1080), 3.0, Rect2i(0, 0, 2400, 984))
	await _check_quick(Vector2i(2556, 1179), 3.0, Rect2i(177, 0, 2202, 1116))
	await _check_quick(Vector2i(2868, 1320), 3.0, Rect2i(186, 0, 2496, 1257))
	await _check_quick(Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1320))


func _key(pad: PopupPanel, text: String) -> void:
	for node: Node in pad.find_children("*", "Button", true, false):
		var button := node as Button
		if button.text == text:
			await click(Vector2(pad.position) + button.get_global_rect().get_center())
			return
	fail_test(text)


func test_cargo_touch_pad_only_applies_to_the_step() -> void:
	var cargo := Cargo.new()
	_host.choose(cargo._spec())
	cargo.free()
	await wait_process_frames(4)
	var board := A3Screens.of(_host).fleet_cargo
	await RealInput.press(self, board.rows()[0])
	await wait_process_frames(3)
	await RealInput.press(self, board.stack.top().find_child("Maximum", true, false) as Button)
	var edit := board.step_box()
	edit.grab_focus()
	assert_false(edit.virtual_keyboard_enabled)
	for accept: bool in [false, true]:
		await click(edit.get_global_rect().get_center())
		await wait_process_frames(3)
		var pad := get_tree().get_first_node_in_group(&"touch_number_pad") as PopupPanel
		assert_not_null(pad)
		if pad == null:
			return
		await _key(pad, "7")
		assert_eq(board.value(), 12)
		await _key(pad, _host.label(TextRef.ui("common.confirm" if accept else "common.back")))
		await wait_process_frames(3)
		assert_true(_answers.is_empty())
		assert_eq(board.value(), 7 if accept else 12)
		assert_eq(edit.text, "7" if accept else "12")
	await RealInput.press(self, board.shell.done_button())
	assert_eq(_answers.size(), 1)
	assert_eq(CargoBoardSpec.numbers(_answers[0]), [0, 7] as Array[int])


func _target(node: Control, pill: bool, tag: String) -> void:
	var rect := node.get_global_rect()
	assert_true(node.is_visible_in_tree(), tag)
	assert_gte(
		minf(rect.size.x, rect.size.y) + 0.01, ceilf(48 * UiScale.device_factor), tag + str(rect)
	)
	if pill:
		assert_gte(rect.size.x + 0.01, rect.size.y * 2.2, tag + str(rect))


func _check_table_top(view: SupplyTableView, tag: String) -> float:
	var bar := _host.facility_view.hd_bar
	assert_true(bar.is_visible_in_tree(), tag)
	var top := bar.get_global_rect().end.y
	var paper := (view.get_node("Bench") as Control).get_global_rect()
	assert_gte(paper.position.y + 0.01, top, tag + str(paper, top))
	var back := view.get_node("Back") as Button
	for tab: Button in view._tabs.tabs:
		assert_false(back.get_global_rect().intersects(tab.get_global_rect()), tag)
	return top


func test_supply_amount_and_table_share_the_safe_width() -> void:
	_host._list.sort_children.connect(HdMenuLayout.settle.bind(_host))
	var fixture := Table.new()
	for item: Array in [
		[Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496)],
		[Vector2i(2160, 1440), 2.0, Rect2i(54, 0, 2106, 1392)],
		[Vector2i(3040, 1904), 2.75, Rect2i(0, 0, 3040, 1904)],
		[Vector2i(1280, 720), 2.25, Rect2i(0, 0, 1280, 648)],
		[Vector2i(2400, 1080), 3.0, Rect2i(0, 0, 2400, 984)],
		[Vector2i(2556, 1179), 3.0, Rect2i(177, 0, 2202, 1116)]
	]:
		var pixels: Vector2i = item[0]
		var dpi: float = item[1]
		var safe: Rect2i = item[2]
		DisplayLayout.set_safe_area_source(func() -> Array: return [safe, pixels, true])
		await use_size(pixels)
		var facility := _host.facility_view
		UiScale.configure(dpi, 100, Vector2(pixels))
		assert_true(facility.open_facility(HdMenuLayout.art, &"harbor", 0, "伦敦", "码头", "", 100))
		for percent: int in [80, 100, 150]:
			UiScale.configure(dpi, percent, Vector2(pixels))
			facility.fit_area()
			UiScale.announce()
			_host.choose(fixture._spec())
			await wait_process_frames(4)
			var tag := str(pixels, percent)
			var view := A3Screens.of(_host).supply_table
			_check_table_top(view, tag)
			var scroll := view.find_child("ShipScroll", true, false) as ScrollContainer
			var window := scroll.get_global_rect().grow(0.5)
			assert_true(window.encloses(view.cells()[0].get_global_rect()), tag + str(window))
			if pixels.x == 2400 and percent >= 100:
				assert_true(window.encloses(view.cells()[-1].get_global_rect()), tag + str(window))
			for tab: Button in view._tabs.tabs:
				_target(tab, false, tag)
			_target(view.cells()[1], false, tag)
			_target(view._quick, true, tag)
			_target(view.find_child("Back", true, false) as Button, false, tag)
			var before := (view.get_node("Bench") as Control).get_global_rect()
			_host.submit(Choice.answer(1))
			HdNumberInput.heading = "圣玛利亚号　食物"
			HdNumberInput.status = "现有 11　最多可补 5"
			HdNumberInput.initial = 3
			_host.input_number(TextRef.ui("supply.food"), 0, 5)
			await wait_process_frames(5)
			var table := (view.get_node("Bench") as Control).get_global_rect()
			var card := _host._panel.get_global_rect()
			var top := _check_table_top(view, tag)
			assert_gte(card.position.y + 0.01, top, tag + str(card, top))
			assert_eq(table, before, tag)
			if table.intersects(card):
				assert_true(view.has_node("Shade"), tag)
			assert_true(Rect2(safe).encloses(table.merge(card)), tag + str(table, card))
			_target(_host._number, false, tag)
			var pair := BankAmountCard._buttons(_host)
			for child: Node in pair.get_children():
				if child is Button:
					_target(child as Button, true, tag)
			for child: Node in _host._list.get_node("NumberRow").get_children():
				_target(child as Control, false, tag)
			for child: Node in _host._list.get_children():
				if child is HSlider:
					_target(child as HSlider, false, tag)
			_host.cancel()
			await wait_process_frames(2)
		facility.close_facility()
	fixture.free()


func test_seven_device_ship_grid() -> void:
	var fixture := Table.new()
	for device: Array in [
		[Vector2i(2400, 1080), 3.0, 4],
		[Vector2i(3088, 1440), 3.75, 4],
		[Vector2i(1280, 720), 2.25, 3],
		[Vector2i(2560, 1600), 2.5, 7],
		[Vector2i(2048, 1536), 2.0, 9],
		[Vector2i(2184, 1968), 2.75, 8],
		[Vector2i(1920, 1080), 1.0, 8]
	]:
		var pixels: Vector2i = device[0]
		var dpi: float = device[1]
		var minimum: int = device[2]
		UiScale.mobile_layout = dpi > 1
		UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
		var safe := Rect2i(100, 0, 2988, 1320) if dpi == 3.75 else Rect2i(Vector2i.ZERO, pixels)
		if dpi == 3:
			safe.size.y = 984
		elif dpi == 2.25:
			safe.size.y = 648
		DisplayLayout.set_safe_area_source(
			func() -> Array: return [safe, pixels, UiScale.mobile_layout]
		)
		await use_size(pixels)
		UiScale.configure(dpi, 100, Vector2(pixels))
		_host.text_service.set_locale(&"zh_Hant" if dpi == 3.75 else &"zh_Hans")
		var facility := _host.facility_view
		assert_true(facility.open_facility(HdMenuLayout.art, &"harbor", 0, "里斯本", "码头", "", 124580))
		UiScale.announce()
		_host.choose(fixture._spec(false, 10))
		await wait_process_frames(5)
		var view := A3Screens.of(_host).supply_table
		var room := DisplayLayout.control_safe_rect(Vector2(pixels))
		var scroll := view.find_child("ShipScroll", true, false) as ScrollContainer
		var rows := scroll.find_child("Rows", true, false) as VBoxContainer
		var row := rows.get_child(0) as Control
		var pitch := row.size.y
		var unit := dpi if dpi > 1 else UiScale.viewport_factor
		assert_between(pitch / unit, 48.0 if minimum <= 4 else 55.8, 60.2, str(pixels))
		assert_eq(view.find_children("Flagship", "Label", true, false).size(), 1)
		for next: Control in rows.get_children():
			assert_eq(next.size.y, pitch)
			assert_not_null(next.find_child("Crest", true, false))
		assert_gte(scroll.size.y, pitch * minimum, str(pixels))
		assert_almost_eq(fmod(scroll.size.y, pitch), 0.0, 0.01)
		assert_true(
			room.encloses((view.get_node("Bench") as Control).get_global_rect()), str(pixels)
		)
		for i: int in HarborRules.KINDS.size():
			var column := (
				view.find_child("Head_" + String(HarborRules.KINDS[i]), true, false) as Control
			)
			var hit: Rect2 = UiGeometry.rects(view.cells()[i]).hit
			assert_almost_eq(column.global_position.x, hit.position.x, 1.0, str(pixels))
			assert_almost_eq(column.size.x, hit.size.x, 1.0, str(pixels))
		var bar := scroll.get_v_scroll_bar()
		if bar.visible:
			assert_almost_eq(bar.global_position.x - rows.get_global_rect().end.x, 8 * unit, 1.0)
			assert_true(UiGeometry.pair_errors(rows, bar, &"gutter").is_empty())
		assert_false(view.has_node("TableTools"))
		var header := view.find_child("Header", true, false) as Control
		assert_gte(header.global_position.y, facility.hd_bar.get_global_rect().end.y)
		assert_between(header.size.y / unit, 45.5, 48.5)
		for tool: Button in [view._tabs.tabs[0], view._tabs.tabs[1], view._quick]:
			var role := &"secondary" if tool == view._quick else &"tab"
			assert_true(header.get_global_rect().encloses(tool.get_global_rect()))
			assert_eq(UiGeometry.violations(tool, role, room), PackedStringArray(), str(pixels))
			if dpi > 1:
				assert_gte(tool.size.y, ceilf(48 * unit))
		if minimum >= 7:
			var clerk := facility.clerk.get_global_rect()
			var head := Rect2(
				clerk.position + clerk.size * Vector2(0.30, 0.06), clerk.size * Vector2(0.38, 0.33)
			)
			var bench := view.get_node("Bench") as Control
			assert_eq(UiGeometry.overlap(bench.get_global_rect(), head), 0.0)
		assert_eq(
			UiGeometry.violations(view.get_node("Back") as Button, &"back", room),
			PackedStringArray(),
			str(pixels)
		)
		# 用真实码头问句叠放调量卡，矮屏也不能切掉底表的实时报价。
		_host.submit(Choice.answer(1))
		HdNumberInput.heading = _host.label(
			TextRef.ui("harbor.cell_head", ["圣玛丽亚号", TextRef.ui("supply.food")])
		)
		HdNumberInput.status = _host.label(TextRef.ui("harbor.cell_load", [11, 30]))
		HdNumberInput.initial = 12
		_host.input_number(TextRef.ui("supply.load"), 0, 30)
		await wait_process_frames(5)
		var card := _host._panel.get_global_rect()
		assert_eq(UiGeometry.overlap(card, view._spent.get_global_rect()), 0.0, str(pixels))
		assert_eq(UiGeometry.overlap(card, view._cash.get_global_rect()), 0.0, str(pixels))
		_host.cancel()
		facility.close_facility()
	fixture.free()


func test_quick_supply_large_balance_and_detail_fit_desktop() -> void:
	UiScale.mobile_layout = false
	UiScale.touch_probe = func() -> bool: return false
	for config: Array in [
		[Vector2i(1280, 720), 1.0], [Vector2i(1280, 720), 2.0], [Vector2i(1920, 1080), 2.0]
	]:
		var pixels: Vector2i = config[0]
		var dpi: float = config[1]
		await use_size(pixels)
		UiScale.configure(dpi, 100, Vector2(pixels))
		var view := await _supply(358214)
		for days: int in [10, 15]:
			view._preset(days)
			await wait_process_frames(2)
			assert_string_contains(view._balance.text, "35")
			assert_string_contains(view._balance.text, "金币")
			assert_false(TextFit.overflows(view._balance), view._balance.text)
			assert_false(TextFit.button_overflows(view._details_button))
			assert_false(TextFit.overflows(view._space), view._space.text)
			assert_false(view._space.get_rect().intersects(view._balance.get_rect()))
		_host.cancel()
		await wait_process_frames(2)
