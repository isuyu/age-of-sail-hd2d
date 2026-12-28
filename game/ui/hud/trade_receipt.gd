# 顶栏下的成交短讯。柜台重开、连买变宽和窗口变化都按当前的保护区重新停靠。
extends Panel

var room: Rect2
var _line := Label.new()


func available(host: NoticeCards) -> Rect2:
	var area := DisplayLayout.control_safe_rect(host.get_viewport().get_visible_rect().size)
	var gap := UiScale.ui_px(4)
	var top: float = host.header.call()
	var left := area.position.x + gap
	var keep: Array[Rect2] = host.avoid.call()
	if keep.size() > 1 and keep[1].has_area() and keep[1].end.x < area.end.x - UiScale.ui_px(92):
		left = maxf(left, keep[1].end.x + gap)
	var start := Vector2(ceilf(left), ceilf(maxf(top, area.position.y) + gap))
	return Rect2(start, area.end.floor() - start - Vector2.ONE * gap)


func measure(
	host: NoticeCards, content: Dictionary, painter: TradeSlipPainter, art: ArtResolver
) -> Vector2:
	room = available(host)
	if not _line.is_inside_tree() and _line.get_parent() == null:
		HdWidgets.dress_toast(self, art)
		_line.mouse_filter = MOUSE_FILTER_IGNORE
		_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(_line)
	var px := ParchmentSkin.type_px(12)
	ParchmentSkin.text(_line, ParchmentSkin.CREAM, px, true)
	var title: String = content.get("title", painter.line)
	var amount: String = content.get("sub", painter.sub)
	var words := (title + "  " + amount).strip_edges()
	var font := _line.get_theme_font(&"font")
	var inset := Vector2(UiScale.ui_px(6), UiScale.ui_px(2))
	var limit := room.size.x - 2 * inset.x
	var extent := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	if extent.x > limit and not amount.is_empty():
		words = title + "\n" + amount
	extent = font.get_multiline_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, limit, px)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.text = words
	_line.position = inset
	_line.size = Vector2(minf(limit, ceilf(extent.x + 2)), ceilf(extent.y))
	return _line.size + 2 * inset


func dock(host: NoticeCards) -> Vector2:
	var origin := Vector2(room.end.x - size.x, room.position.y)
	var keep: Array[Rect2] = host.avoid.call()
	if host.portrait.is_valid():
		# 设施半身立绘头肩占顶部六成，下摆可用于超长回执。
		var bust: Rect2 = host.portrait.call()
		bust.size.y *= 0.60
		keep.append(bust)
	for obstacle: Rect2 in keep:
		if obstacle.has_area() and Rect2(origin, size).intersects(obstacle):
			origin.x = floorf(obstacle.position.x - size.x - UiScale.ui_px(4))
			if origin.x < room.position.x:
				return (room.end - size).floor()
	return origin.floor()
