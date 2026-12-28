# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 数字键盘的滑动撤销、草稿回填与矮屏留白，以及交易柜台的对白与操作区。
extends HdReleaseTest

var _saved: Array
var _host: GameUi
var _safe: Rect2
var _answers: Array[Choice] = []


func before_each() -> void:
	_saved = [UiScale.touch_probe, UiScale.mobile_layout, UiScale.form_override, HdMenuLayout.art]
	await super.before_each()
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return true
	HdMenuLayout.art = ArtResolver.new()
	_host = GameUi.new()
	add_child_autofree(_host)
	_host.text_service = TextService.load_from("res://content/text")
	_host.answered.connect(func(answer: Choice) -> void: _answers.append(answer))
	_answers.clear()
	var skin := Theme.new()
	skin.default_font = FontResolver.new().resolve(_host.text_service.locale())
	_host._root.theme = skin
	_host._list.sort_children.connect(HdMenuLayout.settle.bind(_host))


func after_each() -> void:
	if _host.active:
		_host.release_for_quit()
	DisplayLayout.reset_safe_area_source()
	UiScale.touch_probe = _saved[0]
	UiScale.mobile_layout = _saved[1]
	UiScale.form_override = _saved[2]
	HdMenuLayout.art = _saved[3]
	await super.after_each()


func _screen(pixels: Vector2i, device: float, safe: Rect2i, percent: int) -> void:
	DisplayLayout.set_safe_area_source(func() -> Array: return [safe, pixels, true])
	await use_size(pixels)
	UiScale.configure(device, percent, Vector2(pixels))
	UiScale.announce()
	await wait_process_frames(2)
	_safe = DisplayLayout.control_safe_rect(Vector2(pixels))


func _pad() -> PopupPanel:
	return get_tree().get_first_node_in_group(&"touch_number_pad") as PopupPanel


func _key(pad: PopupPanel, text: String) -> void:
	for node: Node in pad.find_children("*", "Button", true, false):
		var button := node as Button
		if button.text == text:
			await click(Vector2(pad.position) + button.get_global_rect().get_center())
			return
	fail_test(text)


func test_keypad_draft_and_cancel() -> void:
	for item: Array in [
		[Vector2i(1280, 720), 2.25, Rect2i(0, 0, 1280, 648)],
		[Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496)],
		[Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1320)],
		[Vector2i(3040, 1904), 2.75, Rect2i(0, 0, 3040, 1904)]
	]:
		var pixels: Vector2i = item[0]
		var dpi: float = item[1]
		var safe: Rect2i = item[2]
		for percent: int in [150, 80, 125, 100]:
			await _screen(pixels, dpi, safe, percent)
			HdNumberInput.initial = 35
			_host.input_number(TextRef.ui("common.confirm"), 0, 9999)
			await wait_process_frames(5)
			var edit := _host._number.get_line_edit()
			var point := edit.get_global_rect().get_center()
			for down: bool in [true, false]:
				var event := InputEventMouseButton.new()
				event.button_index = MOUSE_BUTTON_LEFT
				event.pressed = down
				event.position = point
				get_viewport().push_input(event, true)
				if down:
					var move := InputEventMouseMotion.new()
					move.position = point + Vector2.RIGHT * 10 * dpi
					move.button_mask = MOUSE_BUTTON_MASK_LEFT
					get_viewport().push_input(move, true)
			await wait_process_frames(2)
			assert_null(_pad(), "滑动折返不弹窗")
			for accept: bool in [false, true]:
				await click(point)
				await wait_process_frames(3)
				var pad := _pad()
				var tag := str(pixels, "@", percent)
				assert_not_null(pad, tag)
				if pad == null:
					return
				var paper := Rect2(pad.position, pad.size)
				var margin := (_safe.size * 0.055).floor()
				assert_true(
					Rect2(_safe.position + margin, _safe.size - margin * 2).encloses(paper),
					str(tag, paper)
				)
				for node: Node in pad.find_children("*", "Button", true, false):
					var key := node as Button
					assert_gte(minf(key.size.x, key.size.y), 48 * dpi, tag)
					if (
						key.text
						in [
							_host.label(TextRef.ui("common.confirm")),
							_host.label(TextRef.ui("common.back"))
						]
					):
						assert_gte(key.size.x / key.size.y, 2.2, tag)
				await _key(pad, "7")
				await _key(
					pad, _host.label(TextRef.ui("common.confirm" if accept else "common.back"))
				)
				await wait_process_frames(3)
				assert_null(_pad())
				assert_true(_host.active and _answers.is_empty())
				assert_eq(_host._number.value, 7.0 if accept else 35.0)
				assert_eq(_host._panel.modulate.a, 1.0)
			_host.submit(Choice.cancel())
			await wait_process_frames(2)
			_answers.clear()


func test_keypad_resize_discards_draft_and_releases_listener() -> void:
	await _screen(Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496), 150)
	HdNumberInput.initial = 35
	_host.input_number(TextRef.ui("common.confirm"), 0, 9999)
	await wait_process_frames(5)
	UiScale._prune()
	var before := UiScale.listener_count()
	var tint := _host._panel.modulate
	var box := _host._number
	HdEditableNumber.TouchNumberPad._open(box.get_instance_id())
	await wait_process_frames(2)
	var pad := _pad()
	assert_not_null(pad)
	if pad == null:
		return
	assert_eq(UiScale.listener_count(), before + 1)
	await _key(pad, "7")
	await _screen(Vector2i(1280, 720), 2.25, Rect2i(0, 0, 1280, 648), 100)
	assert_null(_pad())
	assert_eq(UiScale.listener_count(), before)
	assert_eq(_host._panel.modulate, tint)
	assert_eq(box.value, 35.0, "缩窗不回填未确认的草稿")
	assert_true(_host.active and _answers.is_empty())
	HdEditableNumber.TouchNumberPad._open(box.get_instance_id())
	await wait_process_frames(2)
	pad = _pad()
	assert_not_null(pad)
	if pad == null:
		return
	assert_true(_safe.encloses(Rect2(pad.position, pad.size)), "重开按缩窗后的安全区排版")
	assert_eq(UiScale.listener_count(), before + 1)
	pad.queue_free()
	await wait_process_frames(2)
	assert_eq(UiScale.listener_count(), before, "直接退出场景树也应注销监听")
	assert_eq(_host._panel.modulate, tint)
	_host.submit(Choice.cancel())


func _market() -> TradeDeskSpec:
	var spec := TradeDeskSpec.start(&"market_buy")
	spec.money = 123456789
	spec.quantity = 25
	var row := TradeDeskRow.new()
	row.goods_id = 0
	row.key = 0
	row.name = TextRef.ui("fleet.ship", ["胡椒"])
	row.price = 12345
	row.base_price = 9999
	row.rate = 138
	row.can_haggle = true
	spec.rows.append(row)
	var ship := TradeDeskShip.new()
	ship.uid = 1
	ship.name = TextRef.ui("fleet.ship", ["圣玛利亚"])
	ship.capacity = 1800
	ship.free = 1234
	ship.slots = 5
	spec.ships.append(ship)
	spec.ship = ship.uid
	return spec


func _check_counter(desk: TradeDeskView, tag: String) -> void:
	var board := desk._board
	if desk.spec().stage == &"haggle":
		var page: ScrollContainer = board.get_node("FacilityDecision/DecisionPaper/TradeSayScroll")
		var speech: Label = page.get_node("TradeSay")
		assert_false(page.get_v_scroll_bar().visible, tag)
		assert_eq(speech.get_line_count(), speech.get_visible_line_count(), tag)
		var paper: Control = board.get_node("FacilityDecision/DecisionPaper")
		var area := paper.get_global_rect()
		var safe := DisplayLayout.control_safe_rect(desk.get_viewport_rect().size)
		assert_true(safe.encloses(area), tag)
		assert_lte(area.get_center().distance_to(safe.get_center()), 1.0, tag)
		assert_eq(UiGeometry.violations(desk._deal, &"primary", safe), PackedStringArray(), tag)
		assert_true(area.encloses(desk._deal.get_global_rect()), tag)
		assert_true(area.encloses(desk._number.get_global_rect()), tag)
		assert_false(desk._slider.get_global_rect().intersects(desk._gap.get_global_rect()), tag)
		assert_false(desk._number.get_global_rect().intersects(desk._deal.get_global_rect()), tag)
		return
	assert_false(board.has_node("ContextRibbon"), tag)
	assert_true(board.has_node("TradeShipStatus"), tag)
	var back: Button = board.get_node("TradeBack")
	for node: Node in board.get_children():
		if node is Button:
			var button := node as Button
			if not button.visible or button.text.is_empty():
				continue
			var px := button.get_theme_font_size(&"font_size")
			assert_gte(px, ceili(12 * UiScale.device_factor), tag)
			assert_gte(button.size.y + 0.01, 44 * UiScale.device_factor, tag)
			if button == desk._deal or button == desk._haggle:
				assert_gte(button.size.x / button.size.y, 2.1, tag)
				assert_lte(back.get_global_rect().end.y, button.global_position.y, tag)
	var card: Panel = board.get_node("DealCard")
	var last: Label = desk._balance if desk._balance != null else desk._gap
	assert_lte(last.get_rect().end.y, desk._deal.position.y, tag)
	assert_gte(card.get_rect().end.y - last.get_rect().end.y, 20 * desk._k, tag)
	assert_false(desk._number.get_rect().intersects(desk._slider.get_rect()), tag)


func test_trade_greeting_offer_and_long_speech() -> void:
	var desk := _host.trade_desk
	for item: Array in [
		[Vector2i(1280, 720), 2.25, Rect2i(0, 0, 1280, 648)],
		[Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496)],
		[Vector2i(3040, 1904), 2.75, Rect2i(0, 0, 3040, 1904)],
		[Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1320)]
	]:
		var pixels: Vector2i = item[0]
		var dpi: float = item[1]
		var safe: Rect2i = item[2]
		for percent: int in [80, 100, 150]:
			await _screen(pixels, dpi, safe, percent)
			var tag := str(pixels, "@", percent)
			var spec := _market()
			assert_true(desk.present(spec))
			await wait_process_frames(5)
			_check_counter(desk, tag)
			spec.stage = &"haggle"
			spec.asked = 1500
			spec.offer = 1300
			spec.say = TextRef.ui("fleet.ship", ["这个价格怎么样？"])
			assert_true(desk.present(spec))
			await wait_process_frames(5)
			_check_counter(desk, tag + " 讲价")
			spec.say = TextRef.ui("fleet.ship", ["再考虑一下这个价格吧。".repeat(20)])
			assert_true(desk.present(spec))
			await wait_process_frames(5)
			var page: ScrollContainer = desk._board.get_node(
				"FacilityDecision/DecisionPaper/TradeSayScroll"
			)
			assert_true(page.get_v_scroll_bar().visible, tag)
			var drag := InputEventScreenDrag.new()
			drag.position = page.get_global_rect().get_center()
			drag.relative = Vector2.UP * 50
			assert_true(_host.facility_view.dialogue.handle_scroll(desk._board, drag), tag)
			assert_gt(page.scroll_vertical, 0, tag)
			desk.hide()


func _check_gallery_footer(gallery: StoryGallery, unlocked: bool, tag: String) -> void:
	var replay := gallery._replay_button
	var caption := gallery._caption
	var hero := gallery._hero
	var k := gallery._k
	var dpi := UiScale.device_factor
	var height := ceilf(maxf(64 * k, maxf(UiScale.target(), 48 * dpi)))
	var width := maxf(ceilf(height * 2.2), 192 * k)
	for button: Button in [gallery.back_button, replay]:
		if UiScale.is_compact():
			assert_between(button.size.x, 1.5 * height, 1.7 * height, tag)
			var box := button.get_theme_stylebox(&"normal") as StyleBoxTexture
			var drawn := height + box.expand_margin_top + box.expand_margin_bottom
			assert_between(drawn, 0.64 * height, 0.70 * height, tag)
		else:
			assert_almost_eq(button.size.x, width, 0.1, tag)
		assert_almost_eq(button.size.y, height, 0.001, tag)
		assert_gte(button.get_theme_font_size(&"font_size"), ceili(12 * dpi), tag)
		assert_false(TextFit.button_overflows(button), tag)
		assert_true(_safe.encloses(button.get_global_rect()), tag)
	assert_eq(gallery.back_button.position.y, replay.position.y, tag)
	assert_almost_eq(gallery._canvas.size.y - replay.get_rect().end.y, 26 * k, 1.0, tag)
	assert_almost_eq(caption.get_rect().get_center().y, replay.get_rect().get_center().y, 0.1, tag)
	assert_false(hero.get_rect().intersects(caption.get_rect()), tag)
	for line: Label in [caption, hero]:
		assert_lt(line.get_rect().end.x, replay.position.x, tag)
		assert_gt(line.size.x, 0.0, tag)
		assert_gte(line.get_theme_font_size(&"font_size"), ceili(12 * dpi), tag)
		assert_false(TextFit.overflows(line), str(tag, line.text))
	assert_eq(replay.disabled, not unlocked, tag)
	assert_true(gallery._thumbs_ready, tag)
	if unlocked:
		assert_eq(caption.text, gallery.buttons["SNR3:00000A9B"].text, tag)
		assert_false(hero.text.is_empty(), tag)
		assert_false(gallery.buttons["SNR6:00002901"].has_meta(&"preview_loaded"), tag)
	else:
		assert_eq(caption.text, _host.label(TextRef.ui("gallery.empty")), tag)


func test_gallery_footer_follows_live_screen_and_zoom_changes() -> void:
	var gallery := StoryGallery.new()
	var replay := StoryReplay.new()
	add_child_autofree(replay)
	add_child_autofree(gallery)
	gallery.setup(StoryGalleryStore.new(MemorySaveBackend.new()), replay)
	for unlocked: bool in [false, true]:
		if unlocked:
			# 七字标题带像章，另解锁一项远离当前视口的剧情，检查切屏不预解码。
			gallery.store.unlock("SNR3:00000A9B")
			gallery.store.unlock("SNR6:00002901")
		gallery.open(_host.text_service)
		# 同帧打开并换屏，之后只重排同一画廊。高档切回低档也要恢复按钮宽度。
		for item: Array in [
			[Vector2i(3040, 1904), 2.75, Rect2i(0, 0, 3040, 1904)],
			[Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496)],
			[Vector2i(1280, 720), 2.25, Rect2i(0, 0, 1280, 648)],
			[Vector2i(2360, 1640), 2.0, Rect2i(0, 0, 2360, 1600)],
			[Vector2i(2160, 1440), 2.0, Rect2i(54, 0, 2106, 1392)],
			[Vector2i(2400, 1080), 3.0, Rect2i(0, 0, 2400, 984)],
			[Vector2i(2556, 1179), 3.0, Rect2i(177, 0, 2202, 1116)],
			[Vector2i(2868, 1320), 3.0, Rect2i(186, 0, 2496, 1257)],
			[Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1320)]
		]:
			var pixels: Vector2i = item[0]
			var dpi: float = item[1]
			var inset: Rect2i = item[2]
			DisplayLayout.set_safe_area_source(func() -> Array: return [inset, pixels, true])
			get_window().size = pixels
			for percent: int in [80, 150, 125, 100]:
				UiScale.configure(dpi, percent, Vector2(pixels))
				UiScale.announce()
				_safe = DisplayLayout.control_safe_rect(Vector2(pixels))
				gallery.fit_area(_safe)
				await wait_process_frames(3)
				_check_gallery_footer(gallery, unlocked, str(pixels, "@", percent, " ", unlocked))
		gallery.close()
