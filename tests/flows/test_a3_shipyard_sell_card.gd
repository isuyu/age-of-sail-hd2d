# 需求：REQ-M06-SHIPYARD   验收：ACC-M06-SHIPYARD、ACC-M07-SHIPS
# 用户 11-21 批定稿帧 21、22：名单行尾“收购 ×× 金币”、船况卡底收购价；清单卡后果行按原版 209/211/212 判定出现。
extends GutTest

const UID: int = 2000


func context(answers: Array[Dictionary] = []) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


func _ids(card: ConfirmCardSpec) -> Array[StringName]:
	var ids: Array[StringName] = []
	for row: Dictionary in card.checks:
		var text: TextRef = row["text"]
		ids.append(text.id)
	return ids


func test_card_lists_flagship_cargo_and_crew_with_price() -> void:
	var ctx: FlowContext = context()
	var inventory: ShipInventory = ctx.services.economy.inventory_for(UID)
	inventory.captain_id = ctx.state.player.hero_id
	inventory.food = 30
	ctx.services.fleet.descriptor(UID).crew = 12
	var price: int = ShipyardUi.credit_for(ctx, UID, 0)
	var card: ConfirmCardSpec = ShipyardSellFlow.sell_card(ctx, UID, price, 2001)
	assert_eq(card.layout, ConfirmCardSpec.LAYOUT_CHECKLIST)
	var flagship: TextRef = card.checks[0]["text"]
	var successor: TextRef = flagship.args[0]
	assert_eq(successor.args, [2001], "旗舰行写刚选的新旗舰船名（线 3 定稿）")
	assert_eq(
		_ids(card),
		[&"ui:shipyard.sell.flagship", &"ui:shipyard.sell.cargo", &"ui:shipyard.sell.crew"]
	)
	for row: Dictionary in card.checks:
		var mark: int = row["mark"]
		assert_eq(mark, ConfirmCardSpec.MARK_FAIL, "后果行行首红叉（定稿帧 22）")
	var cargo: TextRef = card.checks[1]["text"]
	assert_eq(cargo.args, [TradeRules.used_space(inventory)], "货物行写已用舱位")
	var crew: TextRef = card.checks[2]["text"]
	assert_eq(crew.args, [12])
	assert_eq(card.amount, price, "底部收购价")
	var caption: TextRef = card.caption
	assert_eq(caption.id, &"ui:shipyard.sell.price")


func test_card_omits_rows_that_original_would_not_ask() -> void:
	var ctx: FlowContext = context()
	var inventory: ShipInventory = ctx.services.economy.inventory_for(UID)
	inventory.captain_id = -1
	inventory.food = 0
	inventory.water = 0
	inventory.materials = 0
	inventory.ammunition = 0
	inventory.cargo_amounts.fill(0)
	ctx.services.fleet.descriptor(UID).crew = 0
	var card: ConfirmCardSpec = ShipyardSellFlow.sell_card(ctx, UID, 100)
	assert_eq(card.checks.size(), 0, "不是旗舰、没货、没水手时不列后果行")


func test_sale_list_shows_offer_and_total() -> void:
	var ctx: FlowContext = context()
	var options: Array[MenuOption] = ShipyardUi.ship_options(ctx)
	var spec: PickListSpec = ShipyardUi._ship_list(ctx, &"shipyard.sell.ship", options, {UID: 4200})
	var row: Dictionary = spec.row(0)
	var value: TextRef = row["value"]
	assert_eq(value.id, &"ui:shipyard.sell.offer", "行尾“收购 ×× 金币”")
	assert_eq(value.args, [4200])
	var total: Array = row["total"]
	var label: TextRef = total[0]
	var amount: TextRef = total[1]
	assert_eq(label.id, &"ui:shipyard.sell.price")
	assert_eq(amount.args, [4200])
	var repair: PickListSpec = ShipyardUi._ship_list(
		ctx, &"shipyard.repair.ship", options, {UID: 300}
	)
	assert_false(repair.row(0).has("total"), "修理名单不加卡底金额")


## ACC-M07-SHIPS-C14、ACC-M06-SHIPYARD-C14
func test_flagship_sale_asks_before_replacement_and_commits_on_confirmation() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "shipyard.sell.ship", "choose": UID},
			{"expect": "show_text:ui:shipyard.message"},
			{"expect": "shipyard.sell.flagship", "choose": 4001},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "show_text:ui:shipyard.message"}
		]
	)
	var successor: int = ctx.services.fleet.acquire_ship(0, &"test")
	assert_eq(successor, 4001)
	ctx.state.ship(UID).material = 2
	ctx.data.rows_for_test(&"ship_types")[0]["base_price_units"] = 1002
	ctx.state.port(0).market_rates.fill(50)
	ctx.state.player.money = 10000
	await ShipyardSellFlow.run(ctx, 0)
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(ui.remaining(), 0)
	var flagship: int = ui.menus[0].context.get("flagship_uid", -1)
	assert_eq(flagship, UID, "卖船名单标出需收起面板听工匠提示的船")
	assert_eq(ui.texts.size(), 2)
	if ui.texts.size() == 2:
		assert_eq(ui.texts[0].args, [210], "工匠先请玩家选择新旗舰")
		assert_eq(ui.texts[1].args, [208], "成交后仅剩旗舰")
	assert_eq(ui.menus[1].options.size(), 1)
	assert_eq(ui.menus[1].options[0].value, successor, "排除正在出售的旗舰")
	assert_eq(ShipRules.inventory(ctx.state, successor).captain_id, ctx.state.player.hero_id)
	assert_null(ctx.state.ship(UID))
	assert_eq(ctx.state.player.money, 15005)


## ACC-M06-SHIPYARD-C14
func test_only_flagship_cannot_be_sold_or_replaced() -> void:
	var ctx: FlowContext = context([{"expect": "show_text:ui:shipyard.message"}])
	var before: Dictionary = ctx.state.to_dict()
	await ShipyardSellFlow.run(ctx, 0)
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(ui.remaining(), 0)
	assert_eq(ui.menus.size(), 0)
	assert_eq(ui.texts[0].args, [208])
	assert_eq(ctx.state.to_dict(), before)
