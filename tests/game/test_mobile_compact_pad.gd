# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 手机横屏实点补给数量，核对数字盘、左表报价与按键热区。
extends HdReleaseTest

const Pad = preload("res://game/ui/widgets/touch_number_pad.gd")
const Table = preload("res://tests/game/test_a3_supply_table.gd")
const SAFE := Rect2i(0, 0, 1280, 648)
const DPI := 2.25

var _host: GameUi
var _saved: Array


func before_each() -> void:
	_saved = [
		UiScale.mobile_layout,
		UiScale.form_override,
		UiScale.touch_probe,
		DisplayLayout._safe_area_source,
		HdMenuLayout.art,
		HdKeyHints.last_device,
		HdNumberInput.initial
	]
	await super.before_each()
	UiScale.mobile_layout = true
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return true
	DisplayLayout.set_safe_area_source(func() -> Array: return [SAFE, screen, true])
	UiScale.configure(DPI, 150, Vector2(screen))
	HdKeyHints.last_device = &"touch"
	HdMenuLayout.art = ArtResolver.new()
	_host = GameUi.new()
	add_child_autofree(_host)
	_host.text_service = TextService.load_from("res://content/text")
	_host._list.sort_children.connect(HdMenuLayout.settle.bind(_host))


func after_each() -> void:
	_host.release_for_quit()
	UiScale.mobile_layout = _saved[0]
	UiScale.form_override = _saved[1]
	UiScale.touch_probe = _saved[2]
	var source: Callable = _saved[3]
	DisplayLayout.set_safe_area_source(source)
	HdMenuLayout.art = _saved[4]
	HdKeyHints.last_device = _saved[5]
	HdNumberInput.initial = _saved[6]
	await super.after_each()


func _open_pad(minimum: int, maximum: int) -> Pad:
	HdNumberInput.initial = 3
	_host.input_number(TextRef.ui("supply.food"), minimum, maximum)
	await wait_process_frames(5)
	await click(_host._number.get_line_edit().get_global_rect().get_center())
	await wait_process_frames(3)
	var pad := get_tree().get_first_node_in_group(Pad.GROUP) as Pad
	assert_not_null(pad)
	return pad


func _check_keys(pad: Pad) -> Dictionary[String, Button]:
	var paper := Rect2(pad.position, pad.size)
	var margin := (Vector2(SAFE.size) * 0.055).floor()
	assert_true(Rect2(margin, Vector2(SAFE.size) - margin * 2).encloses(paper), str(paper))
	assert_lte(paper.size.x, SAFE.size.x * 0.4)
	assert_gte(paper.position.x, SAFE.size.x * 0.54)
	var keys: Dictionary[String, Button] = {}
	var hits: Array[Rect2] = []
	var local := Rect2(Vector2.ZERO, paper.size)
	for node: Node in pad.find_children("*", "Button", true, false):
		var key := node as Button
		var hit := key.get_global_rect()
		assert_true(key.is_visible_in_tree() and local.encloses(hit), key.text)
		assert_gte(minf(hit.size.x, hit.size.y), 48 * DPI, key.text)
		assert_false(TextFit.button_overflows(key), key.text)
		var plate := key.get_theme_stylebox(&"normal") as StyleBoxTexture
		assert_lt(plate.expand_margin_left, 0.0, key.text)
		for other: Rect2 in hits:
			assert_false(hit.intersects(other), str(key.text, hit, other))
		hits.append(hit)
		keys[key.text] = key
	assert_eq(keys.size(), 14)
	for name_key: String in ["common.back", "common.confirm"]:
		var action := keys[_host.label(TextRef.ui(name_key))]
		assert_gte(action.size.x / action.size.y, 2.2)
	for node: Node in pad.find_children("*", "Label", true, false):
		var line := node as Label
		assert_false(TextFit.overflows(line), line.text)
		assert_true(local.encloses(line.get_global_rect()))
		for hit: Rect2 in hits:
			assert_false(hit.intersects(line.get_global_rect()), line.text)
	return keys


func _tap(pad: Pad, key: Button, edge: bool = false) -> void:
	var hit := key.get_global_rect()
	var point := hit.get_center()
	if edge:
		# 左边框内缩后的透明区域也归这枚键。
		point.x = hit.position.x + 1
	await click(Vector2(pad.position) + point)


func test_compact_pad_keeps_live_shortage_and_stock_visible() -> void:
	var facility := _host.facility_view
	assert_true(facility.open_facility(HdMenuLayout.art, &"harbor", 0, "伦敦", "码头", "", 100))
	var fixture := Table.new()
	for percent: int in [80, 100, 150]:
		UiScale.configure(DPI, percent, Vector2(screen))
		facility.fit_area()
		UiScale.announce()
		var spec := fixture._spec()
		spec.cells[1]["max_count"] = 5
		_host.choose(spec)
		await wait_process_frames(4)
		var table := A3Screens.of(_host).supply_table
		await RealInput.press(self, table.cells()[1])
		var pad := await _open_pad(0, 5)
		if pad == null:
			break
		var keys := _check_keys(pad)
		await _tap(pad, keys["6"], true)
		assert_eq(pad._readout.text, "6")
		assert_true(pad._accept.disabled)
		assert_eq(_host._number.value, 3.0)
		var paper := Rect2(pad.position, pad.size)
		assert_lt(table.cells()[1].get_global_rect().end.x, paper.position.x)
		for id: String in ["Spent", "Cash"]:
			var line := table.find_child(id, true, false) as Label
			assert_true(line.is_visible_in_tree())
			assert_true(Rect2(SAFE).encloses(line.get_global_rect()))
			assert_lt(line.get_global_rect().end.x, paper.position.x)
			assert_eq(line.get_theme_color(&"font_color"), UiSkinHd.WARNING)
			assert_true(line.text.contains("120" if id == "Spent" else "100"))
			assert_false(TextFit.overflows(line), line.text)
		await _tap(pad, keys["←"])
		assert_true(pad._accept.disabled)
		await _tap(pad, keys["0"])
		assert_eq(pad._readout.text, "0")
		await _tap(pad, keys[_host.label(TextRef.ui("harbor.quick.max"))])
		assert_eq(pad._readout.text, "5")
		assert_false(pad._accept.disabled)
		await _tap(pad, keys[_host.label(TextRef.ui("common.back"))])
		await wait_process_frames(2)
		assert_null(get_tree().get_first_node_in_group(Pad.GROUP))
		assert_eq(_host._number.value, 3.0)
		_host.cancel()
		await wait_process_frames(2)
	fixture.free()


func test_signed_amount_at_max_scale_stays_inside_pad() -> void:
	var pad := await _open_pad(-99999999, 99999999)
	if pad == null:
		return
	var keys := _check_keys(pad)
	var paper := Rect2i(pad.position, pad.size)
	for digit: String in ["1", "2", "3", "4", "5", "6", "7", "8", "±"]:
		await _tap(pad, keys[digit])
	assert_eq(pad._readout.text, "-12345678")
	assert_eq(Rect2i(pad.position, pad.size), paper)
	assert_false(TextFit.overflows(pad._readout))
	await _tap(pad, pad._accept)
	await wait_process_frames(2)
	assert_true(_host.active)
	assert_eq(_host._number.value, -12345678.0)
