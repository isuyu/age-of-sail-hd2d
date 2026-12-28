# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 船厂、设施子菜单与生涯卡。安全区以物理像素计，翻页触点、父列和返回都计入外框。
extends HdReleaseTest

var _saved: Array
var _host: GameUi
var _safe: Rect2
var _answers: Array[Choice] = []


func before_each() -> void:
	_saved = [UiScale.touch_probe, UiScale.mobile_layout, UiScale.form_override, HdMenuLayout.art]
	await super.before_each()
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return true
	HdMenuLayout.art = ArtResolver.new()
	_host = GameUi.new()
	add_child_autofree(_host)
	_host.text_service = TextService.load_from("res://content/text")
	_host.reference_resolver = ModernUiRefs.resolve.bind(null, null)
	_host.answered.connect(func(answer: Choice) -> void: _answers.append(answer))
	_answers.clear()


func after_each() -> void:
	if _host.active:
		_host.release_for_quit()
	DisplayLayout.reset_safe_area_source()
	UiScale.touch_probe = _saved[0]
	UiScale.mobile_layout = _saved[1]
	UiScale.form_override = _saved[2]
	HdMenuLayout.art = _saved[3]
	await super.after_each()


func _screen(pixels: Vector2i, device: float, safe: Rect2i, percent: int) -> void:
	DisplayLayout.set_safe_area_source(func() -> Array: return [safe, pixels, true])
	await use_size(pixels)
	UiScale.configure(device, percent, Vector2(pixels))
	UiScale.announce()
	await wait_process_frames(2)
	_safe = DisplayLayout.control_safe_rect(Vector2(pixels))


func _bounds(group: Rect2) -> void:
	var edge: Vector2 = Vector2(0.075, 0.07) if UiScale.is_tablet() else Vector2(0.05, 0.05)
	var pad: Vector2 = edge * _safe.size - Vector2.ONE
	assert_true(
		Rect2(_safe.position + pad, _safe.size - pad * 2).encloses(group), str(_safe, " ", group)
	)


func _hit(node: Control) -> Rect2:
	var rect: Rect2 = node.get_global_rect()
	assert_true(node.is_visible_in_tree(), str(node.name))
	assert_gte(
		minf(rect.size.x, rect.size.y), ceilf(44 * UiScale.device_factor) - 0.1, str(node.name)
	)
	assert_true(_safe.grow(1).encloses(rect))
	return rect


func _options(count: int) -> Array[MenuOption]:
	var rows: Array[MenuOption] = []
	for i: int in count:
		rows.append(MenuOption.make(i, TextRef.ui("fleet.ship", ["圣玛丽亚孔塞桑"])))
	return rows


func _facility_list(kind: StringName, spec: PickListSpec) -> void:
	var f: FacilityView = _host.facility_view
	assert_true(f.open_facility(HdMenuLayout.art, kind, 0, "里斯本", "造船厂", "1522", 1000))
	_host.choose(MenuSpec.make(StringName("facility." + String(kind)), _options(6)))
	await wait_process_frames(6)
	_host.submit(Choice.answer(1))
	await wait_process_frames(2)
	f.show_line("请您选择。", _host.get_ui_theme(), ParchmentSkin.INK)
	_host.choose(spec)
	await wait_process_frames(6)
	var view: HdPickList = A3Screens.of(_host).pick_list
	var list: Rect2 = view._panel.get_global_rect()
	var group := list
	assert_false(f.has_node(HdNumberGhost.NAME))
	assert_false(view._scroll.has_node(^"Rivets"))
	assert_eq(view._scroll.vertical_scroll_mode, ScrollContainer.SCROLL_MODE_AUTO)
	if UiScale.is_compact():
		assert_eq(UiGeometry.violations(view._back, &"square", _safe), PackedStringArray())
		assert_true(list.encloses(_hit(view._back)))
		assert_true(await click_control(view.rows()[view.current()]))
		await wait_process_frames(4)
		var detail := view.stack.top()
		assert_eq(view.stack.depth(), 2)
		assert_eq(view.action_buttons().size(), maxi(1, spec.actions.size()))
		for button: Button in view.action_buttons():
			assert_true(detail.get_global_rect().grow(1).encloses(_hit(button)))
		assert_true(await click_control(detail.close_button))
		await wait_process_frames(3)
		assert_eq(view.stack.depth(), 1)
	else:
		var card := view.card().get_global_rect()
		assert_false(list.intersects(card))
		group = list.merge(card)
		assert_eq(UiGeometry.violations(view._back, &"back", _safe), PackedStringArray())
		assert_lte(_hit(view._back).end.y, group.position.y)
		assert_eq(view.action_buttons().size(), spec.actions.size())
		for button: Button in view.action_buttons():
			assert_true(card.grow(1).encloses(_hit(button)))
	for index: int in [0, spec.options.size() - 1]:
		view._focus_row(index)
		await wait_process_frames(4)
		var row: Rect2 = _hit(view.rows()[index])
		assert_true(view._scroll.get_global_rect().grow(1).encloses(row), str(row))
		assert_false(view._frame_scroll.up.visible or view._frame_scroll.down.visible)
	var bar := view._scroll.get_v_scroll_bar()
	if bar.visible:
		assert_eq(UiGeometry.pair_errors(view._list, bar, &"gutter"), PackedStringArray())
	assert_true(_safe.grow(1).encloses(group))
	var bust := f.clerk.get_global_rect()
	var head := Rect2(
		bust.position + bust.size * Vector2(0.14, 0.03), bust.size * Vector2(0.68, 0.48)
	)
	assert_eq(UiGeometry.overlap(group, head), 0.0)
	var context: String = str(spec.id, " ", _safe, " ", UiScale.user_factor, " ", group)
	assert_false(group.intersects(f.hd_bar.get_global_rect()), context)
	assert_eq(f.dialogue.modulate.a, 0.0, context)
	var clicked: bool = await click_control(view._back)
	assert_true(clicked)
	assert_true(_answers[-1].cancelled)
	f.close_facility()


func _ships(count: int = 10) -> PickListSpec:
	var spec := PickListSpec.make_pick(&"shipyard.repair.ship", _options(count), &"ship")
	for i: int in count:
		spec.rows.append(
			{
				"ship_type": 1,
				"crew": 30,
				"cargo_capacity": 145,
				"used_space": 100,
				"bar": Vector2i(68, 100),
				"value": "1,200"
			}
		)
	spec.options[1].enabled = false
	return spec


func _figureheads() -> PickListSpec:
	var options: Array[MenuOption] = []
	for i: int in range(1, 11):
		options.append(MenuOption.make(i, TextRef.ui("shipyard.figurehead", [i])))
	return ShipyardRemodelFlow._figurehead_list(options, 2)


func _people() -> PickListSpec:
	var spec := PickListSpec.make_pick(&"pub.person", _options(6), &"person")
	for i: int in 6:
		var person := Person.new()
		person.portrait_selector = i
		spec.rows.append(
			{
				"person": person,
				"title": TextRef.ui("fleet.ship", ["阿方索·德·阿尔布克尔克"]),
				"tags":
				[
					TextRef.ui("fleet.ship", ["葡萄牙"]),
					TextRef.ui("hero_select.age_value", [30]),
					TextRef.ui("lodge.card.nav_level", [25])
				]
			}
		)
	for i: int in 3:
		spec.actions.append(MenuOption.make(i, TextRef.ui("pub.person_action", [i])))
	return spec


func _offers() -> TaskOfferMenuSpec:
	var options: Array[MenuOption] = []
	var offers: Array[TaskOffer] = []
	for i: int in 5:
		var offer := TaskOffer.new()
		offer.row = i
		offer.mode = i + 1
		offers.append(offer)
		options.append(MenuOption.make(i, TaskEntryFlow.offer_label(offer)))
	return TaskOfferMenuSpec.of(options, offers)


func test_standalone_back_rescales_in_place() -> void:
	var pixels := Vector2i(3040, 1904)
	await _screen(pixels, 2.75, Rect2i(0, 0, 3040, 1904), 80)
	_host.choose(_ships(3))
	await wait_process_frames(6)
	var view: HdPickList = A3Screens.of(_host).pick_list
	var back: Button = view._back
	view._focus_row(2)
	for percent: int in [80, 150, 100, 80]:
		UiScale.configure(2.75, percent, Vector2(pixels))
		UiScale.announce()
		await wait_process_frames(5)
		_host._refresh_whole_rows()
		await wait_process_frames(2)
		assert_same(view._back, back)
		assert_eq(UiGeometry.violations(back, &"back", _safe), PackedStringArray())
		assert_eq(view.current(), 2)
		assert_eq(back.alignment, HORIZONTAL_ALIGNMENT_CENTER)
		assert_eq(back.get_theme_font_size(&"font_size"), ParchmentSkin.type_px(15))
		assert_lte(_hit(back).end.y, view._panel.global_position.y)
	var clicked: bool = await click_control(back)
	assert_true(clicked)
	assert_eq(_answers.size(), 1)
	assert_true(_answers[0].cancelled)


func _choice(kind: StringName, count: int, facility: StringName = &"") -> void:
	var f: FacilityView = _host.facility_view
	if not facility.is_empty():
		assert_true(f.open_facility(HdMenuLayout.art, facility, 0, "里斯本", "设施", "1522", 1000))
	var menu := MenuSpec.make(kind, _options(count))
	if kind == &"lodge.rest_until":
		menu = LodgeRestUntilFlow._menu(31)
	_host.choose(menu)
	await wait_process_frames(6)
	var view: HdChoiceView = A3Screens.of(_host).choice
	if kind == &"lodge.rest_until":
		assert_true(view.rows().is_empty())
		assert_true(view.covers_dialogue() and view.hides_dialogue())
		for button: Button in [view.wheel.back, view.wheel.confirm]:
			assert_true(view._panel.get_global_rect().encloses(_hit(button)))
	for device: StringName in [&"touch", &"controller", &"touch"]:
		view._hints.set_device(device)
		await wait_process_frames(4)
		var group: Rect2 = view._panel.get_global_rect()
		if view._scroll == null:
			for row: Button in view.rows():
				assert_true(group.encloses(_hit(row)))
		elif device == &"touch":
			assert_gte(view._scroll.scroll.size.y, 2 * view.rows()[0].size.y, str(kind, _safe))
		assert_true(group.encloses(_hit(view.back_button())))
		for arrow: Control in [view._scroll.up, view._scroll.down] if view._scroll != null else []:
			if arrow.visible:
				group = group.merge(_hit(arrow))
				assert_false(
					arrow.get_global_rect().intersects(view.back_button().get_global_rect())
				)
		if kind in HdChoiceRows.FLAGS:
			assert_true(_safe.encloses(group))
		elif kind == &"app.sea_options":
			assert_true(_safe.encloses(group))
			assert_lte(group.size.y, UiScale.decision_height(_safe.size.y, _safe.size.y) + 1.0)
			assert_eq(
				UiGeometry.violations(view.back_button(), &"square", _safe), PackedStringArray()
			)
		else:
			_bounds(group)
		if f.visible:
			assert_false(group.intersects(f.hd_bar.get_global_rect()), str(kind, group))
			if kind == &"lodge.rest_until" or kind in HdChoiceRows.FLAGS:
				assert_eq(f.dialogue.modulate.a, 0.0)
			else:
				assert_false(group.intersects(f.dialogue.get_global_rect()), str(kind, group))
		elif device == &"touch":
			assert_almost_eq(group.get_center().y, _safe.get_center().y, 1.1)
		if device == &"controller" and view._hints.visible:
			assert_false(group.intersects(view._hints.get_global_rect()))
		if view._scroll == null:
			continue
		view._scroll.reveal(view.rows()[-1])
		await wait_process_frames(2)
		assert_true(view._scroll.scroll.get_global_rect().grow(1).encloses(_hit(view.rows()[-1])))
	_host.cancel()
	f.close_facility()
	await wait_process_frames(2)


func _career(defeat: bool) -> void:
	var builder := EndingCareerCard.new()
	var rows: Array[Dictionary] = []
	for i: int in 6:
		rows.append(
			{
				"key": str(i),
				"label": TextRef.ui("fleet.ship", ["发现的历史遗迹与珍奇物品"]),
				"value": TextRef.ui("fleet.ship", ["1,234,567,890"])
			}
		)
	var card: Dictionary = {
		"hero": 0,
		"name": "若昂・法雷尔・德・阿尔梅达",
		"rank": "葡萄牙王国公爵兼印度总督",
		"date": TextRef.ui("fleet.ship", ["长日期与地名".repeat(8)]),
		"rows": rows
	}
	if defeat:
		card.merge({"load_slot": "test", "reason": "旗舰沉没", "summary": "最近的存档　1522年5月18日　里斯本"})
	var size: Vector2 = get_viewport().get_visible_rect().size
	var k: float = minf(size.x / 1920.0, size.y / 1080.0)
	var ending: String = "" if defeat else "长文本与换行".repeat(14)
	var panel := builder.build(HdMenuLayout.art, _host.label, card, ending, k)
	add_child(panel)
	builder.place(size, k)
	await wait_process_frames(8)
	var rect := panel.get_global_rect()
	_bounds(rect)
	assert_almost_eq(rect.get_center(), _safe.get_center(), Vector2.ONE)
	assert_gte(rect.end.y - _hit(builder.back).end.y, 20 * k)
	if defeat:
		assert_false(_hit(builder.load_latest).intersects(builder.back.get_global_rect()))
	for item: Node in panel.find_children("*", "Label", true, false):
		var label: Label = item as Label
		assert_true(rect.encloses(label.get_global_rect()), str(label.name))
	panel.queue_free()
	await wait_process_frames(2)


func _check(pixels: Vector2i, device: float, area: Rect2i) -> void:
	for percent: int in [80, 100, 125, 150]:
		await _screen(pixels, device, area, percent)
		await _facility_list(&"shipyard", _ships())
		await _facility_list(&"shipyard", _figureheads())
		await _facility_list(&"pub", _people())
		await _facility_list(&"guild", _offers())
		await _choice(&"guild.country", 6, &"guild")
		await _choice(&"lodge.rest_until", 24, &"lodge")
		await _choice(&"app.sea_options", 4)
		await _career(false)
		await _career(true)


func test_y700() -> void:
	await _check(Vector2i(3040, 1904), 2.75, Rect2i(0, 0, 3040, 1904))


func test_ipad() -> void:
	await _check(Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496))


func test_small_phone() -> void:
	await _check(Vector2i(1280, 720), 2.25, Rect2i(0, 0, 1280, 648))


func test_wide_phone() -> void:
	await _check(Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1320))


func test_iphone() -> void:
	await _check(Vector2i(2868, 1320), 3.0, Rect2i(126, 0, 2616, 1257))


func test_gift_and_wake_time_without_number_pad() -> void:
	await _screen(Vector2i(2400, 1080), 3.0, Rect2i(100, 0, 2200, 1020), 100)
	var session := GameSession.new(
		GameData.load_from(SyntheticData.write_package()),
		GameInteraction.new(_host, null),
		EventBus.new()
	)
	assert_true(session.reset_title())
	var ctx := session.ctx
	ctx.state.inventories[0].food = 120
	var landing := LandingFlow.new(ctx, ctx.services.world as WorldService, 0, 1)
	landing.gift()
	await wait_process_frames(5)
	var view: HdChoiceView = A3Screens.of(_host).choice
	assert_eq(view.rows().size(), 4)
	for button: Button in view.rows():
		view._scroll.scroll.ensure_control_visible(button)
		await wait_process_frames(2)
		assert_gte(_hit(button).size.y, 144.0)
		assert_true(
			view._scroll.scroll.get_global_rect().grow(1).encloses(button.get_global_rect())
		)
		assert_false(TextFit.overflows((button as HdListRow)._name))
		assert_eq(button.disabled, button.get_index() >= 2)
	await RealInput.press(self, view.back_button())
	assert_eq(ctx.state.inventories[0].food, 120)
	var facility := _host.facility_view
	assert_true(facility.open_facility(HdMenuLayout.art, &"lodge", 0, "里斯本", "旅馆", "", 100))
	ctx.state.calendar.tick = 31
	LodgeRestUntilFlow.run(ctx, 0)
	await wait_process_frames(5)
	var center := view.wheel.drum.get_global_rect().get_center()
	for delta: int in [-2, -2, -2, -2, -1]:
		await click(center + Vector2.DOWN * view.wheel.pitch * delta)
	assert_true(view._panel.is_visible_in_tree())
	assert_false(_host._panel.visible)
	assert_eq(facility.dialogue.modulate.a, 0.0)
	assert_eq(view.wheel.confirm.text, "开始小憩")
	assert_eq(view.wheel.preview.text, "次日 02:00 醒来 · 共 15 小时 40 分钟")
	assert_null(get_tree().get_first_node_in_group(&"touch_number_pad"))
	await RealInput.press(self, view.wheel.confirm)
	assert_eq(_answers[-1].value, 2)
	assert_eq(facility.dialogue.modulate.a, 1.0)


func _check_frame(button: Button, low: float, high: float) -> void:
	for pair: Array in ParchmentSkin.STATES:
		var key: StringName = pair[0]
		var style := button.get_theme_stylebox(key) as StyleBoxTexture
		var height := button.size.y + style.expand_margin_top + style.expand_margin_bottom
		assert_between(button.size.x / height, low, high, str(button.name, key))


func test_teaching_picker_status_action_and_back_hit_targets() -> void:
	for config: Array in [
		[Vector2i(2400, 1080), 3.0, Rect2i(100, 0, 2200, 1020)],
		[Vector2i(3040, 1904), 2.75, Rect2i(0, 0, 3040, 1904)],
		[Vector2i(1280, 720), 2.25, Rect2i(0, 0, 1280, 648)],
	]:
		var pixels: Vector2i = config[0]
		var density: float = config[1]
		var safe: Rect2i = config[2]
		await _screen(pixels, density, safe, 100)
		var view := _host.facility_view
		assert_true(view.open_facility(HdMenuLayout.art, &"scholar", 0, "威尼斯", "学者", "1522", 50000))
		var spec := _people()
		spec.id = HdPickList.TEACHING
		spec.actions = [MenuOption.make(0, TextRef.ui("world.teaching.learn", ["地图制作"]))]
		for index: int in spec.options.size():
			spec.options[index].enabled = index != 0
			spec.rows[index]["sub"] = TextRef.ui(
				"world.teaching.known" if index == 0 else "world.teaching.ready"
			)
		_host.choose(spec)
		await wait_process_frames(6)
		var pick := A3Screens.of(_host).pick_list
		assert_eq(pick.current(), 1)
		if UiScale.is_compact():
			assert_true(await click_control(pick.rows()[1]))
			await wait_process_frames(4)
			assert_eq(pick.stack.depth(), 2)
			assert_eq(UiGeometry.violations(pick._back, &"square", _safe), PackedStringArray())
		else:
			assert_false(pick.card().get_global_rect().intersects(pick._panel.get_global_rect()))
			assert_eq(UiGeometry.violations(pick._back, &"back", _safe), PackedStringArray())
			assert_gte(_hit(pick._back).size.y, ceilf(48 * UiScale.device_factor))
		var action := pick.action_buttons()[0]
		for control: Control in [pick.rows()[1], action]:
			assert_gte(_hit(control).size.y, ceilf(48 * UiScale.device_factor))
		assert_false(TextFit.button_overflows(action))
		assert_eq(UiGeometry.violations(action, &"popup", _safe), PackedStringArray())
		var sub := pick.rows()[1].find_child("Sub", true, false) as Label
		assert_eq(sub.get_theme_color(&"font_color"), ParchmentSkin.INK)
		assert_eq(view.dialogue.modulate.a, 0.0)
		assert_true(await click_control(action))
		assert_eq(view.dialogue.modulate.a, 1.0)
		assert_eq(_answers[-1].value, 1)
		var question := TextRef.ui("world.teaching.pay", ["巴尔伯", "地图制作"])
		var card := ConfirmCardSpec.make_price(question, 45000, 50000)
		card.context["hide_dialogue"] = true
		_host.choose(card)
		await wait_process_frames(5)
		for button: Button in [_host.confirm_card._yes, _host.confirm_card._no]:
			assert_gte(_hit(button).size.y, ceilf(48 * UiScale.device_factor))
			_check_frame(button, 2.8, 3.2)
		assert_eq(view.dialogue.modulate.a, 0.0)
		await RealInput.press(self, _host.confirm_card._yes)
		assert_eq(_answers[-1].value, 1)
		assert_eq(view.dialogue.modulate.a, 1.0)
