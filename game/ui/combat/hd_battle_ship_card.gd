# A2 海战子层帧 16（定稿 local/ui-spec/a2-battle/final/16_敌船详情.png，用户 11-11 选 B）：敌船详情卡。
# 全屏压暗、被查看的敌船聚光（V8），中间羊皮纸卡：卷轴标题、船名＋“敌方”签、船型、提督头像与名字、
# 耐久／舵／帆／水手四条“当前／上限”；桌面用底部提示条，移动端用卡内关闭键。用户 11-16 定（方案 A）：内容照原版
# （InformationPanelRules.enemy_ship），不加原版没有的炮门与能力表，写“提督”不写“船长”。只是画面。
class_name HdBattleShipCard
extends Control

signal closed

## 版式（1920 像素）：卡宽、头像边长、条宽。
const WIDTH: float = 416.0
const FACE: float = 104.0
## 卡顶给卷轴标题让出的空（约半行）。
const HEAD_GAP: float = 22.0
const BAR: float = 210.0
## 压暗与聚光：暗幕不透明度、聚光半径与羽化（1920 像素）。
const DIM: float = 0.62
const SPOT: float = 110.0
const FEATHER: float = 60.0
const BAR_COLORS: Array[String] = ["green", "gold", "gold", "gold"]
const SPOT_SHADER: String = """
shader_type canvas_item;
uniform vec2 center;
uniform float radius;
uniform float feather;
uniform float dim;
void fragment() {
	float d = distance(FRAGCOORD.xy, center);
	COLOR = vec4(0.0, 0.0, 0.0, dim * smoothstep(radius, radius + feather, d));
}
"""

## 宿主面板：偏好打开时（paused）不接键。
var host: HdCombatHud
var shade: ColorRect
var card: PanelContainer
var title: PanelContainer
var name_label: Label
var back_button: Button
var bars: Array[HdProgressBar] = []
var open: bool = false
var _art: ArtResolver
var _k: float = 1.0
var _data: Dictionary
var _anchor: Vector2
var _metrics: Vector3
var _room: Rect2
var _outside: bool = false
var _down: Vector2


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade = ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	var material: ShaderMaterial = ShaderMaterial.new()
	var shader: Shader = Shader.new()
	shader.code = SPOT_SHADER
	material.shader = shader
	shade.material = material
	shade.gui_input.connect(_on_click)
	add_child(shade)
	hide()


func set_art(art: ArtResolver, k: float) -> void:
	_art = art
	_k = k
	_metrics = Vector3.ZERO


## spot：被查看的船在屏幕上的位置（聚光中心）；data 见 Hd2dBattleShipDetail.card_data。
func show_card(spot: Vector2, data: Dictionary) -> void:
	open = true
	if UiScale.mobile_layout:
		_data = data.duplicate()
		_anchor = spot / get_viewport_rect().size.max(Vector2.ONE)
		_metrics = Vector3.ZERO
		_outside = false
		fit_mobile()
		show()
		return
	_spotlight(spot)
	_build(data)
	show()
	_layout()


func _spotlight(spot: Vector2) -> void:
	var material: ShaderMaterial = shade.material as ShaderMaterial
	material.set_shader_parameter("center", spot)
	material.set_shader_parameter("radius", SPOT * _k)
	material.set_shader_parameter("feather", FEATHER * _k)
	material.set_shader_parameter("dim", DIM)


func close() -> void:
	open = false
	_outside = false
	_data.clear()
	hide()
	_clear()


func _clear() -> void:
	bars.clear()
	name_label = null
	back_button = null
	if card != null:
		card.hide()
		card.queue_free()
		card = null
	if title != null:
		title.hide()
		title.queue_free()
		title = null


func _build(data: Dictionary) -> void:
	_clear()
	# 没有美术（无头测试）时退回普通底板。
	card = HdBattleSkin.panel(_art, _k)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.gui_input.connect(_on_click)
	add_child(card)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override(&"separation", roundi(10 * _k))
	card.add_child(column)
	# 卷轴标题压在卡顶：船名一行让出约半行（定稿帧 16）。
	var gap: Control = Control.new()
	gap.custom_minimum_size = Vector2(0, HEAD_GAP * _k)
	column.add_child(gap)
	var profile := column
	var stats := column
	if UiScale.mobile_layout:
		var paper := card.get_theme_stylebox(&"panel")
		paper.set_content_margin_all(22 * _k)
		card.add_theme_stylebox_override(&"panel", paper)
		if UiScale.is_compact():
			var body := HBoxContainer.new()
			body.add_theme_constant_override(&"separation", ceili(30 * _k))
			column.add_child(body)
			profile = _section(body)
			stats = _section(body)
			profile.custom_minimum_size.x = ceilf(224 * UiScale.device_factor)
	var head: HBoxContainer = HBoxContainer.new()
	profile.add_child(head)
	name_label = HdWidgets.line(head, _text(data, "name"), 32, ParchmentSkin.INK, _k, true)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var size_px: int = name_label.get_theme_font_size(&"font_size")
	name_label.custom_minimum_size.y = name_label.get_theme_font(&"font").get_height(size_px)
	var floor_ratio := TextFit.shrink_floor(size_px)
	if UiScale.mobile_layout:
		floor_ratio = (ceili(12 * UiScale.device_factor) + 0.01) / size_px
	TextFit.apply(name_label, TextFit.Mode.SHRINK, floor_ratio, size_px)
	var tag_kind: StringName = data.get("tag_kind", &"paper_warn")
	var tag := HdWidgets.tag(head, _art, _text(data, "side"), tag_kind, _k)
	var kind := HdWidgets.line(profile, _text(data, "type"), 22, ParchmentSkin.MUTED, _k)
	var person: HBoxContainer = HBoxContainer.new()
	person.add_theme_constant_override(&"separation", roundi(18 * _k))
	profile.add_child(person)
	person.add_child(_portrait(data.get("face")))
	var facts: VBoxContainer = VBoxContainer.new()
	facts.alignment = BoxContainer.ALIGNMENT_CENTER
	person.add_child(facts)
	var role := HdWidgets.line(facts, _text(data, "role"), 20, ParchmentSkin.MUTED, _k)
	var admiral := HdWidgets.line(facts, _text(data, "admiral"), 26, ParchmentSkin.INK, _k, true)
	if UiScale.mobile_layout:
		for field: Label in [tag.get_child(0) as Label, kind, role, admiral]:
			_readable(field)
		facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for field: Label in [kind, admiral]:
			var base := field.get_theme_font_size(&"font_size")
			TextFit.apply(
				field, TextFit.Mode.SHRINK, (ceili(12 * UiScale.device_factor) + 0.01) / base, base
			)
	var rows: Variant = data.get("rows", [])
	if rows is Array:
		var list: Array = rows
		for index: int in list.size():
			var row: Variant = list[index]
			if row is Dictionary:
				var fields: Dictionary = row
				_stat(stats, fields, BAR_COLORS[mini(index, BAR_COLORS.size() - 1)])
	title = HdBattleSkin.title(self, _art, _text(data, "title"), _k)
	if UiScale.mobile_layout:
		back_button = HdWidgets.button(column, _art, "", &"secondary", _k, Vector2(216, 60))
		back_button.custom_minimum_size = HdCombatHud.touch_action_size()
		back_button.custom_minimum_size.x = maxf(back_button.custom_minimum_size.x, 216 * _k)
		back_button.add_theme_font_size_override(
			&"font_size", ceili(maxf(14 * UiScale.device_factor, 26 * _k))
		)
		back_button.focus_mode = Control.FOCUS_NONE
		back_button.pressed.connect(_close)
		var hud := host as HdBattleHud
		update_device(hud.hint_strip.device if hud != null else &"touch")


static func _readable(field: Label) -> void:
	var px := maxi(ceili(12 * UiScale.device_factor), field.get_theme_font_size(&"font_size"))
	field.add_theme_font_size_override(&"font_size", px)


func _section(parent: Control) -> VBoxContainer:
	var result := VBoxContainer.new()
	result.alignment = BoxContainer.ALIGNMENT_CENTER
	result.add_theme_constant_override(&"separation", roundi(10 * _k))
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(result)
	return result


func update_device(device: StringName) -> void:
	if back_button != null and host != null:
		var suffix := "pad" if device == &"pad" else "touch"
		back_button.text = host.label(TextRef.ui("battle.ship_card.strip." + suffix))


func _portrait(face: Variant) -> Control:
	var slot: Control = Control.new()
	slot.custom_minimum_size = Vector2.ONE * FACE * _k
	var picture: TextureRect = TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.clip_contents = true
	if face is Texture2D:
		picture.texture = face
	var inset: float = FACE * _k * 10.0 / 128.0
	picture.position = Vector2.ONE * inset
	picture.size = Vector2.ONE * (FACE * _k - inset * 2.0)
	slot.add_child(picture)
	var frame: TextureRect = TextureRect.new()
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.texture = UiSkinHd.texture(_art, "portrait.frame_square") if _art != null else null
	frame.size = Vector2.ONE * FACE * _k
	slot.add_child(frame)
	return slot


func _stat(parent: Control, row: Dictionary, color: String) -> void:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override(&"separation", roundi(10 * _k))
	parent.add_child(line)
	var caption: Label = HdWidgets.line(line, str(row.get("label", "")), 24, ParchmentSkin.INK, _k)
	caption.custom_minimum_size.x = 56 * _k
	var bar: HdProgressBar = HdProgressBar.new()
	bar.ink = ParchmentSkin.INK
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(bar)
	if _art != null:
		HdBattleSkin.meter(bar, _art, color)
	bar.fit(_k)
	bar.bar_width(BAR * _k)
	bar.bar_height(20 * _k)
	bar.value_label.custom_minimum_size.x = 90 * _k
	if UiScale.mobile_layout:
		_readable(caption)
		_readable(bar.value_label)
		caption.custom_minimum_size.x = maxf(56 * _k, 28 * UiScale.device_factor)
		bar.value_label.custom_minimum_size.x = maxf(100 * _k, 62 * UiScale.device_factor)
		if UiScale.is_compact():
			bar.bar_width(98 * _k)
	bar.value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var now: Variant = row.get("value", 0)
	var top: Variant = row.get("max", 0)
	if now is int and top is int:
		var current: int = now
		var limit: int = top
		bar.set_value(current, limit)
	bars.append(bar)


## 纸面和卷轴合组排布。优先让出选船的聚光区，极窄屏无法并排时保持居中。
func fit_mobile() -> void:
	if not open or not UiScale.mobile_layout:
		return
	var screen := get_viewport_rect().size
	var safe := DisplayLayout.control_safe_rect(screen)
	var room := HdBattleHud._inner(safe)
	var hud := host as HdBattleHud
	var dpi := UiScale.device_factor
	if hud != null:
		var bottom := room.end.y
		room.position.y = maxf(room.position.y, hud.top_bar.get_rect().end.y + ceilf(5 * dpi))
		room.size.y = bottom - room.position.y
	var metrics := Vector3(UiScale.factor, dpi, UiScale.target())
	if metrics == _metrics and room == _room:
		return
	_outside = false
	_metrics = metrics
	_room = room
	var compact := UiScale.is_compact()
	_k = (
		clampf(UiScale.factor / 1.5, 0.51 * dpi, 0.60 * dpi)
		if compact
		else clampf(UiScale.factor / 1.5, 0.62 * dpi, 0.85 * dpi)
	)
	var spot := _anchor * screen
	_spotlight(spot)
	_build(_data)
	title.reset_size()
	var crown := ceilf(title.size.y * 0.45)
	card.reset_size()
	var width := maxf(400 * dpi, 690 * _k) if compact else maxf(302 * dpi, 460 * _k)
	card.size.x = minf(width, room.size.x)
	var size_now := card.size + Vector2(0, crown)
	var pos := room.get_center() - size_now / 2
	var clearance := SPOT * _k
	if Rect2(pos, size_now).grow(clearance).has_point(spot):
		if spot.x + clearance + size_now.x <= room.end.x:
			pos.x = room.end.x - size_now.x
		elif spot.x - clearance - size_now.x >= room.position.x:
			pos.x = room.position.x
		elif spot.y + clearance + size_now.y <= room.end.y:
			pos.y = room.end.y - size_now.y
		elif spot.y - clearance - size_now.y >= room.position.y:
			pos.y = room.position.y
		# 光圈边缘放不下时仍给船身让位，避免 4:3 平板大字号把中央目标盖住。
		elif spot.x + 20 * dpi + size_now.x <= room.end.x:
			pos.x = room.end.x - size_now.x
		elif spot.x - 20 * dpi - size_now.x >= room.position.x:
			pos.x = room.position.x
	card.position = pos.round() + Vector2(0, crown)
	title.position = Vector2(card.get_rect().get_center().x - title.size.x / 2, pos.y).round()


func _layout() -> void:
	if card == null:
		return
	var screen: Vector2 = get_viewport_rect().size
	card.reset_size()
	card.size.x = WIDTH * _k
	card.reset_size()
	card.size.x = maxf(card.size.x, WIDTH * _k)
	card.position = ((screen - card.size) * 0.5).round()
	title.reset_size()
	title.position = Vector2(
		card.position.x + (card.size.x - title.size.x) * 0.5, card.position.y - title.size.y * 0.45
	)


static func _text(data: Dictionary, key: String) -> String:
	return str(data.get(key, ""))


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_outside = false


func _on_click(event: InputEvent) -> void:
	if not open or (host != null and host.paused):
		return
	if _outside and event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
		if _down.distance_to(motion.global_position) > 6 * UiScale.device_factor:
			_outside = false
	if event is InputEventMouseButton:
		var click: InputEventMouseButton = event
		if click.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			if click.pressed:
				_down = click.global_position
				_outside = (
					not card.get_global_rect().has_point(_down)
					and not title.get_global_rect().has_point(_down)
				)
			elif _outside:
				_outside = false
				if (
					not click.canceled
					and _down.distance_to(click.global_position) <= 6 * UiScale.device_factor
					and not card.get_global_rect().has_point(click.global_position)
					and not title.get_global_rect().has_point(click.global_position)
				):
					_close()
			return
		if click.pressed and click.button_index == MOUSE_BUTTON_RIGHT:
			accept_event()
			_close()


func _close() -> void:
	if open and (host == null or not host.paused):
		close()
		closed.emit()


func _input(event: InputEvent) -> void:
	if not open or (host != null and host.paused):
		return
	if (
		event is InputEventMouseButton
		and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	):
		return
	if (
		GameInputActions.pressed(event, &"app_cancel", false)
		or GameInputActions.pressed(event, &"app_confirm", false)
	):
		get_viewport().set_input_as_handled()
		_close()
