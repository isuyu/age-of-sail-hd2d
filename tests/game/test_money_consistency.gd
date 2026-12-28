# 需求：REQ-M02-TEXT、REQ-M06-TRADE   验收：ACC-X-CONTENT、ACC-M06-TRADE
# 同一笔金额从原文占位、船价卡、开价行、成交预览到余额共用本地化单位。用合成句测试原文引用和控制位置。
extends HdReleaseTest

var _host: GameUi
var _art: ArtResolver
var _text: TextService
var _saved_scale: Array


func before_each() -> void:
	_saved_scale = [UiScale.touch_probe, UiScale.mobile_layout, UiScale.form_override]
	await super.before_each()
	_art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	_host = GameUi.new()
	add_child_autofree(_host)
	_text = TextService.load_from("res://content/text", false)
	_host.text_service = _text


func after_each() -> void:
	if _host.active:
		_host.release_for_quit()
	HdMenuLayout.art = _art
	UiScale.touch_probe = _saved_scale[0]
	UiScale.mobile_layout = _saved_scale[1]
	UiScale.form_override = _saved_scale[2]
	DisplayLayout.reset_safe_area_source()
	await get_tree().process_frame
	await super.after_each()


func test_ship_quotes_keep_source_arguments_and_line_breaks() -> void:
	_text.join_units = true
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		_text.set_locale(locale)
		var package: Dictionary = _text._packages[String(locale)]
		var unit: String = "枚金币" if locale == &"zh_Hans" else "枚金幣"
		var source: String = "1522年，{0:ld}" + unit + "。"
		var expected: String = _text.purse(48000)
		for code: int in [194, 256]:
			var key: String = package["ui:shipyard.confirm"]["variants"][str(code)]
			package[key] = {
				"text": source, "controls": [{"kind": "NEWLINE", "at": source.length() - 1}]
			}
			var quote: TextRef = TextRef.ui("shipyard.confirm", [code, 48000])
			var shown: FormattedText = _text.format(quote)
			assert_eq(shown.text, DisplayFormat.join_units("1522年，") + expected + "。")
			assert_eq(shown.controls[0].at, shown.text.length() - 1)
			assert_eq(quote.args, [code, 48000])
			assert_eq(_text.template(StringName(key)), source)
			quote.line = 1
			assert_eq(_text.plain(quote), "。")
		for code: int in [196, 863]:
			var key: String = package["ui:shipyard.message"]["variants"][str(code)]
			package[key] = {"text": "「{0:ld}枚」", "controls": []}
			assert_eq(
				_text.plain(TextRef.ui("shipyard.message", [code, 48000])), "「" + expected + "」"
			)


func test_localized_amounts_and_unchanged_non_money() -> void:
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		_text.set_locale(locale)
		var package: Dictionary = _text._packages[String(locale)]
		package["ui:facility.status.money_separator"] = {"text": "·", "controls": []}
		var bar: String = "金块" if locale == &"zh_Hans" else "金塊"
		var coin: String = "金币" if locale == &"zh_Hans" else "金幣"
		var full: String = "1·234 %s 5·678 %s" % [bar, coin]
		assert_eq(_text.purse(12345678), full)
		assert_eq(_text.purse(10000), "1 %s 0 %s" % [bar, coin])
		assert_eq(_text.purse(9999), "9·999 " + coin)
		assert_eq(_text.purse(0), "0 " + coin)
		assert_eq(_text.purse(0xffffffff), "-1 " + coin)
		assert_eq(_text.plain(TextRef.ui("trade.coins", [12345678])), full)
		assert_eq(_text.plain(TextRef.ui("shipyard.deal.credit_value", [12345678])), "−" + full)
		var bank: String = _text.plain(TextRef.ui("facility.bank.after.deposit", [12345678, 10000]))
		assert_string_contains(bank, full)
		assert_string_contains(bank, _text.purse(10000))
		assert_eq(_text.plain(TextRef.ui("shipyard.detail_number", [12345])), "12·345")
		var table: TextRef = TextRef.ui("market.rate.cell", ["1522", 12345, 2000])
		assert_eq(_text.plain(table), "1522\t12·345\t2·000")
		var cargo: TextRef = TextRef.ui("market.cargo", ["甲", "乙", 12345, 12345678])
		assert_string_contains(_text.plain(cargo), "12345　" + full)
		package["test:other"] = {"text": "20000枚金币 {0:d}人（0-{1:ld}）", "controls": []}
		# 基线会为紧接“金币 ”的数字和范围上限加千分位，人数和上限都不应拆成金块。
		assert_eq(
			_text.plain(TextRef.of(&"test:other", [1500, 50000])), "20000枚金币 1·500人（0-50·000）"
		)
		var people: String = _text.plain(TextRef.of(&"test:other", [15000, 50000]))
		assert_eq(people, "20000枚金币 15·000人（0-50·000）")
		assert_false(people.contains(bar), "万人以上的人数和数量上限不能换算成金块")


func test_literal_zeroes_expand_only_the_amount() -> void:
	var package: Dictionary = _text._packages["zh_Hans"]
	var key: StringName = &"dos-zh:MESSAGE.DAT:byte:00003282"
	package[String(key)] = {"text": "1000，{0:d}000枚金币，{1:d}人", "controls": []}
	assert_eq(_text.plain(TextRef.of(key, [48, 1500])), "1000，4 金块 8,000 金币，1500人")


func test_deal_card_and_offer_rows_match_ship_detail() -> void:
	var detail: ShipDetailSpec = ShipDetailSpec.make_detail(TextRef.ui("trade.buy"), 1, 1)
	detail.ship_type = 10
	detail.price = 48000
	detail.question = TextRef.ui("common.confirm")
	detail.intro = TextRef.ui("common.back")
	assert_true(_host.ship_detail.present(detail))
	var expected: String = _host.ship_detail._price.text
	assert_eq(expected, "4 金块 8,000 金币")
	_host.ship_detail.hide()
	var spec := _deal()
	assert_true(_host.confirm_card.present(spec))
	await wait_process_frames(2)
	var row: HBoxContainer = _host.confirm_card.find_child("DealAsking", true, false)
	var label: Label = row.get_child(1)
	assert_eq(label.text, expected)
	var rows: Array[Array] = ShipyardUi._offer_rows(detail.price, 12345, 1)
	var asking: TextRef = rows[0][1]
	var credit: TextRef = rows[1][1]
	assert_eq(_host.label(asking), expected)
	assert_eq(_host.label(credit), "−1 金块 2,345 金币")
	assert_eq(spec.money_after, 12000)


func test_trade_total_and_cash_keep_the_original_coin_values() -> void:
	var spec: TradeDeskSpec = TradeDeskSpec.start(&"market_buy")
	spec.money = 60000
	var line: TradeDeskRow = TradeDeskRow.new()
	line.key = 0
	line.goods_id = 0
	line.name = TextRef.ui("trade.buy")
	line.price = 1200
	line.base_price = 1200
	line.rate = 50
	spec.rows = [line]
	var ship: TradeDeskShip = TradeDeskShip.new()
	ship.name = TextRef.ui("trade.buy")
	ship.uid = 1
	ship.capacity = 40
	ship.free = 40
	ship.slots = 5
	spec.ships = [ship]
	spec.ship = ship.uid
	var desk: TradeDeskView = _host.trade_desk
	assert_true(desk.present(spec))
	await wait_process_frames(2)
	assert_eq(spec.quantity, 40)
	assert_eq(desk._total.text, "4 金块 8,000 金币")
	assert_eq(desk._balance.text, "1 金块 2,000 金币")
	assert_eq(line.price, 1200)
	assert_eq(spec.money, 60000)


func _deal(price: int = 48000) -> ConfirmCardSpec:
	var spec: ConfirmCardSpec = ConfirmCardSpec.make_price(
		TextRef.ui("shipyard.deal.asking"), price, 60000
	)
	spec.layout = ConfirmCardSpec.LAYOUT_DEAL
	spec.title_text = "西班牙大帆船"
	spec.deal_sub = TextRef.ui("shipyard.deal.used")
	spec.deal_ship_type = 10
	spec.accept = TextRef.ui("shipyard.deal.accept")
	spec.haggle = TextRef.ui("shipyard.deal.haggle")
	spec.dismiss = TextRef.ui("shipyard.deal.dismiss")
	return spec


func test_deal_border_and_advance_clearance() -> void:
	_text.join_units = true
	var package: Dictionary = _text._packages["zh_Hans"]
	var key: String = package["ui:shipyard.confirm"]["variants"]["194"]
	package[key] = {"text": "您看这艘船怎么样，{0:ld}枚金币就可以成交了。", "controls": []}
	for percent: int in [100, 150]:
		await _check_layout(Vector2i(1280, 720), 648, 2.25, percent)
		await _check_layout(Vector2i(2048, 1536), 1496, 2.0, percent)
		await _check_layout(Vector2i(3040, 1904), 1904, 2.75, percent)
	await _check_layout(Vector2i(1920, 1080), 1080, 1.0, 100, false)


func test_traditional_ship_quote_keeps_grouped_digits_and_units_together() -> void:
	_text.set_locale(&"zh_Hant")
	_text.join_units = true
	var package: Dictionary = _text._packages["zh_Hant"]
	var key: String = package["ui:shipyard.confirm"]["variants"]["194"]
	package[key] = {"text": "您看這艘船怎麼樣，{0:ld}枚金幣就可以成交了。", "controls": []}
	for percent: int in [100, 150]:
		await _check_layout(Vector2i(1280, 720), 648, 2.25, percent, true, 48000)
		await _check_layout(Vector2i(1280, 720), 648, 2.25, percent, true, 12345678)


func _check_quote(box: GameTextBox, amount: String, tag: String) -> void:
	# 检查 RichTextLabel 最终折行，不能只对比没有软换行的 rendered。
	var body := box._body
	var shown := body.get_parsed_text()
	assert_eq(shown.replace(DisplayFormat.WORD_JOINER, ""), box.rendered, tag)
	var first := shown.find(amount.left(1))
	var last := shown.find(amount.right(1))
	assert_true(first >= 0 and last > first, tag)
	if first >= 0 and last > first:
		var line := body.get_character_line(first)
		assert_gte(line, 0, tag)
		assert_eq(body.get_character_line(last), line, tag + shown)
	if screen.x == 1280:
		assert_gt(body.get_line_count(), 1, tag)


func _check_layout(
	pixels: Vector2i, height: int, dpi: float, percent: int, mobile: bool = true, price: int = 48000
) -> void:
	UiScale.form_override = -1
	UiScale.mobile_layout = mobile
	UiScale.touch_probe = func() -> bool: return mobile
	var safe := Rect2i(0, 0, pixels.x, height)
	DisplayLayout.set_safe_area_source(func() -> Array: return [safe, pixels, mobile])
	await use_size(pixels)
	UiScale.configure(dpi, percent, Vector2(pixels))
	var yard := _host.facility_view
	assert_true(
		yard.open_facility(HdMenuLayout.art, &"shipyard", 0, "里斯本", "船厂", "1522", 60000, &"", "工匠")
	)
	yard.dialogue.show()
	var box := GameTextBox.new()
	add_child_autofree(box)
	var skin := Theme.new()
	skin.default_font = FontResolver.new().resolve_hd(_text.locale(), false)
	skin.default_font_size = ceili(maxf(UiSkinHd.MENU_SIZE * yard.layout_scale(), 12 * dpi))
	skin.set_stylebox(&"panel", &"PanelContainer", StyleBoxEmpty.new())
	box._panel.theme = skin
	box.set_continue_art(HdMenuLayout.art)
	box.speed = 0
	box.presentation_area = yard.dialogue.get_global_rect()
	var quote := _host.format_text(TextRef.ui("shipyard.confirm", [194, price]))
	var original_text := quote.text
	box.append(quote)
	yard.fit_text(box)
	await wait_process_frames(2)
	var original := box._next.custom_minimum_size
	var card := _host.confirm_card
	assert_true(card.present(_deal(price)))
	await wait_process_frames(6)
	var paper := card._panel.get_global_rect()
	var tag := "%s @ %d%% %s" % [pixels, percent, paper]
	assert_string_contains(box.rendered, _text.purse(price))
	assert_eq(box.rendered, original_text, tag)
	if mobile:
		_check_quote(box, _text.purse(price), tag)
		assert_false(yard.medallion.is_visible_in_tree(), tag)
		for obstacle: Control in [yard.nameplate, yard.dialogue]:
			assert_true(obstacle.is_visible_in_tree(), tag)
			assert_lt(paper.end.y, obstacle.get_global_rect().position.y, tag)
		assert_gte(paper.position.y, yard.hd_bar.get_global_rect().end.y, tag)
		var hit := box._next.get_global_rect()
		assert_true(box._next.is_visible_in_tree(), tag)
		assert_lte(box._body.get_global_rect().end.x, hit.position.x + 1, tag)
		assert_gte(hit.size.x, ceilf(48 * dpi), tag)
		var dismiss := card.find_child("DealDismiss", true, false) as Button
		for button: Button in [card._yes, card._no, dismiss]:
			var rect := button.get_global_rect()
			assert_true(paper.grow(1).encloses(rect), tag)
			assert_gte(rect.size.y, ceilf(48 * dpi), tag)
			assert_gte(rect.size.x + 0.01, 2.2 * rect.size.y, tag)
	else:
		assert_eq(box._body.get_parsed_text(), original_text, tag)
		assert_eq(box.advance_side, 0.0)
		assert_eq(box._next.custom_minimum_size, original)
		assert_eq(card._yes.get_global_rect().position.y, card._no.get_global_rect().position.y)
	card.hide()
	box.dismiss()
	# 新设施决策只保留纸面里的报价，不以底框承接工匠台词。
	var spec := _deal(price)
	spec.context["decision"] = original_text
	assert_true(card.present(spec))
	await wait_process_frames(3)
	var modal := yard.dialogue.decision
	assert_false(yard.dialogue.visible, tag)
	assert_false(card._panel.visible, tag)
	assert_eq(modal.buttons.size(), 3, tag)
	assert_eq(modal.speech.text.replace(DisplayFormat.WORD_JOINER, ""), original_text, tag)
	var value := DisplayFormat.WORD_JOINER.join(_text.purse(price).split(""))
	var index := modal.speech.text.find(value)
	assert_gte(index, 0, tag)
	if index >= 0:
		var start := modal.speech.get_character_bounds(index)
		var end := modal.speech.get_character_bounds(index + value.length() - 1)
		assert_true(start.has_area() and end.has_area(), tag)
		assert_eq(start.position.y, end.position.y, tag)
	assert_true(Rect2(safe).grow(1).encloses(modal.paper.get_global_rect()), tag)
	for button: Button in modal.buttons:
		assert_true(modal.paper.get_global_rect().grow(1).encloses(button.get_global_rect()), tag)
		assert_gte(button.size.y + 0.1, 44 * dpi, tag)
	card.hide()
	# 普通对白复用同一金额，保留显式换行，不能继承上一页的连排或三角留白。
	var next := FormattedText.new()
	next.text = original_text
	var newline := TextControl.new()
	newline.kind = TextControl.Kind.NEWLINE
	newline.at = original_text.find(_text.purse(price))
	next.controls.append(newline)
	box.append(next)
	await wait_process_frames(2)
	assert_eq(box._body.get_parsed_text(), original_text.insert(newline.at, "\n"), tag)
	assert_eq(box.advance_side, 0.0, tag)
	assert_eq(box.keep_word, "", tag)
	assert_eq(box._next.custom_minimum_size, original, tag)
	box.dismiss()
	yard.close_facility()
	box.queue_free()
	await wait_process_frames(2)
