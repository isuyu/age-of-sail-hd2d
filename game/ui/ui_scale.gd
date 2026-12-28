# #290：窗口与偏好决定设计布局；设备倍率只换算触控和字号的物理点下限。
class_name UiScale
extends RefCounted

enum Form { DESKTOP, TABLET, COMPACT }
const COMPACT_BELOW: float = 520.0

## 移动版式与触屏物理尺寸分别判断，带触屏的电脑保留桌面布局。离屏夹具可切换。
static var mobile_layout: bool = OS.has_feature("mobile")
static var form_override: int = -1
static var _safe_short: float = 720.0
static var factor: float = 1.0
static var device_factor: float = 1.0
static var _previous_device_factor: float = 1.0
static var _warned: bool = false
static var viewport_factor: float = 1.0
static var user_factor: float = 1.0
## 44pt 物理触控下限只在有触屏时加（主导 2026-10-26 定）：桌面用鼠标或手柄时按钮按设计稿尺寸，
## 不再在高倍屏上撑到 44pt 物理尺寸；手机和带触屏的设备照旧保留，仍可只用触屏玩通。测试可替换。
static var touch_probe: Callable = DisplayServer.is_touchscreen_available
## 倍率重算完成的统一通知（主导 11-19 定）：协调器 _finish_window_change 按新窗口重算 factor、
## 换好主题后调 announce()；各屏只在收到它时重排，不各自监听 size_changed 再数帧。
static var _listeners: Array[Callable] = []
## RC-420：指针按着（鼠标左键；触屏经“触屏模拟鼠标”也算）时，重排通知推迟到松开后那一帧再发，
## 免得各屏在按下与松开之间换掉按钮实例、吞掉这次点击（#1662 同类）。测试可替换。
static var held_probe: Callable = func() -> bool:
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
## 窗口失焦就不算按着：按着时切走窗口，系统可能吞掉松开事件，失焦当场补发（RC-420 兜底）。测试可替换。
static var focus_probe: Callable = DisplayServer.window_is_focused
## 连续按着超过这么久也补发（松开事件丢了、按键状态卡住时的最后兜底；测试可调小）。
static var hold_limit_msec: int = 5000
static var _deferred: bool = false
## 本次按住从哪一刻起算（毫秒）；没按着为 -1。
static var _held_since: int = -1


static func configure(
	device: float, percent: int = 100, viewport: Vector2 = Vector2(1280, 720)
) -> void:
	_previous_device_factor = device_factor
	device_factor = device if is_finite(device) and device > 0.0 else 1.0
	if device_factor != device and not _warned:
		_warned = true
		Diagnostics.warn(&"ui.scale_fallback")
	var available: Vector2 = DisplayLayout.safe_rect(viewport).size
	_safe_short = minf(available.x, available.y)
	viewport_factor = minf(available.x / 1280.0, available.y / 720.0)
	if not is_finite(viewport_factor) or viewport_factor <= 0.0:
		viewport_factor = 1.0
	user_factor = (percent if percent in [80, 90, 100, 125, 150] else 100) / 100.0
	factor = viewport_factor * user_factor


## 共用物理安全区，方向变化随 configure 更新，不随用户界面倍率跳档。
static func form() -> Form:
	if form_override in [Form.DESKTOP, Form.TABLET, Form.COMPACT]:
		return form_override as Form
	if not mobile_layout:
		return Form.DESKTOP
	return Form.COMPACT if _safe_short / device_factor < COMPACT_BELOW else Form.TABLET


static func is_compact() -> bool:
	return form() == Form.COMPACT


static func is_tablet() -> bool:
	return form() == Form.TABLET


## 平板按物理尺寸整行扩展，容器和命中区使用同一个高度。
static func menu_height(design_px: float) -> float:
	return maxf(design_px, ceilf(44.0 * device_factor)) if is_tablet() else design_px


static func listen(callback: Callable) -> void:
	# 线 8 夹具普查（11-22）：重建会话时旧屏已释放、却只在 announce 时才清，表随会话次数只涨不跌。
	# 登记新回调时先剔除已失效的（对象已释放），表长只随在场的屏走。
	_prune()
	if not _listeners.has(callback):
		_listeners.append(callback)


static func unlisten(callback: Callable) -> void:
	_listeners.erase(callback)


## 当前登记的回调数（含尚未剔除的失效项；用例查泄漏用）。
static func listener_count() -> int:
	return _listeners.size()


static func _prune() -> void:
	_listeners = _listeners.filter(func(callback: Callable) -> bool: return callback.is_valid())


## 倍率已按新窗口算好、主题已换：通知各屏重排。
static func announce() -> void:
	if pointer_held() and _defer():
		return
	_prune()
	for callback: Callable in _listeners.duplicate():
		callback.call()


## 指针是否正按着（按下到松开之间）。失焦或按住超过 hold_limit_msec 算松开，推迟的通知不会永远挂着。
static func pointer_held() -> bool:
	var held: bool = held_probe.is_valid() and held_probe.call()
	if held and focus_probe.is_valid() and not focus_probe.call():
		held = false
	if not held:
		_held_since = -1
		return false
	var now: int = Time.get_ticks_msec()
	if _held_since < 0:
		_held_since = now
	return now - _held_since <= hold_limit_msec


## 指针按着就把 callback 挂到下一帧（同一个只挂一次）并返回真；调用方据此先返回，松开后再跑整套刷新。
## 协调器的倍率刷新（换主题、缩放控件、通知各屏）用它，按钮在按下与松开之间不变样、不换实例。
static func wait_release(callback: Callable) -> bool:
	if not pointer_held():
		return false
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and not tree.process_frame.is_connected(callback):
		tree.process_frame.connect(callback, CONNECT_ONE_SHOT)
	return true


## 按着时挂到下一帧再试；按住期间多次通知并成一个，松开后那一帧补发一次，读的是那时的最新倍率。
## 回调是不绑对象的静态闭包；补发时 announce 先剔除已释放的屏，不会打到释放掉的对象上。
## 没有场景树可挂（不在运行中）时返回假，由 announce 当场通知。
static func _defer() -> bool:
	if _deferred:
		return true
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null:
		return false
	_deferred = true
	tree.process_frame.connect(
		func() -> void:
			_deferred = false
			announce(),
		CONNECT_ONE_SHOT
	)
	return true


static func detected_device() -> float:
	if DisplayServer.get_name() == "headless":
		return 1.0
	var screen: int = DisplayServer.window_get_current_screen()
	if OS.get_name() in ["macOS", "iOS"]:
		return DisplayServer.screen_get_scale(screen)
	return DisplayServer.screen_get_dpi(screen) / (160.0 if OS.has_feature("mobile") else 96.0)


## 宪法单位：物理点或桌面设计单位。用户偏好只在明确需要的地方乘一次。
static func ui_unit() -> float:
	return device_factor if mobile_layout else viewport_factor


static func ui_px(units: float) -> int:
	return roundi(units * ui_unit())


## 居中决策窗。实测内容和已扣键盘、提示带的可用高度都传视口 px。
static func decision_height(content_px: float, available_px: float) -> int:
	var budget := ui_unit() * maxf(1, user_factor)
	var goal := maxf(0.58 * available_px, minf(264 * budget, 0.92 * available_px))
	var limit := minf(available_px - 16 * ui_unit(), minf(420 * budget, goal))
	return maxi(0, mini(ceili(content_px), floori(limit)))


## v1.2 角色上限，比例以控制安全区为准。room 已扣顶栏、键盘及立绘。
static func popup_limit(
	role: HdOverlayCard.Role, safe: Vector2, room: Vector2, long_list := false
) -> Vector2:
	var compact := is_compact()
	var overview := role == HdOverlayCard.Role.OVERVIEW
	var ratio := Vector2(0.72, 0.72) if overview else Vector2(0.56, 0.54)
	var units := Vector2(760, 480) if overview else Vector2(520, 364)
	if compact:
		ratio = Vector2(0.76, 0.76) if overview else Vector2(0.68, 0.70)
		units = Vector2(600, 252) if overview else Vector2(440, 228)
		if long_list and overview:
			ratio.y = 0.90
			units.y = 320
	return room.min(safe * ratio).min((units * ui_unit()).round()).floor().max(Vector2.ZERO)


static func popup_pad() -> int:
	return ui_px(10 if is_compact() else 12)


static func popup_gap() -> int:
	return ui_px(4 if is_compact() else 6)


static func px(pt: float) -> float:
	return ceilf(pt * factor)


static func target(pt: float = 44.0) -> float:
	if not touch_probe.call():
		return ceilf(pt * factor)
	return ceilf(maxf(pt * factor, 44.0 * device_factor))


## 只用于文本操作，图标、步进和数字格保留各自的热区。
static func pill_minimum(
	height: float = -1.0, ratio: float = 2.2, min_width: float = 0.0
) -> Vector2:
	var h: float = target() if height <= 0.0 else height
	var w: float = maxf(ceilf(h * ratio), min_width)
	return Vector2(w, h)


## 沿用设计宽度，移动端按最终触控高度补足宽度。
static func text_minimum(design: Vector2) -> Vector2:
	if not mobile_layout and not touch_probe.call():
		return design
	var height: float = ceilf(maxf(design.y, target())) if mobile_layout else design.y
	return pill_minimum(height, 2.2, design.x)


static func font_size(pt: float = 24.0) -> int:
	return ceili(maxf(pt * factor, 12.0 * device_factor))


static func size(width: float, height: float) -> Vector2:
	return Vector2(px(width), px(height))


static func touch_minimum(control: Control, points: Vector2 = Vector2(44, 44)) -> void:
	control.set_meta(&"ui_logical_minimum", points)
	control.custom_minimum_size = Vector2(target(points.x), target(points.y))


static func control_minimum(control: Control, points: Vector2) -> void:
	control.set_meta(&"ui_logical_minimum", points)
	control.custom_minimum_size = size(points.x, points.y)


static func control_constant(control: Control, key: StringName, points: float) -> void:
	control.set_meta(StringName("ui_logical_" + key), points)
	control.add_theme_constant_override(key, ceili(px(points)))


static func control_font(control: Control, points: float = 24.0) -> void:
	control.set_meta(&"ui_logical_font", points)
	control.add_theme_font_size_override(&"font_size", font_size(points))


# 跨屏/偏好刷新已有Control；新控件用px/target创建，不缩放Node2D原图。
static func rescale_controls(root: Node, ratio: float) -> void:
	# 新着装件持有原始规格，自行重采样。避免从已取整的像素反推旧版设计值。
	if root.has_meta(&"ui_dress"):
		var dress: Callable = root.get_meta(&"ui_dress")
		dress.call()
	elif root is Control:
		var control: Control = root as Control
		var old_factor: float = factor / ratio
		var touch: bool = control is BaseButton or control is LineEdit or control is SpinBox
		if not control.has_meta(&"ui_logical_minimum"):
			var logical: Vector2 = control.custom_minimum_size / old_factor
			if touch:
				# 旧控件尚未登记设计值时，按变更前设备倍率识别已夹取的物理下限。
				if control.custom_minimum_size.x <= ceilf(44.0 * _previous_device_factor):
					logical.x = 44.0
				if control.custom_minimum_size.y <= ceilf(44.0 * _previous_device_factor):
					logical.y = 44.0
			control.set_meta(&"ui_logical_minimum", logical)
		var baseline: Vector2 = control.get_meta(&"ui_logical_minimum")
		control.custom_minimum_size = Vector2(
			ceilf(baseline.x * factor), ceilf(baseline.y * factor)
		)
		if touch:
			control.custom_minimum_size = control.custom_minimum_size.max(Vector2.ONE * target())
		if control.has_theme_font_size_override(&"font_size"):
			var points: float = control.get_theme_font_size(&"font_size") / old_factor
			if control.get_theme_font_size(&"font_size") <= ceili(12.0 * _previous_device_factor):
				points = 12.0
			if not control.has_meta(&"ui_logical_font"):
				control.set_meta(&"ui_logical_font", points)
			var logical_font: float = control.get_meta(&"ui_logical_font")
			control.add_theme_font_size_override(&"font_size", font_size(logical_font))
		for key: StringName in [
			&"separation",
			&"h_separation",
			&"v_separation",
			&"margin_left",
			&"margin_right",
			&"margin_top",
			&"margin_bottom",
			&"icon_max_width"
		]:
			if control.has_theme_constant_override(key):
				var meta_key: StringName = StringName("ui_logical_" + key)
				if not control.has_meta(meta_key):
					control.set_meta(meta_key, control.get_theme_constant(key) / old_factor)
				var points: float = control.get_meta(meta_key)
				control.add_theme_constant_override(key, ceili(points * factor))
	for child: Node in root.get_children():
		rescale_controls(child, ratio)
	if root.has_method("refresh_ui_scale"):
		root.call("refresh_ui_scale")
