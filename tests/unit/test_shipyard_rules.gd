# 需求：REQ-M06-SHIPYARD   验收：ACC-M06-SHIPYARD、ACC-X-STAGED-CANCEL
extends GutTest


## ACC-M06-SHIPYARD-C02
func test_price_material_half_credit_and_unsigned_quote_input() -> void:
	# MOD06:SHIPYARD:DOS-EN:price-negotiation，合成边界，不声称原机回放。
	assert_eq(ShipyardRules.quote(1001, 2, 50, true), 10000)
	assert_eq(ShipyardRules.quote(1001, 2, 50, false), 10010)
	assert_eq(ShipyardRules.credit(1001, 2, 51), 5050)
	assert_eq(ShipyardRules.minimum_offer(10001, 99), 8020)
	assert_eq(ShipyardRules.quote(65536 + 1001, 2, 50, false), 10010)


## ACC-M06-SHIPYARD-C03
func test_steel_and_zero_day_order() -> void:
	assert_eq(ShipyardRules.material_count(22, 0), 6)
	assert_eq(ShipyardRules.material_count(0, 500), 3)
	assert_eq(ShipyardRules.material_count(0, 900), 5)
	assert_eq(ShipyardRules.durability(50, 5), 65)
	assert_eq(ShipyardRules.build_days(1, 1000), 0)
	assert_eq(ShipyardRules.used_durability(100), 84)


## ACC-M07-CONDITION-C18、ACC-M06-SHIPYARD-C15
func test_repair_uses_current_damage_not_max_hull_increase() -> void:
	var desc: FleetShip = FleetShip.new()
	desc.max_durability = 70
	desc.durability = 60
	desc.rudder = 7
	desc.sails = 4
	var definition: ShipTypeDef = ShipTypeDef.new({"base_rudder": 10, "base_sails": 6})
	assert_eq(ShipyardRules.repair_cost(desc, definition), 300)


## ACC-M06-SHIPYARD-C18
func test_rare_figurehead_gate_r20_then_luck_roll_boundaries() -> void:
	# effective-shipyard-contracts figurehead：N=min(Economy//100+1,8)；
	# Industry>800、Economy>800、Luck>80 才抽R20，结果0再抽R(Luck)>=90。
	var port: PortState = PortState.new()
	port.commerce = 800
	port.industry = 900
	var rng: TestSequenceRng = TestSequenceRng.new([])
	assert_eq(ShipyardRules.figurehead_count(port, 100, rng), 8)
	port.commerce = 801
	assert_eq(ShipyardRules.figurehead_count(port, 80, rng), 8)
	assert_eq(rng.bounds, [], "门外不抽随机")
	rng = TestSequenceRng.new([1])
	assert_eq(ShipyardRules.figurehead_count(port, 81, rng), 8)
	assert_eq(rng.bounds, [20], "R20非零不再抽幸运")
	rng = TestSequenceRng.new([0, 89])
	assert_eq(ShipyardRules.figurehead_count(port, 81, rng), 9)
	assert_eq(rng.bounds, [20, 81])
	rng = TestSequenceRng.new([0, 90])
	assert_eq(ShipyardRules.figurehead_count(port, 100, rng), 10)
	assert_eq(rng.tags, [&"shipyard.figurehead.rare", &"shipyard.figurehead.extra"])
	port.commerce = 0
	port.industry = 0
	assert_eq(ShipyardRules.figurehead_count(port, 100, TestSequenceRng.new([])), 1)


## ACC-M06-SHIPYARD-C19
func test_rare_gun_gate_single_r20_and_count_cap() -> void:
	# effective-shipyard-contracts guns：N=min((Industry+Economy)//200+1,6)；
	# 两者>900且Luck>90才抽一次R20，结果0加第7种。
	var port: PortState = PortState.new()
	port.commerce = 901
	port.industry = 900
	var rng: TestSequenceRng = TestSequenceRng.new([])
	assert_eq(ShipyardRules.gun_count(port, 100, rng), 6)
	port.industry = 901
	assert_eq(ShipyardRules.gun_count(port, 90, rng), 6)
	assert_eq(rng.bounds, [])
	rng = TestSequenceRng.new([1])
	assert_eq(ShipyardRules.gun_count(port, 91, rng), 6)
	rng = TestSequenceRng.new([0])
	assert_eq(ShipyardRules.gun_count(port, 91, rng), 7)
	assert_eq(rng.bounds, [20])
	assert_eq(rng.tags, [&"shipyard.guns.rare"])
	port.commerce = 199
	port.industry = 0
	assert_eq(ShipyardRules.gun_count(port, 100, TestSequenceRng.new([])), 1)
	port.commerce = 200
	assert_eq(ShipyardRules.gun_count(port, 100, TestSequenceRng.new([])), 2)


## ACC-M06-SHIPYARD-C02
func test_odd_credit_and_synthetic_out_of_domain_repair_wrap() -> void:
	assert_eq(ShipyardRules.credit(1002, 2, 50), 5005)
	# 人工异常宽度夹具；正常u8字段不可能产生units2000，不宣称原机正常费用。
	var desc: FleetShip = FleetShip.new()
	desc.max_durability = 2000
	desc.durability = 0
	desc.rudder = 0
	desc.sails = 0
	var definition: ShipTypeDef = ShipTypeDef.new({"base_rudder": 0, "base_sails": 0})
	assert_eq(ShipyardRules.repair_cost(desc, definition), -25536)


## ACC-M06-SHIPYARD-C18、ACC-M06-SHIPYARD-C19
func test_guaranteed_rare_preserves_port_and_luck_gates_without_draws() -> void:
	var port := PortState.new()
	var rng := TestSequenceRng.new([])
	for gate: Array in [
		# 商业、工业、幸运、船首像总数、炮型总数。
		[800, 901, 91, 8, 6],
		[901, 800, 91, 8, 6],
		[801, 801, 80, 8, 6],
		[801, 801, 81, 9, 6],
		[901, 901, 90, 9, 6],
		[801, 801, 91, 10, 6],
		[900, 901, 91, 10, 6],
		[901, 900, 91, 10, 6],
		[901, 901, 91, 10, 7],
	]:
		port.commerce = gate[0]
		port.industry = gate[1]
		var luck: int = gate[2]
		var heads: int = gate[3]
		var guns: int = gate[4]
		assert_eq(ShipyardRules.figurehead_count(port, luck, rng, true), heads, str(gate))
		assert_eq(ShipyardRules.gun_count(port, luck, rng, true), guns, str(gate))
	assert_eq(rng.bounds, [])


## ACC-M06-SHIPYARD-C18
func test_classic_extra_roll_first_possible_at_luck_91() -> void:
	var port := PortState.new()
	port.commerce = 901
	port.industry = 901
	for luck: int in [80, 81, 90, 91]:
		var rng := TestSequenceRng.new([0, luck - 1])
		var count := ShipyardRules.figurehead_count(port, luck, rng, false)
		assert_eq(count, 8 if luck == 80 else (9 if luck <= 90 else 10))
		assert_eq(rng.bounds, [] if luck == 80 else [20, luck])
