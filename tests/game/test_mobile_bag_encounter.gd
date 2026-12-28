# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 随身物品、海上遭遇在真实港内和海上 HUD 下的移动版式与交互。
extends HdReleaseTest

var _saved: Array
var _host: GameUi
var _hud: GameHud
var _answers: Array[Choice] = []
var _safe: Rect2
var _box: GameTextBox


func before_each() -> void:
	await super.before_each()
	_saved = [
		UiScale.touch_probe,
		UiScale.mobile_layout,
		UiScale.form_override,
		HdMenuLayout.art,
		HdMenuLayout.anchor,
		HdMenuLayout.bottom_align,
		HdKeyHints.last_device,
		HdMenuLayout.hide_back
	]
	UiScale.touch_probe = func() -> bool: return true
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	HdMenuLayout.art = ArtResolver.new()
	HdMenuLayout.anchor = Rect2(1200, 128, 360, 800)
	HdMenuLayout.bottom_align = true
	HdKeyHints.last_device = &"touch"
	_host = GameUi.new()
	add_child_autofree(_host)
	_host.text_service = TextService.load_from("res://content/text")
	_host.text_service.add_pack_texts(
		{
			"zh_Hans":
			{
				"test:scope": "望远镜",
				"test:kind": "航海仪器",
				"test:blocked": "这件物品不能佩戴。",
				"dos-zh:MENU.DAT:byte:0000051B": "佩  戴",
				"dos-zh:MENU.DAT:byte:00000522": "使  用",
				"dos-zh:MENU.DAT:byte:00000884": "交  战",
				"dos-zh:MENU.DAT:byte:0000088B": "撤  离",
				"dos-zh:MENU.DAT:byte:00000892": "投  降",
				String(CombatText.message(820).id): "船长！情况有点不妙呀！"
			}
		}
	)
	_hud = GameHud.new()
	add_child_autofree(_hud)
	_hud.set_skin(Theme.new(), HdMenuLayout.art)
	_hud.city_menu.busy = func() -> bool: return _host.active
	_hud.city_menu.covered = func() -> bool: return CityMenu.screen_open(_host)
	_hud.set_status("里斯本", ["1522年5月17日 08:00", "1000 金币"])
	_hud.set_goal(_host.label, TextRef.ui("archive.total", [130]))
	_box = GameTextBox.new()
	add_child_autofree(_box)
	_box.at_sea = func() -> bool: return true
	_box.reserved_rects = _hud.occupied_rects
	_box.speed = 0
	_host.sea_encounter.box = func() -> Rect2: return _box.panel_rect() if _box.active else Rect2()
	_hud.set_sea_status(["1522年5月17日", "金币 1,000", "水 127"], "晴")


func after_each() -> void:
	if _host.active:
		_host.release_for_quit()
	DisplayLayout.reset_safe_area_source()
	UiScale.touch_probe = _saved[0]
	UiScale.mobile_layout = _saved[1]
	UiScale.form_override = _saved[2]
	HdMenuLayout.art = _saved[3]
	HdMenuLayout.anchor = _saved[4]
	HdMenuLayout.bottom_align = _saved[5]
	HdKeyHints.last_device = _saved[6]
	HdMenuLayout.hide_back = _saved[7]
	await super.after_each()


func _ask(spec: MenuSpec) -> void:
	_answers.clear()
	var ask: Callable = func() -> void: _answers.append(await _host.choose(spec))
	ask.call()
	await wait_process_frames(4)


func _pick(count: int) -> ItemMenuSpec:
	var spec: ItemMenuSpec = ItemMenuSpec.new()
	spec.id = &"item.pick"
	spec.title = TextRef.ui("item.inventory")
	spec.empty_text = TextRef.ui("item.none")
	spec.initial_focus = 0
	for i: int in count:
		var label: TextRef = TextRef.of(&"test:scope")
		spec.options.append(MenuOption.make(i, label))
		spec.cells.append([label, TextRef.of(&"test:kind")])
		spec.row_metadata.append(
			{
				"item_id": 24 + i,
				"slot": i,
				"desc_key": "item.desc.original:item:24",
				"image_selector": 0
			}
		)
	return spec


func _action() -> ItemMenuSpec:
	var spec: ItemMenuSpec = ItemMenuSpec.new()
	spec.id = &"item.action"
	spec.title = TextRef.of(&"test:scope")
	var blocked: MenuOption = MenuOption.make(0, TextRef.of(&"dos-zh:MENU.DAT:byte:0000051B"))
	blocked.enabled = false
	blocked.hint.assign([TextRef.of(&"test:blocked")])
	spec.options = [blocked, MenuOption.make(1, TextRef.of(&"dos-zh:MENU.DAT:byte:00000522"))]
	spec.fields = [
		{"label": TextRef.ui("item.description"), "value": TextRef.ui("item.desc.original:item:24")}
	]
	return spec


func _bounds(group: Rect2) -> void:
	var margin: Vector2 = (
		_safe.size * (Vector2(0.05, 0.07) if UiScale.is_compact() else Vector2(0.08, 0.08))
	)
	var area: Rect2 = Rect2(_safe.position + margin, _safe.size - 2 * margin)
	var msg: String = "%s %s %s 边界 %s" % [screen, UiScale.user_factor, group, area]
	assert_true(area.grow(1).encloses(group), msg)
	if UiScale.is_tablet():
		assert_lte(group.get_area(), _safe.get_area() * 0.65, msg)
	for used: Rect2 in GameHud.reserved_rects(true):
		assert_false(group.intersects(used), msg + " HUD " + str(used))
	var gear: Rect2 = Rect2(
		_safe.end.x - PreferenceGear.slot_width(),
		_safe.position.y,
		PreferenceGear.slot_width(),
		PreferenceGear.bottom()
	)
	assert_false(group.intersects(gear), msg)


func _hit(control: Control, rect: Rect2) -> void:
	var hit: Rect2 = control.get_global_rect()
	var msg: String = "%s %s %s %s 在 %s" % [screen, UiScale.user_factor, control.name, hit, rect]
	assert_gte(minf(hit.size.x, hit.size.y), UiScale.target(), msg)
	assert_true(rect.grow(1).encloses(hit), msg)


func _bag_layout(bag: ItemBagView) -> void:
	var paper: Rect2 = bag._panel.get_global_rect()
	var title: Control = bag._panel.get_node(^"Title")
	_bounds(paper.merge(title.get_global_rect()))
	for button: Button in bag._buttons.get_children():
		_hit(button, paper)
		assert_false(TextFit.button_overflows(button))
	if bag._cards.is_empty():
		return
	var clip: Rect2 = bag._clip.get_global_rect()
	_hit(bag._cards[0], clip)
	assert_false(clip.intersects(bag._buttons.get_global_rect()))
	assert_false(bag._body.text.is_empty())
	var desc: ScrollContainer = bag._body.get_parent()
	assert_gte(desc.size.y, float(bag._body.get_line_height()), str(screen))
	assert_false(desc.get_global_rect().intersects(bag._buttons.get_global_rect()))
	if bag._clip.get_v_scroll_bar().visible:
		assert_false(bag._clip.has_node(^"Rivets"))
		assert_gt(bag._clip.get_v_scroll_bar().size.x, 0.0)


func _swipe(start: Vector2) -> void:
	var finger: InputEventScreenTouch = InputEventScreenTouch.new()
	finger.position = start
	finger.pressed = true
	get_viewport().push_input(finger, true)
	var mouse: InputEventMouseButton = InputEventMouseButton.new()
	mouse.device = InputEvent.DEVICE_ID_EMULATION
	mouse.position = start
	mouse.global_position = start
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	get_viewport().push_input(mouse, true)
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.position = start - Vector2(0, 40 * UiScale.device_factor)
	get_viewport().push_input(drag, true)
	finger.pressed = false
	finger.position = drag.position
	get_viewport().push_input(finger, true)
	mouse.pressed = false
	mouse.position = drag.position
	get_viewport().push_input(mouse, true)
	await wait_process_frames(2)


func _bag() -> void:
	_hud.set_phase(GameFlow.Phase.PORT)
	_hud.city_menu.open = true
	_hud.set_phase(GameFlow.Phase.PORT)
	await wait_process_frames(2)
	var bag: ItemBagView = _host.item_bag
	await _ask(_pick(2))
	_bag_layout(bag)
	assert_false(bag._clip.get_v_scroll_bar().visible)
	assert_false(_hud.command_panel.visible)
	bag._cards[1].grab_focus()
	await RealInput.press(self, bag.find_child("Select", true, false) as Button)
	assert_eq(_answers.size(), 1)
	assert_eq(_answers[0].value, 1)
	await _ask(_action())
	_bag_layout(bag)
	var reason: Label = bag.find_child("DisabledReason", true, false)
	assert_true(reason.is_visible_in_tree())
	assert_false(reason.get_global_rect().intersects(bag._buttons.get_global_rect()))
	assert_true((bag.find_child("Action_0", true, false) as Button).disabled)
	await click_control(bag.find_child("Back", true, false) as Button)
	assert_true(_answers[0].cancelled)
	assert_true(_hud.command_panel.visible)
	await _ask(_pick(25))
	_bag_layout(bag)
	assert_true(bag._clip.get_v_scroll_bar().visible)
	await _swipe(bag._cards[0].get_global_rect().get_center())
	assert_gt(bag._clip.scroll_vertical, 0)
	assert_true(_answers.is_empty())
	bag._move(0)
	await wait_process_frames(2)
	assert_eq(bag._clip.scroll_vertical, 0)
	await click_control(bag.find_child("Back", true, false) as Button)
	assert_true(_answers[0].cancelled)
	assert_eq(_hud.overlay_title, "")


func _fleet() -> Dictionary:
	var ships: Array[Dictionary] = []
	for i: int in 7:
		ships.append({"type_id": 1, "name": "大型多桅横帆船"})
	return {"name": "西蒙・斯卡隆", "flag": "portugal", "nation": "葡萄牙", "kind": "商船队", "ships": ships}


func _encounter() -> MenuSpec:
	var menu: MenuSpec = MenuSpec.new()
	menu.id = &"combat.encounter"
	menu.title = CombatText.message(820)
	for offset: int in [0x884, 0x88b, 0x892]:
		menu.options.append(
			MenuOption.make(
				menu.options.size(), TextRef.of(StringName("dos-zh:MENU.DAT:byte:%08X" % offset))
			)
		)
	return menu


func _sea() -> void:
	_hud.set_phase(GameFlow.Phase.SEA)
	await wait_process_frames(2)
	var view: SeaEncounterView = _host.sea_encounter
	var summary: Dictionary = _fleet()
	view.open_card(summary, &"column", _host.label)
	var menu: MenuSpec = _encounter()
	await _ask(menu)
	var paper: Rect2 = view.card.get_global_rect()
	var row: Rect2 = view._row.get_global_rect()
	var title: Rect2 = view.card.title.get_global_rect()
	var prompt: Rect2 = view.prompt.get_global_rect()
	_bounds(paper.merge(title).merge(row).merge(prompt))
	assert_almost_eq(title.get_center().x, paper.get_center().x, 1.0)
	assert_almost_eq(row.size.x, paper.size.x, 1.0)
	assert_gt(prompt.position.y, paper.end.y)
	assert_gt(row.position.y, prompt.end.y)
	assert_false(TextFit.overflows(view.prompt))
	for cell: Control in view.card.ships.get_children():
		assert_true(paper.grow(1).encloses(cell.get_global_rect()))
		var label: Label = cell.get_child(1)
		assert_gte(label.get_theme_font_size(&"font_size"), ceili(12 * UiScale.device_factor))
		assert_eq(label.get_visible_line_count(), label.get_line_count())
	for button: Button in view.buttons:
		_hit(button, row)
		for part: String in ["Title", "Note"]:
			var line: Label = button.get_node(part)
			assert_true(
				button.get_global_rect().grow(1).encloses(line.get_global_rect()),
				"%s %s %s" % [screen, part, line.text]
			)
			assert_false(TextFit.overflows(line))
	var right: InputEventAction = InputEventAction.new()
	right.action = &"app_right"
	right.pressed = true
	assert_true(view.handle_input(right))
	assert_true(view.buttons[1].has_focus())
	await click_control(view.buttons[2])
	assert_eq(_answers[0].value, 2)
	assert_true(view.card.visible)
	await _with_dialog(view, menu)
	view.close_card()
	view.open_card(summary, &"row", _host.label)
	var panel: InfoPanelSpec = InfoPanelSpec.new()
	panel.id = &"voyage.scout.panel"
	panel.fields.append(InformationText.row(&"speed", TextRef.ui("common.yes")))
	panel.fields.append(InformationText.row(&"heading", TextRef.ui("common.no")))
	panel.fields.append(InformationText.row(&"range", TextRef.ui("sea.attack.out_of_range", [2])))
	panel.fields.append(InformationText.row(&"night", TextRef.ui("sea.attack.night")))
	await _ask(panel)
	_bounds(view.card.get_global_rect().merge(view.card.title.get_global_rect()))
	assert_true(view.card.extra_label.visible)
	assert_eq(
		view.card.extra_label.get_visible_line_count(), view.card.extra_label.get_line_count()
	)
	await click(view.card.get_global_rect().get_center())
	assert_false(view.visible)
	view.close_card()


func test_encounter_with_skinned_dialog_and_gear() -> void:
	var pixels := Vector2i(1280, 720)
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [Rect2i(0, 0, 1280, 648), pixels, true]
	)
	await use_size(pixels)
	_hud.queue_free()
	await wait_process_frames(1)
	var coordinator := GameUiCoordinator.new()
	add_child_autofree(coordinator)
	var store := AppSettings.new(MemorySaveBackend.new())
	coordinator.platform = DesktopPlatformServices.new()
	var texts: TextService = _host.text_service
	coordinator.configure(
		_host,
		_box,
		store,
		store.load_settings(),
		"user://missing-mobile-encounter",
		HdMenuLayout.art
	)
	_host.text_service = texts
	coordinator.attach_view(null, GameFlow.Phase.SEA)
	_hud = coordinator.hud
	_hud.set_sea_status(["1522年5月17日", "金币 1,000", "水 127"], "晴")
	_box.speed = 0
	_box.reserved_rects = _hud.occupied_rects
	_host.sea_encounter.box = func() -> Rect2: return _box.panel_rect() if _box.active else Rect2()
	for pct: int in [80, 100, 150]:
		UiScale.configure(2.25, pct, Vector2(pixels))
		_hud.set_phase(GameFlow.Phase.SEA)
		_hud.set_sea_open(true)
		UiScale.announce()
		await wait_process_frames(2)
		_safe = DisplayLayout.control_safe_rect(Vector2(pixels))
		var view: SeaEncounterView = _host.sea_encounter
		view.open_card(_fleet(), &"column", _host.label)
		await _with_dialog(view, _encounter(), coordinator.preference_button)
		view.close_card()


func _with_dialog(view: SeaEncounterView, menu: MenuSpec, gear: Control = null) -> void:
	var msg: FormattedText = FormattedText.new()
	msg.text = "船长！情况有点不妙呀！"
	_box.left_clear = DialogMedallion.TEXT_LEFT * DialogPortraits.medal_scale(Vector2(screen))
	_box.present(msg)
	_box.linger()
	await _ask(menu)
	var group: Rect2 = view.card.get_global_rect().merge(view.card.title.get_global_rect()).merge(
		view._row.get_global_rect()
	)
	group = group.merge(view.prompt.get_global_rect())
	if gear != null:
		assert_true(gear.is_visible_in_tree())
		assert_false(_hud.sea_menu.open)
		assert_false(
			group.intersects(gear.get_global_rect()),
			"三选 %s 齿轮 %s" % [group, gear.get_global_rect()]
		)
		for button: Button in view.buttons:
			_hit(button, view._row.get_global_rect())
	_bounds(group)
	var dialog: Rect2 = _box.panel_rect()
	var size: float = DialogPortraits.medal_scale(Vector2(screen)) * GameInteraction.ECHO_MEDAL
	var medal: Rect2 = Rect2(
		dialog.position + DialogMedallion.CANVAS.position * size, DialogMedallion.CANVAS.size * size
	)
	var info: String = "%s %s %s 对白 %s 像章 %s" % [screen, UiScale.user_factor, group, dialog, medal]
	assert_false(group.intersects(dialog), info)
	assert_false(group.intersects(medal), info)
	await click_control(view.buttons[1])
	assert_eq(_answers[0].value, 1)
	_box.release_for_quit()


func _check(pixels: Vector2i, device: float, inset: Rect2i = Rect2i()) -> void:
	var area: Rect2i = inset if inset.has_area() else Rect2i(Vector2i.ZERO, pixels)
	DisplayLayout.set_safe_area_source(func() -> Array: return [area, pixels, true])
	await use_size(pixels)
	for percent: int in [80, 100, 150]:
		UiScale.configure(device, percent, Vector2(pixels))
		UiScale.announce()
		_safe = DisplayLayout.control_safe_rect(Vector2(pixels))
		await _bag()
		await _sea()


func test_empty_and_unusable_bag() -> void:
	var pixels: Vector2i = Vector2i(1280, 720)
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [Rect2i(0, 0, 1280, 648), pixels, true]
	)
	await use_size(pixels)
	UiScale.configure(2.25, 150, Vector2(pixels))
	UiScale.announce()
	_safe = DisplayLayout.control_safe_rect(Vector2(pixels))
	_hud.set_phase(GameFlow.Phase.PORT)
	var bag: ItemBagView = _host.item_bag
	await _ask(_pick(0))
	_bag_layout(bag)
	assert_null(bag.find_child("Select", true, false))
	await RealInput.press(self, bag.find_child("Back", true, false) as Button)
	assert_true(_answers[0].cancelled)
	await _ask(_pick(1))
	await RealInput.press(self, bag._cards[0])
	var action: ItemMenuSpec = _action()
	action.options[1].enabled = false
	action.options[1].hint.assign([TextRef.of(&"test:blocked")])
	await _ask(action)
	_bag_layout(bag)
	var back: Button = bag.find_child("Back", true, false)
	assert_true(back.has_focus())
	await RealInput.press(self, back)
	assert_true(_answers[0].cancelled)


func test_phones() -> void:
	await _check(Vector2i(1280, 720), 2.25, Rect2i(0, 0, 1280, 648))
	await _check(Vector2i(2400, 1080), 3.0, Rect2i(0, 0, 2400, 984))
	await _check(Vector2i(2556, 1179), 3.0, Rect2i(177, 0, 2202, 1116))
	await _check(Vector2i(2868, 1320), 3.0, Rect2i(186, 0, 2496, 1257))
	await _check(Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1320))


func test_tablets() -> void:
	await _check(Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496))
	await _check(Vector2i(2160, 1440), 2.0, Rect2i(54, 0, 2106, 1392))
	await _check(Vector2i(2360, 1640), 2.0, Rect2i(0, 0, 2360, 1600))
	await _check(Vector2i(3040, 1904), 2.75)


func test_sea_stack_keeps_first_slot_and_full_touch_targets() -> void:
	HdMenuLayout.bottom_align = false
	HdMenuLayout.hide_back = true
	var ledger := _host.item_bag
	for config: Array in [
		[Vector2i(1280, 720), 2.25, 150],
		[Vector2i(2400, 1080), 3.0, 100],
		[Vector2i(3040, 1904), 2.75, 100]
	]:
		var pixels: Vector2i = config[0]
		var density: float = config[1]
		var percent: int = config[2]
		var hot: float = ceilf(48 * density)
		DisplayLayout.set_safe_area_source(
			func() -> Array: return [Rect2i(Vector2i.ZERO, pixels), pixels, true]
		)
		await use_size(pixels)
		UiScale.configure(density, percent, Vector2(pixels))
		var spec := _pick(200)
		for i: int in range(1, 190):
			spec.row_metadata[i]["item_id"] = 24
		await _ask(spec)
		assert_true(ledger.visible)
		assert_eq(ledger._cards.size(), 11)
		var caption: Label = ledger._cards[0].get_node(^"Quantity")
		assert_string_ends_with(caption.text, "×190")
		assert_gte(ledger._cards[0].size.y, hot)
		assert_false(ledger._clip.has_node(^"Rivets"))
		assert_false(ledger._clip.get_global_rect().intersects(ledger._buttons.get_global_rect()))
		await RealInput.press(self, ledger._cards[0])
		assert_eq(_answers[0].value, 0)
		await _ask(_action())
		var buttons: Array[Button] = []
		buttons.assign(ledger._buttons.get_children())
		for button: Button in buttons:
			assert_gte(button.size.y, hot)
			var role := &"compact" if hot <= UiScale.ui_px(44) else &"secondary"
			var face: Rect2 = UiGeometry.rects(button).face
			assert_between(face.size.x / face.size.y, 2.19, 3.0, str(role))
		await RealInput.press(self, buttons[1])
		assert_eq(_answers[0].value, 1)
