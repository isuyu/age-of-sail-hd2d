# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 中小屏实际触控矩形、交易文案和回想图像生命周期。
extends HdReleaseTest

const Cargo = preload("res://tests/game/test_a3_fleet_cargo_board.gd")
const Market = preload("res://tests/game/test_phone_compact_batch6.gd")
const DEVICES: Array[Array] = [
	["SE", 1334, 750, 2.0, 0, 708],
	["A", 1600, 720, 2.0, 48, 720],
	["M", 2340, 1080, 3.0, 141, 1017],
	["F", 2400, 1080, 3.0, 88, 1080],
	["I", 2556, 1179, 3.0, 177, 1116],
	["iPad", 2048, 1536, 2.0, 0, 1536],
	["Air", 2360, 1640, 2.0, 0, 1640],
	["Tab", 2560, 1600, 2.5, 0, 1600],
	["Y700", 3040, 1904, 2.75, 0, 1904],
	["PC", 1920, 1080, 1.0, 0, 1080],
]
var _old: Array
var _text: TextService
var _device: String
var _safe: Rect2
var _gear: Rect2


func before_each() -> void:
	_old = [
		UiScale.touch_probe,
		UiScale.mobile_layout,
		UiScale.form_override,
		HdMenuLayout.art,
		HdKeyHints.last_device
	]
	await super.before_each()
	UiScale.touch_probe = func() -> bool: return true
	UiScale.form_override = -1
	HdMenuLayout.art = ArtResolver.new()
	HdKeyHints.last_device = &"touch"
	_text = TextService.load_from("res://content/text")


func after_each() -> void:
	UiScale.touch_probe = _old[0]
	UiScale.mobile_layout = _old[1]
	UiScale.form_override = _old[2]
	HdMenuLayout.art = _old[3]
	HdKeyHints.last_device = _old[4]
	DisplayLayout.reset_safe_area_source()
	await super.after_each()


func _device_size(config: Array) -> void:
	_device = config[0]
	var width: int = config[1]
	var height: int = config[2]
	var bottom: int = config[5]
	var pixels: Vector2i = Vector2i(width, height)
	var device: float = config[3]
	var left: int = config[4]
	var inset: Rect2i = Rect2i(left, 0, pixels.x - left, bottom)
	UiScale.mobile_layout = _device != "PC"
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [inset, pixels, UiScale.mobile_layout]
	)
	await use_size(pixels)
	UiScale.configure(device, 100, Vector2(pixels))
	_safe = DisplayLayout.control_safe_rect(Vector2(pixels))
	_gear = Rect2(
		_safe.end.x - PreferenceGear.slot_width(),
		0,
		PreferenceGear.slot_width(),
		PreferenceGear.bottom()
	)
	assert_eq(UiScale.is_compact(), _device in ["SE", "A", "M", "F", "I"])


func _hit(node: Control) -> Rect2:
	var rect: Rect2 = node.get_global_rect()
	var msg: String = "%s %s %s" % [_device, node.name, rect]
	assert_true(node.is_visible_in_tree(), msg)
	assert_true(_safe.encloses(rect), msg)
	assert_gte(minf(rect.size.x, rect.size.y), UiScale.target(), msg)
	return rect


func test_last_rows_and_pagers() -> void:
	for config: Array in DEVICES:
		await _device_size(config)
		var panel: PreferencesPanel = PreferencesPanel.new()
		add_child(panel)
		panel.platform = (
			MobilePlatformServices.new() if UiScale.mobile_layout else DesktopPlatformServices.new()
		)
		panel.save_source = func() -> SessionSettings: return SessionSettings.new()
		panel.leave = {"show": true}
		panel.open(AppSettings.defaults(), _text)
		panel.fit_area(_safe)
		var ends: Dictionary[int, String] = {
			0: "AnimSpeed",
			1: "OriginalSfx",
			3: "SeaSteering" if UiScale.mobile_layout else "InputBindings"
		}
		for index: int in ends:
			panel._show_page(index)
			await wait_process_frames(5)
			if index == 3 and UiScale.mobile_layout:
				assert_false(panel._column.has_node(^"Help"))
				var help := panel.find_child("HelpFooter", true, false) as Button
				_hit(help)
				assert_false(help.disabled)
				assert_ne(help.mouse_filter, Control.MOUSE_FILTER_IGNORE)
			var frame: FrameScrollController = panel._frame_scroll
			var tail: Button = panel._column.get_node(ends[index])
			# 短页全部露出时不翻页。按内容高度判断，不能用铆扣自身的可见性跳过检查。
			var overflow: bool = panel._column.size.y > panel._scroll.size.y + 1.0
			if UiScale.is_compact():
				assert_false(_gear.intersects(_hit(panel._tabs[-1])))
				for hint: FacilityScrollHint in [frame.up, frame.down]:
					assert_false(hint.is_visible_in_tree())
					assert_true(hint.disabled)
					assert_eq(hint.mouse_filter, Control.MOUSE_FILTER_IGNORE)
				assert_almost_eq(panel._scroll_panel.size.x, panel._scroll.size.x, 1.0)
				assert_eq(panel._scroll.get_v_scroll_bar().is_visible_in_tree(), overflow)
				var area := panel._scroll.get_global_rect()
				assert_false(area.intersects(panel.back_button().get_global_rect()))
				assert_false(area.intersects(panel._tabs[-1].get_global_rect()))
			if UiScale.is_compact() and overflow:
				frame.turn_page(1)
				await wait_process_frames(2)
				assert_gt(panel._scroll.scroll_vertical, 0)
			panel._scroll.scroll_vertical = 100000
			await wait_process_frames(3)
			assert_eq(tail.modulate.a, 1.0, str(_device, tail.name))
			assert_ne(tail.mouse_filter, Control.MOUSE_FILTER_IGNORE)
			assert_false(tail.disabled)
			assert_eq(frame.button_at(tail.get_global_rect().get_center()), tail)
			if UiScale.is_compact() and overflow:
				var bar := panel._scroll.get_v_scroll_bar()
				assert_almost_eq(bar.value + bar.page, bar.max_value, 1.0)
				assert_eq(bar.mouse_filter, Control.MOUSE_FILTER_IGNORE)
				frame.turn_page(-1)
				await wait_process_frames(2)
				assert_lt(bar.value + bar.page, bar.max_value)
		panel.free()


func _host() -> GameUi:
	var ui: GameUi = GameUi.new()
	add_child(ui)
	ui.text_service = _text
	var skin: Theme = Theme.new()
	skin.default_font = FontResolver.new().resolve(_text.locale())
	skin.default_font_size = UiScale.font_size(24)
	UiSkin.apply(skin, HdMenuLayout.art)
	ui._root.theme = skin
	return ui


func _sea(ui: GameUi) -> void:
	var coordinator: GameUiCoordinator = GameUiCoordinator.new()
	coordinator.ui = ui
	add_child(coordinator)
	var link: SeaQuickLink = SeaQuickLink.attach(coordinator)
	var visual: Vector2 = Hd2dSeaWayfinding.DOCK_BUTTON * (UiScale.factor / 1.5)
	var edge: float = _safe.end.x - Hd2dSeaWayfinding.quick_size().x - 1
	for point: Vector2 in [
		_safe.get_center(), Vector2(edge, _safe.get_center().y), _safe.end, _gear.get_center()
	]:
		var plate: Rect2 = Rect2(point - Vector2(60, 20), Vector2(60, 40))
		var at: Dictionary = Hd2dSeaWayfinding.quick_anchor(plate, Vector2(screen))
		link._place_quick(link.dock, at, "sea.dock", "sail.port_call")
		link._place_quick(link.land, at, "menu.world.land", "sail.landing")
		if point.x == edge:
			assert_eq(str(at["side"]), "left")
		for button: Button in [link.dock, link.land]:
			if UiScale.mobile_layout:
				assert_false(_gear.intersects(_hit(button)))
				var face: Button = button.get_node(^"Face")
				assert_almost_eq(face.size, visual, Vector2.ONE * 0.1)
				assert_almost_eq(face.get_rect().get_center(), button.size * 0.5, Vector2.ONE * 0.1)
				assert_eq(face.mouse_filter, Control.MOUSE_FILTER_IGNORE)
			else:
				assert_eq(button.size, visual)
	print("B12 ", _device, " dock/land ", link.dock.size, link.land.size)
	coordinator.free()


func _cargo(ui: GameUi) -> void:
	var fixture: Cargo = Cargo.new()
	var spec: CargoBoardSpec = fixture._spec()
	fixture.free()
	var board: FleetCargoBoard = A3Screens.of(ui).fleet_cargo
	assert_true(board.present(spec))
	await wait_process_frames(5)
	var panel: Rect2 = board.shell._panel.get_global_rect()
	var done: Rect2 = board.shell.done_button().get_global_rect()
	assert_true(panel.encloses(done))
	assert_eq(board.overview.scale, Vector2.ONE)
	for card in board.cards():
		_hit(card)
		assert_gte(card.size.y, UiScale.target())
		assert_lte(card.size.y, maxf(UiScale.target(), UiScale.ui_px(44)) + 1)
	for index: int in [0, board.rows().size() - 1]:
		board._set_focus(index)
		await wait_process_frames(3)
		var rect := _hit(board.rows()[index])
		assert_true(board.overview.scroll.get_global_rect().grow(1).encloses(rect))
		assert_false(done.intersects(rect))
		assert_null(board.step_box())
	board.hide()


func _trade(desk: TradeDeskView) -> void:
	var fixture: Market = Market.new()
	for stage: int in 3:
		var spec: TradeDeskSpec = fixture._market(stage == 1, stage == 2)
		assert_true(desk.present(spec))
		await wait_process_frames(5)
		var board: Control = desk._board
		if not UiScale.is_compact():
			assert_true(board.has_node("TradeTitle"))
			assert_true(board.has_node("TradeBack"))
			continue
		var title: Label = board.get_node("TradeTitle")
		var stock: Label = board.get_node("TradeStock")
		assert_between(title.get_line_count(), 1, 2)
		assert_eq(title.get_visible_line_count(), title.get_line_count())
		if title.get_line_count() == 1:
			assert_false(TextFit.overflows(title), str(_device, title.text, title.size))
		assert_false(
			title.get_rect().intersects(stock.get_rect()),
			str(_device, title.get_rect(), stock.get_rect())
		)
		assert_false(
			title.get_rect().intersects((board.get_node("TradePrice") as Label).get_rect())
		)
		if stage == 0:
			var strip: Control = board.get_node(^"ShipSummary")
			var second: Control = strip.get_node("ShipNext")
			_hit(strip.get_node("ShipChoose") as Button)
			_hit(second)
			assert_true(strip.get_global_rect().encloses(second.get_global_rect()))
			var tabs: int = 0
			var back: Button = board.get_node(^"TradeBack")
			for child: Node in board.get_children():
				if child.name in [&"TradeBuy", &"TradeSell"]:
					assert_gte((child as Button).position.y, back.get_rect().end.y)
					_hit(child as Button)
					tabs += 1
			assert_eq(tabs, 2)
			print(
				"B12 ",
				_device,
				" tabs ",
				back.size,
				" ship margin ",
				strip.get_global_rect().end.x - second.get_global_rect().end.x
			)
		elif stage == 1:
			for index: int in 2:
				var count: Label = board.get_node("LegendAmount%d" % index)
				var caption: Label = board.get_node("LegendName%d" % index)
				assert_eq(count.text, "50")
				assert_false(TextFit.overflows(count))
				assert_eq(count.horizontal_alignment, HORIZONTAL_ALIGNMENT_RIGHT)
				assert_eq(count.text_overrun_behavior, TextServer.OVERRUN_NO_TRIMMING)
				assert_false(count.get_rect().intersects(caption.get_rect()))
				assert_eq(caption.text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS)
	fixture.free()


func test_fleet_cargo_short_screen() -> void:
	for config: Array in DEVICES:
		await _device_size(config)
		var ui := _host()
		await _cargo(ui)
		ui.free()


func test_sea_cargo_and_market() -> void:
	for config: Array in DEVICES:
		await _device_size(config)
		var ui: GameUi = _host()
		_sea(ui)
		await _trade(ui.trade_desk)
		ui.free()


func _full_images(gallery: StoryGallery) -> int:
	var originals: Dictionary = {}
	for path: String in gallery._art._cache:
		if path.contains("/story/"):
			originals[gallery._art._cache[path]] = true
	for node: Node in gallery.find_children("*", "TextureRect", true, false):
		var picture: TextureRect = node as TextureRect
		if picture.name not in [&"Thumbnail", &"Scene"] or picture.texture == null:
			continue
		if picture.texture.get_width() > 320 or picture.texture.get_height() > 180:
			originals[picture.texture] = true
	return originals.size()


func _static_mib() -> float:
	return OS.get_static_memory_usage() / 1048576.0


func test_unlocked_gallery_retains_only_selection() -> void:
	for config: Array in DEVICES:
		await _device_size(config)
		var gallery: StoryGallery = StoryGallery.new()
		var player: StoryReplay = StoryReplay.new()
		add_child(player)
		gallery.setup(StoryGalleryStore.new(MemorySaveBackend.new()), player)
		add_child(gallery)
		gallery.open(_text)
		await wait_process_frames(5)
		var locked: float = _static_mib()
		gallery.close()
		for key: String in gallery.buttons:
			gallery.store.unlock(key)
		gallery.open(_text)
		await wait_process_frames(5)
		var opened: float = _static_mib()
		var loaded: int = 0
		var full: int = _full_images(gallery)
		assert_not_null(gallery._preview.texture)
		if UiScale.mobile_layout:
			assert_gte(full, 1)
			assert_lte(full, 3)
			for button: Button in gallery.buttons.values():
				var thumb: TextureRect = button.get_node(^"Thumbnail")
				if thumb.texture != null:
					loaded += 1
					assert_lte(thumb.texture.get_width(), 320)
					assert_lte(thumb.texture.get_height(), 180)
			assert_gt(loaded, 0)
			assert_lt(loaded, gallery.buttons.size())
			var first: WeakRef = weakref(gallery._preview.texture)
			var last: Button = gallery._column.get_child(-1)
			last.grab_focus()
			await wait_process_frames(4)
			assert_true(first.get_ref() == null)
			assert_not_null(gallery._preview.texture)
			assert_lte(_full_images(gallery), 3)
			gallery.hide()
			await wait_process_frames(3)
			assert_eq(_full_images(gallery), 0)
			assert_null(gallery._preview.texture)
			for button: Button in gallery.buttons.values():
				assert_null((button.get_node(^"Thumbnail") as TextureRect).texture)
				assert_false(button.has_meta(&"preview_loaded"))
			print(
				"B12 ",
				_device,
				" gallery originals/thumbs ",
				full,
				"/",
				loaded,
				(
					" Static locked/open/closed/delta %.2f/%.2f/%.2f/%+.2f MiB"
					% [locked, opened, _static_mib(), opened - locked]
				)
			)
			gallery.open(_text)
			await wait_process_frames(5)
			assert_not_null(gallery._preview.texture)
			assert_lte(_full_images(gallery), 3)
			gallery.close()
			assert_eq(_full_images(gallery), 0)
			if _device == "Y700":
				# 先由重播路径取图，画廊关闭不能逐出这一张。
				var art: ArtResolver = gallery._art
				var shared: Texture2D = art.resolve(&"story:ev1_0", &"shared") as Texture2D
				assert_not_null(shared)
				gallery.open(_text)
				await wait_process_frames(5)
				gallery.close()
				assert_same(art.resolve(&"story:ev1_0", &"shared"), shared)
		else:
			assert_gt(gallery._preview.texture.get_width(), 320)
		gallery.free()
		player.free()
