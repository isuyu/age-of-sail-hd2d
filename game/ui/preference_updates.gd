# 偏好按实际差异分发。海上倍率也是全局动画速度，不能因此重建镜头、主题或控件。
extends RefCounted


static func changed(before: Dictionary, after: Dictionary, keys: Array[String]) -> bool:
	for key: String in keys:
		if before.get(key) != after.get(key):
			return true
	return false


## 返回已保存的偏好。窗口可能被平台回退，设置页输入还需经过 AppSettings 的校验和规范化。
static func save(host: GameUiCoordinator, values: Dictionary) -> Dictionary:
	var previous: Dictionary = host.preferences
	if values == previous:
		return previous
	values = values.duplicate(true)
	if values.get("keymaps") != previous.get("keymaps"):
		values["keymaps"] = GameInputBindings.apply(values.get("keymaps"))
	var window: Dictionary = values.get("window", {})
	if host.platform != null and window != previous.get("window"):
		host.platform.apply_window(window)
		if host.preferences_panel != null:
			host.preferences_panel.sync_window(window)
	if host.settings.save_settings(values) != OK:
		Diagnostics.warn(&"app.preferences_save_failed")
		return previous
	return host.settings.load_settings()


static func refresh_language(host: GameUiCoordinator) -> void:
	host.text_box.palette = ClassicPalette.load_from(host.content_directory)
	InfoWindow.palette = host.text_box.palette
	var locale: StringName = host.ui.text_service.package_for(str(host.preferences["locale"]))
	host.ui.text_service.set_locale(locale)
	UiSkinHd.set_locale(locale)
	DeckDuelCatalog.use_text(host.ui.text_service)
	if is_instance_valid(host.title_screen):
		# 标题 logo 按界面语言选简繁。
		host.title_screen.set_art(host.resolver)
		host._hero_select_art()
	var font: Font = UiSkin.body_font(FontResolver.new().resolve(locale))
	host.ui._root.theme.default_font = font
	host.text_box._panel.theme.default_font = font
	# 字体原地变化也要重投影派生主题，不能以基础Theme对象身份当作字体身份。
	host._facility_snapshot.clear()
	host.ui._layout()
	host._apply_preference_gear(host.preference_gear.title)
	host._relabel()
	host._update_port_title()


static func apply_runtime(main: GameMain, previous: Dictionary) -> void:
	var values: Dictionary = main.preferences
	var current: Node = (
		main.stage.get_node_or_null("View") if is_instance_valid(main.stage) else null
	)
	if (
		main.session != null
		and changed(
			previous,
			values,
			["extended_shipyard_rare", "extended_officer_skills", "extended_item_bag_200"]
		)
	):
		main.session.extended.apply(values)
	if changed(previous, values, ["original_sfx", "haptics", "volume", "music_pack"]):
		main._apply_feedback()
	if changed(previous, values, ["quality_tier", "window"]):
		main._apply_quality()
	elif changed(previous, values, ["sea_steering", "storm_shake", "sea_survey_fog"]):
		main._apply_sea_preferences(current)
	if previous.get("anim_speed") != values["anim_speed"]:
		var speed: float = values["anim_speed"]
		main.combat_host.speed = speed
		if current is Hd2dSeaView:
			(current as Hd2dSeaView).animation_speed = speed
		elif current is Hd2dCityView:
			var city := current as Hd2dCityView
			city.animation_speed = speed
			if city.hero != null:
				city.hero.time_scale = speed
		elif current is EndingStageBase:
			current.call("configure", main.session, main._stage_resolver(), speed)
	if previous.get("locale") != values["locale"]:
		main.story.set_skip_label(main.ui.label(TextRef.ui("story.skip")))
		main.replay.presenter.set_skip_label(main.ui.label(TextRef.ui("story.skip")))
		main.combat_host.refresh_layout()
