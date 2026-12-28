# K10 建筑7教学（#319）：制图学者菜单25第1项32B3A、居民类别2测量32FB6、类别3炮术330F5。
# 出处：docs/research/scholar-teaching.md。无随机；确认取消视为“否”；
# 每次await后验证所有权，学费与技能在原版提交点之后才写。
class_name SkillTeachingFlow
extends RefCounted

## 中文MENU 43第0..2项（32B42载入）：制图学者门槛提示502的属性名。
const CARTOGRAPHY_LABELS: Array[StringName] = [
	&"dos-zh:MENU.DAT:byte:00000627",
	&"dos-zh:MENU.DAT:byte:0000062E",
	&"dos-zh:MENU.DAT:byte:00000633"
]
const CARTOGRAPHY_ABILITIES: Array[StringName] = [&"seamanship", &"knowledge", &"intuition"]
## 32B7B：三项都须≥75。
const CARTOGRAPHY_MINIMUMS: Array[int] = [75, 75, 75]

## 居民类别2/3：门槛表来自32FBD/330FC局部字节与DS:B4DC/B4E0属性下标；
## 消息依次为询问、已会、不足、钱不够、确认、告别。
const RESIDENTS: Dictionary = {
	2:
	{
		"skill": "survey",
		"abilities": [1, 2, 3],
		"minimums": [70, 80, 70],
		"messages": [750, 751, 752, 504, 505, 753],
	},
	3:
	{
		"skill": "gunnery",
		"abilities": [0, 2, 4],
		"minimums": [75, 65, 80],
		"messages": [743, 744, 745, 747, 748, 749],
	},
}
const PRICE_MESSAGE: int = 503
const MESSAGES: Dictionary = {
	501: "dos-zh:MESSAGE.DAT:byte:000036FB",
	502: "dos-zh:MESSAGE.DAT:byte:0000370A",
	503: "dos-zh:MESSAGE.DAT:byte:0000373B",
	504: "dos-zh:MESSAGE.DAT:byte:00003756",
	505: "dos-zh:MESSAGE.DAT:byte:00003767",
	743: "dos-zh:MESSAGE.DAT:byte:00005472",
	744: "dos-zh:MESSAGE.DAT:byte:0000548A",
	745: "dos-zh:MESSAGE.DAT:byte:00005497",
	747: "dos-zh:MESSAGE.DAT:byte:000054E5",
	748: "dos-zh:MESSAGE.DAT:byte:000054FA",
	749: "dos-zh:MESSAGE.DAT:byte:00005501",
	750: "dos-zh:MESSAGE.DAT:byte:0000550E",
	751: "dos-zh:MESSAGE.DAT:byte:00005534",
	752: "dos-zh:MESSAGE.DAT:byte:00005547",
	753: "dos-zh:MESSAGE.DAT:byte:0000556B",
}


static func is_resident_category(category: int) -> bool:
	return RESIDENTS.has(category)


## 中文32B3A..32C29：501→三项≥75→503学费→现金不足504→确认505→扣费并授制图。
## 返回后回到菜单25循环。
static func cartography(dialog: WorldDialog) -> void:
	var hero: Person = _hero(dialog)
	if hero == null:
		return
	if dialog.ctx.extended.officer_skills:
		await _teach_member(dialog, "cartography", CARTOGRAPHY_ABILITIES, CARTOGRAPHY_MINIMUMS)
		return
	if not await _say(dialog, 501):
		return
	var short: int = TeachingRules.first_shortfall(
		hero, CARTOGRAPHY_ABILITIES, CARTOGRAPHY_MINIMUMS
	)
	if short >= 0:
		await _say(dialog, 502, [TextRef.of(CARTOGRAPHY_LABELS[short])])
		return
	var fee: int = TeachingRules.price(hero.charm)
	if not await _say(dialog, PRICE_MESSAGE, [fee]):
		return
	if not dialog.services.economy.can_pay(fee):
		await _say(dialog, 504)
		return
	if not await _ask(dialog, 505, fee):
		return
	_commit(dialog, hero, fee, "cartography")


## 中文32FB6..330F4与330F5..33233：询问→已会→三项门槛→学费→现金→确认，
## 除“已会/不足/钱不够”提前结束外都以告别语收尾；同意时告别语之后才扣费授技。
static func resident(dialog: WorldDialog, category: int) -> void:
	var hero: Person = _hero(dialog)
	if hero == null:
		return
	var spec: Dictionary = RESIDENTS[category]
	var raw_messages: Array = spec["messages"]
	var messages: Array[int] = []
	messages.assign(raw_messages)
	var skill: String = spec["skill"]
	if not await _ask(dialog, messages[0]):
		if dialog.valid():
			await _say(dialog, messages[5])
		return
	if not dialog.ctx.extended.officer_skills and hero.skills.has(skill):
		if await _say(dialog, messages[1]):
			await _say(dialog, messages[5])
		return
	var abilities: Array[StringName] = []
	var labels: Array[StringName] = []
	var raw_abilities: Array = spec["abilities"]
	for index: int in raw_abilities:
		abilities.append(InformationProjection.ABILITIES[index])
		labels.append(InformationProjection.ABILITY_LABELS[index])
	var raw_minimums: Array = spec["minimums"]
	var minimums: Array[int] = []
	minimums.assign(raw_minimums)
	if dialog.ctx.extended.officer_skills:
		await _teach_member(dialog, skill, abilities, minimums)
		return
	var short: int = TeachingRules.first_shortfall(hero, abilities, minimums)
	if short >= 0:
		if await _say(dialog, messages[2], [TextRef.of(labels[short]), minimums[short]]):
			await _say(dialog, messages[5])
		return
	var fee: int = TeachingRules.price(hero.charm)
	if not await _say(dialog, PRICE_MESSAGE, [fee]):
		return
	if not dialog.services.economy.can_pay(fee):
		if await _say(dialog, messages[3]):
			await _say(dialog, messages[5])
		return
	var accepted: bool = await _ask(dialog, messages[4], fee)
	if not dialog.valid():
		return
	if not await _say(dialog, messages[5]) or not accepted:
		return
	_commit(dialog, hero, fee, skill)


static func message(code: int, args: Array = []) -> TextRef:
	var identifier: String = MESSAGES[code]
	return TextRef.of(StringName(identifier), args)


## 直接用原消息稳定ID（同HostileEntryFlow），不经 world.message 间接码。
static func _say(dialog: WorldDialog, code: int, args: Array = []) -> bool:
	await dialog.ctx.ui.show_text(message(code, args))
	return dialog.valid()


## fee 大于 0 时是报学费的问句，用账册确认卡。
static func _ask(dialog: WorldDialog, code: int, fee: int = 0) -> bool:
	var card: ConfirmCardSpec = null
	if fee > 0:
		card = ConfirmCardSpec.quote(dialog.services.economy, "teaching", fee)
	var choice: Choice = await dialog.ctx.ui.confirm(message(code), card)
	return dialog.valid() and not choice.cancelled and choice.value == 1


static func _hero(dialog: WorldDialog) -> Person:
	var hero: Person = dialog.services.economy.hero()
	if hero == null or dialog.services.fleet == null:
		dialog.world.warn_once(&"world.teaching_hero_missing")
		return null
	return hero


static func _commit(dialog: WorldDialog, hero: Person, fee: int, skill: String) -> void:
	dialog.services.economy.add_money(-fee, &"world.teaching")
	dialog.services.fleet.commit_world_person(
		hero.id, {"skills": TeachingRules.with_skill(hero.skills, skill)}
	)


## 扩展教学沿用原三位导师的门槛，学费按学员本人的魅力算。名单按主角、名册顺序展示。
static func _teach_member(
	dialog: WorldDialog, skill: String, abilities: Array[StringName], minimums: Array[int]
) -> void:
	var ctx: FlowContext = dialog.ctx
	var state: GameState = ctx.state
	var members: Array[Person] = [dialog.services.economy.hero()]
	for member: Person in RosterRules.members(state):
		if _in_party(state, member) and not members.has(member):
			members.append(member)
	var course: TextRef = InformationText.main(InformationProjection.SKILL_OFFSETS[skill])
	var spec: PickListSpec = PickListSpec.make_pick(&"world.teaching", [], &"person")
	spec.actions = [MenuOption.make(0, TextRef.ui("world.teaching.learn", [course]))]
	var available: bool = false
	for member: Person in members:
		var short: int = TeachingRules.first_shortfall(member, abilities, minimums)
		var known: bool = member.skills.has(skill)
		var eligible: bool = not known and short < 0
		available = available or eligible
		var status: TextRef = TextRef.ui("world.teaching.ready")
		if known:
			status = TextRef.ui("world.teaching.known")
		elif short >= 0:
			var index: int = InformationProjection.ABILITIES.find(abilities[short])
			var label: TextRef = TextRef.of(InformationProjection.ABILITY_LABELS[index])
			status = TextRef.ui("world.teaching.short", [label, minimums[short]])
		var row: Dictionary = LodgeGossipFlow.person_row(member)
		row["sub"] = status
		spec.rows.append(row)
		spec.options.append(
			MenuOption.make(member.id, InformationText.person_name(member), eligible)
		)
	if not available:
		await ctx.ui.show_text(TextRef.ui("world.teaching.none", [course]))
		return
	var pick: Choice = await ctx.ui.choose(spec)
	if not dialog.valid() or pick.cancelled:
		return
	var student: Person = state.person(pick.value)
	if not members.has(student) or not _can_learn(state, student, skill, abilities, minimums):
		return
	var fee: int = TeachingRules.price(student.charm)
	var economy: EconomyService = dialog.services.economy
	if not economy.can_pay(fee):
		if await _say(dialog, PRICE_MESSAGE, [fee]):
			await _say(dialog, 504)
		return
	var args: Array = [InformationText.person_first(student), course]
	var question: TextRef = TextRef.ui("world.teaching.pay", args)
	var card: ConfirmCardSpec = ConfirmCardSpec.make_price(question, fee, economy.get_money())
	card.context["hide_dialogue"] = true
	var answer: Choice = await ctx.ui.confirm(question, card)
	if not dialog.valid() or answer.cancelled or answer.value != 1:
		return
	# 等确认期间若读档、离队或报价变化，不向其他人授技，也不扣款。
	if not _can_learn(state, student, skill, abilities, minimums):
		return
	if not economy.can_pay(fee) or fee != TeachingRules.price(student.charm):
		return
	var skills: Array[String] = TeachingRules.with_skill(student.skills, skill)
	if dialog.services.fleet.commit_world_person(student.id, {"skills": skills}):
		economy.add_money(-fee, &"world.teaching")
		await ctx.ui.show_text(TextRef.ui("world.teaching.learned", args))


static func _in_party(state: GameState, member: Person) -> bool:
	if member.id == state.player.hero_id:
		return true
	var fleet: Fleet = state.player_fleet()
	return (
		fleet != null
		and state.party.person_ids.has(member.id)
		and member.post != Person.Post.UNEMPLOYED
		and member.fleet_link == Person.FleetLink.FLEET
		and member.fleet_uid == fleet.uid
	)


static func _can_learn(
	state: GameState,
	student: Person,
	skill: String,
	abilities: Array[StringName],
	minimums: Array[int]
) -> bool:
	return (
		state.person(student.id) == student
		and _in_party(state, student)
		and not student.skills.has(skill)
		and TeachingRules.first_shortfall(student, abilities, minimums) == -1
	)
