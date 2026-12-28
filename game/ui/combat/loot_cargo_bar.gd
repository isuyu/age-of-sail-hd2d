# 船卡上的耐久和舱位共用同一条铜槽，绿段为预装，红段为将卸下的货。
extends Control

var _total: int
var _used: int
var _delta: int


func _init(used: int, total: int) -> void:
	name = "CargoBar"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.y = UiScale.ui_px(9)
	_total = maxi(1, total)
	_used = used


func preview(delta: int) -> void:
	_delta = delta
	queue_redraw()


func _draw() -> void:
	var area := Rect2(Vector2.ZERO, size)
	draw_rect(area, ParchmentSkin.COPPER)
	area = area.grow(-maxf(1, UiScale.ui_px(1)))
	draw_rect(area, Color("523924"))
	var before := area.size.x * clampf(float(_used) / _total, 0, 1)
	var after := area.size.x * clampf(float(_used + _delta) / _total, 0, 1)
	var start := minf(before, after)
	draw_rect(Rect2(area.position, Vector2(start, area.size.y)), ParchmentSkin.GOLD)
	if before != after:
		var change := Rect2(
			area.position + Vector2(start, 0), Vector2(absf(after - before), area.size.y)
		)
		draw_rect(change, Color("638347") if _delta > 0 else Color("b14c31"))
