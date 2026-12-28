# 航海仪器共用的铜圈、压边和铆钉。画布保留绘制命令，转向时只移动子层。
extends RefCounted

const WOOD := Color("1e150f")
const BRASS := Color("d3a55e")
const GLINT := Color("ffedb2")
const BRONZE := Color("75441d")
const SHADE := Color("160c07")


static func disk(c: CanvasItem, p: Vector2, r: float, color: Color) -> void:
	c.draw_circle(p, r, color, true, -1, true)


static func ring(c: CanvasItem, p: Vector2, r: float, width: float) -> void:
	# 下缘反光、左上主光，内侧倒角与外缘相反。
	c.draw_arc(p, r, 0, TAU, 96, SHADE, width * 1.35, true)
	c.draw_arc(p, r, 0, TAU, 96, BRONZE, width, true)
	c.draw_arc(p, r, 0, TAU, 96, BRASS, width * .52, true)
	for i: int in 2:
		var a := -2.2 + i * PI
		c.draw_arc(p, r + width * .31, a - 1.15, a + 1.15, 36, BRASS, width * .32, true)
		c.draw_arc(p, r + width * .24, a - .6, a + .6, 24, GLINT, width * .21, true)
		c.draw_arc(p, r - width * .37, a - .7, a + .7, 24, BRONZE, width * .22, true)


static func pin(c: CanvasItem, p: Vector2, r: float) -> void:
	disk(c, p, r, SHADE)
	disk(c, p, r * .85, BRONZE)
	disk(c, p - Vector2.ONE * r * .13, r * .67, BRASS)
	disk(c, p - Vector2.ONE * r * .3, r * .32, GLINT)


static func plate(c: CanvasItem, box: Rect2, u: float) -> void:
	var frame := StyleBoxFlat.new()
	frame.bg_color = WOOD
	frame.border_color = BRONZE
	frame.set_border_width_all(ceili(2 * u))
	frame.set_corner_radius_all(roundi(8 * u))
	frame.shadow_size = ceili(3 * u)
	frame.shadow_offset = Vector2(0, u)
	frame.shadow_color = Color("120b0899")
	c.draw_style_box(frame, box)
	var line := StyleBoxFlat.new()
	line.draw_center = false
	line.set_border_width_all(maxi(1, roundi(u * .65)))
	line.border_color = BRASS
	line.set_corner_radius_all(roundi(6 * u))
	c.draw_style_box(line, box.grow(-2 * u))
	for x: float in [box.position.x + 6 * u, box.end.x - 6 * u]:
		for y: float in [box.position.y + 6 * u, box.end.y - 6 * u]:
			pin(c, Vector2(x, y), 1.65 * u)


static func dial(c: CanvasItem, p: Vector2, r: float) -> void:
	disk(c, p, r, WOOD)
	ring(c, p, r * .92, r * .12)
	for i: int in 32:
		var ray := Vector2.UP.rotated(i * TAU / 32)
		var major := i % 4 == 0
		c.draw_line(
			p + ray * r * (.65 if major else .74),
			p + ray * r * .81,
			GLINT if major else BRASS,
			r * (.05 if major else .025),
			true
		)


static func needle(c: CanvasItem, p: Vector2, dir: int, color: Color, r: float) -> void:
	if dir < 0 or dir > 7:
		return
	var ray := Vector2.UP.rotated(dir * PI / 4)
	var wing := ray.orthogonal() * r * .24
	c.draw_colored_polygon(
		PackedVector2Array([p + wing, p + ray * r, p - wing, p - ray * r * .22]), color
	)
	c.draw_colored_polygon(PackedVector2Array([p + wing, p + ray * r, p]), Color("00000048"))
