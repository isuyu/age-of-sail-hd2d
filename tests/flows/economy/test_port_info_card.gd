# 需求：REQ-M06-TRADE   验收：ACC-M06-SERVICE、ACC-M06-TRADE、ACC-M07-SUMMARY
# 本港资料只读快照，选择入口与金额预演不写存档状态。
extends GutTest

var ctx: FlowContext
var text: TextService
var port: PortState
var location: PortLocation


func before_each() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	ctx = FlowContext.new(
		state, data, FacilityInteraction.new(), events, Services.for_state(state, data, events)
	)
	text = TextService.load_from("res://content/text")
	state.world.current_port_id = 0
	state.person(state.player.hero_id).nation_id = 0
	for nation: NationState in state.nations:
		nation.capital_port_id = 1
	location = state.port_locations[0]
	location.nation_id = NationDomain.PIRATES
	location.custom_name = "南湾"
	port = state.port(0)
	port.commerce = 100
	port.industry = 300
	port.support = [74, 26, 0, 0, 0, 0]
	state.rng.main.set_trace(true)


## ACC-M06-SERVICE-C26
func test_owner_and_support_are_independent_and_localized() -> void:
	location.known = false
	assert_null(PortInfoCard.dock_owner(ctx, 0))
	location.known = true
	assert_eq(PortInfoCard.dock_owner(ctx, 0).id, &"ui:port_info.neutral")
	var card: PortInfoCard = PortInfoCard.build(ctx, 0)
	assert_eq(text.plain(card.title), "南湾")
	assert_eq(text.plain(card.owner), "中立港")
	assert_eq(card.crest, &"status.port")
	assert_eq(card.metrics.size(), 4)
	assert_eq(card.countries.size(), NationDomain.KINGDOMS)
	assert_true(card.countries[0].home)
	assert_false(card.countries[0].control)
	assert_eq(text.plain(card.countries[0].value), "74%")
	for country: PortInfoCard.Country in card.countries:
		assert_true(text.plain(country.value).ends_with("%"))
	for nation: int in [0, 1]:
		location.nation_id = nation
		port.support.assign([75, 25, 0, 0, 0, 0] if nation == 0 else [25, 75, 0, 0, 0, 0])
		ctx.state.hero_fame[0].relations = [100, 0, 100, 100, 100, 100]
		card = PortInfoCard.build(ctx, 0)
		assert_eq(card.owner.id, &"ui:port_info.ally")
		var owner := PortInfoCard.dock_owner(ctx, 0)
		assert_eq(owner.id, card.owner.id)
		var shown: TextRef = owner.args[0]
		var expected: TextRef = CombatText.nation(nation)
		assert_eq(shown.id, expected.id)
		assert_eq(card.crest, PortInfoCard.flag(nation))
		assert_true(card.countries[nation].control)
		assert_eq(card.countries[nation].home, nation == 0)
		assert_eq(text.plain(card.countries[nation].value), "75%")
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		text.set_locale(locale)
		assert_string_contains(text.plain(card.support_note), "75%")


## ACC-M06-SERVICE-C26
func test_six_capitals_and_supply_have_no_investment_progress() -> void:
	for id: int in NationDomain.KINGDOMS:
		var nation: NationState = ctx.state.nations[id]
		nation.id = id
		nation.capital_port_id = 0
		location.nation_id = id
		var card: PortInfoCard = PortInfoCard.build(ctx, 0)
		assert_eq(card.owner.id, &"ui:port_info.capital")
		assert_eq(card.crest, PortInfoCard.flag(id))
		assert_eq(card.metrics.size(), 2)
		assert_eq(text.plain(card.note), "首都不可投资")
		assert_eq(card.countries.size(), 6)
		nation.capital_port_id = 1
	location.id = ctx.data.id_of(&"original:port:100")
	location.nation_id = NationDomain.PIRATES
	var supply: PortInfoCard = PortInfoCard.build(ctx, location.id)
	assert_eq(text.plain(supply.title), "南湾")
	assert_eq(supply.crest, &"status.port")
	assert_eq(text.plain(supply.owner), "补给港")
	assert_true(supply.metrics.is_empty())
	assert_true(supply.countries.is_empty())
	assert_string_contains(text.plain(supply.note), "不可投资")


## ACC-M06-TRADE-C36
func test_live_preview_uses_the_right_development_and_never_commits() -> void:
	for industry: bool in [false, true]:
		var input: ScriptedInteraction = ScriptedInteraction.new(
			[{"expect": "input_number:ui:market.invest_prompt", "cancelled": true}], fail_test
		)
		ctx.ui = UiPort.new(input, ctx.rng)
		var before: Dictionary = ctx.state.to_dict()
		await MarketInvestFlow.ask(ctx, port, industry, 50000)
		var preview: Callable = input.number_results[0]
		var degree: int = port.industry if industry else port.commerce
		for amount: int in [0, degree - 1, degree, 50000, 0]:
			var ref: TextRef = preview.call(amount)
			var expected: Array[int] = InvestmentRules.support(port.support, 0, amount, degree)
			var after: int = ref.args[2]
			assert_eq(after, expected[0])
			assert_eq(text.plain(ref).contains("将成为同盟港"), amount >= degree)
		assert_eq(ctx.state.to_dict(), before)
		assert_eq(ctx.rng.main.trace().size(), 0)
	location.nation_id = 0
	port.support = [75, 25, 0, 0, 0, 0]
	var stable: TextRef = MarketInvestFlow.preview(ctx, port, port.commerce).call(500)
	assert_false(text.plain(stable).contains("将成为同盟港"))


func test_missing_location_is_not_neutral() -> void:
	var unknown: PortInfoCard = PortInfoCard.build(ctx, -1)
	assert_eq(unknown.owner.id, &"ui:modern.port_unavailable")
	assert_true(unknown.metrics.is_empty())


func test_preview_does_not_claim_an_existing_ally_with_low_support() -> void:
	# 突尼斯（原港 5）已有葡萄牙归属，葡萄牙支持度却为 0。
	location.nation_id = 0
	port.support = [0, 0, 15, 0, 0, 0]
	port.commerce = 130
	var before: Dictionary = ctx.state.to_dict()
	var amount: int = port.commerce * 75
	var ref: TextRef = MarketInvestFlow.preview(ctx, port, port.commerce).call(amount)
	var after: int = ref.args[2]
	assert_eq(after, 75)
	assert_eq(ref.id, &"ui:market.invest_preview")
	assert_eq(ctx.state.to_dict(), before)
	assert_true(ctx.services.economy.invest_commerce(0, amount))
	assert_eq(location.nation_id, 0)


func test_preview_matches_positive_commit_for_neutral_port_above_threshold() -> void:
	# 波尔多、南特、奥斯陆、斯德哥尔摩（原港 27、28、36、37）归属中立，英国已过线。
	ctx.state.person(ctx.state.player.hero_id).nation_id = 3
	for share: int in [80, 85]:
		location.nation_id = NationDomain.PIRATES
		port.support = [0, 0, 0, share, 0, 0]
		var before: Dictionary = ctx.state.to_dict()
		var line: Callable = MarketInvestFlow.preview(ctx, port, port.industry)
		for amount: int in [0, 1, 0]:
			var ref: TextRef = line.call(amount)
			var after: int = ref.args[2]
			assert_eq(after, share)
			assert_eq(ref.id == &"ui:market.invest_crossing", amount > 0)
		assert_eq(ctx.state.to_dict(), before)
		assert_true(ctx.services.economy.invest_industry(0, 1))
		assert_eq(location.nation_id, 3)


## ACC-M06-TRADE-C38、ACC-M06-TRADE-C40
func test_refusals_include_degree_and_monthly_cap() -> void:
	for industry: bool in [false, true]:
		var input: ScriptedInteraction = ScriptedInteraction.new(
			[
				{"expect": "show_text:ui:market.invest_refused"},
				{"expect": "show_text:ui:market.invest_full"}
			],
			fail_test
		)
		ctx.ui = UiPort.new(input, ctx.rng)
		port.commerce_investment = 50000
		port.industry_investment = 50000
		for capital: bool in [true, false]:
			ctx.state.nations[0].capital_port_id = 0 if capital else 1
			var before: Dictionary = ctx.state.to_dict()
			if industry:
				await ShipyardInvestFlow.run(ctx, 0)
			else:
				await MarketInvestFlow.run(ctx, 0)
			var message: String = text.plain(input.texts[-1]).replace(String.chr(0xA0), " ")
			assert_string_contains(message, "工业度：300" if industry else "商业度：100")
			assert_eq(message.contains("50,000 / 50,000"), not capital)
			assert_eq(ctx.state.to_dict(), before)
		assert_true(input.number_limits.is_empty())


## ACC-M06-TRADE-C36
func test_new_snapshot_reflects_investment_then_monthly_commit() -> void:
	var original: PortInfoCard = PortInfoCard.build(ctx, 0)
	assert_true(ctx.services.economy.invest_commerce(0, 600))
	assert_true(ctx.services.economy.invest_industry(0, 900))
	var current: PortInfoCard = PortInfoCard.build(ctx, 0)
	assert_eq(original.metrics[1].progress.x, 0)
	assert_eq(current.metrics[1].progress, Vector2i(600, 50000))
	assert_eq(current.metrics[3].progress, Vector2i(900, 50000))
	assert_eq(current.crest, &"flag.portugal")
	assert_eq(text.plain(current.countries[0].value), "83%")
	var world: WorldService = ctx.services.world
	var result: FlowResult = NationCalendarFlow.monthly(ctx, world)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var settled: PortInfoCard = PortInfoCard.build(ctx, 0)
	assert_eq(settled.metrics[0].progress, Vector2i(102, 1000))
	assert_eq(settled.metrics[2].progress, Vector2i(303, 1000))
	assert_eq(settled.metrics[1].progress.x, 0)
	assert_eq(settled.metrics[3].progress.x, 0)


## ACC-M07-SUMMARY-C10、ACC-M06-SERVICE-C26
func test_three_entries_show_same_readonly_card_and_restore_focus() -> void:
	var input: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "fleet.information", "choose": InfoMenuFlow.PORT_INFO},
			{"expect": "info.card", "wait_units": 5},
			{"expect": "fleet.information", "cancelled": true},
			{"expect": "info.card", "wait_units": 9},
			{"expect": "info.card", "wait_units": 3}
		],
		fail_test
	)
	ctx.ui = UiPort.new(input, ctx.rng)
	var before: Dictionary = ctx.state.to_dict()
	await InfoMenuFlow.run(ctx)
	await LodgePortInfoFlow.run(ctx, 0)
	await CitySideMenuFlow.run(ctx, TravelInput.SIDEBAR.find(&"port_info"))
	var options: Array[MenuOption] = input.menus[0].options
	assert_eq(options[-3].value, InfoMenuFlow.HARBOR_MAP)
	assert_eq(options[-2].value, InfoMenuFlow.PORT_INFO)
	assert_eq(input.menus[2].initial_focus, InfoMenuFlow.PORT_INFO)
	for index: int in [1, 3, 4]:
		var card: PortInfoCard = input.menus[index] as PortInfoCard
		assert_not_null(card)
		assert_eq(card.metrics[0].progress, Vector2i(100, 1000))
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(ctx.rng.main.trace().size(), 0)
	assert_eq(input.remaining(), 0)
