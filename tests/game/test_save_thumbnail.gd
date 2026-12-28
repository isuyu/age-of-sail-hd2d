# 验收：无（A2 城市 16 存档缩略图；主导 2026-11-12 定）
# 缩略图编码、读回、坏数据与超限处理；无头运行抓不到画面时交空。
extends GutTest


func test_png_roundtrip_and_empty_cases() -> void:
	var thumb: SaveThumbnail = SaveThumbnail.new()
	assert_true(thumb.png().is_empty(), "没抓到画面时交空")
	thumb.capture(get_viewport())
	if DisplayServer.get_name() == "headless":
		assert_true(thumb.png().is_empty(), "无头运行不抓")
	var image: Image = Image.create_empty(32, 18, false, Image.FORMAT_RGB8)
	image.fill(Color.ORANGE)
	thumb._frame = image
	var bytes: PackedByteArray = thumb.png()
	assert_false(bytes.is_empty())
	assert_lte(bytes.size(), SaveThumbnail.MAX_BYTES)
	var texture: Texture2D = SaveThumbnail.texture_of(bytes)
	assert_not_null(texture, "PNG 读回成贴图")
	assert_eq(texture.get_size(), Vector2(32, 18))
	assert_null(SaveThumbnail.texture_of(PackedByteArray()), "空数据")
	assert_null(SaveThumbnail.texture_of(PackedByteArray([1, 2, 3])), "坏数据不报错，返回空")


func test_capture_skips_when_menu_just_closed() -> void:
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	var thumb: SaveThumbnail = SaveThumbnail.new()
	thumb.capture(get_viewport(), host)
	assert_eq(thumb.grabs, 1, "空闲时判定要抓")
	host.answered.emit(Choice.cancel())
	thumb.capture(get_viewport(), host)
	assert_eq(thumb.grabs, 1, "刚关菜单又开（流程连着开）不抓")
	assert_eq(thumb.skipped, 1)
	# 判定按墙钟（Time.get_ticks_msec），测试可能定帧快跑，这里也按墙钟等。
	var until: int = Time.get_ticks_msec() + SaveThumbnail.CHAIN_MSEC + 50
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
	thumb.capture(get_viewport(), host)
	assert_eq(thumb.grabs, 2, "过了判定时长又照常抓")


func test_port_thumbnail_excludes_title_and_covers_and_matches_port_and_hero() -> void:
	var data := GameData.load_from(SyntheticData.write_package())
	var session := GameSession.new(data, ScriptedInteraction.new([], fail_test), EventBus.new())
	assert_true(session.reset_title())
	var state: GameState = session.ctx.state
	state.world.current_port_id = 0
	var thumb := SaveThumbnail.new()
	var cover := Control.new()
	add_child_autofree(cover)
	thumb.watch_covers([cover])
	thumb.enter_stage(GameFlow.Phase.PORT, session)
	thumb.capture(get_viewport())
	assert_eq(thumb.grabs, 0, "加载遮罩可见时不抓")
	assert_true(thumb.png().is_empty(), "首次进港没有实景，交空")
	cover.hide()
	if DisplayServer.get_name() != "headless":
		thumb.capture(get_viewport())
		assert_eq(thumb.grabs, 0, "遮罩刚收起还没重绘")
	thumb._frame = Image.create_empty(32, 18, false, Image.FORMAT_RGB8)
	thumb._frame.fill(Color.ORANGE)
	var scene: PackedByteArray = thumb.png()
	assert_false(scene.is_empty())
	thumb.enter_stage(GameFlow.Phase.TITLE, session)
	thumb.capture(get_viewport())
	assert_eq(thumb.grabs, 0, "标题菜单不抓")
	assert_true(thumb.png().is_empty())
	thumb.enter_stage(GameFlow.Phase.PORT, session)
	assert_eq(thumb.png(), scene, "同港同主角可复用上次干净街景")
	state.player.hero_id += 1
	thumb.enter_stage(GameFlow.Phase.PORT, session)
	assert_true(thumb.png().is_empty(), "换主角不复用")
	thumb._frame = Image.create_empty(32, 18, false, Image.FORMAT_RGB8)
	state.world.current_port_id += 1
	thumb.enter_stage(GameFlow.Phase.PORT, session)
	assert_true(thumb.png().is_empty(), "换港不复用")
