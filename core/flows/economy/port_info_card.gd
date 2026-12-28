# 港内情报、顶栏、旅馆共用的只读快照。每次打开重取，归属读地点记录，不按当前支持度倒推。
class_name PortInfoCard
extends InfoCardSpec

const FLAGS: Array[String] = ["portugal", "spain", "turkey", "england", "italy", "holland"]
## NationCalendarRules.monthly_port 的发展度上限。支持度控制线见 InvestmentRules.controller。
const DEVELOPMENT_LIMIT: int = 1000
const CONTROL_LINE: int = 75

var owner: TextRef
var note: TextRef
var support_note: TextRef
## 每项含名称、已格式化的数值、进度条所用的（实际值，上限）。
var metrics: Array[Metric] = []
var countries: Array[Country] = []


class Metric:
	var name: TextRef
	var value: TextRef
	var progress: Vector2i
	var investment: bool


class Country:
	var icon: StringName
	var name: TextRef
	var value: TextRef
	var home: bool
	var control: bool


static func build(ctx: FlowContext, port_id: int) -> PortInfoCard:
	var card: PortInfoCard = PortInfoCard.new()
	card.placement = PLACE_CENTER
	var location: PortLocation = NationDomain.location(ctx.state, port_id)
	card.title = TextRef.ui("modern.port_unavailable")
	if location != null:
		card.title = (
			TextRef.ui("name.value", [location.custom_name])
			if not location.custom_name.is_empty()
			else TextRef.of(StringName(location.name_text_id))
		)
	card.crest = emblem(controller(ctx, port_id))
	card.owner = ownership(ctx, port_id)
	var port: PortState = ctx.state.port(port_id)
	# 补给港通常只有地点记录，不能伪造发展度、进度或六个 0%。
	if location == null:
		card.note = card.title
		return card
	if _supply(ctx, port_id) or port == null:
		card.note = TextRef.ui(
			"port_info.supply_note" if _supply(ctx, port_id) else "modern.port_unavailable"
		)
		return card
	var blocked: bool = ctx.services.economy.invest_refusal(port_id, false) == 2
	card._metric("commerce", port.commerce)
	if not blocked:
		card._metric("commerce_month", port.commerce_investment, true)
	card._metric("industry", port.industry)
	if not blocked:
		card._metric("industry_month", port.industry_investment, true)
	card.note = TextRef.ui("port_info.settlement")
	if blocked:
		# 投资判定还包含非六国的据点，不能把它误标为首都。
		var world := ctx.services.world as WorldService
		var capital: bool = world != null and world.palace_nation(port_id) != null
		card.note = TextRef.ui("port_info.no_invest" if capital else "port_info.unavailable")
	card.support_note = TextRef.ui("lodge.support.note")
	var home: int = NationDomain.hero_nation(ctx.state)
	for nation: int in mini(port.support.size(), NationDomain.KINGDOMS):
		var amount: int = port.support[nation]
		var country: Country = Country.new()
		country.icon = flag(nation)
		country.name = CombatText.nation(nation)
		country.value = TextRef.ui("port_info.percent", [amount])
		country.home = nation == home
		country.control = amount >= CONTROL_LINE
		card.countries.append(country)
	return card


static func open(ctx: FlowContext, port_id: int) -> void:
	if port_id >= 0:
		await ctx.ui.choose(build(ctx, port_id))


static func flag(nation: int) -> StringName:
	if nation >= 0 and nation < FLAGS.size():
		return StringName("flag." + FLAGS[nation])
	return &"flag.unknown"


## 港名旁的无国籍标记与一般国家情报的未知国旗分开。
static func emblem(nation: int) -> StringName:
	return flag(nation) if nation >= 0 and nation < NationDomain.KINGDOMS else &"status.port"


static func controller(ctx: FlowContext, port_id: int) -> int:
	var location: PortLocation = NationDomain.location(ctx.state, port_id)
	return location.nation_id if location != null else -1


static func ownership(ctx: FlowContext, port_id: int) -> TextRef:
	if NationDomain.location(ctx.state, port_id) == null:
		return TextRef.ui("modern.port_unavailable")
	if _supply(ctx, port_id):
		return TextRef.ui("port_info.supply")
	var world := ctx.services.world as WorldService
	var capital: NationState = world.palace_nation(port_id) if world != null else null
	if capital != null:
		return TextRef.ui("port_info.capital", [CombatText.nation(capital.id)])
	var nation: int = controller(ctx, port_id)
	if nation >= 0 and nation < NationDomain.KINGDOMS:
		return TextRef.ui("port_info.ally", [CombatText.nation(nation)])
	return TextRef.ui("port_info.neutral")


## 靠港前只展示已有归属概念的已知港。补给港不借用中立港的标签。
static func dock_owner(ctx: FlowContext, port_id: int) -> TextRef:
	var location := NationDomain.location(ctx.state, port_id)
	if location == null or not location.known or ctx.state.port(port_id) == null:
		return null
	return null if _supply(ctx, port_id) else ownership(ctx, port_id)


static func _supply(ctx: FlowContext, port_id: int) -> bool:
	return NationDomain.ordinal(ctx.data, port_id) >= NationDomain.REGULAR_PORTS


func _metric(key: String, amount: int, investment: bool = false) -> void:
	var limit: int = EconomyService.INVEST_LIMIT if investment else DEVELOPMENT_LIMIT
	var row: Metric = Metric.new()
	row.name = TextRef.ui("port_info." + key)
	row.value = TextRef.ui("port_info.money" if investment else "port_info.level", [amount, limit])
	row.progress = Vector2i(amount, limit)
	row.investment = investment
	metrics.append(row)
