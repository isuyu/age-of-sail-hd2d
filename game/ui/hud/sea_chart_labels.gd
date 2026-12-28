# 海图港名纸牌的尺寸（C3：自绘文字量宽用例与绘制共用同一算法）。
# 纸牌按港名宽度加左右内边距生成，字号随海图缩放（SeaChartView._font：SECONDARY_SIZE × 1.5 × 缩放）。
class_name SeaChartLabels
extends RefCounted


## 量宽、碰撞筛选与实际绘制必须共用同一字号。
static func pixels(scale: float) -> int:
	return TextFit.readable(UiSkinHd.SECONDARY_SIZE * 1.5, scale)


## 港名 text 在海图缩放 scale 下的纸牌尺寸（像素）。
static func box(text: String, scale: float) -> Vector2:
	var font: Font = UiSkinHd.font(true)
	var font_size: int = pixels(scale)
	var pad: Vector2 = SeaChartView.LABEL_PAD * scale
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size) + pad * 2.0


## 已知港与测绘位相互独立（开局黑海东岸港中心在第 17 列，测绘只到第 16 列）。
## 总图边沿的图钉贴最近的已测绘边，留出外圈与墨线。选格、细图和世界坐标不变。
static func port_point(view: SeaChartView, spot: Vector2i) -> Vector2:
	var center := Vector2(spot) + Vector2.ONE
	var point := view.world_point(center)
	if view._spec.detail:
		return point
	var cells := Vector2(SeaChartRules.COLUMNS, SeaChartRules.ROWS)
	var pitch := view._overlay.size * view.camera.zoom / cells
	var at := center / SeaChartRules.CELL
	var cell := Vector2i(at.floor())
	var charted := view._spec.charted
	var inset := minf(pitch.x * 0.49, 6 * maxf(1, view._scale * 1.5) + 2)
	if (
		_charted_cell(charted, cell.x, cell.y)
		and _charted_cell(charted, cell.x - 1, cell.y)
		and _charted_cell(charted, cell.x + 1, cell.y)
		and _charted_cell(charted, cell.x, cell.y - 1)
		and _charted_cell(charted, cell.x, cell.y + 1)
	):
		return point
	var best := Vector2.INF
	# 仅吸附本格或邻格的外边界。独立远港不挪到无关海域。
	for y: int in range(cell.y - 1, cell.y + 2):
		for x: int in range(cell.x - 1, cell.x + 2):
			if not _charted_cell(charted, x, y):
				continue
			var lo := (Vector2(x, y) - at) * pitch
			var hi := lo + pitch
			if not _charted_cell(charted, x - 1, y):
				lo.x += inset
			if not _charted_cell(charted, x + 1, y):
				hi.x -= inset
			if not _charted_cell(charted, x, y - 1):
				lo.y += inset
			if not _charted_cell(charted, x, y + 1):
				hi.y -= inset
			var shift := Vector2.ZERO.clamp(lo, hi)
			if shift.length_squared() < best.length_squared():
				best = shift
	return point + best if best.is_finite() else point


static func _charted_cell(charted: Array[bool], x: int, y: int) -> bool:
	var index := y * SeaChartRules.STRIDE + posmod(x, SeaChartRules.COLUMNS)
	return index >= 0 and index < charted.size() and charted[index]
