# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 个别下令挂在战斗宿主下，由生产入口自行接入反馈，夹具不补菜单监听。
extends HdReleaseTest

const Motion = preload("res://game/ui/widgets/mobile_motion.gd")
const Haptics = preload("res://game/input/mobile_haptics.gd")

var _saved: Array
var _hud: HdBattleHud
var _orders: HdBattleOrders
var _pulses: Array[int] = []
var _answers: Array[int] = []


func before_each() -> void:
	_saved = [
		UiScale.mobile_layout,
		UiScale.touch_probe,
		Haptics._sink,
		Haptics._enabled,
		Haptics._paused,
		Haptics._last_ms
	]
	screen = Vector2i(1920, 1080)
	await super.before_each()
	_pulses.clear()
	_answers.clear()
	Haptics._sink = func(ms: int, _strength: float) -> void: _pulses.append(ms)
	Haptics.set_paused(false)
	Haptics.configure(true)
	Haptics._last_ms = -Haptics.COOLDOWN_MS


func after_each() -> void:
	UiScale.mobile_layout = _saved[0]
	UiScale.touch_probe = _saved[1]
	Haptics.configure(false)
	Haptics._sink = _saved[2]
	var enabled: bool = _saved[3]
	var paused: bool = _saved[4]
	Haptics.set_paused(paused)
	Haptics.configure(enabled)
	Haptics._last_ms = _saved[5]
	await super.after_each()


func _mount(mobile: bool) -> void:
	UiScale.mobile_layout = mobile
	UiScale.touch_probe = func() -> bool: return mobile
	var host := CombatViewHost.new()
	add_child_autofree(host)
	_hud = HdBattleHud.new()
	host.battle_hud = _hud
	host.add_child(_hud)
	var art := ArtResolver.new()
	var skin := Theme.new()
	UiSkin.apply(skin, art)
	_hud.setup(art, skin, Callable(), 5)
	_hud.show_state(BattleHudState.new())
	_orders = _hud.orders
	_orders.picked.connect(func(value: int) -> void: _answers.append(value))
	_orders.set_done_text("完成", "返回")
	_open()


func _open() -> void:
	_orders.show_orders("命令·2号舰", [PackedStringArray(["策略", "攻击"])])
	_orders.waiting = true


func test_orders_and_title_enter_together_and_refresh_does_not_restart() -> void:
	_mount(true)
	var panel := _orders.panel
	var title := _orders.title
	assert_true(panel.has_meta(Motion.PROGRESS))
	assert_true(title.has_meta(Motion.PROGRESS))
	assert_true(panel.has_meta(Motion.TWEEN))
	assert_true(title.has_meta(Motion.TWEEN))
	if not panel.has_meta(Motion.TWEEN) or not title.has_meta(Motion.TWEEN):
		return
	var paper: Tween = panel.get_meta(Motion.TWEEN)
	var plaque: Tween = title.get_meta(Motion.TWEEN)
	paper.custom_step(0.05)
	plaque.custom_step(0.05)
	var progress: float = panel.get_meta(Motion.PROGRESS)
	assert_between(progress, 0.01, 0.99)
	var title_progress: float = title.get_meta(Motion.PROGRESS)
	assert_eq(title_progress, progress)
	_orders.show_orders("命令·2号舰", [PackedStringArray(["策略", "待机"])])
	_hud.refresh()
	var refreshed_paper: Tween = panel.get_meta(Motion.TWEEN)
	var refreshed_plaque: Tween = title.get_meta(Motion.TWEEN)
	var refreshed_progress: float = panel.get_meta(Motion.PROGRESS)
	var refreshed_title_progress: float = title.get_meta(Motion.PROGRESS)
	assert_same(refreshed_paper, paper)
	assert_same(refreshed_plaque, plaque)
	assert_eq(refreshed_progress, progress)
	assert_eq(refreshed_title_progress, progress)
	_orders.close()
	assert_false(panel.has_meta(Motion.PROGRESS))
	assert_false(title.has_meta(Motion.PROGRESS))
	_open()
	var reopened_paper: Tween = panel.get_meta(Motion.TWEEN)
	var reopened_plaque: Tween = title.get_meta(Motion.TWEEN)
	assert_ne(reopened_paper, paper)
	assert_ne(reopened_plaque, plaque)
	assert_true(_pulses.is_empty())


func test_orders_rows_and_actions_press_and_pulse_once_each() -> void:
	_mount(true)
	var buttons: Array[Button] = _orders.rows.duplicate()
	buttons.append(_orders.done_button)
	buttons.append(_orders.back_button)
	for button: Button in buttons:
		Haptics._last_ms = -Haptics.COOLDOWN_MS
		_pulses.clear()
		var scales: Array[float] = []
		button.gui_input.connect(
			func(event: InputEvent) -> void:
				if event is InputEventMouseButton and event.is_pressed():
					var ratio: float = button.get_meta(Motion.SCALE, 1.0)
					scales.append(ratio)
		)
		await RealInput.press(self, button)
		assert_eq(scales, [0.96] as Array[float])
		assert_eq(_pulses, [Haptics.LIGHT_MS] as Array[int])
	assert_eq(_answers, [0, 1, 2, HdBattleOrders.DONE, HdBattleOrders.BACK] as Array[int])


func test_target_selection_blocks_inactive_orders_feedback() -> void:
	_mount(true)
	_orders.waiting = false
	await wait_process_frames(3)
	await click(_orders.done_button.get_global_rect().get_center())
	assert_true(_answers.is_empty())
	assert_true(_pulses.is_empty())


func test_desktop_answers_without_mobile_motion_or_haptics() -> void:
	_mount(false)
	assert_false(_orders.panel.has_meta(Motion.PROGRESS))
	assert_false(_orders.title.has_meta(Motion.PROGRESS))
	await RealInput.press(self, _orders.back_button)
	assert_eq(_answers, [HdBattleOrders.BACK] as Array[int])
	assert_true(_pulses.is_empty())
