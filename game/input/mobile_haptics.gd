# 只接收已确认的动作。原始触点、模拟鼠标、滚动与悬停均不在这里监听。
extends RefCounted

const LIGHT_MS: int = 16
const MEDIUM_MS: int = 34
const COOLDOWN_MS: int = 75

static var _enabled: bool = false
static var _paused: bool = false
static var _pending: int = 0
static var _last_ms: int = -COOLDOWN_MS
## 离屏自测只记录请求，不调用硬件。
static var _sink: Callable


static func configure(enabled: bool) -> void:
	_enabled = enabled and (_sink.is_valid() or _native_mobile())
	if not _enabled:
		_pending = 0


static func _native_mobile() -> bool:
	return OS.has_feature("mobile") and OS.get_name() in ["Android", "iOS"]


static func set_paused(paused: bool) -> void:
	_paused = paused
	if paused:
		_pending = 0


static func light() -> void:
	_request(LIGHT_MS)


static func medium() -> void:
	_request(MEDIUM_MS)


## 一次按键会先后收到按钮和结算回调，合并到本帧末，以较强的为准。
static func _request(duration: int) -> void:
	if not _enabled or _paused or Time.get_ticks_msec() - _last_ms < COOLDOWN_MS:
		return
	if _pending == 0:
		_flush.call_deferred()
	_pending = maxi(_pending, duration)


static func _flush() -> void:
	var duration := _pending
	_pending = 0
	if duration == 0 or not _enabled or _paused:
		return
	_last_ms = Time.get_ticks_msec()
	var strength := 0.42 if duration == LIGHT_MS else 0.78
	if _sink.is_valid():
		_sink.call(duration, strength)
	elif _native_mobile():
		# Godot 4.7.2 在 iOS 成功时也打印 (null)（上游 #121614），不重试。
		# CoreHaptics 从空闲恢复会同步等待，单列耗时，避免算进按钮回调。
		var started: int = FrameLog.begin()
		Input.vibrate_handheld(duration, strength)
		FrameLog.lap(&"haptics", started)


## 成交以服务提交事件为准。只取造成实际损失的攻击，不订阅发炮、命中音效或击沉等派生事件。
static func on_event(event: GameEvent) -> void:
	if not _enabled or _paused:
		return
	match event.type:
		&"economy.goods_bought", &"economy.goods_sold":
			if _positive(event.data.get("amount")):
				medium()
		&"economy.item_bought", &"economy.item_sold":
			var item: Variant = event.data.get("item_id")
			if item is int:
				var id: int = item
				if id >= 0:
					medium()
		&"combat.shot", &"combat.duel_round":
			if _positive(event.data.get("damage")):
				medium()
		&"combat.boarded":
			var losses: Variant = event.data.get("losses")
			if losses is Vector2i:
				var crew: Vector2i = losses
				if crew.x > 0 or crew.y > 0:
					medium()
		&"combat.duel_clash":
			# 对招的兼容 duel_round 只携带对手损伤，玩家单方受伤也要有反馈。
			var lost: Array = event.data.get("lost", [])
			if lost.size() == 2 and (_positive(lost[0]) or _positive(lost[1])):
				medium()


static func _positive(value: Variant) -> bool:
	if not value is int:
		return false
	var amount: int = value
	return amount > 0
