# 需求：REQ-M06-TRADE   验收：ACC-M06-TRADE、ACC-X-STAGED-CANCEL
# FB4B：随身物容量只约束新增。旧档、切换开关与高位槽的持有权。
extends GutTest


func _session() -> GameSession:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.party.item_ids.fill(-1)
	state.port(0).shop_item_ids[0] = 41
	state.port_locations[0].nation_id = 0
	state.player.money = 100000
	var rows: Array = data.rows_for_test(&"items")
	rows[41]["category"] = 9
	rows[41]["price_hundreds"] = 1
	rows[35]["permit_nation_id"] = 0
	rows[0]["category"] = 0
	rows[18]["category"] = 6
	var session := GameSession.new(data, ScriptedInteraction.new([], fail_test), EventBus.new())
	assert_true(session.adopt(state))
	return session


func _roundtrip(session: GameSession, size: int) -> void:
	var store := SaveStore.new(MemorySaveBackend.new(), session.data)
	var save := SaveData.capture(session.ctx.state, 1)
	assert_eq(store.save("slot_01", save), OK)
	var loaded := store.load("slot_01")
	assert_eq(loaded.error, OK)
	assert_not_null(loaded.state)
	if loaded.state == null:
		return
	assert_eq(loaded.state.party.item_ids.size(), size)
	assert_eq(loaded.state.party.item_ids, session.ctx.state.party.item_ids.slice(0, size))
	assert_true(session.adopt(loaded.state))


func test_shop_limits_old_and_new_saves_and_sparse_overflow() -> void:
	var session := _session()
	var economy := session.ctx.services.economy
	for i: int in 20:
		assert_true(economy.buy_item(0, 41))
	assert_false(economy.buy_item(0, 41))
	assert_eq(economy.get_money(), 98000)
	_roundtrip(session, 20)
	economy = session.ctx.services.economy
	session.extended.apply({"extended_item_bag_200": true})
	var desk := TradeDeskSpec.start(&"shop_buy")
	TradeDeskRows.shop_buy(session.ctx, 0, desk)
	assert_eq(desk.bag_used, 20)
	assert_eq(desk.bag_size, 200)
	assert_false(economy.bag_full())
	assert_true(economy.buy_item(0, 41))
	_roundtrip(session, 21)
	economy = session.ctx.services.economy
	for i: int in range(21, 200):
		assert_true(economy.buy_item(0, 41))
	assert_eq(session.ctx.state.party.item_ids[199], 41)
	assert_false(economy.buy_item(0, 41))
	assert_false(economy.add_battle_item(0))
	assert_false(economy.grant_carried_item_last_empty(35))
	assert_eq(economy.get_money(), 80000)
	session.extended.apply({})
	_roundtrip(session, 200)
	economy = session.ctx.services.economy
	for i: int in 180:
		assert_true(economy.remove_first_carried_item(41))
	assert_eq(economy.bag_items().size(), 20)
	assert_false(economy.buy_item(0, 41))
	assert_false(economy.add_battle_item(0))
	assert_eq(PermitRules.can_grant(session.ctx.state, 35), &"bag_full")
	assert_true(economy.remove_first_carried_item(41))
	assert_true(economy.buy_item(0, 41))
	assert_eq(session.ctx.state.party.item_ids[0], 41)
	assert_eq(session.ctx.state.party.item_ids[199], 41)


func test_grant_gear_sale_and_compact_save() -> void:
	var session := _session()
	var state := session.ctx.state
	var economy := session.ctx.services.economy
	state.party.item_ids.fill(41)
	session.extended.item_bag_200 = true
	assert_ne(PermitRules.can_grant(state, 35, economy.bag_capacity()), &"bag_full")
	assert_true(economy.grant_carried_item_last_empty(35))
	assert_eq(state.party.item_ids[199], 35)
	assert_true(economy.add_battle_item(0))
	assert_true(economy.add_battle_item(18))
	state.items[0].rating_or_discovery = 30
	state.items[18].rating_or_discovery = 17
	state.items[0].equipped = false
	state.items[18].equipped = false
	session.extended.item_bag_200 = false
	assert_true(session.ctx.services.fleet.equip_item(0))
	assert_true(session.ctx.services.fleet.equip_item(18))
	_roundtrip(session, 200)
	state = session.ctx.state
	economy = session.ctx.services.economy
	assert_true(economy.has_permit(0))
	assert_eq(PermitRules.can_grant(state, 35), &"already_held")
	var fighter := DuelEquipment.build(state, session.data, state.persons[0], true)
	assert_eq(fighter.weapon, 30)
	assert_eq(fighter.armor, 17)
	assert_false(economy.sell_item(0, 100))
	for id: int in [0, 18]:
		assert_true(session.ctx.services.fleet.equip_item(id))
		assert_true(economy.sell_item(id, 100))
	assert_true(economy.remove_first_carried_item(35))
	assert_false(economy.has_permit(0))
	assert_eq(state.party.item_ids.size(), 200)
	_roundtrip(session, 20)
	assert_eq(state.party.item_ids.size(), 200, "仅收起快照中的空槽")


func test_schema_rejects_short_and_oversized_bags() -> void:
	var state := _session().ctx.state
	for size: int in [19, 201]:
		state.party.item_ids.resize(size)
		state.party.item_ids.fill(-1)
		assert_null(GameState.from_dict(state.to_dict()))
