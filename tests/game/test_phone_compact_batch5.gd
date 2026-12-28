# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 用真机的内存首行和 040 船详的长介绍，检查内存分档、诊断浮窗及触控安全区。
extends HdReleaseTest

const MEM_TOTAL: String = "MemTotal:       11473784 kB"
const SHIP: String = "圣玛丽亚孔塞桑"


## 只统计进入探测流程的次数，三个入口保持默认，才能覆盖进程缓存分支。
class CountedPlatform:
	extends MobilePlatformServices
	var probes: int = 0
	var sample: int = 11749154816

	func _probe_physical_memory(_report: bool) -> int:
		probes += 1
		return sample


var _saved_physical: int
var _touch: Callable
var _mobile: bool
var _form: int
var _art: ArtResolver


func before_each() -> void:
	_saved_physical = MobilePlatformServices._cached_physical
	MobilePlatformServices._cached_physical = -1
	_touch = UiScale.touch_probe
	_mobile = UiScale.mobile_layout
	_form = UiScale.form_override
	_art = HdMenuLayout.art
	await super.before_each()
	UiScale.touch_probe = func() -> bool: return true
	UiScale.form_override = -1
	HdMenuLayout.art = ArtResolver.new()


func after_each() -> void:
	MobilePlatformServices._cached_physical = _saved_physical
	HdMenuLayout.art = _art
	UiScale.touch_probe = _touch
	UiScale.mobile_layout = _mobile
	UiScale.form_override = _form
	DisplayLayout.reset_safe_area_source()
	await super.after_each()


func test_zero_length_proc_stream_reads_before_eof_and_stops_at_limit() -> void:
	# 模拟长度为 0 且首读前 EOF 已为真的 proc 文件。
	var eof: Callable = func() -> bool: return true
	var first: Callable = func() -> String: return MEM_TOTAL
	assert_eq(MobilePlatformServices._meminfo_total_line(first, eof), MEM_TOTAL)
	var reads: Array[int] = [0]
	var missing: Callable = func() -> String:
		reads[0] += 1
		return ""
	assert_eq(MobilePlatformServices._meminfo_total_line(missing, eof), "")
	assert_eq(reads[0], 1)
	reads[0] = 0
	var more: Callable = func() -> bool: return false
	assert_eq(MobilePlatformServices._meminfo_total_line(missing, more), "")
	assert_eq(reads[0], 128)
	if not OS.has_feature("android"):
		assert_eq(MobilePlatformServices._read_meminfo(), "")
		assert_eq(MobilePlatformServices._read_android_activity_memory(), -1)


func test_java_reader_skips_other_fields_and_stops_on_null() -> void:
	var rows: Array = ["MemFree: 8 kB", "", "MemTotal: 15517668 kB", "Buffers: 12 kB"]
	var read_line: Callable = func() -> Variant: return rows.pop_front()
	var line: String = MobilePlatformServices._meminfo_total_line(read_line)
	assert_eq(MobilePlatformServices.parse_meminfo_total_bytes(line), 15890092032)
	assert_eq(rows.size(), 1)
	rows.append(null)
	rows.append(MEM_TOTAL)
	assert_eq(MobilePlatformServices._meminfo_total_line(read_line), "")
	assert_eq(rows.size(), 1)


func test_activity_manager_precedes_proc_and_uses_64_bit_bytes() -> void:
	var mobile: MobilePlatformServices = MobilePlatformServices.new()
	var calls: Array[String] = []
	mobile.memory_info = func() -> Dictionary: return {"physical": -1}
	mobile.rendering_method = func() -> String: return "mobile"
	mobile.meminfo_reader = func() -> String:
		calls.append("proc")
		return MEM_TOTAL
	for bytes: int in [11749154816, 15890092032]:
		mobile.adapter_name = func() -> String:
			return "Adreno (TM) 730" if bytes == 11749154816 else "Adreno (TM) 830"
		mobile.android_memory_reader = func() -> int:
			calls.append("am")
			return bytes
		assert_eq(mobile.physical_memory_bytes(), bytes)
		assert_eq(mobile.device_tier(), 2)
	assert_eq(calls.size(), 4)
	assert_false(calls.has("proc"))
	mobile.memory_info = func() -> Dictionary: return {"physical": 4294967296}
	assert_eq(mobile.physical_memory_bytes(), 4294967296)
	assert_eq(calls.size(), 4)
	assert_eq(MobilePlatformServices._cached_physical, -1)


func test_default_memory_probe_is_shared_even_on_failure() -> void:
	var first: CountedPlatform = CountedPlatform.new()
	var second: CountedPlatform = CountedPlatform.new()
	assert_eq(first.physical_memory_bytes(), first.sample)
	first.device_tier()
	assert_eq(second.physical_memory_bytes(), first.sample)
	assert_eq(first.probes, 1)
	assert_eq(second.probes, 0)
	MobilePlatformServices._cached_physical = -1
	second.sample = -1
	assert_eq(second.physical_memory_bytes(), -1)
	assert_eq(first.physical_memory_bytes(), -1)
	assert_eq(second.probes, 1)
	assert_eq(first.probes, 1)


func test_each_custom_reader_bypasses_the_process_cache() -> void:
	MobilePlatformServices._cached_physical = 15890092032
	for key: StringName in [&"memory_info", &"android_memory_reader", &"meminfo_reader"]:
		var isolated: CountedPlatform = CountedPlatform.new()
		match key:
			&"memory_info":
				isolated.memory_info = func() -> Dictionary: return {}
			&"android_memory_reader":
				isolated.android_memory_reader = func() -> int: return -1
			&"meminfo_reader":
				isolated.meminfo_reader = func() -> String: return MEM_TOTAL
		assert_eq(isolated.physical_memory_bytes(), isolated.sample, str(key))
		assert_eq(isolated.probes, 1, str(key))
		assert_eq(MobilePlatformServices._cached_physical, 15890092032)


func test_s22_ram_tier_and_diagnostics_use_the_same_fallback() -> void:
	var mobile: MobilePlatformServices = MobilePlatformServices.new()
	mobile.memory_info = func() -> Dictionary: return {"physical": -1}
	mobile.android_memory_reader = func() -> int: return -1
	mobile.meminfo_reader = func() -> String: return MEM_TOTAL
	mobile.adapter_name = func() -> String: return "Adreno (TM) 730"
	mobile.rendering_method = func() -> String: return "mobile"
	assert_eq(mobile.physical_memory_bytes(), 11749154816)
	assert_eq(mobile.device_tier(), 2)
	var overlay: MobileDiagnostics = MobileDiagnostics.new(mobile)
	add_child_autofree(overlay)
	overlay._set_open(true)
	assert_string_contains(overlay._stats.text, "tier 2")
	assert_string_contains(overlay._stats.text, "RAM 11204.9 MiB")
	mobile.memory_info = func() -> Dictionary: return {"physical": 4294967296}
	assert_eq(mobile.physical_memory_bytes(), 4294967296)
	assert_eq(mobile.device_tier(), 1)
	mobile.memory_info = func() -> Dictionary: return {"physical": 0}
	mobile.meminfo_reader = func() -> String: return ""
	overlay._refresh(0.0)
	assert_string_contains(overlay._stats.text, "RAM N/A")
	assert_string_contains(overlay._stats.text, "tier 0")


func _ship() -> ShipDetailSpec:
	var spec: ShipDetailSpec = ShipDetailSpec.make_detail(TextRef.ui("fleet.ship", [SHIP]), 3, 12)
	spec.ship_type = 10
	spec.stock_no = 2
	spec.durability = 180
	spec.durability_max = 180
	spec.crew_min = 145
	spec.crew_max = 999
	spec.cargo = 1800
	spec.cannons = 120
	spec.price = 1234567
	spec.intro = TextRef.ui("fleet.ship", ["这艘船船体结实、货舱宽敞，适合远洋贸易；但转向迟缓，遇上暴风时要格外小心。"])
	spec.question = TextRef.ui("fleet.ship", ["要用 1,234,567 金币买下这艘%s吗？" % SHIP])
	return spec


func _check_ship(pixels: Vector2i, device: float, safe: Rect2i, percent: int = 100) -> void:
	UiScale.mobile_layout = device > 1.0
	DisplayLayout.set_safe_area_source(func() -> Array: return [safe, pixels, true])
	await use_size(pixels)
	UiScale.configure(device, percent, Vector2(pixels))
	var room: Rect2 = DisplayLayout.control_safe_rect(Vector2(pixels))
	var expected: Rect2 = Rect2(safe)
	if pixels.x in [3088, 2400]:
		expected.size.y -= 32.0 * device
	assert_eq(room, expected)
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	host.facility_view.nameplate.text = "造船厂老板"
	var view: ShipDetailView = host.ship_detail
	assert_true(view.present(_ship()))
	await wait_process_frames(3)
	var buttons: Array[Button] = [view._previous, view._next, view._yes, view._no]
	var sizes: Array[Vector2] = []
	for button: Button in buttons:
		sizes.append(button.size)
	print("B5 ", pixels, " @", device, " ", percent, "% ", sizes, " safe ", room)
	assert_lte(view._name.get_rect().end.y, view._title_bar.position.y)
	var content: Array[Control] = [
		view._card,
		view._picture,
		view._page,
		view._plate,
		view._reading,
		view._name,
		view._subtitle,
		view._ready_note,
		view._price_box,
		view._price_label,
		view._price
	]
	content.append_array(view._stat_labels)
	content.append_array(view._stat_values)
	assert_true(view._plate.is_visible_in_tree())
	assert_not_null(view._picture.texture)
	assert_almost_eq(view._picture.size.aspect(), 16.0 / 9.0, 0.001)
	var panel: Rect2 = view._panel.get_global_rect()
	assert_true(panel.encloses(view._card.get_global_rect()))
	assert_true(panel.encloses(view._price_box.get_global_rect()))
	assert_false(panel.intersects(view._plate.get_global_rect()))
	assert_false(panel.intersects(view._dialog.get_global_rect()))
	assert_false(view._intro.get_global_rect().intersects(view._question.get_global_rect()))
	for node: Control in content + [view._panel, view._dialog]:
		assert_true(room.grow(0.1).encloses(node.get_global_rect()), str(node.get_global_rect()))
	for index: int in buttons.size():
		var button: Button = buttons[index]
		var rect: Rect2 = button.get_global_rect()
		assert_true(button.is_visible_in_tree())
		assert_true(room.encloses(rect), str(rect))
		assert_gte(minf(rect.size.x, rect.size.y), UiScale.target(), str(rect))
		var role: StringName = (
			&"square" if index < 2 else (&"primary" if index == 2 else &"secondary")
		)
		assert_eq(UiGeometry.violations(button, role, room), PackedStringArray())
		var frame: Control = view._panel if index < 2 else view._dialog
		assert_true(frame.get_global_rect().grow(0.1).encloses(rect), str(rect))
		for other: int in range(index):
			assert_false(rect.intersects(buttons[other].get_global_rect()))
		for item: Control in content:
			assert_false(
				rect.intersects(item.get_global_rect()), "%s %s" % [rect, item.get_global_rect()]
			)


func test_ipad_4_3() -> void:
	await _check_ship(Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496))


func test_ipad_air() -> void:
	await _check_ship(Vector2i(2360, 1640), 2.0, Rect2i(0, 0, 2360, 1600))


func test_y700() -> void:
	await _check_ship(Vector2i(3040, 1904), 2.75, Rect2i(0, 0, 3040, 1904))


func test_s22() -> void:
	await _check_ship(Vector2i(3088, 1440), 3.75, Rect2i(100, 0, 2988, 1440))


func test_iphone_max() -> void:
	await _check_ship(Vector2i(2868, 1320), 3.0, Rect2i(186, 0, 2496, 1257))


func test_iphone_pro() -> void:
	await _check_ship(Vector2i(2556, 1179), 3.0, Rect2i(177, 0, 2202, 1116))


func test_small_phone() -> void:
	await _check_ship(Vector2i(2400, 1080), 2.75, Rect2i(0, 0, 2400, 1080))


func test_small_phone_high_dpi() -> void:
	await _check_ship(Vector2i(2400, 1080), 3.0, Rect2i(0, 0, 2400, 1080))


func test_small_phone_at_min_scale() -> void:
	await _check_ship(Vector2i(2400, 1080), 3.0, Rect2i(0, 0, 2400, 1080), 80)


func test_tablet_at_max_scale() -> void:
	await _check_ship(Vector2i(2048, 1536), 2.0, Rect2i(0, 0, 2048, 1496), 150)


func test_desktop_at_max_scale() -> void:
	await _check_ship(Vector2i(1920, 1080), 1.0, Rect2i(0, 0, 1920, 1080), 150)


func test_touch_desktop() -> void:
	await _check_ship(Vector2i(1920, 1080), 1.0, Rect2i(0, 0, 1920, 1080))
