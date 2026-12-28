# 验收：无（C3 实测：港务所“停泊”留在对白框里的两行说明，界面倍率 150% 时第二行“总共可以保管10条船。”看不到）
# 真实 main、港务所流程走到“停泊”菜单：1280×720 与 1920×1080 × 100/125/150%，设施逐句显示两句说明，留在菜单的末句整行显示。
extends UiWalkTest

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080)]
const PERCENTS: Array[int] = [100, 125, 150]


func test_moor_line_shows_every_line() -> void:
	if not ready_to_walk():
		return
	for window: Vector2i in SIZES:
		for percent: int in PERCENTS:
			await _check(window, percent)


func _check(window: Vector2i, percent: int) -> void:
	var tag: String = "%dx%d %d%%" % [window.x, window.y, percent]
	get_window().size = window
	await _settle()
	var coordinator: GameUiCoordinator = main.presentation
	var store: AppSettings = AppSettings.new(MemorySaveBackend.new())
	store.save_settings(coordinator.preferences)
	coordinator.settings = store
	var values: Dictionary = coordinator.preferences.duplicate(true)
	values["ui_scale_percent"] = percent
	coordinator._save_preferences(values)
	await _settle()
	var port: int = data.id_of(&"original:port:0")
	session.ctx.state.world.current_port_id = port
	var ctx: FlowContext = session.ctx
	var done: Array[bool] = [false]
	var task: Callable = func() -> void:
		await FacilityMenuFlow.run(ctx, &"harbor", port)
		done[0] = true
	task.call()
	assert_true(await _wait_menu(&"facility.harbor"), "%s：进港务所" % tag)
	main.ui.submit(Choice.answer(FacilityMenuFlow.COMMANDS[&"harbor"].find(&"moor")))
	var pages: Array[String] = []
	var reached: bool = await _wait_menu(&"harbor.moor", pages)
	assert_true(reached, "%s：进停泊菜单" % tag)
	if reached:
		await _settle()
		var view: FacilityView = main.ui.facility_view
		var line: Label = view.line
		var shown: int = line.get_visible_line_count()
		var total: int = line.get_line_count()
		var box: Rect2 = Rect2(view.dialogue.position, view.dialogue.size)
		gut.p("C3_MOOR %s shown=%d/%d grown=%.1f box=%s" % [tag, shown, total, view._grown, box])
		var placed: Rect2 = Rect2(line.position, line.size)
		assert_true(box.grow(0.5).encloses(placed), "%s：台词在对白框里 %s" % [tag, placed])
		assert_true(get_viewport().get_visible_rect().encloses(box), "%s：对白框在窗口内" % tag)
		if percent == 100:
			assert_eq(view._grown, 0.0, "%s：放得下时对白框不变" % tag)
		_check_hints(view, tag)
		# UI v1.1 设施对白按句翻页。两句都须完整显示，进入停泊菜单后保留末句。
		var first: String = main.ui.label(TextRef.ui("harbor.message", [0x115, 0]))
		var last: String = main.ui.label(TextRef.ui("harbor.message", [0x116, 10]))
		assert_true(pages.has(first) and pages.find(last) > pages.find(first), "%s：先空位再容量" % tag)
		assert_true(line.visible, "%s：停泊菜单保留容量说明" % tag)
		assert_eq(line.text, last, "%s：容量说明完整" % tag)
		assert_eq(shown, total, "%s：留下的台词每行都显示（%s）" % [tag, line.text])
		if window == SIZES[-1] and percent == PERCENTS[-1]:
			await _restore(ctx, port)
	# 收起：停泊菜单、港务所根菜单各返回一次，告别台词翻过去，流程走完再换下一档。
	for frame: int in 600:
		if done[0]:
			break
		if main.ui.active:
			main.ui.submit(Choice.cancel())
		elif main.text_box.active:
			main.text_box.advance()
		await get_tree().process_frame
	assert_true(done[0], "%s：退出港务所" % tag)


## 用最大字号走完取船，检查实际显示给玩家的空船提示。
func _restore(ctx: FlowContext, port: int) -> void:
	var uid: int = ctx.services.fleet.acquire_ship_at(4, 10)
	assert_gte(uid, 0)
	if uid < 0:
		return
	MoorRules.clear_crew(ctx.state, 10, port)
	main.ui.submit(Choice.answer(1))
	if not await _wait_menu(&"harbor.moor.ship"):
		fail_test("未进入取船名单")
		return
	main.ui.submit(Choice.answer(uid))
	if not await _wait_menu(ConfirmCardSpec.MENU):
		fail_test("未进入取船确认")
		return
	main.ui.submit(Choice.answer(1))
	var pages: Array[String] = []
	assert_true(await _wait_menu(&"harbor.moor", pages))
	assert_true(pages.has(main.ui.label(TextRef.ui("harbor.restore_empty"))), "取船后提醒编组或招募")
	assert_true(ShipRules.inventory(ctx.state, uid).slot < 10)
	assert_eq(ShipRules.descriptor(ctx.state, uid).crew, 0)


func _wait_menu(menu_id: StringName, pages: Array[String] = []) -> bool:
	for frame: int in 600:
		await get_tree().process_frame
		if main.text_box.active and not main.text_box.lingering:
			pages.append(main.text_box.rendered.strip_edges())
			main.text_box.advance()
			continue
		if main.ui.active and main.ui.menu_id == menu_id:
			return true
	return false


func _settle() -> void:
	for frame: int in 8:
		await get_tree().process_frame


## 按键提示条与对白框各部件（框、名牌、像章）两两不相交（主导 12-07：150% 时提示条下沿压到像章顶部）。
func _check_hints(view: FacilityView, tag: String) -> void:
	var hints: HdKeyHints = view.key_hints
	if not hints.is_visible_in_tree():
		return
	var strip: Rect2 = hints.get_global_rect()
	var parts: Dictionary = {
		"对白框": view.dialogue.get_global_rect(), "名牌": view.nameplate.get_global_rect()
	}
	if view.medallion.is_visible_in_tree():
		parts["像章"] = view.medallion.get_global_rect()
	gut.p("C3_HINTS %s strip=%s parts=%s" % [tag, strip, parts])
	for part: String in parts:
		var rect: Rect2 = parts[part]
		assert_false(strip.intersects(rect), "%s：提示条不压%s %s %s" % [tag, part, strip, rect])
