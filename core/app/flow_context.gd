class_name FlowContext
extends RefCounted


## 航程内的测量凭据。只有合格测量员可留下实时仪器，估测只留当次输出。
class Survey:
	var rating: int = 0
	var estimate: Dictionary = {}

	func reading(fleet: Fleet) -> Dictionary:
		if rating > 0:
			return ItemUseRules.measure_reading(Vector2i(fleet.world_x, fleet.world_y), rating, 0)
		return estimate


## 仅在运行期共享，采用新局或读档时由会话继续传入，不进入 GameState。
class ExtendedRules:
	var shipyard_rare: bool = false
	var officer_skills: bool = false
	var item_bag_200: bool = false

	func apply(values: Dictionary) -> void:
		shipyard_rare = values.get("extended_shipyard_rare", false)
		officer_skills = values.get("extended_officer_skills", false)
		item_bag_200 = values.get("extended_item_bag_200", false)


var extended: ExtendedRules
var state: GameState
var data: GameData
var rng: RngSet
var ui: UiPort
var events: EventBus
var services: Services
var survey: Survey
# #160/6230666775：只读表现协议门，不持久化、不依赖game类。
var music_can_toggle: Callable
# DEC-SFX：仅表现等待，单位为FMDRV IRQ；不消费规则随机，无绑定时立即完成。
var sfx_wait: Callable
# 用户 11-24：第一次能在城市里自由走动前的操作说明（组合根注入）；直接问表现层，不经 UiPort、不取规则随机。
var city_guide: Callable
# DEC-SFX：战斗纯表现阶段，不决定伤害或消费规则随机。
var combat_presentation: Callable


func _init(
	game_state: GameState,
	game_data: GameData,
	interaction: Interaction,
	event_bus: EventBus,
	service_set: Services,
	rules: ExtendedRules = ExtendedRules.new()
) -> void:
	state = game_state
	data = game_data
	rng = state.rng
	ui = UiPort.new(interaction, rng)
	events = event_bus
	services = service_set
	extended = rules
	if services != null and services.economy != null:
		services.economy.extended = extended
