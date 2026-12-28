# 工作台只整理语境，不再创建独立对白框。
class_name TradeDeskDialog
extends RefCounted


static func build(desk: TradeDeskView, line: TradeDeskRow) -> void:
	var spec := desk._spec
	var content := _speech_content(desk.host, spec, line)
	if content.is_empty():
		return
	var k := desk._k
	var y := TradeDeskNumber.ship_y(desk)
	var height := TradeDeskNumber.ship_height(k)
	if not spec.market():
		y = 418 * k
		height = 68 * k
	else:
		# 提示不挤掉切船入口，取代次要的持仓/涨跌行。
		var stock := desk._board.get_node("TradeStock") as Label
		y = (
			stock.position.y
			if stock.visible
			else (desk._board.get_node("TradeTitle") as Label).position.y
		)
		height = minf(stock.size.y, TradeDeskNumber.ship_y(desk) - y)
		for child: Node in desk._board.get_children():
			if child is Label and is_equal_approx((child as Label).position.y, y):
				(child as Label).hide()
	var x := 704 if spec.market() else 618
	var area := Rect2(x * k, y, (1256 - x) * k, height)
	desk.host.facility_view.dialogue.ribbon(desk, area, content)


static func _speech_content(host: GameUi, spec: TradeDeskSpec, line: TradeDeskRow) -> Dictionary:
	if line != null and line.reason != null and not spec.just_dealt:
		return {"text": host.label(line.reason), "color": TradeDeskView.BAD, "bold": true}
	if spec.say != null:
		return {"text": host.label(spec.say), "color": ParchmentSkin.INK, "bold": false}
	# 现金够讲价门槛却不够买一件时，规则层仍允许选货。保留讲价和成交后的原对白。
	if (
		UiScale.mobile_layout
		and spec.mode == &"market_buy"
		and spec.stage == &"trade"
		and not spec.just_dealt
		and line != null
		and line.enabled
	):
		var message := _purchase_hint(host, spec, line)
		if not message.is_empty():
			return {"text": message, "color": TradeDeskView.BAD, "bold": true}
	return {}


static func _purchase_hint(host: GameUi, spec: TradeDeskSpec, line: TradeDeskRow) -> String:
	# 舰队预检合并各船标志，空舱和空货槽可能分属不同的船，实际没有可选船。
	if spec.ship < 0 and not spec.ships.is_empty():
		var reason := "market.no_room"
		for ship: TradeDeskShip in spec.ships:
			if ship.enabled:
				return ""
			if ship.free > 0:
				reason = "market.no_empty_slot"
		return host.label(TextRef.ui(reason))
	if line.price <= spec.money:
		return ""
	var message := host.label(TextRef.ui("confirm.short"))
	if line.can_haggle and spec.ship >= 0:
		message += " → " + host.label(TextRef.ui("trade.haggle"))
	return message
