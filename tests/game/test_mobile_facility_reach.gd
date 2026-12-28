# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 横持平板设施根菜单靠左下，按钮可见边界就是触点边界，右侧留给人物与对白。
extends HdReleaseTest

const TABLETS: Array[Array] = [
	[2048, 1536, 2.0, Rect2i(0, 0, 2048, 1496)],
	[2360, 1640, 2.0, Rect2i(0, 0, 2360, 1600)],
	[3040, 1904, 2.75, Rect2i(0, 0, 3040, 1904)],
	[2160, 1440, 2.0, Rect2i(54, 0, 2106, 1392)]
]
# 用确定的文案测整行，不依赖本地是否挂载了原版菜单文本包。
const ROWS: Dictionary = {
	&"market": ["买入", "卖出", "投资", "查看物价"],
	&"shipyard": ["造新船", "买旧船", "修理", "卖船", "改造", "投资"],
	&"lodge": ["与航海者闲聊", "海港支持度", "就寝", "小憩"],
	&"pub": ["招募水手", "解雇水手", "请客", "会见航海士", "找女侍", "赌博"],
	&"palace": ["晋见国王", "投靠", "请求资金", "请求船只"]
}

var _saved: Array
var _ui: GameUi
var _safe: Rect2
var _answers: Array[Choice] = []
var _tag: String


func before_each() -> void:
	_saved = [
		UiScale.mobile_layout,
		UiScale.touch_probe,
		UiScale.form_override,
		DisplayLayout._safe_area_source,
		HdMenuLayout.art,
		HdKeyHints.last_device
	]
	await super.before_each()
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
	HdKeyHints.last_device = &"touch"
	HdMenuLayout.art = ArtResolver.new()
	_ui = GameUi.new()
	add_child_autofree(_ui)
	_ui.text_service = TextService.load_from("res://content/text")
	_ui._list.sort_children.connect(HdMenuLayout.settle.bind(_ui))
	_ui.answered.connect(func(answer: Choice) -> void: _answers.append(answer))
	_answers.clear()


func after_each() -> void:
	_ui.release_for_quit()
	UiScale.mobile_layout = _saved[0]
	UiScale.touch_probe = _saved[1]
	UiScale.form_override = _saved[2]
	var source: Callable = _saved[3]
	DisplayLayout.set_safe_area_source(source)
	HdMenuLayout.art = _saved[4]
	HdKeyHints.last_device = _saved[5]
	await super.after_each()


func _screen(config: Array, percent: int) -> void:
	var width: int = config[0]
	var height: int = config[1]
	var pixels := Vector2i(width, height)
	var dpi: float = config[2]
	var area: Rect2i = config[3]
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [area, pixels, UiScale.mobile_layout]
	)
	if pixels != screen:
		await use_size(pixels)
	UiScale.configure(dpi, percent, Vector2(pixels))
	var skin := Theme.new()
	UiSkin.apply(skin, HdMenuLayout.art)
	_ui._root.theme = skin
	UiScale.announce()
	_safe = DisplayLayout.control_safe_rect(Vector2(pixels))
	_tag = str(screen, " @", percent)
	if _ui.active:
		_ui._layout()
		await wait_process_frames(5)


func _menu(kind: StringName) -> MenuSpec:
	var menu := MenuSpec.make(StringName("facility." + String(kind)))
	var words: Array = ["存款", "提款", "贷款", "还款"] if kind == &"bank" else ROWS[kind]
	for i: int in words.size():
		var option := MenuOption.make(i, TextRef.ui("fleet.ship", [words[i]]))
		if kind == &"shipyard" and i == 0:
			option.note = TextRef.ui("facility.shipyard.ready")
		menu.options.append(option)
	return menu


func _open(kind: StringName) -> void:
	var view := _ui.facility_view
	assert_true(
		view.open_facility(
			HdMenuLayout.art, kind, 0, "里斯本", "设施", "1522", 1000, &"original:port:0", "店主"
		)
	)
	view.dialogue.show()
	view.show_line("欢迎光临。", _ui.get_ui_theme(), ParchmentSkin.INK)
	_ui.choose(_menu(kind))
	await wait_process_frames(5)


func _check_root() -> void:
	var panel := _ui._panel.get_global_rect()
	var view := _ui.facility_view
	var tag := str(_tag, " ", view.facility, " ", panel)
	var pad := _safe.size * 0.055
	assert_true(Rect2(_safe.position + pad, _safe.size - 2 * pad).encloses(panel), tag)
	assert_gt(panel.get_center().y, _safe.get_center().y, tag)
	# 80% 档对白随居中设计区收缩，直接核对外框底边，不能仍按整屏占比摆菜单。
	assert_almost_eq(panel.end.y, view.dialogue.get_global_rect().end.y, 0.001, tag)
	if UiScale.user_factor >= 1.0:
		assert_gte(panel.end.y, _safe.position.y + _safe.size.y * 0.84, tag)
	assert_lt(panel.get_center().x, _safe.position.x + _safe.size.x * 0.25, tag)
	assert_lt(panel.end.x, view.dialogue.get_global_rect().position.x, tag)
	assert_false(panel.intersects(view.hd_bar.get_global_rect()), tag)
	assert_false(_ui._rivet_down.visible, tag)
	var rows: Array[Button] = _ui._buttons.duplicate()
	rows.append(_ui._facility_back)
	var previous := Rect2()
	for button: Button in rows:
		var rect := button.get_global_rect()
		assert_true(button.is_visible_in_tree() and button.modulate.a > 0, tag)
		assert_true(panel.grow(1).encloses(rect), tag)
		assert_gte(rect.size.y, ceilf(48 * UiScale.device_factor), tag)
		assert_gte(rect.size.x, 2.2 * rect.size.y, tag)
		assert_false(previous.intersects(rect), tag)
		if previous.has_area():
			assert_almost_eq(rect.position.x, previous.position.x, 1.0, tag)
			assert_almost_eq(rect.end.x, previous.end.x, 1.0, tag)
		var hit: Rect2 = button.get_meta(&"facility_hit_rect", Rect2())
		assert_eq(hit, rect, tag)
		assert_same(_ui._facility_button_at(rect.position + Vector2.ONE), button, tag)
		assert_same(_ui._facility_button_at(rect.end - Vector2.ONE), button, tag)
		previous = rect


func test_tablet_roots_keep_touch_rects_and_right_column_at_each_scale() -> void:
	for config: Array in TABLETS:
		await _screen(config, 100)
		for kind: StringName in ROWS:
			await _open(kind)
			_check_root()
			var original := _ui._panel.get_global_rect()
			var dialogue := _ui.facility_view.dialogue
			for percent: int in [150, 80, 125, 100]:
				await _screen(config, percent)
				_check_root()
				var before := _ui._panel.get_global_rect()
				dialogue.visible = not dialogue.visible
				_ui._layout()
				await wait_process_frames(3)
				assert_eq(_ui._panel.get_global_rect(), before, str(_tag, kind))
			assert_eq(_ui._panel.get_global_rect(), original, str(_tag, kind))
			_ui.cancel()
			_ui.facility_view.close_facility()
			await wait_process_frames(2)


func test_picking_and_leaving_use_real_buttons_and_snapshot() -> void:
	await _screen(TABLETS[3], 150)
	await _open(&"shipyard")
	var paper := _ui._panel.get_global_rect()
	await RealInput.press(self, _ui._buttons[1])
	assert_eq(_answers.size(), 1)
	if not _answers.is_empty():
		assert_eq(_answers[0].value, 1)
	var ghost := _ui.facility_view.get_node_or_null(HdNumberGhost.NAME) as HdMenuSnapshot
	assert_not_null(ghost)
	if ghost != null:
		assert_eq(ghost.get_global_rect(), paper)
		assert_eq(ghost.selected, 1)
	_ui.choose(_menu(&"shipyard"))
	await RealInput.press(self, _ui._facility_back)
	assert_eq(_answers.size(), 2)
	if _answers.size() == 2:
		assert_true(_answers[1].cancelled)


func test_long_root_scrolls_whole_rows_without_moving_leave() -> void:
	await _screen(TABLETS[3], 80)
	await _open(&"market")
	_ui.cancel()
	var menu := _menu(&"market")
	for index: int in 20:
		menu.options.append(MenuOption.make(index + 4, TextRef.ui("common.yes")))
	_ui.choose(menu)
	await wait_process_frames(5)
	var leave := _ui._facility_back.get_global_rect()
	var first := _ui._buttons[0].get_global_rect()
	var bar := _ui._scroll.get_v_scroll_bar()
	assert_true(bar.is_visible_in_tree())
	assert_gt(bar.max_value, bar.page)
	for hint: FacilityScrollHint in [_ui._rivet_up, _ui._rivet_down]:
		assert_false(hint.is_visible_in_tree())
		assert_true(hint.disabled)
		assert_eq(hint.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(_ui._frame_scroll.pitch, roundi(first.size.y))
	_ui._page_facility(1)
	await wait_process_frames(3)
	assert_gt(_ui._scroll.scroll_vertical, 0)
	assert_eq(_ui._scroll.scroll_vertical % _ui._frame_scroll.pitch, 0)
	_ui._scroll.scroll_vertical = 100000
	await wait_process_frames(3)
	var last := _ui._buttons[-1]
	assert_true(_ui._whole_button_visible(last))
	assert_same(_ui._facility_button_at(last.get_global_rect().get_center()), last)
	assert_eq(_ui._facility_back.get_global_rect(), leave)
	assert_false(leave.intersects(last.get_global_rect()))


func test_desktop_and_tablet_submenus_keep_design_anchors() -> void:
	UiScale.mobile_layout = false
	await _screen([1920, 1080, 1.0, Rect2i(0, 0, 1920, 1080)], 100)
	await _open(&"shipyard")
	assert_eq(_ui._panel.position, Vector2(24, 128))
	assert_eq(_ui._buttons[0].size.y, 66.0)
	_ui.cancel()
	UiScale.mobile_layout = true
	await _screen(TABLETS[0], 100)
	var menu := _menu(&"shipyard")
	menu.id = &"shipyard.remodel"
	_ui.choose(menu)
	await wait_process_frames(5)
	assert_eq(_ui._panel.position, _ui.facility_view.menu_area(false).position)


func test_compact_phone_retains_paired_commands() -> void:
	await _screen([2400, 1080, 3.0, Rect2i(0, 0, 2400, 984)], 100)
	await _open(&"market")
	var first := _ui._buttons[0].get_global_rect()
	var second := _ui._buttons[1].get_global_rect()
	assert_almost_eq(first.position.y, second.position.y, 1.0)
	assert_lt(first.position.x, second.position.x)
	assert_almost_eq(_ui._panel.get_global_rect().get_center().y, _safe.get_center().y, 1.0)


func test_qa_phone_layouts() -> void:
	for config: Array in [
		[3088, 1440, 3.75, Rect2i(100, 0, 2988, 1320)],
		[2532, 1170, 3.0, Rect2i(141, 0, 2250, 1107)]
	]:
		await _screen(config, 100)
		await _open(&"lodge")
		for col: int in 2:
			var first := _ui._buttons[col].get_global_rect()
			var next := _ui._buttons[col + 2].get_global_rect()
			assert_almost_eq(first.position.x, next.position.x, 1.0)
			assert_almost_eq(first.size.x, next.size.x, 1.0)
		_ui.cancel()
		var facility := _ui.facility_view
		facility.close_facility()
		await wait_process_frames(2)
		facility.open_facility(
			HdMenuLayout.art, &"shipyard", 0, "里斯本", "造船厂", "", 223, &"original:port:0", "工匠"
		)
		var ship := ShipDetailSpec.make_detail(TextRef.ui("name.value", ["轻木帆船"]), 1, 7)
		ship.intro = TextRef.ui("name.value", ["大约100年前在里斯本极为流行。\n特点是容易操纵。"])
		ship.question = TextRef.ui("name.value", ["造这条船吗？"])
		_ui.choose(ship)
		await wait_process_frames(5)
		var page := _ui.ship_detail
		assert_eq(page._intro.get_line_count(), 2)
		assert_false(page._reading.get_v_scroll_bar().visible, _tag)
		assert_true(
			page._reading.get_global_rect().grow(1).encloses(page._question.get_global_rect())
		)
		assert_gte(page._panel.global_position.y, facility.hd_bar.get_global_rect().end.y)
		_ui.cancel()
		facility.close_facility()
		await wait_process_frames(2)
		for count: int in [3, 6]:
			var wage := FleetPanelSpec.make_panel(
				&"city.sidebar.wage.person", [], FleetPanelSpec.WAGE, []
			)
			for i: int in count:
				wage.options.append(MenuOption.make(i, TextRef.ui("fleet.hero")))
				wage.rows.append({"name": TextRef.ui("fleet.hero"), "wage": 20})
			_ui.choose(wage)
			await wait_process_frames(6)
			var board := A3Screens.of(_ui).fleet_wage
			assert_true(board.overview.paired, _tag)
			assert_eq(board.overview.heading.text, "酬金设定")
			assert_string_contains((board.overview.footer_bar.get_child(0) as Label).text, "每月酬金合计")
			var rows := board.rows()
			assert_eq(rows[0].global_position.y, rows[1].global_position.y)
			assert_gt(rows[1].global_position.x, rows[0].global_position.x)
			for row: Button in rows:
				assert_gte(row.size.y, UiScale.target())
				assert_true(
					board.overview.scroll.get_global_rect().grow(1).encloses(row.get_global_rect()),
					_tag
				)
			_ui.cancel()
			await wait_process_frames(3)


func test_bank_commands_ledger_and_face_have_separate_columns() -> void:
	var data := GameData.load_from(SyntheticData.write_package())
	var state := GameState.from_dict(data.initial_state())
	var events := EventBus.new()
	var ctx := FlowContext.new(
		state, data, FacilityInteraction.new(), events, Services.for_state(state, data, events)
	)
	BankLedger.attach(_ui.facility_view, ctx)
	for config: Array in [
		[3088, 1440, 3.75, Rect2i(100, 0, 2988, 1320)],
		[2532, 1170, 3.0, Rect2i(141, 0, 2250, 1107)],
		[2560, 1600, 2.5, Rect2i(0, 0, 2560, 1600)],
		[1920, 1080, 1.0, Rect2i(0, 0, 1920, 1080)]
	]:
		UiScale.mobile_layout = config[2] != 1.0
		await _screen(config, 100)
		await _open(&"bank")
		var book := BankLedger.find(_ui.facility_view).get_global_rect()
		var actor := _ui.facility_view.clerk.get_global_rect()
		assert_lte(_ui._panel.get_global_rect().end.x, book.position.x, _tag)
		assert_lte(book.end.x, actor.position.x + actor.size.x * 0.14, _tag)
		_ui.cancel()
		_ui.facility_view.close_facility()
		await wait_process_frames(3)
