# 验收：无（A2 城市 16 存档缩略图；主导 2026-11-12 定，元数据由线 2 #1260 提供 GameSession.thumbnail_provider）
# 存档时菜单正挡在画面上，不能当场截图：每次从“没有菜单”打开第一个菜单时，先抓下视口上一帧
# （街景或海面加常驻栏），缩到 320×180 留着；存档时把它编码成 PNG 交给存档元数据。
# 无头运行、没抓到画面或超过上限时交空，存档照常、界面不显示缩略图。
class_name SaveThumbnail
extends RefCounted

const SIZE: Vector2i = Vector2i(320, 180)
## 与 SaveData.THUMBNAIL_MAX_BYTES 同值（192 KiB）；超了就不交。
const MAX_BYTES: int = 196608
## PNG 文件头八字节。
const SIGNATURE: PackedByteArray = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]

## RC-411：关菜单后这么久之内又开菜单，算流程连着开（返回上一级、选项打开下一级），不抓。
## 流程在 answered 里同步续跑，连着开间隔为 0；玩家关了马上再开也只是沿用上一张，画面仍干净。
const CHAIN_MSEC: int = 200
## 移动端同一舞台复用 320×180 的干净街景或海面；换港、换主角、出海立即失效。
const MOBILE_INTERVAL: int = 30_000

## 判定要抓的次数（无头也计，供守门用例断言；无头只是不真读回）。
var grabs: int = 0
## 因连着开菜单跳过的次数。
var skipped: int = 0
var _captured_at: int = -MOBILE_INTERVAL
var _frame: Image
var _closed_at: int = -CHAIN_MSEC - 1
var _host: GameUi
var _covers: Array[Control] = []
var _covered_frame: int = -1
var _playable: bool = true
var _port_hero: Vector2i = Vector2i(-1, -1)


## PortFlow 在 run_walk 初始化城市前就要存档，不能等城市首帧。仅复用同港同主角的实景，
## 没有合适的画面就交空。标题与选角期间保留原图，但不采集也不提供。
func enter_stage(phase: int, session: GameSession) -> void:
	_playable = phase in [GameFlow.Phase.PORT, GameFlow.Phase.SEA]
	if not _playable:
		return
	var location := Vector2i(-1, -1)
	if phase == GameFlow.Phase.PORT and session != null and session.ctx != null:
		var state: GameState = session.ctx.state
		if state != null and state.world != null and state.player != null:
			location = Vector2i(state.world.current_port_id, state.player.hero_id)
	if location.x < 0 or location != _port_hero:
		_frame = null
		_captured_at = -MOBILE_INTERVAL
	_port_hero = location
	_mark_covered_frame()


func watch_covers(covers: Array[Control]) -> void:
	_covers = covers
	for cover: Control in covers:
		cover.visibility_changed.connect(_mark_covered_frame)


## hide() 当帧读回的仍可能是遮罩、确认框或章题卡，至少等一帧真正绘制。
func _mark_covered_frame() -> void:
	_covered_frame = Engine.get_frames_drawn()


func opaque_cover() -> bool:
	for cover: Control in _covers:
		if cover is LoadingCurtain or cover is OpeningChapterCard:
			if (
				cover.is_visible_in_tree()
				and cover.modulate.a >= 1.0
				and cover.self_modulate.a >= 1.0
				and (not cover is ColorRect or (cover as ColorRect).color.a >= 1.0)
				and cover.get_global_rect().encloses(cover.get_viewport_rect())
			):
				return true
	return false


func _can_capture() -> bool:
	if not _playable:
		return false
	for cover: Control in _covers:
		if cover.is_visible_in_tree():
			return false
	return DisplayServer.get_name() == "headless" or Engine.get_frames_drawn() > _covered_frame


## 菜单从无到有时调用：抓视口当前帧（此刻还没画新菜单）。
## 整屏同步读回每次 13～17 ms（11-29 macOS 带窗口实测），所以流程连着开菜单时不抓（RC-411）：
## 传入 host 时挂上它的 answered，记下每次关菜单的时刻。
func capture(viewport: Viewport, host: GameUi = null) -> void:
	if host != null and host != _host:
		if is_instance_valid(_host) and _host.answered.is_connected(_on_answered):
			_host.answered.disconnect(_on_answered)
		_host = host
		host.answered.connect(_on_answered)
	if Time.get_ticks_msec() - _closed_at <= CHAIN_MSEC:
		skipped += 1
		return
	if not _can_capture():
		return
	var now := Time.get_ticks_msec()
	if UiScale.mobile_layout and now - _captured_at < MOBILE_INTERVAL:
		skipped += 1
		return
	grabs += 1
	if DisplayServer.get_name() == "headless" or viewport == null:
		_captured_at = now
		return
	var texture: ViewportTexture = viewport.get_texture()
	if texture == null:
		return
	var image: Image = texture.get_image()
	if image == null or image.is_empty():
		return
	image.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_BILINEAR)
	_frame = image
	_captured_at = now


func _on_answered(_choice: Choice) -> void:
	_closed_at = Time.get_ticks_msec()


## 存档时调用：最近一次抓到的画面编成 PNG；没有或太大时返回空。
func png() -> PackedByteArray:
	if _frame == null or not _playable:
		return PackedByteArray()
	var bytes: PackedByteArray = _frame.save_png_to_buffer()
	return bytes if bytes.size() <= MAX_BYTES else PackedByteArray()


## 读回：存档元数据里的 PNG 字节做成贴图；空或坏数据返回 null。
static func texture_of(bytes: PackedByteArray) -> Texture2D:
	# 先看 PNG 文件头：坏数据不交给解码器（解码失败会报引擎错误）。线 2 写入时也校验过。
	if bytes.size() < SIGNATURE.size() or bytes.slice(0, SIGNATURE.size()) != SIGNATURE:
		return null
	var image: Image = Image.new()
	if image.load_png_from_buffer(bytes) != OK or image.is_empty():
		return null
	return ImageTexture.create_from_image(image)
