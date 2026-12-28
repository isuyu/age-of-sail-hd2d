# 宪法 v1.1：切角牌面、内沿和独立焦点。只在创建样式时构造资源。
class_name HdSurface
extends StyleBox

const MARKER_INK := Color("99571f")
var body: StyleBoxFlat
var inner: StyleBoxFlat
var grain: StyleBoxTexture
## 黄铜切图有一圈烘焙投影，保留其原有扩展边距。
var baked_edge := false
var top: Color = Color.TRANSPARENT
var bottom: Color = Color.TRANSPARENT
var marker: int = 0
var _inset := Vector2.ZERO


func _init(
	fill: Color = Color.TRANSPARENT, edge: Color = Color.TRANSPARENT, width: int = 1
) -> void:
	body = _line(edge, width)
	body.bg_color = fill
	body.draw_center = fill.a > 0
	set_content_margin_all(0)


static func _line(color: Color, width: int) -> StyleBoxFlat:
	var line := StyleBoxFlat.new()
	line.draw_center = false
	line.border_color = color
	line.set_border_width_all(width)
	line.corner_detail = 1
	line.set_corner_radius_all(3)
	line.anti_aliasing = false
	return line


func inner_line(color: Color, width: int = 1) -> void:
	inner = _line(color, width)
	inner.set_corner_radius_all(2)


## 牌面内收不改变热区。方钮两轴同收。
func inset_skin(inset: Vector2) -> void:
	_inset = inset.max(Vector2.ZERO)
	emit_changed()


func face_rect(area: Rect2) -> Rect2:
	return Rect2(area.position + _inset, (area.size - 2 * _inset).max(Vector2.ZERO))


func _get_draw_rect(area: Rect2) -> Rect2:
	var face := face_rect(area)
	if baked_edge and grain != null:
		return face.grow_individual(
			grain.expand_margin_left,
			grain.expand_margin_top,
			grain.expand_margin_right,
			grain.expand_margin_bottom
		)
	if body.shadow_size == 0:
		return face
	return face.merge(Rect2(face.position + body.shadow_offset, face.size).grow(body.shadow_size))


func _draw(canvas: RID, area: Rect2) -> void:
	var face := face_rect(area)
	if not face.has_area():
		return
	body.draw(canvas, face)
	if baked_edge and grain != null:
		grain.draw(canvas, face)
		return
	var inside := face.grow(-body.border_width_top)
	if not inside.has_area():
		return
	if grain != null:
		grain.draw(canvas, inside.grow(-1))
	if inner != null:
		inner.draw(canvas, inside)
	if top.a > 0 and inside.size.x > 6:
		var x := inside.position.x + 3
		var w := inside.size.x - 6
		RenderingServer.canvas_item_add_rect(canvas, Rect2(x, inside.position.y + 1, w, 1), top)
		RenderingServer.canvas_item_add_rect(canvas, Rect2(x, inside.end.y - 3, w, 2), bottom)
	if marker > 0:
		RenderingServer.canvas_item_add_rect(
			canvas,
			Rect2(inside.position.x, inside.position.y + 2, marker, inside.size.y - 4),
			MARKER_INK
		)
