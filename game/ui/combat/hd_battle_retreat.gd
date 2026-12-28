# A2 海战子层帧 11、12（定稿 local/ui-spec/a2-battle/final/11、12，用户 11-11 选 B）：撤退的界面部分。
# 帧 11：船旁海图气泡（纸尖指向船）写原版问句，是／否两钮、默认“否”；
# 船到场外画金色撤退箭头（V6）。帧 12：左上羊皮纸小横幅“N号舰 撤出战场／点击跳过”。
# 只是画面：问句文字、作答值都由视图转来、交回视图，不读 core。
class_name HdBattleRetreat
extends Control

## 气泡作答：true 为“是”。
signal answered(yes: bool)
## 横幅期间点击或按确认、取消键：跳过离场演出。
signal skipped

## V6 撤退箭头（1920 像素）：颜色、不透明度、杆宽、箭头长与两翼宽、外发光。
const ARROW_COLOR: Color = Color8(197, 152, 84, 230)
const ARROW_SHAFT: float = 14.0
const ARROW_HEAD: float = 34.0
const ARROW_WINGS: float = 30.0
const ARROW_GLOW: float = 8.0
## 撤退箭头切图（用户 11-16 否决程序画的黄箭头，选定生图 B 款浮雕厚金，美术 #1402）：192×128 朝左，
## 锚点＝箭尖 (10, 64)，箭身 172 像素；引擎绕锚点按撤退方向旋转，等比缩到箭身 ARROW_FROM～ARROW_TO 的长度。
## 没交付时程序画。
const ARROW_KEY: String = "battle_menu.retreat_arrow"
const ARROW_ANCHOR: Vector2 = Vector2(10, 64)
const ARROW_BODY: float = 172.0
## 描边：深金、宽 3。
const ARROW_EDGE: Color = Color8(150, 98, 24, 240)
const ARROW_RIM: float = 3.0
## 箭头起止离船心的距离。
const ARROW_FROM: float = 66.0
const ARROW_TO: float = 150.0
## 气泡版式（帧 11：418×168，离船身包围盒 40（尖伸出 34），左右放时略高于船心）。
const BUBBLE: Vector2 = Vector2(418, 168)
const BUBBLE_GAP: float = 40.0
const BUBBLE_LIFT: float = 26.0
## 避让时其他船包围盒外扩的留白（帆角、底圈的阴影也别压）。
const OTHER_MARGIN: float = 10.0
const QUESTION: float = 30.0
const BUTTON: Vector2 = Vector2(146, 54)
const BUBBLE_PAD := 18.0
const BUTTON_GAP := 30.0
const POINTER: Vector2 = Vector2(48, 36)
## 横幅版式（帧 12：左上 (60,150)，360×95）。
const BANNER: Rect2 = Rect2(60, 150, 360, 95)
const BANNER_TITLE: float = 30.0
const BANNER_HINT: float = 18.0
const INK: Color = Color("3b2416")
const HINT_INK: Color = ParchmentSkin.MUTED

## 宿主面板：偏好打开时（paused）不接键。
var host: HdCombatHud
var bubble: PanelContainer
var question: Label
var yes_button: Button
var no_button: Button
var pointer: TextureRect
var banner: PanelContainer
var banner_title: Label
var banner_hint: Label
var arrow_layer: Control = Control.new()
## 撤退箭头切图（朝左）；null 时程序画。
var arrow_texture: Texture2D
var asking: bool = false
## 气泡放在船的哪一侧：0 右、1 左、2 上、3 下。
var placement: int = 0
var _arrow: PackedVector2Array = []
var _ship: Vector2 = Vector2.ZERO
var _ship_box: Rect2 = Rect2()
var _others: Array[Rect2] = []
var _blocked: Array[Rect2] = []
var _k: float = 1.0
var _metrics: Vector3


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(arrow_layer)
	arrow_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow_layer.draw.connect(_draw_arrow)
	bubble = PanelContainer.new()
	bubble.hide()
	add_child(bubble)
	var column: VBoxContainer = VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	bubble.add_child(column)
	question = Label.new()
	question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(question)
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(row)
	yes_button = Button.new()
	no_button = Button.new()
	for button: Button in [yes_button, no_button]:
		MenuFocus.follow_pointer(
			button, func() -> bool: return asking and (host == null or not host.paused)
		)
		button.focus_mode = Control.FOCUS_ALL
		row.add_child(button)
	yes_button.pressed.connect(_answer.bind(true))
	no_button.pressed.connect(_answer.bind(false))
	pointer = TextureRect.new()
	pointer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pointer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pointer.hide()
	add_child(pointer)
	banner = PanelContainer.new()
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.hide()
	add_child(banner)
	var lines: VBoxContainer = VBoxContainer.new()
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override(&"separation", 0)
	banner.add_child(lines)
	banner_title = Label.new()
	banner_hint = Label.new()
	for line: Label in [banner_title, banner_hint]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.add_child(line)


## 宿主换切图或倍率时调用。
func set_art(art: ArtResolver, k: float) -> void:
	if UiScale.mobile_layout:
		_metrics = Vector3(k, UiScale.device_factor, UiScale.target())
		k = clampf(k, 0.48 * UiScale.device_factor, 0.74 * UiScale.device_factor)
	_k = k
	if art == null:
		return
	var frame: StyleBox = HdBattleSkin.frame(k)
	frame.set_content_margin_all(BUBBLE_PAD * k)
	bubble.add_theme_stylebox_override(&"panel", frame)
	# 行底切图自带的内容边距会把钮撑高：按钮高度按定稿（54）定，只留左右字距。
	var styles := HdBattleSkin.rows(art, k, 12 * k)
	for button: Button in [yes_button, no_button]:
		if UiScale.mobile_layout:
			HdBattleSkin.action(button, art, button == yes_button, k)
			button.custom_minimum_size = HdCombatHud.touch_action_size(BUTTON.y * k)
			continue
		HdBattleSkin.dress(button, styles)
		button.add_theme_font_override(&"font", UiSkinHd.font(true))
		button.add_theme_font_size_override(&"font_size", ceili(QUESTION * k))
		button.custom_minimum_size = BUTTON * k
	(yes_button.get_parent() as HBoxContainer).add_theme_constant_override(
		&"separation", roundi(BUTTON_GAP * k)
	)
	(question.get_parent() as VBoxContainer).add_theme_constant_override(
		&"separation", roundi(14.0 * k)
	)
	question.add_theme_font_override(&"font", UiSkinHd.font(true))
	question.add_theme_font_size_override(&"font_size", ceili(QUESTION * k))
	question.add_theme_color_override(&"font_color", INK)
	pointer.texture = UiSkinHd.texture(art, "panel.s.pointer")
	var arrow_id: StringName = StringName("ui:hd2d." + ARROW_KEY)
	arrow_texture = (
		art.resolve(arrow_id, &"shared") as Texture2D
		if not art.asset_path(arrow_id, &"shared").is_empty()
		else null
	)
	# 撤出横幅照定稿 360×95 收小。
	var paper: StyleBox = HdBattleSkin.frame(k)
	paper.set_content_margin_all(8.0 * k)
	banner.add_theme_stylebox_override(&"panel", paper)
	banner_title.add_theme_font_override(&"font", UiSkinHd.serif(true))
	banner_title.add_theme_font_size_override(&"font_size", ceili(BANNER_TITLE * k))
	banner_title.add_theme_color_override(&"font_color", INK)
	banner_hint.add_theme_font_override(&"font", UiSkinHd.serif(false))
	banner_hint.add_theme_font_size_override(&"font_size", ceili(BANNER_HINT * k))
	if UiScale.mobile_layout:
		banner_hint.add_theme_font_size_override(
			&"font_size", ceili(maxf(12 * UiScale.device_factor, BANNER_HINT * k))
		)
	banner_hint.add_theme_color_override(&"font_color", HINT_INK)
	_place_banner()
	if asking:
		_place_bubble()


## 打开前也要检查倍率。换档时气泡可能还没有显示。
func fit_mobile() -> void:
	if not UiScale.mobile_layout or host == null:
		return
	var k := UiScale.factor / 1.5
	if _metrics != Vector3(k, UiScale.device_factor, UiScale.target()):
		set_art(host.art, k)
	elif asking:
		_place_bubble()
	elif banner.visible:
		_place_banner()


## 帧 11：ship 为船在屏幕上的位置，ship_box 为船身（含帆）在屏幕上的包围盒，others 为其余船的包围盒，
## outward 为从船指向场外的屏幕方向（零向量时不画箭头）。默认焦点在“否”。
func ask(
	ship: Vector2,
	ship_box: Rect2,
	others: Array[Rect2],
	blocked: Array[Rect2],
	outward: Vector2,
	text: String,
	yes: String,
	no: String
) -> void:
	fit_mobile()
	asking = true
	_ship = ship
	_ship_box = ship_box
	_others = others
	_blocked = blocked
	bubble.show()
	_refresh_blocked()
	question.text = text
	yes_button.text = UiSkinHd.tighten(yes)
	no_button.text = UiSkinHd.tighten(no)
	# outward 为零：只问不画箭头（帧 05 移动后取消攻击的确认）。
	_arrow = PackedVector2Array()
	if outward.length() > 0.0:
		for way: Vector2 in directions(outward.normalized()):
			_arrow = _fit_arrow(way)
			if _arrow.size() == 2:
				break
	pointer.show()
	_place_bubble()
	no_button.grab_focus.call_deferred()
	arrow_layer.queue_redraw()


## 极大倍率下舰栏会封住正南方向，允许向两侧斜指出界；船的离场航向仍由原有逻辑决定。
static func directions(outward: Vector2) -> Array[Vector2]:
	return [outward, outward.rotated(-PI / 4.0), outward.rotated(PI / 4.0)]


func _fit_arrow(way: Vector2) -> PackedVector2Array:
	var start: Vector2 = _ship + way * ARROW_FROM * _k
	var screen: Rect2 = get_viewport_rect()
	if UiScale.mobile_layout:
		screen = DisplayLayout.control_safe_rect(screen.size)
	for length: int in range(int(ARROW_TO), int(ARROW_FROM + ARROW_HEAD), -1):
		var tip: Vector2 = _ship + way * length * _k
		var box: Rect2 = arrow_bounds(start, tip, _k)
		if not screen.encloses(box):
			continue
		if not _blocked.any(func(panel: Rect2) -> bool: return panel.intersects(box)):
			return PackedVector2Array([start, tip])
	return PackedVector2Array()


## 同时包含切图透明边和程序箭头外发光，短箭也保留完整箭头宽度。
static func arrow_bounds(start: Vector2, tip: Vector2, k: float) -> Rect2:
	var side: Vector2 = (tip - start).normalized().orthogonal().abs()
	var pad: Vector2 = (side * ARROW_WINGS + Vector2.ONE * (ARROW_GLOW + 3.0)) * k
	return Rect2(start.min(tip) - pad, (tip - start).abs() + pad * 2.0)


func close_ask() -> void:
	asking = false
	bubble.hide()
	pointer.hide()
	_arrow = PackedVector2Array()
	arrow_layer.queue_redraw()


## 帧 12：撤出横幅；hide_banner 收起。
func show_banner(title: String, hint: String) -> void:
	fit_mobile()
	banner_title.text = title
	banner_hint.text = hint
	banner.show()
	_place_banner()


func hide_banner() -> void:
	banner.hide()


func _refresh_blocked() -> void:
	var hud := host as HdBattleHud
	if UiScale.mobile_layout and hud != null:
		# 指令已收起，原先预留的整列不再挡住气泡候选位置。
		_blocked = hud.visible_keepouts()
		var safe := DisplayLayout.control_safe_rect(get_viewport_rect().size)
		var slot := PreferenceGear.slot_width()
		_blocked.append(Rect2(safe.end.x - slot, safe.position.y, slot, slot))


## 气泡避开船身：右、左、上、下四侧（离船包围盒 BUBBLE_GAP），每侧再沿边滑开三分之一、上下两侧再外移一档，
## 整块要在画面内、不压界面面板；取压住其他船（包围盒外扩 OTHER_MARGIN）最少的位置，同样少时按候选顺序。
## 尖贴在靠船的一边、指向船。
func _place_bubble() -> void:
	_refresh_blocked()
	var screen: Rect2 = Rect2(Vector2.ZERO, get_viewport_rect().size)
	var box: Rect2 = _ship_box if _ship_box.has_area() else Rect2(_ship, Vector2.ZERO)
	if UiScale.mobile_layout:
		screen = HdBattleHud._inner(DisplayLayout.control_safe_rect(screen.size))
		_fit_button_spacing(screen, box)
	var size_now := _bubble_size()
	bubble.size = size_now
	if UiScale.mobile_layout:
		size_now = bubble.size
	var gap: float = BUBBLE_GAP * _k
	var middle_y: float = _ship.y - BUBBLE_LIFT * _k - size_now.y * 0.5
	var middle_x: float = _ship.x - size_now.x * 0.5
	var slide: Vector2 = size_now / 3.0
	var sides: Array[int] = []
	var spots: Array[Vector2] = []
	var left: float = box.position.x - gap
	var right: float = box.end.x + gap
	if _arrow.size() == 2:
		var bounds: Rect2 = arrow_bounds(_arrow[0], _arrow[1], _k)
		left = minf(left, bounds.position.x - gap)
		right = maxf(right, bounds.end.x + gap)
	for shift: float in [0.0, -slide.y, slide.y]:
		sides.append_array([0, 1])
		spots.append(Vector2(right, middle_y + shift))
		spots.append(Vector2(left - size_now.x, middle_y + shift))
	for away: float in [0.0, gap * 1.5]:
		for shift: float in [0.0, -slide.x, slide.x]:
			sides.append_array([2, 3])
			spots.append(Vector2(middle_x + shift, box.position.y - gap - away - size_now.y))
			spots.append(Vector2(middle_x + shift, box.end.y + gap + away))
	if UiScale.mobile_layout:
		# 边缘船的候选位置沿同侧平移；中间没有足够空间时优先让出船身和舰况。
		for index: int in spots.size():
			spots[index] = spots[index].clamp(screen.position, screen.end - size_now)
		for x: float in [screen.position.x, screen.end.x - size_now.x]:
			var y := clampf(middle_y, screen.position.y, screen.end.y - size_now.y)
			sides.append(0 if x > _ship.x else 1)
			spots.append(Vector2(x, y))
	var best: int = -1
	var best_cost: float = INF
	for index: int in spots.size():
		var rect: Rect2 = Rect2(spots[index], size_now)
		if not screen.encloses(rect):
			continue
		# 压到界面面板（顶栏、指令框、舰栏）的位置只在别无选择时用。
		var cost: float = 0.0
		if UiScale.mobile_layout:
			if rect.intersects(box) or rect.has_point(_ship):
				cost += 1.0e8
			if not _points_at_ship(rect, sides[index]):
				cost += 1.0e6
		if _arrow.size() == 2 and rect.intersects(arrow_bounds(_arrow[0], _arrow[1], _k)):
			cost += 1.0e7
		for panel: Rect2 in _blocked:
			if rect.intersects(panel):
				cost += 1.0e7
		for other: Rect2 in _others:
			cost += rect.intersection(other.grow(OTHER_MARGIN * _k)).get_area()
		if cost < best_cost - 0.5:
			best = index
			best_cost = cost
	if best < 0:
		# 全部出屏（极小窗口）：退回右侧并夹进画面。
		best = 0
		spots[0] = spots[0].clamp(screen.position, screen.end - size_now)
	placement = sides[best]
	bubble.position = spots[best]
	_place_pointer(size_now)


## 船在窄屏中央时，固定的横向留白会把问句挤到舰况栏上。先为两个完整热区留位，
## 再按船身较宽一侧的空间分配左右边距与钮间距。下次换船时重新按原始间距计算。
func _fit_button_spacing(screen: Rect2, ship: Rect2) -> void:
	if not bubble.has_theme_stylebox_override(&"panel"):
		return
	var room := maxf(ship.position.x - screen.position.x, screen.end.x - ship.end.x)
	var cells := yes_button.get_combined_minimum_size().x + no_button.get_combined_minimum_size().x
	var spare := room - cells - BUBBLE_GAP * _k
	var pad := clampf(floorf(spare / 3), 10 * _k, BUBBLE_PAD * _k)
	var gap := clampi(floori(spare - 2 * pad), ceili(10 * _k), roundi(BUTTON_GAP * _k))
	var frame := bubble.get_theme_stylebox(&"panel")
	frame.content_margin_left = pad
	frame.content_margin_right = pad
	(yes_button.get_parent() as HBoxContainer).add_theme_constant_override(&"separation", gap)


func _points_at_ship(rect: Rect2, side: int) -> bool:
	match side:
		0:
			return rect.position.x >= _ship.x
		1:
			return rect.end.x <= _ship.x
		2:
			return rect.end.y <= _ship.y
		_:
			return rect.position.y >= _ship.y


## 气泡尺寸：宽按问句字宽加两侧各约一个字宽的留白（再加框的内边距），不小于定稿的 418；高按定稿。
func _bubble_size() -> Vector2:
	var font: Font = question.get_theme_font(&"font")
	var font_size: int = question.get_theme_font_size(&"font_size")
	var text: float = (
		font.get_string_size(question.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	)
	var frame: StyleBox = bubble.get_theme_stylebox(&"panel")
	var inner: float = (
		frame.get_margin(SIDE_LEFT) + frame.get_margin(SIDE_RIGHT) if frame != null else 0.0
	)
	var width: float = text + inner + 2.0 * QUESTION * _k
	if UiScale.mobile_layout:
		var minimum := bubble.get_combined_minimum_size()
		return Vector2(maxf(width, BUBBLE.x * _k), minimum.y).ceil().max(minimum)
	return Vector2(maxf(BUBBLE.x * _k, ceilf(width)), BUBBLE.y * _k)


## 切图尖朝上；右侧气泡的尖朝左（-90°）、左侧朝右（90°）、上方朝下（180°）、下方朝上（0°）。
## 旋转后尖的底边贴在气泡边线上（切图高 36 的底边与框线接缝）。
func _place_pointer(size_now: Vector2) -> void:
	var tip: Vector2 = POINTER * _k
	pointer.size = tip
	pointer.pivot_offset = tip * 0.5
	var turns: Array[float] = [-PI * 0.5, PI * 0.5, PI, 0.0]
	pointer.rotation = turns[placement]
	var area: Rect2 = Rect2(bubble.position, size_now)
	var seam: float = tip.y * 0.5 - 2.0 * _k
	var along_y: float = clampf(_ship.y, area.position.y + tip.x, area.end.y - tip.x)
	var along_x: float = clampf(_ship.x, area.position.x + tip.x, area.end.x - tip.x)
	var centers: Array[Vector2] = [
		Vector2(area.position.x - seam, along_y),
		Vector2(area.end.x + seam, along_y),
		Vector2(along_x, area.end.y + seam),
		Vector2(along_x, area.position.y - seam),
	]
	pointer.position = centers[placement] - tip * 0.5


func _place_banner() -> void:
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport_rect().size)
	banner.position = safe.position + BANNER.position * _k
	banner.size = BANNER.size * _k
	if UiScale.mobile_layout:
		var room := HdBattleHud._inner(DisplayLayout.control_safe_rect(get_viewport_rect().size))
		var hud := host as HdBattleHud
		banner.position = room.position
		if hud != null:
			banner.position.y = maxf(room.position.y, hud.message.get_rect().end.y + ceilf(16 * _k))


func _draw_arrow() -> void:
	if _arrow.size() < 2:
		return
	var start: Vector2 = _arrow[0]
	var tip: Vector2 = _arrow[1]
	if arrow_texture != null:
		_draw_arrow_texture(start, tip)
		return
	var way: Vector2 = (tip - start).normalized()
	var side: Vector2 = Vector2(-way.y, way.x)
	var neck: Vector2 = tip - way * ARROW_HEAD * _k
	var head: PackedVector2Array = PackedVector2Array(
		[tip, neck + side * ARROW_WINGS * _k, neck - side * ARROW_WINGS * _k]
	)
	var outline: PackedVector2Array = head.duplicate()
	outline.append(tip)
	# 外发光：同色由宽到窄叠几层淡线（V6 外发光 8）。
	for layer: int in 4:
		var spread: float = ARROW_GLOW * _k * (4 - layer) / 4.0
		var glow: Color = Color(ARROW_COLOR, 0.08)
		arrow_layer.draw_line(start, neck, glow, ARROW_SHAFT * _k + spread * 2.0, true)
		arrow_layer.draw_polyline(outline, glow, spread * 2.0 + 1.0, true)
	# 金色描边箭头（定稿帧 11）：深金描边，再画金色箭身。
	var rim: float = ARROW_RIM * _k
	arrow_layer.draw_line(
		start, neck + way * 2.0 * _k, ARROW_EDGE, ARROW_SHAFT * _k + rim * 2.0, true
	)
	arrow_layer.draw_polyline(outline, ARROW_EDGE, rim * 2.0, true)
	arrow_layer.draw_colored_polygon(head, ARROW_EDGE)
	arrow_layer.draw_line(start, neck + way * 2.0 * _k, ARROW_COLOR, ARROW_SHAFT * _k, true)
	arrow_layer.draw_colored_polygon(_inset(head, rim), ARROW_COLOR)


## 切图箭头：锚点（箭尖）放在 tip，绕锚点转到撤退方向（切图朝左＝角度 π），等比缩到箭身等于 start→tip。
func _draw_arrow_texture(start: Vector2, tip: Vector2) -> void:
	var ratio: float = start.distance_to(tip) / ARROW_BODY
	arrow_layer.draw_set_transform(tip, (tip - start).angle() - PI, Vector2.ONE * ratio)
	arrow_layer.draw_texture(arrow_texture, -ARROW_ANCHOR, Color("dfd5c9"))
	arrow_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 三角形向重心收进 inset 像素（描边内的箭头填色）。
static func _inset(points: PackedVector2Array, inset: float) -> PackedVector2Array:
	var center: Vector2 = (points[0] + points[1] + points[2]) / 3.0
	var result: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in points:
		var reach: float = point.distance_to(center)
		result.append(center.lerp(point, maxf(0.0, (reach - inset * 2.0) / reach)))
	return result


func _answer(yes: bool) -> void:
	if not asking:
		return
	close_ask()
	answered.emit(yes)


func _input(event: InputEvent) -> void:
	if host != null and host.paused:
		return
	if banner.visible and not asking:
		var click: bool = event is InputEventMouseButton and event.is_pressed()
		var key: bool = (
			GameInputActions.pressed(event, &"app_confirm", false)
			or GameInputActions.pressed(event, &"app_cancel", false)
		)
		if click or key:
			get_viewport().set_input_as_handled()
			skipped.emit()
		return
	if not asking or event is InputEventMouse:
		return
	if GameInputActions.pressed(event, &"app_cancel", false):
		get_viewport().set_input_as_handled()
		_answer(false)
	elif GameInputActions.pressed(event, &"app_confirm", false):
		get_viewport().set_input_as_handled()
		_answer(yes_button.has_focus())
	else:
		for action: StringName in [&"app_left", &"app_right", &"app_up", &"app_down"]:
			if GameInputActions.pressed(event, action, true):
				get_viewport().set_input_as_handled()
				(no_button if yes_button.has_focus() else yes_button).grab_focus()
				return
