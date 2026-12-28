# MOD06:DOS-EN:FACILITY:00:COMMAND:02，2ABC7；中文2A2B6..2A377（Ghidra空洞，按原字节核对）。
# 首都MESSAGE2、已满MESSAGE7，否则MESSAGE8后输入0..min(金,50000-已投)；0回13，<500/<10000/其余回14/15/16。
class_name MarketInvestFlow
extends RefCounted

const REFUSED: StringName = &"dos-zh:MESSAGE.DAT:byte:00000822"
const SATURATED: StringName = &"dos-zh:MESSAGE.DAT:byte:0000086F"
const PROMPT: StringName = &"dos-zh:MESSAGE.DAT:byte:0000088A"
const REPLIES: Array[StringName] = [
	&"dos-zh:MESSAGE.DAT:byte:00000907",
	&"dos-zh:MESSAGE.DAT:byte:00000916",
	&"dos-zh:MESSAGE.DAT:byte:0000092B",
	&"dos-zh:MESSAGE.DAT:byte:0000093A",
]


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var economy: EconomyService = ctx.services.economy
	var owner: GameState = ctx.state
	var services: Services = ctx.services
	var refusal: int = economy.invest_refusal(port_id, false)
	if refusal != 0:
		await ctx.ui.show_text(refusal_text(ctx.state.port(port_id), false, refusal))
		return _result(ctx, owner, services, economy, FlowResult.Kind.CANCELLED)
	# 无钱时原版仍提示并以上限0输入，只能输入0而回MESSAGE13。
	var upper: int = economy.commerce_invest_limit(port_id)
	var port: PortState = ctx.state.port(port_id)
	var selected: Choice = await ask(ctx, port, false, upper)
	if not _owns(ctx, owner, services, economy):
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	if selected.cancelled or selected.value == 0:
		await ctx.ui.show_text(TextRef.of(REPLIES[0]))
		return _result(ctx, owner, services, economy, FlowResult.Kind.CANCELLED)
	var before: int = PortInfoCard.controller(ctx, port_id)
	if not economy.invest_commerce(port_id, selected.value):
		return _result(ctx, owner, services, economy, FlowResult.Kind.CANCELLED)
	var code: int = 1 if selected.value < 500 else 2 if selected.value < 10000 else 3
	await report(
		ctx, "commerce", TextRef.of(REPLIES[code]), selected.value, port.commerce_investment
	)
	if _owns(ctx, owner, services, economy):
		await ally_hint(ctx, port_id, before)
	return _result(ctx, owner, services, economy, FlowResult.Kind.OK)


## 投资拒绝仍只等一次确认，原版回复与发展度放在同一页。
static func refusal_text(port: PortState, industry: bool, refusal: int) -> TextRef:
	var reply: TextRef = TextRef.of(REFUSED if refusal == 2 else SATURATED)
	if port == null:
		return reply
	var degree: TextRef = TextRef.ui("port_info.industry" if industry else "port_info.commerce")
	var value: int = port.industry if industry else port.commerce
	var level: TextRef = TextRef.ui("port_info.level", [value, PortInfoCard.DEVELOPMENT_LIMIT])
	var result: TextRef = TextRef.ui("market.invest_refused", [reply, degree, level])
	if refusal == 7:
		var full: int = EconomyService.INVEST_LIMIT
		return TextRef.ui(
			"market.invest_full", [result, TextRef.ui("market.invest_total", [full, full])]
		)
	return result


## 使用数量卡已有的实时行。闭包只留快照，不持有会话，取消、改数均不写入港口。
static func preview(ctx: FlowContext, port: PortState, development: int) -> Callable:
	var shares: Array[int] = port.support.duplicate()
	var home: int = NationDomain.hero_nation(ctx.state)
	var owner: TextRef = PortInfoCard.ownership(ctx, port.id)
	# 有些港的初始归属与支持度不一致。与实际投资提交一样，比较投前归属与投后控制者。
	var before: int = PortInfoCard.controller(ctx, port.id)
	return func(amount: int) -> TextRef:
		if home < 0 or home >= shares.size() or development <= 0:
			return TextRef.ui("market.invest_owner", [owner])
		var after: Array[int] = InvestmentRules.support(shares, home, amount, development)
		var crossing: bool = (
			amount > 0 and before != home and InvestmentRules.controller(after) == home
		)
		return TextRef.ui(
			"market.invest_crossing" if crossing else "market.invest_preview",
			[owner, shares[home], after[home]]
		)


## A3 船-15：原版问句由店主说，数量卡保留已投与拟投进度。
static func ask(ctx: FlowContext, port: PortState, industry: bool, upper: int) -> Choice:
	var kind: String = "industry" if industry else "commerce"
	var value: int = port.industry if industry else port.commerce
	var invested: int = port.industry_investment if industry else port.commerce_investment
	var name: TextRef = TextRef.ui("market.invest_" + kind)
	var limit: int = EconomyService.INVEST_LIMIT
	await ctx.ui.append_text(TextRef.of(PROMPT))
	var rows: Array[Array] = [
		[null, TextRef.ui("market.invest_total", [invested, limit]), Vector2i(invested, limit)]
	]
	return await ctx.ui.input_number(
		prompt(kind, value),
		0,
		upper,
		0,
		-1,
		null,
		TextRef.ui("market.invest_head", [name]),
		TextRef.ui("market.invest_now", [name, value]),
		preview(ctx, port, value),
		rows
	)


static func prompt(kind: String, value: int) -> TextRef:
	var name: TextRef = TextRef.ui("market.invest_" + kind)
	return TextRef.ui("market.invest_prompt", [TextRef.of(PROMPT), name, value])


## RC-223：原版回话下写明这次投了多少、本港累计多少，取消时不写，看得出是否生效。
static func done(reply: TextRef, amount: int, invested: int) -> TextRef:
	var limit: int = EconomyService.INVEST_LIMIT
	return TextRef.ui("market.invest_done", [reply, amount, invested, limit])


## 结果：HD 皮肤出羊皮纸结果卡，经典皮肤照旧一段文字。
static func report(
	ctx: FlowContext, kind: String, reply: TextRef, amount: int, invested: int
) -> void:
	var head: TextRef = TextRef.ui("market.invest_head", [TextRef.ui("market.invest_" + kind)])
	var total: Array = [invested, EconomyService.INVEST_LIMIT]
	var note: TextRef = TextRef.ui("market.invest_total", total)
	await ctx.ui.show_text(
		done(reply, amount, invested), ConfirmCardSpec.make_notice(head, reply, amount, note)
	)


## B3 现代化改动（DEC-MODERNIZE，用户 11-02 批准）：投资让本港改由主角本国控制
## （InvestmentWorldCommit 发奖励的同一条件）时，原版回话后追加一句说明成了同盟港。
static func ally_hint(ctx: FlowContext, port_id: int, before: int) -> void:
	var hero: Person = ctx.services.economy.hero()
	var location: PortLocation = NationDomain.location(ctx.state, port_id)
	if hero == null or location == null:
		return
	if before == hero.nation_id or location.nation_id != hero.nation_id:
		return
	var name: Variant = (
		location.custom_name
		if not location.custom_name.is_empty()
		else TextRef.of(StringName(location.name_text_id))
	)
	await ctx.ui.show_text(TextRef.ui("market.invest_ally", [name]))


static func _owns(
	ctx: FlowContext, owner: GameState, services: Services, economy: EconomyService
) -> bool:
	return ctx.state == owner and ctx.services == services and ctx.services.economy == economy


static func _result(
	ctx: FlowContext, owner: GameState, services: Services, economy: EconomyService, kind: int
) -> FlowResult:
	return FlowResult.make(
		kind if _owns(ctx, owner, services, economy) else FlowResult.Kind.LOAD_REQUESTED
	)
