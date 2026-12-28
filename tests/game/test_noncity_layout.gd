# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 实际视口的触点、字高和安全区。所有判定在容器与 PanelFit 完成之后进行。
extends HdReleaseTest

const DEVICES: Array[Array] = [
	[Vector2i(2532, 1170), 3.0, Rect2i(141, 0, 2250, 1110)],
	[Vector2i(1918, 822), 2.625, Rect2i(0, 0, 1918, 822)],
	[Vector2i(2160, 1584), 2.625, Rect2i(0, 0, 2160, 1584)],
	[Vector2i(1920, 1080), 1.0, Rect2i(0, 0, 1920, 1080)],
]
var _saved: Array
var _viewport: SubViewport
var _ui: GameUi
var _safe: Rect2
var _tag: String


func before_each() -> void:
	_saved = [
		UiScale.mobile_layout,
		UiScale.touch_probe,
		UiScale.form_override,
		DisplayLayout._safe_area_source,
		HdMenuLayout.art,
		HdKeyHints.last_device,
		HdMenuLayout.anchor,
		HdMenuLayout.bottom_align,
		InfoWindow.art
	]
	await super.before_each()
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
	HdMenuLayout.art = ArtResolver.new()
	InfoWindow.art = HdMenuLayout.art
	HdMenuLayout.anchor = Rect2()
	HdMenuLayout.bottom_align = false
	_viewport = SubViewport.new()
	add_child_autofree(_viewport)
	_ui = GameUi.new()
	_viewport.add_child(_ui)
	_ui.text_service = TextService.load_from("res://content/text")
	_ui._list.sort_children.connect(HdMenuLayout.settle.bind(_ui))


func after_each() -> void:
	_ui.release_for_quit()
	UiScale.mobile_layout = _saved[0]
	UiScale.touch_probe = _saved[1]
	UiScale.form_override = _saved[2]
	var source: Callable = _saved[3]
	DisplayLayout.set_safe_area_source(source)
	HdMenuLayout.art = _saved[4]
	HdKeyHints.last_device = _saved[5]
	HdMenuLayout.anchor = _saved[6]
	HdMenuLayout.bottom_align = _saved[7]
	InfoWindow.art = _saved[8]
	await super.after_each()


func _device(index: int, percent: int) -> void:
	var config := DEVICES[index]
	var pixels: Vector2i = config[0]
	var dpi: float = config[1]
	var safe: Rect2i = config[2]
	_tag = str(pixels, " @", percent)
	UiScale.mobile_layout = dpi > 1
	HdKeyHints.last_device = &"touch" if UiScale.mobile_layout else &"keyboard"
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [safe, pixels, UiScale.mobile_layout]
	)
	_viewport.size = pixels
	UiScale.configure(dpi, percent, Vector2(pixels))
	_safe = DisplayLayout.control_safe_rect(Vector2(pixels))
	var skin := Theme.new()
	UiSkin.apply(skin, HdMenuLayout.art)
	_ui._root.theme = skin
	UiScale.announce()
	await wait_process_frames(3)


func _word(value: String) -> TextRef:
	return TextRef.ui("fleet.ship", [value])


func _ships() -> FleetPanelSpec:
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	var names: Array[String] = ["圣玛利亚号", "圣加百列号", "海燕号"]
	for i: int in names.size():
		options.append(MenuOption.make(2000 + i, _word(names[i])))
		rows.append(
			{"ship_type": [10, 5, 1][i], "crew": [128, 75, 42][i], "capacity": [200, 120, 60][i]}
		)
	var spec := FleetPanelSpec.make_panel(&"fleet.crew.ship", options, FleetPanelSpec.CREW, rows)
	spec.title = _word("水手编组")
	spec.pool = 24
	return spec


func _slots() -> SaveMenuSpec:
	var spec := SaveMenuSpec.new()
	spec.id = &"app.load"
	spec.title = TextRef.ui("save.tab_load")
	spec.cancellable = true
	for i: int in 5:
		var slot := SaveSlotStatus.new()
		slot.valid = true
		slot.info = SaveSlotInfo.new()
		slot.info.hero_id = i
		slot.info.date = GameDate.new()
		slot.info.date.year = 1526 - i
		slot.info.date.month = 11
		slot.info.date.day = 27 - i
		var hero: String = ["若昂·法雷尔", "卡特琳娜", "皮耶德", "恩斯特", "奥托"][i]
		var port: String = ["里斯本", "塞维利亚", "热那亚", "阿姆斯特丹", "伦敦"][i]
		var ref := TextRef.ui(
			"save.summary", [TextRef.ui("save.slot", [i + 1]), hero, "", "", "", port]
		)
		spec.options.append(MenuOption.make(i, ref))
		spec.slots.append(slot)
	return spec


func _discovery() -> InfoPanelSpec:
	var spec := InfoPanelSpec.new()
	spec.id = &"world.discovery_card"
	spec.discovery_id = 1
	spec.title = _word("罗塞塔石碑")
	spec.fields.append(
		{"key": &"description", "value": _word("石碑上刻着三种文字，记载着古埃及国王颁布的一道诏令。相同的文字以不同的书写方式流传下来。")}
	)
	return spec


func _hit(item: Control) -> Rect2:
	var rect := item.get_global_rect()
	var context := str(_tag, " ", item.name, " ", rect)
	assert_true(item.is_visible_in_tree() and _safe.grow(1).encloses(rect), context)
	if UiScale.mobile_layout:
		assert_gte(
			minf(rect.size.x, rect.size.y) + 0.01, ceilf(48 * UiScale.device_factor), context
		)
	return rect


func _action(button: Button) -> void:
	if not UiScale.mobile_layout:
		return
	var hit := _hit(button)
	for pair: Array in ParchmentSkin.STATES:
		var state: StringName = pair[0]
		var skin := button.get_theme_stylebox(state)
		var height := button.size.y
		if skin is HdSurface:
			height = (skin as HdSurface).face_rect(Rect2(Vector2.ZERO, button.size)).size.y
		elif skin is StyleBoxTexture:
			var texture := skin as StyleBoxTexture
			height += texture.expand_margin_top + texture.expand_margin_bottom
		else:
			fail_test(str(_tag, button.name, " 未知按钮样式：", skin))
			continue
		var visual := height * button.get_global_transform().get_scale().y
		assert_between(visual / UiScale.device_factor, 31.0, 38.5, str(_tag, button.name))
		assert_gte(hit.size.x / visual, 3.0, str(_tag, button.name))


func _font(label: Label) -> void:
	var px := label.get_theme_font_size(&"font_size") * label.get_global_transform().get_scale().y
	assert_gte(px + 0.01, 12 * UiScale.device_factor, str(_tag, " ", label.text))


func _crew() -> void:
	_ui.choose(_ships())
	await wait_process_frames(6)
	var crew := A3Screens.of(_ui).fleet_crew
	_hit(crew.cards()[0])
	await RealInput.press(self, crew.cards()[0])
	_ui.choose(FleetNumberSpec.make_number(TextRef.ui("fleet.crew.count"), 0, 152, 128))
	await wait_process_frames(6)
	var hits: Array[Rect2] = [_hit(crew._slider), _hit(crew.shell.done_button()), _hit(crew._field)]
	for step: Button in crew._steps:
		var rect := _hit(step)
		for previous: Rect2 in hits:
			assert_false(previous.intersects(rect), str(_tag, previous, rect))
		hits.append(rect)
	assert_false(hits[0].intersects(hits[1]), _tag)
	_font(crew._count)
	_font(crew._pool_label)
	assert_eq(
		UiGeometry.violations(crew.shell.done_button(), &"primary", _safe),
		PackedStringArray(),
		_tag
	)
	_ui.cancel()
	await wait_process_frames(2)


func _save() -> void:
	_ui.choose(_slots())
	await wait_process_frames(6)
	var top := _ui._slot_list._all_buttons[0]
	var row := _hit(top)
	_action(_ui._facility_back)
	var cells: Array[Rect2] = []
	for label: Label in top.get_node(^"HdRow").find_children("*", "Label", false, false):
		_font(label)
		var rect := label.get_global_rect()
		assert_true(row.grow(1).encloses(rect), str(_tag, row, rect))
		for previous: Rect2 in cells:
			assert_false(previous.grow(-1).intersects(rect), str(_tag, previous, rect))
		cells.append(rect)
	assert_eq(cells.size(), 4)
	_ui.cancel()
	await wait_process_frames(2)


func test_safe_areas_and_size_floors() -> void:
	for index: int in DEVICES.size():
		for percent: int in [80, 100, 150]:
			await _device(index, percent)
			assert_gte(SeaChartLabels.pixels(0.25), UiScale.font_size(0))
			await _crew()
			await _save()
			_ui.choose(_discovery())
			await wait_process_frames(6)
			var card := _ui.sea_landing.card
			var rect := card.get_global_rect()
			assert_true(
				card.is_visible_in_tree() and _safe.grow(-8).encloses(rect), str(_tag, _safe, rect)
			)
			_font(card.body)
			assert_false(card.picture.get_global_rect().intersects(card.body.get_global_rect()))
			_ui.cancel()
			await wait_process_frames(2)


func test_gambling_plaque_clears_header_and_gear() -> void:
	for index: int in DEVICES.size():
		for percent: int in [100, 150]:
			await _device(index, percent)
			var view := _ui.facility_view
			assert_true(view.open_facility(HdMenuLayout.art, &"pub", 0, "里斯本", "酒馆", "1522", 1000))
			var table := view.gamble
			table.labeler = _ui.label
			table.observe(TextRef.ui("pub.blackjack.first", [3]))
			table.observe(TextRef.ui("pub.blackjack.player", [[3, 9], 14, 120]))
			await wait_process_frames(4)
			var box := table.plaque_rect()
			assert_true(box.has_area() and _safe.encloses(box), _tag)
			assert_gt(box.position.y, _safe.position.y + PreferenceGear.bottom(), _tag)
			assert_gt(box.position.y, view.hd_bar.get_global_rect().end.y, _tag)
			var k := table._k()
			var label := _ui.label(TextRef.ui("pub.table.stake"))
			var value := _ui.label(DisplayFormat.purse(table.stake))
			var used := 0.0
			for part: String in [label, value]:
				var bold := part == value
				var px := TextFit.readable(
					GambleTable.PLAQUE_VALUE_SIZE if bold else GambleTable.PLAQUE_LABEL_SIZE, k
				)
				used += (
					UiSkinHd.font(bold).get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
				)
			assert_gte(GambleTable.PLAQUE_PAD.x, ParchmentSkin.PAD.x)
			assert_gte(GambleTable.CHIP_SPACE, 2 * GambleTable.CHIP_RADIUS + 12)
			assert_gte(
				box.size.x - (2 * GambleTable.PLAQUE_PAD.x + GambleTable.CHIP_SPACE) * k,
				used + 12 * k,
				_tag
			)
			table.end()
			view.close_facility()
			await wait_process_frames(2)


func test_chart_places_name_outside_cursor() -> void:
	var frame := Rect2(140, 60, 100, 90)
	var labels := SeaChartView.place_labels(
		[Vector2(130, 100)],
		[Vector2(64, 32)],
		Vector2(25, 20),
		Rect2(0, 0, 512, 288),
		12,
		22,
		6,
		[frame]
	)
	assert_true(labels[0].has_area())
	assert_false(frame.intersects(labels[0]))


func test_mobile_dossier_and_stake_actions() -> void:
	for index: int in [0, 1, 2]:
		await _device(index, 100)
		var person := InfoPanelSpec.new()
		person.id = InfoDossierView.PERSON
		person.person = Person.new()
		person.title = _word("若昂")
		_ui.choose(person)
		await wait_process_frames(5)
		_action(_ui.info_dossier._board.get_node(^"Back") as Button)
		_ui.cancel()
		await wait_process_frames(2)
		var view := _ui.facility_view
		assert_true(view.open_facility(HdMenuLayout.art, &"pub", 0, "里斯本", "酒馆", "1522", 1000))
		view.gamble.observe(TextRef.ui("pub.blackjack.first", [3]))
		_ui.input_number(TextRef.ui("pub.bet"), 10, 1000)
		await wait_process_frames(6)
		var row := BankAmountCard._buttons(_ui)
		assert_not_null(row)
		for button: Button in row.get_children():
			_hit(button)
			var role := &"primary" if button.get_meta(&"primary_action", false) else &"secondary"
			if button.size.x < 2.6 * button.size.y:
				role = &"compact"
			assert_eq(UiGeometry.violations(button, role, _safe), PackedStringArray(), _tag)
		var controls := _ui._list.get_node(^"NumberRow")
		for item: Node in controls.get_children():
			if item is Button:
				var button := item as Button
				_hit(button)
				assert_eq(
					UiGeometry.violations(button, &"square", _safe), PackedStringArray(), _tag
				)
		_ui.cancel()
		view.gamble.end()
		view.close_facility()
		await wait_process_frames(3)
