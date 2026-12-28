# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 实际菜单快照、设施对白、数量卡与确认卡。在离屏视口按物理像素检查可见区域和高层碰撞。
extends HdReleaseTest

const DEVICES: Array[Array] = [
	[Vector2i(2532, 1170), 3.0, Rect2i(141, 0, 2250, 1110)],
	[Vector2i(1918, 822), 2.625, Rect2i(0, 0, 1918, 822)],
	[Vector2i(2160, 1584), 2.625, Rect2i(0, 0, 2160, 1584)],
	[Vector2i(1920, 1080), 1.0, Rect2i(0, 0, 1920, 1080)],
]
const CASES: Dictionary = {
	"recruit": [&"pub", "酒馆", "招募水手", "要带几个人去？"],
	"treat": [&"pub", "酒馆", "请客", "要请大家喝几份？"],
	"dismiss": [&"pub", "酒馆", "解雇水手", "要让几人下船？"],
	"deposit": [&"bank", "银行", "存款", "您想存多少？"],
	"invest": [&"market", "交易所", "商业投资", "您打算投资多少？"],
	"industry": [&"shipyard", "造船厂", "工业投资", "您打算投资多少？"],
	"equip": [&"shipyard", "造船厂", "加农炮", "要安装几门炮？"],
	"offer": [&"shipyard", "造船厂", "您开价多少？", "这艘船要价 24,000 金币。"],
	"donate": [&"church", "教会", "捐款", "愿您一路平安。"],
	"bet": [&"pub", "酒馆", "下注金额", "这一局，您打算下注多少？"],
	"confirm": [&"shipyard", "造船厂", "修理", "要修理这艘船吗？"],
}
const COMMANDS: Dictionary = {
	&"pub": ["招募水手", "解雇水手", "请客", "会见航海士", "找女侍", "赌博"],
	&"bank": ["存款", "取款", "贷款", "还款"],
	&"market": ["买入", "卖出", "投资", "查看物价"],
	&"shipyard": ["造新船", "买旧船", "修理", "卖船", "改造", "投资"],
	&"church": ["祈祷", "捐款"]
}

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
		HdKeyHints.last_device
	]
	await super.before_each()
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout
	HdMenuLayout.art = ArtResolver.new()
	_viewport = SubViewport.new()
	add_child_autofree(_viewport)
	_ui = GameUi.new()
	_viewport.add_child(_ui)
	_ui.text_service = TextService.load_from("res://content/text")
	_ui._list.sort_children.connect(HdMenuLayout.settle.bind(_ui))
	var ledger := BankLedger.new()
	ledger.name = BankLedger.NAME
	ledger.source = func() -> Dictionary:
		return {
			"cash": 48200,
			"balance": 1200,
			"limits": {BankRules.BORROW: 32000},
			"deposit_rate": 1,
			"loan_rate": 2
		}
	_ui.facility_view.add_child(ledger)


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


func _device(config: Array, percent: int) -> void:
	var pixels: Vector2i = config[0]
	var dpi: float = config[1]
	var safe: Rect2i = config[2]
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
	await wait_process_frames(2)


func _open(key: String) -> void:
	var view := _ui.facility_view
	var spec: Array = CASES[key]
	var kind: StringName = spec[0]
	var title: String = spec[1]
	var heading: String = spec[2]
	var line: String = spec[3]
	var caption: String = {&"bank": "银行家", &"market": "店主", &"shipyard": "工匠", &"church": "神父"}.get(
		kind, "老板"
	)
	assert_true(
		view.open_facility(
			HdMenuLayout.art,
			kind,
			0,
			"里斯本",
			title,
			"1522年5月17日 10:00",
			48200,
			&"original:port:0",
			caption
		)
	)
	view.dialogue.show()
	view.show_line(
		line, UiSkin.facility_theme(_ui._root.theme, view.layout_scale()), ParchmentSkin.INK
	)
	if not view.medallion.visible:
		view.set_dialog_speaker(true, caption, &"original:person:0")
	assert_true(view.medallion.is_visible_in_tree() and view.nameplate.is_visible_in_tree(), _tag)
	if key == "confirm":
		_ui.choose(ConfirmCardSpec.make_price(TextRef.ui("confirm.repair"), 260, 48200))
		return
	if key == "bet":
		view.gamble.labeler = _ui.label
		view.gamble.observe(TextRef.ui("pub.blackjack.first", [3]))
	else:
		var menu := MenuSpec.make(StringName("facility." + String(kind)))
		var commands: Array = COMMANDS[kind]
		for i: int in commands.size():
			menu.options.append(MenuOption.make(i, TextRef.ui("fleet.ship", [commands[i]])))
		_ui.choose(menu)
		await wait_process_frames(3)
		var selected: int = {"invest": 2, "industry": 5, "equip": 4, "offer": 1}.get(
			key, maxi(0, commands.find(heading))
		)
		_ui.submit(Choice.answer(selected))
		if UiScale.is_compact():
			assert_false(view.has_node(HdNumberGhost.NAME), _tag)
		else:
			assert_not_null(view.get_node_or_null(HdNumberGhost.NAME), _tag)
	_number(key, heading)


func _number(key: String, heading: String) -> void:
	HdNumberInput.heading = heading
	HdNumberInput.spoken = key not in ["offer", "donate", "deposit", "bet"]
	var maximum := 60
	match key:
		"recruit", "treat", "dismiss":
			HdNumberInput.status = "来了 60 人　每人 5 金币" if key == "recruit" else "现有 60 人"
			HdNumberInput.total_text = func(n: int) -> String:
				return _ui.label(TextRef.ui("pub.recruit_total", [DisplayFormat.purse(n * 5), 80]))
		"deposit":
			maximum = 48200
			HdNumberInput.status = "您想存多少？"
			HdNumberInput.result_text = func(n: int) -> String: return "存款余额 %d 金币" % (1200 + n)
		"invest", "industry":
			maximum = 40000
			HdNumberInput.status = "本港商业 770" if key == "invest" else "本港工业 770"
			HdNumberInput.rows.append(
				[
					"",
					_ui.label(TextRef.ui("market.invest_total", [10000, 50000])),
					Vector2i(10000, 50000)
				]
			)
			HdNumberInput.result_text = func(n: int) -> String:
				return _ui.label(TextRef.ui("market.invest_crossing", ["西班牙", 40, 40 + n / 500]))
		"equip":
			HdNumberInput.status = "现有 散弹炮 4 门"
			HdNumberInput.rows.append(["", "原有 散弹炮 4 门将全部替换。", true])
			HdNumberInput.result_text = func(n: int) -> String: return "改装后 加农炮 %d 门" % n
		"offer":
			maximum = 24000
			HdNumberInput.rows.append(["要价", "24,000 金币"])
			HdNumberInput.rows.append(["旧船折价", "1,000 金币"])
			HdNumberInput.result_text = func(n: int) -> String: return "付后现金 %d 金币" % (48200 - n)
		_:
			maximum = 1000
	HdNumberInput.initial = 12 if maximum == 60 else maximum / 4
	if key == "bet":
		HdNumberInput.heading = ""
		_ui.input_number(TextRef.ui("pub.bet"), 10, maximum)
	else:
		_ui.input_number(TextRef.ui("fleet.ship", [heading]), 0, maximum)


func _check(control: Control, obstacles: Array[Control]) -> void:
	var rect := control.get_global_rect()
	var tag := str(_tag, " ", control.name, " ", rect)
	assert_true(control.is_visible_in_tree() and rect.has_area(), tag)
	assert_true(_safe.encloses(rect), tag)
	if UiScale.mobile_layout:
		assert_gte(rect.size.y + 0.01, ceilf(44 * UiScale.device_factor), tag)
	if _ui._list.is_ancestor_of(control):
		assert_true(
			_ui._scroll.get_global_rect().grow(1).encloses(rect),
			str(tag, " 滚区 ", _ui._scroll.get_global_rect())
		)
	for obstacle: Control in obstacles:
		if obstacle.is_visible_in_tree():
			assert_eq(
				rect.intersection(obstacle.get_global_rect()).get_area(),
				0.0,
				str(tag, " 障碍 ", obstacle.name)
			)


func test_popups_at_every_scale() -> void:
	for config: Array in DEVICES:
		for percent: int in [100, 80, 90, 125, 150]:
			await _device(config, percent)
			for key: String in CASES:
				_tag = str(config[0], "@", percent, " ", key)
				await _open(key)
				await wait_process_frames(5)
				var view := _ui.facility_view
				var obstacles: Array[Control] = [view.nameplate, view.medallion, view.hd_bar]
				if key == "confirm":
					_check(_ui.confirm_card._yes, obstacles)
					_check(_ui.confirm_card._no, obstacles)
					assert_true(
						_safe.grow(1).encloses(_ui.confirm_card._seal.get_global_rect()), _tag
					)
				else:
					_check(_ui._buttons[0], obstacles)
					_check(_ui._facility_back, obstacles)
					var slider := _ui._list.find_children("*", "HSlider", true, false)[0] as Control
					# 紧凑上下双纸先露金额行。滑轨位于同一滚区，滚到后仍须整块可命中。
					if (
						key == "deposit"
						and UiScale.is_compact()
						and BankLedger.stacked(BankLedger.stage(view))
					):
						_check(_ui._number, obstacles)
						_ui._scroll.ensure_control_visible(slider)
						await wait_process_frames(2)
					_check(slider, obstacles)
					if key == "deposit":
						var ledger := BankLedger.find(view).get_global_rect()
						assert_false(ledger.intersects(_ui._panel.get_global_rect()), _tag)
				_ui.cancel()
				await wait_process_frames(1)
				assert_eq(view.dialogue.self_modulate.a, 1.0, _tag)
				assert_true(
					view.nameplate.is_visible_in_tree() and view.medallion.is_visible_in_tree(),
					_tag
				)
				view.gamble.end()
				view.close_facility()
				await wait_process_frames(1)


func test_outside_portraits_yield_and_return() -> void:
	await _device(DEVICES[1], 100)
	var box := GameTextBox.new()
	_viewport.add_child(box)
	var portraits := DialogPortraits.new()
	_viewport.add_child(portraits)
	portraits.resolver = HdMenuLayout.art
	portraits.text_box = box
	_ui.clearance.bind_portraits(portraits)
	box._panel.show()
	portraits.set_recast(true, &"original:person:0", "参谋")
	assert_true(portraits._medal.is_visible_in_tree())
	_ui.input_number(TextRef.ui("fleet.ship", ["赠礼数量"]), 0, 100)
	await wait_process_frames(5)
	# 模拟对话撑高、换人和重排，刻意让两个独立高层进入确认键区域。
	box._panel.position = _ui._buttons[0].global_position
	await wait_process_frames(2)
	assert_false(portraits._medal.is_visible_in_tree())
	assert_false(box._panel.is_visible_in_tree())
	_ui.cancel()
	await wait_process_frames(2)
	assert_true(portraits._medal.is_visible_in_tree() and box._panel.is_visible_in_tree())
