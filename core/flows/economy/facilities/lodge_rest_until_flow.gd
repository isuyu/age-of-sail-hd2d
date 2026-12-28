# RC-266、FB2：旅馆小憩。由港内流程把进门耗时替换为实际休息时长，沿用日结，不置就寝位。
class_name LodgeRestUntilFlow
extends RefCounted

const TICKS_PER_HOUR: int = 3


static func run(ctx: FlowContext, _port_id: int) -> FlowResult:
	var owner: GameState = ctx.state
	var now: int = owner.calendar.tick
	var selected: Choice = await ctx.ui.choose(_menu(now))
	if ctx.state != owner:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	if selected.cancelled or selected.value < 0 or selected.value >= 24:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var result: FlowResult = FlowResult.make()
	result.data["leave_facility"] = true
	result.data["rest_ticks"] = ticks_until(now, selected.value * TICKS_PER_HOUR)
	return result


## 目标和当前时刻均为日内 tick。同一整点也顺延到次日，即休息整整一天。
static func ticks_until(now: int, target: int) -> int:
	return target - now if target > now else CalendarRules.TICKS_PER_DAY - now + target


static func _menu(now: int) -> MenuSpec:
	var menu: MenuSpec = MenuSpec.make(&"lodge.rest_until")
	menu.title = TextRef.ui("lodge.rest_until.title")
	menu.context["now_tick"] = now
	menu.initial_focus = (IntOps.div_trunc(now, TICKS_PER_HOUR) + 1) % 24
	for hour: int in 24:
		var target: TextRef = _target(hour, now)
		if hour == 2:
			target = TextRef.ui("lodge.rest_until.secret", [target])
		var option: MenuOption = MenuOption.make(hour, target)
		option.note = _duration(ticks_until(now, hour * TICKS_PER_HOUR))
		menu.options.append(option)
	return menu


static func _target(hour: int, now: int) -> TextRef:
	return (
		TextRef.ui("lodge.rest_until.today", [hour])
		if hour * TICKS_PER_HOUR > now
		else TextRef.ui("lodge.rest_until.tomorrow", [hour])
	)


static func _duration(ticks: int) -> TextRef:
	var hours: int = IntOps.div_trunc(ticks, TICKS_PER_HOUR)
	var minutes: int = ticks % TICKS_PER_HOUR * 20
	if minutes == 0:
		return TextRef.ui("lodge.rest_until.hours", [hours])
	if hours == 0:
		return TextRef.ui("lodge.rest_until.minutes", [minutes])
	return TextRef.ui("lodge.rest_until.mixed", [hours, minutes])
