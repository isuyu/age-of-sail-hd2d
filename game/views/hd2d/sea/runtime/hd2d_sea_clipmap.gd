# 航海地形共用一张环形图。坐标和裁剪都用整数纹素，避免跨接缝时半像素重叠或漏画。
extends SubViewport

const SIZE: int = 2048
const BYTES: int = SIZE * SIZE * 4
const WORLD: int = Hd2dSeaChunkSource.WORLD_W

var density: int = 0
var ring_offset: Vector2i
var coverage: Rect2i
var _center: Vector2i
var _shown: Array[Hd2dSeaChunk] = []
var _patches: Array[ColorRect] = []
var _used: int = 0


func _init() -> void:
	name = "SeaClipmap"
	size = Vector2i(SIZE, SIZE)
	disable_3d = true
	use_hdr_2d = false
	transparent_bg = true
	render_target_clear_mode = CLEAR_MODE_NEVER
	render_target_update_mode = UPDATE_DISABLED


## 近景、常态、远眺分别约 32、51、102 格。离散档避免平滑缩放期间每帧全烤。
## 镜头上边比中心略宽，另留一格对齐及起伏、插值余量。
static func pixels_per_cell(half_width: float) -> int:
	var radius: float = half_width * 1.13 + 1.5
	for rate: int in [64, 48, 40, 32, 24, 20, 16, 12]:
		if radius * rate <= SIZE * 0.5:
			return rate
	return maxi(1, floori(SIZE * 0.5 / radius))


## next 去掉已经有效的矩形。斜航时横条不重复绘制竖条的两角。
static func exposed(previous: Rect2i, next: Rect2i) -> Array[Rect2i]:
	var strips: Array[Rect2i] = []
	var kept: Rect2i = previous.intersection(next)
	if not kept.has_area():
		if next.has_area():
			strips.append(next)
		return strips
	var a: Vector2i = next.position
	var b: Vector2i = next.end
	var lo: Vector2i = kept.position
	var hi: Vector2i = kept.end
	if lo.x > a.x:
		strips.append(Rect2i(a.x, a.y, lo.x - a.x, next.size.y))
	if hi.x < b.x:
		strips.append(Rect2i(hi.x, a.y, b.x - hi.x, next.size.y))
	if lo.y > a.y:
		strips.append(Rect2i(lo.x, a.y, kept.size.x, lo.y - a.y))
	if hi.y < b.y:
		strips.append(Rect2i(lo.x, hi.y, kept.size.x, b.y - hi.y))
	return strips


static func ring_pixel(pixel: Vector2i) -> Vector2i:
	return Vector2i(posmod(pixel.x, SIZE), posmod(pixel.y, SIZE))


## 把一块世界纹素矩形拆成最多四个物理画布矩形。
static func patches(area: Rect2i, offset: Vector2i) -> Array[Rect2i]:
	var result: Array[Rect2i] = []
	var start: Vector2i = ring_pixel(area.position + offset)
	var bounds := Rect2i(0, 0, SIZE, SIZE)
	for shift: Vector2i in [Vector2i.ZERO, Vector2i(SIZE, 0), Vector2i(0, SIZE), bounds.size]:
		var part: Rect2i = bounds.intersection(Rect2i(start - shift, area.size))
		if part.has_area():
			result.append(part)
	return result


## 普通相邻块共享 40 格边距，沿用当前块的地貌。大西洋两侧没有边距，按各自矩形分割。
## 只记实际填过的范围，另一半晚到、或换块后多出来的宽边会在同一帧补上。
func update_window(point: Vector2, half_width: float, chunks: Array[Hd2dSeaChunk]) -> void:
	var center := Vector2i(point.floor())
	var rate: int = pixels_per_cell(half_width)
	if chunks.is_empty() or (center == _center and density == rate and _shown == chunks):
		return
	# 相邻两次提交间没有绘制（窗口挂起）时不能把未执行的绘制当成有效缓存。
	if density != rate or render_target_update_mode == UPDATE_ONCE:
		coverage = Rect2i()
		ring_offset = Vector2i.ZERO
		density = rate
	elif absi(center.x - _center.x) > WORLD / 2:
		# 整个世界挪动时，纹素的物理地址保持不变。
		var jump := Vector2i(roundi(float(center.x - _center.x) / WORLD) * WORLD * rate, 0)
		coverage.position += jump
		ring_offset = ring_pixel(ring_offset - jump)
	_center = center
	_shown = chunks
	var window := Rect2i(center * rate - size / 2, size)
	var available: Rect2i
	for chunk: Hd2dSeaChunk in chunks:
		var region := Rect2i(chunk.rect.position * rate, chunk.rect.size * rate)
		available = available.merge(region) if available.has_area() else region
		chunk.bind_clipmap(get_texture(), rate, ring_offset)
	var next: Rect2i = window.intersection(available)
	var strips: Array[Rect2i] = exposed(coverage, next)
	coverage = next
	_used = 0
	for chunk: Hd2dSeaChunk in chunks:
		var region := Rect2i(chunk.rect.position * rate, chunk.rect.size * rate)
		for strip: Rect2i in strips:
			var area: Rect2i = strip.intersection(region)
			if not area.has_area():
				continue
			var bake: ShaderMaterial = chunk.bake_mat
			bake.set_shader_parameter(
				&"ring_start", Vector2(ring_pixel(window.position + ring_offset))
			)
			bake.set_shader_parameter(&"window_pixel", Vector2(window.position))
			for part: Rect2i in patches(area, ring_offset):
				_paint(part, bake)
	for i: int in range(_used, _patches.size()):
		_patches[i].hide()
		_patches[i].material = null
	if _used > 0:
		render_target_update_mode = UPDATE_ONCE
		if not RenderingServer.frame_post_draw.is_connected(_drawn):
			RenderingServer.frame_post_draw.connect(_drawn, CONNECT_ONE_SHOT)


## 渲染服务器画完一次会停更，但 SubViewport 的脚本属性仍可读到 UPDATE_ONCE。
## 明确写回停更状态，让下一步只补边条。帧间没有绘制时仍保留待提交标记。
func _drawn() -> void:
	render_target_update_mode = UPDATE_DISABLED


func _paint(part: Rect2i, bake: ShaderMaterial) -> void:
	if _used == _patches.size():
		var node := ColorRect.new()
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(node)
		_patches.append(node)
	var patch: ColorRect = _patches[_used]
	_used += 1
	patch.position = part.position
	patch.size = part.size
	patch.material = bake
	patch.show()
