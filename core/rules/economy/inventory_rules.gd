# MOD10 CB4 中文 MAIN.EXE 15749 原版 20 格；FB4B 可选 200 格。
class_name InventoryRules
extends RefCounted

const ORIGINAL_SLOTS: int = 20
const EXTENDED_SLOTS: int = 200


static func max_slots(expanded: bool) -> int:
	return EXTENDED_SLOTS if expanded else ORIGINAL_SLOTS


## 限制新增件数，已有物品始终按完整数组读取。关回原版后即使低位有空洞也先检查总数。
## 商店和战利品取首空，王宫取末空。未分配的扩展槽视为空，不在查询时修改存档。
static func empty_slot(bag: Array[int], capacity: int, last: bool = false) -> int:
	if bag.size() - bag.count(-1) >= capacity:
		return -1
	var limit: int = mini(bag.size(), capacity)
	if last and capacity > ORIGINAL_SLOTS and limit < capacity:
		return capacity - 1
	for i: int in limit:
		var slot: int = limit - i - 1 if last else i
		if bag[slot] == -1:
			return slot
	return limit if capacity > ORIGINAL_SLOTS and limit < capacity else -1
