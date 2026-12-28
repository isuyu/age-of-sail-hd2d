# EC7中文算术；常量来自MAIN5854c3fc，见facility数值oracle。
class_name FacilityRules
extends RefCounted
## 道具店 02:00 开门至 03:00 前，开门、问候、加售共用同一时段。
const SECRET_FROM_TICK: int = 6
const SECRET_UNTIL_TICK: int = 9


static func shop_secret_hours(tick: int) -> bool:
	return tick >= SECRET_FROM_TICK and tick < SECRET_UNTIL_TICK


## 中文20D84/3244B：低16位差，等级只在此阈值函数min18。
static func experience_gap(level: int, experience: int) -> int:
	var value: int = mini(IntOps.u8(level), 18)
	return IntOps.u16(30 * value * value - IntOps.u16(experience))


## 按王命资格 B16 的实际门槛提示，满爵没有下一阶。原占卜表末项偏低，表后是回调地址。
static func rank_threshold(rank: int) -> int:
	if rank >= 0 and rank < TaskRules.MAX_RANK:
		return 500 * (rank + 1) * (rank + 1)
	return -1


## 中文2EEB7：先s16除2再乘100。
static func sale_quote(price: int) -> int:
	return IntOps.div_trunc(IntOps.s16(price), 2) * 100


## 中文2EF2A..42：乘法截低32，signed长除，ADD/ADC。
static func counter_quote(quote: int, charm: int) -> int:
	return IntOps.s32(quote + IntOps.div_trunc(IntOps.s32(IntOps.u8(charm) * quote), 200))
