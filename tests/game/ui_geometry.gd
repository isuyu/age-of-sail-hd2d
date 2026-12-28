# 验收：无（v1.1 只读几何探针，期望值不调用生产布局公式）
class_name UiGeometry
extends RefCounted

## 比例下限、上限、默认高度下限和上限；单位取自规范第三条。
const BANDS := {
	&"popup": Vector4(2.8, 3.6, 38, 38),
	&"single": Vector4(2.8, 3.8, 44, 50),
	&"primary": Vector4(2.6, 3.6, 44, 48),
	&"secondary": Vector4(2.2, 3.6, 44, 48),
	&"compact": Vector4(2.2, 3.0, 44, 44),
	&"footer": Vector4(1.6, 2.8, 44, 44),
	&"tool": Vector4(1.6, 2.4, 40, 44),
	&"tight_tool": Vector4(1.25, 1.6, 40, 44),
	&"square": Vector4(0.95, 1.05, 36, 44),
	&"back": Vector4(2.4, 2.9, 32, 40),
	&"seal": Vector4(2.0, 2.6, 20, 24),
	&"long_seal": Vector4(2.4, 3.2, 20, 24),
	&"tab": Vector4(0, INF, 36, 44),
	&"row": Vector4(0, INF, 44, 50),
	&"detail": Vector4(0, INF, 56, 72),
	&"settings": Vector4(0, INF, 68, 84),
	&"compact_settings": Vector4(0, INF, 56, 64),
	&"short_settings": Vector4(0, INF, 48, 55),
}


static func overlap(a: Rect2, b: Rect2) -> float:
	return a.intersection(b).get_area()


static func _expanded(area: Rect2, box: StyleBox) -> Rect2:
	var left: float = box.get("expand_margin_left")
	var top: float = box.get("expand_margin_top")
	var right: float = box.get("expand_margin_right")
	var bottom: float = box.get("expand_margin_bottom")
	return area.grow_individual(left, top, right, bottom)


static func _style(c: Control) -> StyleBox:
	if c is Button:
		var keys: Array[StringName] = [
			&"normal", &"pressed", &"hover", &"disabled", &"hover_pressed"
		]
		return c.get_theme_stylebox(keys[(c as Button).get_draw_mode()])
	if c is Label:
		return c.get_theme_stylebox(&"normal")
	if c is HSlider:
		return c.get_theme_stylebox(&"slider")
	if c is VScrollBar:
		return c.get_theme_stylebox(&"scroll")
	if c is Panel or c is PanelContainer:
		return c.get_theme_stylebox(&"panel")
	return null


## 坐标统一到各自 Viewport。clip 是命中框经视口及祖先裁剪后的可见部分。
static func rects(c: Control) -> Dictionary:
	var local := Rect2(Vector2.ZERO, c.size)
	var xf := c.get_global_transform_with_canvas()
	var hit := xf * local
	var clip := hit.intersection(c.get_viewport_rect())
	var parent := c.get_parent_control()
	while parent != null:
		if parent.clip_contents:
			var bounds := (
				parent.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, parent.size)
			)
			clip = clip.intersection(bounds)
		parent = parent.get_parent_control()
	var face := local
	var draw := local
	var style := _style(c)
	var known := true
	if style == null:
		known = false
	elif c is HSlider:
		var height := style.get_minimum_size().y
		face = Rect2(0, (local.size.y - height) * 0.5, local.size.x, height)
		var knob := c.get_theme_icon(&"grabber").get_height()
		draw = local.grow_individual(0, (knob - local.size.y) * 0.5, 0, (knob - local.size.y) * 0.5)
		known = style is StyleBoxTexture and (style as StyleBoxTexture).texture != null
	elif style is HdSurface:
		face = (style as HdSurface).face_rect(local)
		draw = (style as HdSurface)._get_draw_rect(local)
	elif style is StyleBoxTexture:
		draw = _expanded(local, style)
		face = draw
		known = (style as StyleBoxTexture).texture != null
	elif style is StyleBoxFlat:
		face = _expanded(local, style)
		var flat := style as StyleBoxFlat
		draw = face.merge(
			Rect2(face.position + flat.shadow_offset, face.size).grow(flat.shadow_size)
		)
	else:
		known = false
	if c.has_focus() and c.has_theme_stylebox_override(&"focus"):
		var ring := c.get_theme_stylebox(&"focus") as HdSurface
		if ring != null:
			draw = draw.merge(ring._get_draw_rect(local))
	return {"hit": hit, "face": xf * face, "draw": xf * draw, "clip": clip, "known": known}


static func _unit() -> float:
	return UiScale.device_factor if UiScale.mobile_layout else UiScale.viewport_factor


static func violations(c: Control, role: StringName, safe: Rect2) -> PackedStringArray:
	var errors := PackedStringArray()
	var areas := rects(c)
	var hit: Rect2 = areas.hit
	var face: Rect2 = areas.face
	var clip: Rect2 = areas.clip
	if not areas.known:
		errors.append("unknown_surface")
	if not safe.grow(0.01).encloses(hit):
		errors.append("unsafe")
	if not clip.grow(0.01).encloses(hit):
		errors.append("clipped")
	if not BANDS.has(role):
		errors.append("unknown_role")
		return errors
	var band: Vector4 = BANDS[role]
	var unit := _unit()
	if not UiScale.mobile_layout and role in [&"single", &"primary", &"secondary"]:
		band.z = 40
		band.w = 46
	var touch: bool = UiScale.mobile_layout or UiScale.touch_probe.call()
	if touch and role not in [&"seal", &"long_seal"]:
		if minf(hit.size.x, hit.size.y) < ceilf(44 * UiScale.device_factor):
			errors.append("hit_small")
	if role == &"square" and absf(hit.size.x - hit.size.y) > hit.size.y * 0.05:
		errors.append("hit_not_square")
	if face.size.x < band.x * face.size.y - 1 or face.size.x > band.y * face.size.y + 1:
		errors.append("face_ratio")
	var low := 1.0 if UiScale.mobile_layout else minf(1, UiScale.user_factor)
	if (
		face.size.y < band.z * unit * low - 1
		or face.size.y > band.w * unit * maxf(1, UiScale.user_factor) + 1
	):
		errors.append("face_height")
	var style := _style(c)
	var flat := (style as HdSurface).body if style is HdSurface else style as StyleBoxFlat
	if flat != null:
		for side: Corner in [
			CORNER_TOP_LEFT, CORNER_TOP_RIGHT, CORNER_BOTTOM_LEFT, CORNER_BOTTOM_RIGHT
		]:
			if flat.get_corner_radius(side) > 3:
				errors.append("round_plate")
				break
	if role == &"secondary":
		if flat != null and (not flat.draw_center or flat.bg_color.a < 0.95):
			errors.append("hollow")
		if style is StyleBoxTexture:
			var image := style as StyleBoxTexture
			var source: Texture2D = style.get_meta(UiSkin.SOURCE_TEXTURE_META, image.texture)
			var pixels := source.get_image() if source != null else null
			if (
				not image.draw_center
				or image.modulate_color.a < 0.95
				or pixels == null
				or pixels.get_pixelv(pixels.get_size() / 2).a < 0.95
			):
				errors.append("hollow")
	return errors


## 两件之间的约束及事件计数必须取自同帧或同一输入序列。
static func pair_errors(a: Control, b: Control, relation: StringName) -> PackedStringArray:
	var first := rects(a)
	var second := rects(b)
	var hit_a: Rect2 = first.hit
	var hit_b: Rect2 = second.hit
	var draw_a: Rect2 = first.draw
	var left: Rect2 = first.face
	var right: Rect2 = second.face
	var errors := PackedStringArray()
	if relation == &"group":
		if absf(left.size.y - right.size.y) > 1:
			errors.append("unequal_height")
		if overlap(hit_a, hit_b) > 0:
			errors.append("hit_overlap")
	elif relation == &"gutter":
		# 桌面透明拖拽边仍属于滚条，不能计入内容沟槽。
		var gap := hit_b.position.x - hit_a.end.x
		if gap < 6 * _unit() - 1 or gap > 8 * _unit() + 1:
			errors.append("gutter")
	elif relation == &"receipt" and overlap(draw_a, hit_b) > 0:
		errors.append("occluded")
	return errors


static func submit_errors(disabled: bool, count: int) -> PackedStringArray:
	var errors := PackedStringArray()
	if disabled and count > 0:
		errors.append("disabled_submit")
	if count > 1:
		errors.append("double_submit")
	return errors
