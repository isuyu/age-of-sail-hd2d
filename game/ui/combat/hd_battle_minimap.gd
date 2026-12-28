## 海战总览。海岸只在换战场时烘焙，罗盘与风力常驻，卷动只更新取景框。
class_name HdBattleMinimap
extends Control

signal navigated(cell: Vector2, tap: bool)
signal folded

const FIELD := Vector2(BattleMap.WIDTH, BattleMap.HEIGHT)
const COLORS: Dictionary[StringName, Color] = {
	&"own": Color("4fa3ff"),
	&"ally": Color("5fd08a"),
	&"enemy": Color("e8534a"),
	&"enemy_ally": Color("f2c14e")
}
const GOLD := Color("f5cc5a")
const INK := Color("10202c")
var expanded: bool = not UiScale.is_compact()
var chart: Rect2
var header: Rect2
var footprint: Rect2
var contacts: Array[CombatService.ActiveUnit] = []
var vane: BattleWindVane
var strength: int
var _paper: ImageTexture
var _rim := HdSurface.new(Color("281b153d"), HdBattleSkin.BRASS)
var _wood := HdSurface.new(Color("301c12d9"), HdBattleSkin.BRASS)
var _scale: float
var _pressed := false
var _dragged := false
var _down: Vector2


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_wood.inner_line(Color("f7dd963d"))
	_rim.inner_line(Color("281a11d0"))


func mount(compass: BattleWindVane, classes: PackedByteArray) -> void:
	vane = compass
	vane.reparent(self, false)
	if classes.size() != BattleMap.WIDTH * BattleMap.HEIGHT:
		return
	var image := Image.create_empty(BattleMap.WIDTH, BattleMap.HEIGHT, false, Image.FORMAT_RGBA8)
	for y: int in BattleMap.HEIGHT:
		for x: int in BattleMap.WIDTH:
			var i := y * BattleMap.WIDTH + x
			var edge := false
			for step: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
				var neighbor := Vector2i(x, y) + step
				if Rect2i(0, 0, BattleMap.WIDTH, BattleMap.HEIGHT).has_point(neighbor):
					var other := classes[neighbor.y * BattleMap.WIDTH + neighbor.x]
					if (
						(other == CombatService.TerrainClass.LAND)
						!= (classes[i] == CombatService.TerrainClass.LAND)
					):
						edge = true
			var color := Color("3c6a74d9") if edge else Color("18394cce")
			if classes[i] == CombatService.TerrainClass.LAND:
				color = Color("908058e6")
				if edge:
					color = Color("d7bc82f0")
			elif classes[i] == CombatService.TerrainClass.COAST:
				color = Color("517877d9")
			image.set_pixel(x, y, color)
	_paper = ImageTexture.create_from_image(image)
	queue_redraw()


func fit(at: Vector2, room: Vector2, k: float) -> void:
	var width := 216.0 * k
	if UiScale.mobile_layout:
		width = maxf(168 * k, 116 * UiScale.device_factor)
	var touch_height := 44 * UiScale.device_factor if UiScale.mobile_layout else 0.0
	width = floorf(minf(width, minf(room.x, minf(room.y / 1.30, room.y - touch_height))))
	_scale = width / 216.0
	position = at.round()
	header = Rect2(0, 0, width, maxf(ceilf(touch_height), roundf(76 * _scale)))
	var pad := roundf(9 * _scale)
	chart = Rect2(Vector2(pad, header.end.y + pad), FIELD * ((width - pad * 2) / FIELD.x))
	size = Vector2(width, ceilf(chart.end.y + pad) if expanded else header.size.y)
	if vane != null:
		vane.size = Vector2.ONE * roundf(70 * _scale)
		vane.position = Vector2(pad, (header.size.y - vane.size.y) * 0.5)
		vane.needle.pivot_offset = vane.size * 0.5
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	var motion := event as InputEventMouseMotion
	if click != null and click.button_index == MOUSE_BUTTON_LEFT:
		if click.pressed:
			_pressed = true
			_dragged = false
			_down = click.position
		elif _pressed:
			_pressed = false
			if click.canceled:
				return
			if header.has_point(_down) and header.has_point(click.position):
				expanded = not expanded
				folded.emit()
			elif expanded and chart.has_point(_down):
				navigated.emit((click.position - chart.position) / chart.size * FIELD, not _dragged)
	elif motion != null and _pressed and expanded and chart.has_point(_down):
		if _dragged or _down.distance_to(motion.position) > 4 * UiScale.device_factor:
			_dragged = true
			navigated.emit((motion.position - chart.position) / chart.size * FIELD, false)


func _draw() -> void:
	if not header.has_area():
		return
	draw_style_box(_wood, header)
	var k := _scale
	var center := header.get_center()
	var font := UiSkinHd.serif(true)
	var px := maxi(14, roundi(31 * k))
	var value := str(strength)
	var baseline := center.y + (font.get_ascent(px) - font.get_descent(px)) / 2
	draw_string(
		font,
		Vector2(109 * k, baseline),
		value,
		HORIZONTAL_ALIGNMENT_CENTER,
		35 * k,
		px,
		UiSkinHd.CREAM
	)
	var gold := Color("e4c58c")
	# 黄铜风羽与数字成组，风向由旁边的盘针给出。
	for n: int in 3:
		var end := Vector2((103 - absi(n - 1) * 5) * k, center.y + (n - 1) * 8 * k)
		draw_line(Vector2(85 * k, end.y), end, gold, maxf(1.0, 2 * k), true)
		draw_arc(
			end - Vector2(0, 2 * k), 2 * k, -PI * 0.7, PI * 0.5, 8, gold, maxf(1, 1.8 * k), true
		)
	var divider := Vector2(148 * k, center.y)
	draw_line(
		divider - Vector2(0, 23 * k), divider + Vector2(0, 23 * k), Color("b38a5080"), maxf(1, k)
	)
	for dy: int in [-5, 5]:
		var tip := center + Vector2(73, dy) * k
		var h := 9 * k if expanded else -9 * k
		draw_polyline(
			PackedVector2Array(
				[
					tip + Vector2(-14 * k, h * 0.5),
					tip - Vector2(0, h * 0.5),
					tip + Vector2(14 * k, h * 0.5)
				]
			),
			gold,
			maxf(1.6, 3 * k),
			true
		)
	if not expanded:
		return
	var outer := Rect2(Vector2(0, header.end.y - 1), Vector2(size.x, size.y - header.end.y + 1))
	draw_style_box(_rim, outer)
	draw_rect(outer.grow(-4 * k), Color("e7c5816e"), false, maxf(1, k))
	for corner: Vector2 in [
		chart.position,
		chart.end,
		Vector2(chart.end.x, chart.position.y),
		Vector2(chart.position.x, chart.end.y)
	]:
		var axis := (chart.get_center() - corner).sign()
		draw_line(corner, corner + Vector2(axis.x * 14 * k, 0), gold, 2 * k)
		draw_line(corner, corner + Vector2(0, axis.y * 14 * k), gold, 2 * k)
	if _paper != null:
		draw_texture_rect(_paper, chart, false)
	for n: int in range(1, 4):
		var d := chart.size * n / 4.0
		draw_line(
			chart.position + Vector2(d.x, 0),
			chart.end - Vector2(chart.size.x - d.x, 0),
			Color("efd49e30")
		)
		draw_line(
			chart.position + Vector2(0, d.y),
			chart.end - Vector2(0, chart.size.y - d.y),
			Color("efd49e30")
		)
	draw_rect(chart, Color("e7c581a0"), false, maxf(1, k))
	var box := (
		Rect2(
			chart.position + footprint.position * chart.size / FIELD,
			footprint.size * chart.size / FIELD
		)
		. intersection(chart)
	)
	if box.has_area():
		draw_rect(box, Color("ffffff12"))
		draw_rect(box, Color("ffffffcc"), false, maxf(1.1, 1.6 * k))
	for flag: bool in [false, true]:
		for ship: CombatService.ActiveUnit in contacts:
			if ship.flagship == flag:
				_dot(ship)


func _dot(ship: CombatService.ActiveUnit) -> void:
	var at := chart.position + (Vector2(ship.position) + Vector2(0.5, 0.5)) * chart.size / FIELD
	var k := maxf(_scale, 0.75)
	var radius := (4.4 if ship.flagship else 3.1) * k
	if ship.flagship:
		draw_circle(at, radius + 3.7 * k, INK, true, -1, true)
		draw_circle(at, radius + 2.6 * k, GOLD, true, -1, true)
	draw_circle(at, radius + k, INK, true, -1, true)
	draw_circle(at, radius, COLORS[ship.camp], true, -1, true)
