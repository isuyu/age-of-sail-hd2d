# 船长仪表座。头像和读数共用一个透明热区，海图独立，抽屉与测量铭牌只读。
class_name HdFleetBar
extends Panel

signal chart_requested
signal collapse_changed(collapsed: bool)

const Trim = preload("nautical_trim.gd")
const IVORY := Color("f4e7c8")
const GOLD := Color("ffda86")
const LOW := Color("ff7660")
const WATER := Color("5ce0a8")
const CREW := Color("f0b63a")
const SLOT := Color("0e0906")
const HEIGHT := 64.
const WIDTH := 370.
const COMPACT_WIDTH := 360.
const DRAWER := 84.
const GAP := 8.

static var bar_top: float = INF

var portrait := TextureRect.new()
var name_label := Label.new()
var captions: Array[Label] = []
var bars: Array[HdProgressBar] = []
var weather_label := Label.new()
var speed_label := Label.new()
var wind_label := Label.new()
var current_label := Label.new()
var health_label := Label.new()
var coordinates := Label.new()
var chart_button := Button.new()
var toggle_button := Button.new()
var tags := HBoxContainer.new()
var collapsed: bool = true
var refits: int = 0
var arrangements: int = 0
var _clip := Control.new()
var _extra := Label.new()
var _paper := Panel.new()
var _art: ArtResolver
var _tag_texts: Array = []
var _fitted: Array = []
var _drawer_height := DRAWER
var _unit: float = 1.
var _px: int = 13
var _face_key: String = ""
var _face: Texture2D
var _wind_ink := IVORY
var _current_ink := IVORY
var _wind: int = -1
var _current: int = -1
var _last_safe: Rect2
var _motion: Tween
var _reveal: float = 0.
var _health_ink := WATER
var _quiet := false
var _narrow := false
var _height := HEIGHT
var _coordinate_text := ""
var _titles: Array[String] = []
var _readings: Array[String] = []
var _values: Array[Vector2i] = []
var _batch: int = 0
var _dirty: bool = false


static func reset_collapsed() -> void:
	bar_top = INF


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	add_child(_paper)
	_paper.draw.connect(_draw_detail)
	for label: Label in [name_label, weather_label, health_label, _extra]:
		_paper.add_child(label)
	_paper.add_child(tags)
	add_child(coordinates)
	_clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_clip.draw.connect(
		func() -> void:
			_clip.draw_circle(_clip.size * .5, _clip.size.x * .5, Color.WHITE, true, -1, true)
	)
	add_child(_clip)
	_clip.add_child(portrait)
	portrait.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	for label: Label in [speed_label, wind_label, current_label]:
		add_child(label)
	for index: int in 2:
		var caption := Label.new()
		add_child(caption)
		captions.append(caption)
		var bar := HdProgressBar.new()
		add_child(bar)
		bar.value_label.reparent(self, false)
		bars.append(bar)
	for child: Control in find_children("*", "Control", true, false):
		child.mouse_filter = MOUSE_FILTER_IGNORE
	for button: Button in [chart_button, toggle_button]:
		button.mouse_filter = MOUSE_FILTER_STOP
		button.focus_mode = FOCUS_NONE
		button.clip_text = true
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		for key: StringName in GameHud.PAPER_STATES:
			button.add_theme_stylebox_override(key, StyleBoxEmpty.new())
		button.mouse_entered.connect(queue_redraw)
		button.mouse_exited.connect(queue_redraw)
		add_child(button)
	chart_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chart_button.expand_icon = true
	chart_button.pressed.connect(func() -> void: chart_requested.emit())
	toggle_button.pressed.connect(func() -> void: set_collapsed(not collapsed))
	visibility_changed.connect(_record_top)


func _record_top() -> void:
	bar_top = global_position.y if is_visible_in_tree() else INF
	if coordinates.is_visible_in_tree():
		bar_top = minf(bar_top, coordinates.global_position.y)


func _exit_tree() -> void:
	bar_top = INF


func design_size() -> Vector2:
	var width := 310. if _narrow else (COMPACT_WIDTH if UiScale.is_compact() else WIDTH)
	return (Vector2(width, _height + _reveal * _drawer_height) * _unit).round()


func place_in(safe: Rect2, k: float) -> void:
	var narrow := UiScale.is_compact() and safe.size.x < 620 * UiScale.device_factor
	if narrow != _narrow or _last_safe.size != safe.size:
		_narrow = narrow
		_height = 54. if narrow else HEIGHT
		_last_safe = safe
		_request_layout()
	_last_safe = safe
	fit(k)
	_position_bar()


func _position_bar() -> void:
	var safe := _last_safe
	if safe.has_area():
		if UiScale.is_compact() and is_inside_tree():
			var viewport := get_viewport().get_visible_rect().size
			safe = DisplayLayout.control_safe_rect_from(
				viewport, safe, UiScale.device_factor, true, UiScale.mobile_layout
			)
		var inset := roundf(10 * UiScale.device_factor)
		position = Vector2(safe.position.x + inset, safe.end.y - size.y - inset)
	_record_top()


func close_details() -> void:
	set_collapsed(true)


func set_collapsed(value: bool) -> void:
	if collapsed == value:
		return
	collapsed = value
	if _motion:
		_motion.kill()
	var target := 0. if value else 1.
	# 紧凑屏铭牌和折页共用同一上边缘，动画过程中也不穿过彼此。
	if UiScale.is_compact() and is_visible_in_tree() and coordinates.visible:
		_motion = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_motion.tween_method(_slide, _reveal, target, .16)
	else:
		_slide(target)
	collapse_changed.emit(value)


func _slide(value: float) -> void:
	_reveal = value
	_request_layout()
	_position_bar()


func set_art(art: ArtResolver) -> void:
	_art = art
	_fitted = []


func set_chart_caption(text: String) -> void:
	chart_button.tooltip_text = text
	chart_button.accessibility_name = text


func fit(k: float) -> void:
	var basis: Array = [
		k,
		_art,
		UiSkinHd.font(),
		UiSkinHd.font(true),
		UiScale.device_factor,
		UiScale.form(),
		UiScale.factor
	]
	if basis == _fitted:
		return
	_fitted = basis
	refits += 1
	_px = maxi(UiScale.font_size(13), ceili(13 * UiScale.device_factor))
	_unit = _px / 13.
	if _art != null:
		chart_button.icon = UiSkinHd.icon_or_blank(_art, "info.sea_chart")
		if HdWidgets.has_cut(_art, "panel.s"):
			_paper.add_theme_stylebox_override(
				&"panel", HdPaper.panel(_art, _unit * .68, Vector2.ZERO)
			)
	chart_button.add_theme_constant_override(&"icon_max_width", roundi(32.5 * _unit))
	for label: Label in [name_label, weather_label, _extra]:
		ParchmentSkin.text(label, ParchmentSkin.INK, _px, true)
	ParchmentSkin.text(coordinates, IVORY, _px, true)
	coordinates.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	coordinates.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_build_tags()
	_request_layout()


func set_coordinates(text: String) -> void:
	if _coordinate_text == text:
		return
	_coordinate_text = text
	_locate_plate()


func quiet(value: bool) -> void:
	_quiet = value
	_locate_plate()


func _locate_plate() -> void:
	coordinates.visible = not _quiet and not _coordinate_text.is_empty()
	if coordinates.visible:
		# 右侧还要容纳一整个对白框。窄余量时经纬各成一行，仍在海图右侧。
		var split := not UiScale.is_compact() and _last_safe.size.x < 860 * _unit
		coordinates.text = _coordinate_text.replace(" · ", "\n") if split else _coordinate_text
		coordinates.size = coordinates.get_combined_minimum_size() + Vector2(28, 10) * _unit
		if UiScale.is_compact():
			coordinates.position = Vector2(0, -coordinates.size.y - GAP * _unit)
		else:
			coordinates.position = (
				Vector2(size.x + GAP * _unit, size.y - (_height * _unit + coordinates.size.y) * .5)
				. round()
			)
	_record_top()
	queue_redraw()


func right_edge() -> float:
	var edge := get_global_rect().end.x
	if coordinates.visible:
		edge = maxf(edge, coordinates.get_global_rect().end.x)
	return edge


func _line(label: Label, x: float, y: float, ink: Color, align: float = 0.) -> void:
	ParchmentSkin.text(label, ink, _px, true)
	label.reset_size()
	label.position = Vector2(x - label.size.x * align, y - label.size.y * .5).round()


func begin_update() -> void:
	_batch += 1


func end_update() -> void:
	_batch -= 1
	if _batch == 0 and _dirty:
		_dirty = false
		_arrange()
		_position_bar()


func _request_layout() -> void:
	if _batch > 0:
		_dirty = true
	else:
		_arrange()


func _arrange() -> void:
	arrangements += 1
	if _fitted.is_empty():
		return
	var u := _unit
	_drawer_height = DRAWER
	if not _tag_texts.is_empty() and not _extra.text.is_empty():
		var span := tags.get_combined_minimum_size().x + _extra.get_combined_minimum_size().x
		if span + 36 * u > design_size().x:
			_drawer_height += 25
	size = design_size()
	var mid := size.y - _height * u * .5
	chart_button.size = Vector2.ONE * ceilf(50 * u)
	chart_button.position = (
		Vector2(size.x - chart_button.size.x, mid - chart_button.size.y * .5).round()
	)
	toggle_button.size = Vector2(chart_button.position.x - GAP * u, roundf(_height * u))
	toggle_button.position = Vector2(0, size.y - toggle_button.size.y)
	_clip.size = Vector2.ONE * roundf(47 * u)
	_clip.position = (Vector2(27 * u, mid) - _clip.size * .5).round()
	_clip.queue_redraw()
	var right := toggle_button.size.x - 11 * u
	var left := right - (50 if _narrow else 76) * u
	if not _readings.is_empty():
		wind_label.text = _readings[0].left(1) + _readings[0].right(1) if _narrow else _readings[0]
		current_label.text = (
			_readings[1].left(1) + _readings[1].right(1) if _narrow else _readings[1]
		)
	_line(speed_label, (left + right) * .5, mid - 10 * u, GOLD, .5)
	_line(wind_label, left, mid + 10 * u, _wind_ink)
	_line(current_label, right, mid + 10 * u, _current_ink, 1)
	var end := left - 54 * u
	for i: int in 2:
		var bar := bars[i]
		if i < _titles.size():
			captions[i].text = _titles[i].left(1) if _narrow else _titles[i]
		var y := mid + ((i * 21 - 10.5) if _narrow else (i * 26 - 18.0)) * u
		_line(captions[i], 61 * u, y, IVORY)
		_line(bar.value_label, end, y, LOW if bar._ratio < .25 else IVORY, 1)
		bar.position = Vector2(61 * u, y + 10 * u).round()
		bar.size = Vector2(end - 61 * u, 7.5 * u).round()
	if _narrow:
		var start := 77 * u
		var limit := minf(bars[0].value_label.position.x, bars[1].value_label.position.x) - 2 * u
		for bar: HdProgressBar in bars:
			bar.position = (
				Vector2(start, bar.value_label.get_rect().get_center().y - bar.size.y * .5).round()
			)
			bar.size.x = maxf(1., limit - start)
	if collapsed and _reveal == 0.0:
		_paper.hide()
		tags.hide()
	else:
		_arrange_detail()
	_locate_plate()


func _arrange_detail() -> void:
	var u := _unit
	_paper.visible = _reveal > 0
	_paper.modulate.a = _reveal
	_paper.clip_contents = _reveal < 1.
	_paper.size = Vector2(size.x, roundf((_drawer_height - 3) * u * _reveal))
	var margin := 15 * u
	_line(name_label, margin, 18 * u, ParchmentSkin.INK)
	_line(health_label, size.x - margin - 6 * u, 18 * u, _health_ink, 1)
	tags.visible = _paper.visible and not _tag_texts.is_empty()
	var bottom := tags.visible or not _extra.text.is_empty()
	_line(weather_label, margin, (40 if bottom else 51) * u, ParchmentSkin.INK)
	tags.reset_size()
	tags.position = Vector2(margin, 62 * u - tags.size.y * .5).round()
	_line(_extra, size.x - margin, (_drawer_height - 22) * u, Color("6e170f"), 1)
	_paper.queue_redraw()


func _draw_detail() -> void:
	if not health_label.text.is_empty():
		var rect := health_label.get_rect().grow_individual(6 * _unit, 0, 6 * _unit, 0)
		var pill := StyleBoxFlat.new()
		pill.bg_color = Trim.WOOD
		pill.set_corner_radius_all(roundi(4 * _unit))
		_paper.draw_style_box(pill, rect)


func _draw() -> void:
	if _fitted.is_empty():
		return
	var u := _unit
	var mid := toggle_button.get_rect().get_center().y
	var base := toggle_button.get_rect().grow_individual(-22 * u, -2 * u, 0, -2 * u)
	Trim.plate(self, base, u)
	if coordinates.visible:
		Trim.plate(self, coordinates.get_rect(), u)
	var face_center := Vector2(27 * u, mid)
	Trim.disk(self, face_center, 27 * u, Trim.WOOD)
	Trim.ring(self, face_center, 25 * u, 3.4 * u)
	var tip := face_center + Vector2(20, 19) * u
	Trim.disk(self, tip, 7 * u, Trim.WOOD)
	Trim.ring(self, tip, 6.6 * u, u)
	var arrow := -2 if collapsed else 2
	for x: int in [-1, 1]:
		draw_line(
			tip + Vector2(3 * x, -arrow * .5) * u,
			tip + Vector2(0, arrow * .6) * u,
			GOLD,
			1.5 * u,
			true
		)
	for i: int in bars.size():
		var bar := bars[i]
		var slot := bar.get_rect()
		draw_rect(slot.grow(1), Color("805533"))
		draw_rect(slot, SLOT)
		slot.size.x = roundf(slot.size.x * bar._ratio)
		var fill := WATER if i == 0 else CREW
		draw_rect(slot, LOW if bar._ratio < .25 else fill)
		draw_line(slot.position, Vector2(slot.end.x, slot.position.y), Color("ffffff50"), u)
	var dial := Vector2(toggle_button.size.x - (87 if _narrow else 113) * u, mid)
	Trim.dial(self, dial, 21 * u)
	Trim.needle(self, dial, _wind, _wind_ink, 16 * u)
	Trim.needle(self, dial, _current, _current_ink, 11 * u)
	Trim.pin(self, dial, 3 * u)
	var chart := chart_button.get_rect().get_center()
	Trim.disk(self, chart, 24 * u, Color("56331a") if chart_button.is_hovered() else Trim.WOOD)
	Trim.ring(self, chart, 22.5 * u, 3 * u)
	Trim.ring(self, chart, 19 * u, u)


func set_tags(entries: Array) -> void:
	if entries != _tag_texts:
		_tag_texts = entries.duplicate(true)
		_build_tags()
		_slide(_reveal)


func _build_tags() -> void:
	for child: Node in tags.get_children():
		tags.remove_child(child)
		child.queue_free()
	for entry: Array in _tag_texts:
		var icon := (
			UiSkinHd.icon(_art, str(entry[3])) if entry.size() > 3 and _art != null else null
		)
		var tag := HdWidgets.tag(
			tags, _art, str(entry[0]), &"paper_alert" if entry[1] else &"paper", _unit * .32, icon
		)
		for label: Label in tag.find_children("*", "Label", true, false):
			label.add_theme_font_size_override(&"font_size", _px)


func show_ship(
	face: Texture2D, ship_name: String, values: Array[Vector2i], labels: Array[String] = []
) -> void:
	if (
		portrait.texture == face
		and name_label.text == ship_name
		and _titles == labels
		and _values == values
	):
		return
	_values = values.duplicate()
	_titles = labels.duplicate()
	portrait.texture = face
	name_label.text = ship_name
	toggle_button.accessibility_name = ship_name
	for i: int in mini(values.size(), bars.size()):
		bars[i].set_value(values[i].x, values[i].y)
	_request_layout()


func set_health(text: String, health: int) -> void:
	var ink := LOW if health < SeaGauges.HEALTH_WARN else (GOLD if health < 70 else WATER)
	if health_label.text == text and _health_ink == ink:
		return
	health_label.text = text
	_health_ink = ink
	if not collapsed or _reveal > 0.0:
		_request_layout()


func set_weather(text: String, moved: Array[String]) -> void:
	var extra := " · ".join(moved)
	if weather_label.text == text and _extra.text == extra:
		return
	weather_label.text = text
	_extra.text = extra
	_slide(_reveal)


func set_readings(voyage: VoyageControl, heading: int, speed: int, label: Callable) -> void:
	var bow := -1 if voyage.anchored or voyage.landing_kind != 0 else heading
	var pace := SeaGauges.pace(voyage, speed, label)
	var wind := str(label.call(TextRef.ui("sea.gauge.calm"))).right(1)
	var flow := str(label.call(TextRef.ui("sea.gauge.still"))).right(1)
	var readings: Array[String] = [
		wind + SeaGauges.reading(voyage.wind_direction, voyage.wind_speed),
		flow + SeaGauges.reading(voyage.current_direction, voyage.current_speed)
	]
	var needle := SeaGauges.needle(voyage)
	var direction := voyage.current_direction if voyage.current_speed > 0 else -1
	var wind_ink := SeaGauges.ink(bow, voyage.wind_direction, voyage.wind_speed)
	var current_ink := SeaGauges.ink(bow, voyage.current_direction, voyage.current_speed)
	if (
		speed_label.text == pace
		and readings == _readings
		and needle == _wind
		and direction == _current
		and wind_ink == _wind_ink
		and current_ink == _current_ink
	):
		return
	speed_label.text = pace
	_readings = readings
	_wind = needle
	_current = direction
	_wind_ink = wind_ink
	_current_ink = current_ink
	_request_layout()


## 全舰队合计（只读，不进规则）：[(在役船数, 旗舰 ship_uid), 耐久(当前, 上限), 水手(当前, 上限)]。
## FLEET-10：旗舰取主角任船长的在役船（mod07-ships.md），没有再取第一艘在役船；
## 水手上限取本船人员舱 Ship.crew_capacity（原版 Ship+12，改舱后会变，与舰船面板同口径）。
static func totals(state: GameState, fleet: Fleet) -> Array[Vector2i]:
	var head: Vector2i = Vector2i(0, -1)
	var durability: Vector2i = Vector2i.ZERO
	var crew: Vector2i = Vector2i.ZERO
	var flagship: int = -1
	var hero: int = state.player.hero_id if state.player != null else -1
	for member: FleetShip in fleet.ships:
		var ship: Ship = state.ship(member.ship_uid)
		if member.activity != 1 or ship == null:
			continue
		if head.x == 0:
			head.y = member.ship_uid
		if flagship < 0 and captain(state, member.ship_uid) == hero:
			flagship = member.ship_uid
		head.x += 1
		durability += Vector2i(member.durability, member.max_durability)
		crew += Vector2i(member.crew, ship.crew_capacity)
	if flagship >= 0:
		head.y = flagship
	return [head, durability, crew]


## RC-043：舰队栏头像框取这艘船船长的脸（非主角按头像号取，见 UiSkinHd.person_face）。
static func face(art: ArtResolver, state: GameState, ship_uid: int) -> Texture2D:
	return UiSkinHd.person_face(art, state, captain(state, ship_uid))


## 同 face，带缓存（舰队栏刷新用）。
func face_for(art: ArtResolver, state: GameState, ship_uid: int) -> Texture2D:
	var person: Person = state.person(captain(state, ship_uid))
	if person == null:
		_face_key = ""
		return face(art, state, ship_uid)
	var key: String = (
		"%d:%s:%d" % [person.id, PortraitIds.person(person, person.nation_id), hash(art)]
	)
	if key != _face_key:
		_face_key = key
		_face = face(art, state, ship_uid)
	return _face


## 船的船长人物 id（积载记录 captain_id）；没有积载记录返回 -1。
static func captain(state: GameState, ship_uid: int) -> int:
	for inventory: ShipInventory in state.inventories:
		if inventory.ship_uid == ship_uid:
			return inventory.captain_id
	return -1
