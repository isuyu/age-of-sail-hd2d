# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 移动端人事两问共用居中版式。长名单正文独立滚动，两个层级均需保留完整行与方叉。
extends HdReleaseTest

const SIDE_TEXT: Array[String] = ["船长变更", "人事变更"]
const LONG_SHIP: String = "圣玛丽亚孔塞桑"

var _touch: Callable
var _mobile: bool
var _form: int
var _art: ArtResolver
var _host: GameUi
var _hud: GameHud
var _device: StringName


func before_each() -> void:
	await super.before_each()
	_touch = UiScale.touch_probe
	_mobile = UiScale.mobile_layout
	_form = UiScale.form_override
	_art = HdMenuLayout.art
	_device = HdKeyHints.last_device
	UiScale.touch_probe = func() -> bool: return true
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	HdMenuLayout.art = ArtResolver.new()
	HdKeyHints.last_device = &"touch"


func after_each() -> void:
	if is_instance_valid(_host) and _host.active:
		_host.release_for_quit()
	DisplayLayout.reset_safe_area_source()
	UiScale.touch_probe = _touch
	UiScale.mobile_layout = _mobile
	UiScale.form_override = _form
	HdMenuLayout.art = _art
	HdKeyHints.last_device = _device
	await super.after_each()


func _roster(count: int, parent: RosterPickSpec = null) -> RosterPickSpec:
	var ships: bool = parent == null
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	for i: int in count:
		var label: TextRef = (
			TextRef.ui("fleet.ship", [LONG_SHIP]) if ships else TextRef.ui("fleet.hero")
		)
		options.append(MenuOption.make(i, label))
		if ships:
			rows.append({"ship_type": 1, "sub": TextRef.ui("fleet.captain.of", ["若昂・法雷尔"])})
		else:
			var person := Person.new()
			person.id = i
			person.nav_level = 99
			person.battle_level = 100
			rows.append({"name": "卡特琳娜・艾兰茨", "tag": LONG_SHIP + "船长", "person": person})
	var spec: RosterPickSpec = RosterPickSpec.make_roster(
		&"fleet.captain.ship" if ships else &"fleet.captain.person",
		options,
		RosterPickSpec.SHIP if ships else RosterPickSpec.PERSON,
		rows
	)
	if ships:
		spec.side = MenuSpec.make(&"city.sidebar.menu27")
		for index: int in 2 if count > 3 else 6:
			var offset: int = OrganizationMenuFlow.TEXT[index % SIDE_TEXT.size()]
			spec.side.options.append(MenuOption.make(index, InformationText.menu(offset)))
		spec.ask = TextRef.ui("fleet.captain.ask_ship")
	else:
		spec.side = parent.side
		spec.parent = parent
		spec.parent_value = 1
		spec.ask = TextRef.ui("fleet.captain.ask", [LONG_SHIP])
	spec.side_value = 0
	return spec


func _readable(label: Label) -> void:
	var message: String = "%s %s %s 倍率 %s" % [screen, label.text, label.size, UiScale.user_factor]
	assert_false(TextFit.overflows(label), message)
	assert_gte(label.get_theme_font_size(&"font_size"), ceili(UiScale.device_factor * 12), message)


func _layout(board: RosterBoard, safe: Rect2) -> void:
	assert_eq(board.scale, Vector2.ONE)
	assert_false(board._hints.is_visible_in_tree())
	var stack := board.stack
	var card := stack.top()
	assert_eq(stack.depth(), 1 if board.spec().parent == null else 2)
	assert_eq(stack.veil.get_index(), card.get_index() - 1)
	assert_almost_eq(stack.veil.color.a, 0.45, 0.001)
	assert_eq(card.scale, Vector2.ONE)
	var paper := card.get_global_rect()
	assert_true(safe.grow(1).encloses(paper))
	var room := stack._area(card)
	assert_true(room.grow(1).encloses(paper))
	assert_lte(paper.get_center().distance_to(room.get_center()), 1.0)
	assert_lte(paper.size.y, UiScale.popup_limit(card.role, safe.size, room.size, card.long_list).y)
	var close := card.close_button
	assert_eq(close.size.x, close.size.y)
	assert_gte(close.size.y, UiScale.target())
	assert_false(close.get_global_rect().intersects(card.scroll.get_global_rect()))
	assert_false(close.get_global_rect().intersects(card.heading.get_global_rect()))
	_readable(card.heading)
	var bar := card.scroll.get_v_scroll_bar()
	if bar.visible:
		var gap := bar.get_global_rect().position.x - card.content_root.get_global_rect().end.x
		assert_almost_eq(gap, float(UiScale.ui_px(8)), 1.0)
	for row: Button in board.rows():
		assert_gte(row.size.y, UiScale.target())
		for label: Label in row.find_children("*", "Label", true, false):
			_readable(label)
			assert_eq(label.get_line_count(), 1)
			assert_true(
				row.get_global_rect().grow(1).encloses(label.get_global_rect()),
				str(label.text, row.get_global_rect(), label.get_global_rect())
			)
		if board.spec().parent != null:
			var face := row.find_child("Framed", true, false) as Control
			assert_gte(face.size.x, float(UiScale.ui_px(56)))
			assert_true(
				row.get_global_rect().grow(1).encloses(face.get_global_rect()),
				str("头像", row.get_global_rect(), face.get_global_rect())
			)


func _check(pixels: Vector2i, device: float, inset: Rect2i = Rect2i()) -> void:
	var area: Rect2i = inset if inset.has_area() else Rect2i(Vector2i.ZERO, pixels)
	DisplayLayout.set_safe_area_source(func() -> Array: return [area, pixels, true])
	await use_size(pixels)
	if not is_instance_valid(_host):
		_setup_host()
	for percent: int in [80, 100, 125, 150]:
		UiScale.configure(device, percent, Vector2(pixels))
		if is_instance_valid(_hud):
			_hud.set_phase(GameFlow.Phase.PORT)
			UiScale.announce()
			await wait_process_frames(1)
		await _stages(DisplayLayout.control_safe_rect(Vector2(pixels)))


func _setup_host() -> void:
	_host = GameUi.new()
	add_child_autofree(_host)
	if FileAccess.file_exists("res://data/text/index.json"):
		_host.text_service = TextService.load_from("res://data/text")
	else:
		_host.text_service = TextService.load_from("res://content/text")
		# 用真实菜单的键和四字文案，离线运行无需加载完整游戏数据包。
		var labels: Dictionary = {}
		for index: int in SIDE_TEXT.size():
			labels[String(InformationText.menu(OrganizationMenuFlow.TEXT[index]).id)] = SIDE_TEXT[index]
		_host.text_service.add_pack_texts({"zh_Hans": labels})


func _setup_port() -> void:
	_setup_host()
	_hud = GameHud.new()
	add_child_autofree(_hud)
	_hud.set_skin(Theme.new(), HdMenuLayout.art)
	_hud.set_status("里斯本", ["1522年5月17日 08:00", "1000 金币"])
	_hud.set_goal(_host.label, TextRef.ui("archive.total", [130]))
	_hud.set_phase(GameFlow.Phase.PORT)


func _stages(safe: Rect2) -> void:
	for count: int in [3, 10]:
		var ships: RosterPickSpec = _roster(count)
		for menu: RosterPickSpec in [ships, _roster(count, ships)]:
			var open: Callable = func() -> void: await _host.choose(menu)
			open.call()
			await wait_process_frames(4)
			var board: RosterBoard = A3Screens.of(_host).roster
			_layout(board, safe)
			var card := board.stack.top()
			if count == 10:
				var scroll := card.scroll
				if (
					UiScale.is_compact()
					and UiScale.user_factor == 1
					and safe.size.x >= UiScale.ui_px(730)
				):
					var last := 5 if menu.parent != null else 2
					assert_eq(card.paired, menu.parent != null)
					assert_true(
						scroll.get_global_rect().grow(1).encloses(
							board.rows()[last].get_global_rect()
						)
					)
				var point := scroll.get_global_rect().get_center()
				assert_eq(
					scroll.scroll_vertical,
					0,
					str("初始滚动位 ", UiScale.user_factor, scroll.size, board.rows()[0].size)
				)
				await RealInput.wheel(get_tree(), get_viewport(), point, false)
				assert_gt(scroll.scroll_vertical, 0)
				await RealInput.wheel(get_tree(), get_viewport(), point, true)
				assert_eq(scroll.scroll_vertical, 0)
				scroll.scroll_vertical = 99999
				await wait_process_frames(2)
				assert_true(
					scroll.get_global_rect().grow(1).encloses(board.rows()[-1].get_global_rect())
				)
			await RealInput.press(self, card.close_button)
			await wait_process_frames(2)
			assert_false(_host.active)
			if is_instance_valid(_hud):
				assert_eq(_hud.overlay_title, "")
				assert_true(_hud.goal_strip.is_visible_in_tree())


func test_ipad() -> void:
	await _check(Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496))


func test_y700() -> void:
	await _check(Vector2i(2560, 1600), 2.5)


func test_trifold() -> void:
	await _check(Vector2i(2160, 1584), 269.0 / 160.0)
	assert_true(UiScale.is_tablet())


func test_iphone() -> void:
	await _check(Vector2i(2556, 1179), 3.0, Rect2i(177, 0, 2202, 1116))


func test_android_phone() -> void:
	await _check(Vector2i(2400, 1080), 3.0)


func test_small_phone() -> void:
	await _check(Vector2i(1280, 720), 2.25)


func test_port_phones() -> void:
	_setup_port()
	await _check(Vector2i(1280, 720), 2.25, Rect2i(0, 0, 1280, 648))
	await _check(Vector2i(2400, 1080), 3.0, Rect2i(0, 0, 2400, 984))
	await _check(Vector2i(2556, 1179), 3.0, Rect2i(177, 0, 2202, 1116))
	await _check(Vector2i(2868, 1320), 3.0, Rect2i(186, 0, 2496, 1257))
	await _check(Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1320))


func test_port_tablets() -> void:
	_setup_port()
	await _check(Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496))
	await _check(Vector2i(2160, 1440), 2.0, Rect2i(54, 0, 2106, 1392))
	await _check(Vector2i(2360, 1640), 2.0, Rect2i(0, 0, 2360, 1600))
	await _check(Vector2i(3040, 1904), 2.75)


func test_port_overlay_ownership() -> void:
	await use_size(Vector2i(2400, 1080))
	UiScale.configure(3.0, 100, Vector2(screen))
	_setup_port()
	var menu: RosterPickSpec = _roster(3)
	var open: Callable = func() -> void: await _host.choose(menu)
	_hud.set_overlay("已打开的界面")
	open.call()
	await wait_process_frames(2)
	assert_eq(_hud.overlay_title, "已打开的界面")
	_host.cancel()
	assert_eq(_hud.overlay_title, "已打开的界面")
	_hud.set_overlay("")
	open.call()
	await wait_process_frames(2)
	assert_string_contains(_hud.overlay_title, "人事")
	_hud.set_overlay("接管标题的界面")
	_host.cancel()
	assert_eq(_hud.overlay_title, "接管标题的界面")
	_hud.set_overlay("")
	open.call()
	await wait_process_frames(2)
	var board: RosterBoard = A3Screens.of(_host).roster
	var parent: Node = board.get_parent()
	parent.remove_child(board)
	assert_eq(_hud.overlay_title, "")
	assert_true(_hud.goal_strip.is_visible_in_tree())
	assert_false(_hud.top_bar.item_rect_changed.is_connected(board._rebuild))
	assert_false(_hud.city_menu.button.visibility_changed.is_connected(board._rebuild))
	parent.add_child(board)
	assert_true(board.present(menu))
	await wait_process_frames(2)
	assert_string_contains(_hud.overlay_title, "人事")
	_host.cancel()
	assert_eq(_hud.overlay_title, "")
	assert_true(_hud.goal_strip.is_visible_in_tree())


func test_candidate_three_digits_keep_the_requested_font() -> void:
	var locale := UiSkinHd.locale
	_setup_host()
	var menu := _roster(6, _roster(3))
	for code: StringName in [&"zh_Hans", &"zh_Hant"]:
		UiSkinHd.set_locale(code)
		_host.text_service.set_locale(code)
		for size: Vector3 in [
			Vector3(1920, 1080, 1),
			Vector3(1280, 720, 1),
			Vector3(2400, 1080, 3),
			Vector3(1280, 720, 2.25)
		]:
			UiScale.mobile_layout = size.z > 1
			await use_size(Vector2i(size.x, size.y))
			for percent: int in [80, 100, 125, 150]:
				UiScale.configure(size.z, percent, Vector2(screen))
				var open := func() -> void: await _host.choose(menu)
				open.call()
				await wait_process_frames(4)
				var row := A3Screens.of(_host).roster.rows()[0]
				var count := 0
				for label: Label in row.find_children("Value", "Label", true, false):
					if label.text != "100":
						continue
					count += 1
					assert_eq(label.get_theme_font_size(&"font_size"), ParchmentSkin.type_px(17))
					assert_eq(label.get_theme_font(&"font"), UiSkinHd.font(true))
					assert_eq(label.horizontal_alignment, HORIZONTAL_ALIGNMENT_RIGHT)
					assert_false(TextFit.overflows(label))
					assert_true(row.get_global_rect().grow(1).encloses(label.get_global_rect()))
				assert_eq(count, 1)
				_host.cancel()
	UiSkinHd.set_locale(locale)
