# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 离屏只记录振动请求，不调用设备马达。
extends HdReleaseTest

const Haptics = preload("res://game/input/mobile_haptics.gd")

var _old: Array
var _pulses: Array[int] = []
var _strengths: Array[float] = []


func before_each() -> void:
	_old = [
		UiScale.mobile_layout,
		UiScale.form_override,
		UiScale.touch_probe,
		HdMenuLayout.art,
		Haptics._sink,
		Haptics._enabled,
		Haptics._paused,
		Haptics._last_ms,
		HdKeyHints.last_device
	]
	await super.before_each()
	_pulses.clear()
	_strengths.clear()
	Haptics._sink = func(ms: int, strength: float) -> void:
		_pulses.append(ms)
		_strengths.append(strength)
	Haptics.set_paused(false)
	Haptics._last_ms = -Haptics.COOLDOWN_MS
	Haptics.configure(true)


func after_each() -> void:
	Haptics.configure(false)
	Haptics._sink = _old[4]
	Haptics._enabled = _old[5]
	Haptics._paused = _old[6]
	Haptics._last_ms = _old[7]
	UiScale.mobile_layout = _old[0]
	UiScale.form_override = _old[1]
	UiScale.touch_probe = _old[2]
	HdMenuLayout.art = _old[3]
	HdKeyHints.last_device = _old[8]
	await super.after_each()


func test_same_press_uses_strongest_feedback_only() -> void:
	var bus := EventBus.new(false)
	bus.emitted.connect(Haptics.on_event)
	Haptics.light()
	bus.emit(&"economy.goods_bought", {"amount": 3})
	Haptics.light()
	assert_true(_pulses.is_empty())
	await wait_process_frames(2)
	assert_eq(_pulses, [Haptics.MEDIUM_MS])
	Haptics._last_ms = Time.get_ticks_msec()
	Haptics.medium()
	Haptics.light()
	assert_eq(Haptics._pending, 0)
	Haptics._last_ms = -Haptics.COOLDOWN_MS
	Haptics.light()
	Haptics.light()
	await wait_process_frames(2)
	assert_eq(_pulses, [Haptics.MEDIUM_MS, Haptics.LIGHT_MS])
	if _strengths.size() == 2:
		assert_gt(_strengths[0], _strengths[1])


func test_disable_or_suspend_discards_pending_feedback() -> void:
	Haptics.medium()
	Haptics.configure(false)
	Haptics.light()
	Haptics.configure(true)
	await wait_process_frames(2)
	assert_true(_pulses.is_empty())
	Haptics.light()
	Haptics.set_paused(true)
	Haptics.medium()
	Haptics.set_paused(false)
	await wait_process_frames(2)
	assert_true(_pulses.is_empty())
	if OS.get_name() not in ["Android", "iOS"]:
		UiScale.mobile_layout = true
		Haptics._sink = Callable()
		Haptics.configure(true)
		assert_false(Haptics._enabled, "桌面模拟手机布局也不能调用马达")


func test_focus_change_discards_queued_pulse_and_resumes_once() -> void:
	var hook: PlatformNotificationHook = PlatformNotificationHook.new()
	add_child_autofree(hook)
	hook.setup(MobilePlatformServices.new())
	hook.audio_pause_callback = Haptics.set_paused
	Haptics.light()
	hook.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	hook.notification(NOTIFICATION_APPLICATION_PAUSED)
	Haptics.medium()
	hook.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	hook.notification(NOTIFICATION_APPLICATION_RESUMED)
	await wait_process_frames(2)
	assert_true(_pulses.is_empty(), "切回前台不补振")
	Haptics.light()
	await wait_process_frames(2)
	assert_eq(_pulses, [16])
	assert_eq(_strengths, [0.42])


func test_trade_and_damage_only_after_success() -> void:
	var bus := EventBus.new(false)
	bus.emitted.connect(Haptics.on_event)
	bus.emit(&"economy.money_changed", {"delta": 40})
	bus.emit(&"economy.goods_sold", {"amount": 0})
	bus.emit(&"combat.shot", {"damage": 0})
	bus.emit(&"combat.boarded", {"losses": Vector2i.ZERO})
	bus.emit(&"combat.duel_round", {"damage": 0})
	bus.emit(&"combat.duel_clash", {"lost": [0, 0]})
	bus.emit(&"combat.ship_sunk", {"id": 3})
	assert_eq(Haptics._pending, 0)
	for entry: Array in [
		[&"economy.goods_sold", {"amount": 1}],
		[&"economy.item_bought", {"item_id": 0}],
		[&"economy.item_sold", {"item_id": 1}],
		[&"combat.shot", {"damage": 7}],
		[&"combat.boarded", {"losses": Vector2i(2, 1)}],
		[&"combat.duel_round", {"damage": 5}],
		[&"combat.duel_clash", {"lost": [4, 0]}]
	]:
		var kind: StringName = entry[0]
		var payload: Dictionary = entry[1]
		Haptics._last_ms = -Haptics.COOLDOWN_MS
		bus.emit(kind, payload)
		assert_eq(Haptics._pending, Haptics.MEDIUM_MS, str(kind))
		Haptics._flush()


func test_only_playable_card_selection_is_light() -> void:
	var hand := HdDuelDeckHand.new()
	add_child_autofree(hand)
	var card := HdDuelDeckCard.new()
	card.action = 0
	card.locked = true
	hand.fill([card], [])
	hand._on_pointed(card, true)
	hand._on_picked(card, false)
	assert_eq(Haptics._pending, 0)
	card.locked = false
	hand._on_picked(card, false)
	assert_eq(hand.selected, 0)
	assert_eq(Haptics._pending, Haptics.LIGHT_MS)
	Haptics._flush()
	Haptics._last_ms = -Haptics.COOLDOWN_MS
	hand.select(0)
	hand.deselect()
	assert_eq(Haptics._pending, 0)


func test_haptics_settings_persist_and_upgrade() -> void:
	var backend := MemorySaveBackend.new()
	var settings := AppSettings.new(backend)
	var old := AppSettings.defaults()
	old.erase("haptics")
	old["locale"] = "zh_hant"
	backend.files[AppSettings.NAME] = JSON.stringify(old).to_utf8_buffer()
	var doc := settings.load_settings()
	var upgraded: bool = doc["haptics"]
	assert_eq(upgraded, true)
	var saved_locale: String = doc["locale"]
	assert_eq(saved_locale, "zh_hant")
	doc["haptics"] = false
	assert_eq(settings.save_settings(doc), OK)
	var reloaded: bool = AppSettings.new(backend).load_settings()["haptics"]
	assert_eq(reloaded, false)
	doc["haptics"] = "false"
	assert_eq(settings.save_settings(doc), OK)
	var fallback: bool = settings.load_settings()["haptics"]
	assert_eq(fallback, true)


func test_sound_page_toggle_and_restore_on_phone_and_tablet_only() -> void:
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return true
	HdMenuLayout.art = ArtResolver.new()
	var text := TextService.load_from("res://content/text")
	for width: int in [1280, 3040, 1920]:
		UiScale.mobile_layout = width != 1920
		HdKeyHints.last_device = &"touch" if UiScale.mobile_layout else &"mouse"
		var pixels := Vector2i(width, 1904 if width == 3040 else (720 if width == 1280 else 1080))
		await use_size(pixels)
		UiScale.configure(2.75 if width == 3040 else 2.25, 100, Vector2(pixels))
		var panel := PreferencesPanel.new()
		add_child(panel)
		panel.platform = (
			MobilePlatformServices.new() if UiScale.mobile_layout else DesktopPlatformServices.new()
		)
		text.set_locale(&"zh_Hant" if width == 3040 else &"zh_Hans")
		var doc := AppSettings.defaults()
		doc["haptics"] = UiScale.mobile_layout
		var backend := MemorySaveBackend.new()
		var store := AppSettings.new(backend)
		panel.changed.connect(
			func(values: Dictionary) -> void: assert_eq(store.save_settings(values), OK)
		)
		panel.open(doc, text)
		panel.fit_area(DisplayLayout.control_safe_rect(Vector2(pixels)))
		panel._show_page(1)
		await wait_process_frames(3)
		var row := panel.find_child("Haptics", true, false) as Button
		if UiScale.mobile_layout:
			assert_not_null(row)
			if row != null:
				assert_true(row.is_visible_in_tree())
				assert_string_contains(row.text, "觸覺回應" if width == 3040 else "触感反馈")
				row.grab_focus()
				panel._frame_scroll.reveal(row)
				await wait_process_frames(3)
				var receivers := panel.changed.get_connections().size()
				watch_signals(panel)
				await RealInput.press(self, row, Vector2(0.3, 0.5))
				assert_signal_emit_count(panel, "changed", 1)
				# GUT 用被监听对象作字典键。逐屏解绑，避免用例收尾时遍历多个已释放的面板。
				clear_signal_watcher()
				assert_eq(panel.changed.get_connections().size(), receivers)
				var toggled: bool = panel.values["haptics"]
				assert_eq(toggled, false)
				var saved: bool = AppSettings.new(backend).load_settings()["haptics"]
				assert_eq(saved, false)
		else:
			assert_null(row)
		panel._restore_answered(true)
		var restored: bool = panel.values["haptics"]
		assert_eq(restored, UiScale.mobile_layout)
		var reloaded: bool = AppSettings.new(backend).load_settings()["haptics"]
		assert_eq(reloaded, UiScale.mobile_layout)
		panel.free()
