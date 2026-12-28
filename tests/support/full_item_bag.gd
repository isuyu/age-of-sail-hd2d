# 验收：ACC-X-DEVICE、ACC-M06-TRADE
# 真实运行包 90 种 200 件，武器、防具、航具、证件、药品、服饰、财宝、地图与秘宝。
extends RefCounted


static func fill(session: GameSession) -> void:
	session.extended.item_bag_200 = true
	var state := session.ctx.state
	var bag := state.party.item_ids
	bag.assign([41, 11, 2, 18, 24, 0, 19, 42, 21, 25, 35, 60, 43, 94, 29, 80])
	for item: ItemState in state.items:
		item.equipped = item.id in [2, 18]
		# 排除空白、预留记录和重复的望远镜、圣香油，保留正式物品。
		if item.id not in [27, 28, 45, 48, 49, 70, 71, 72, 79, 89] and item.id not in bag:
			bag.append(item.id)
	for i: int in 99:
		bag.append(41)
	for i: int in 11:
		bag.append(42)
