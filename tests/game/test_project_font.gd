# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT、ACC-X-DEVICE
# 独立画布没有父主题。既检查项目资源，也验证已建港名类标签实际取得的字库。
extends HdReleaseTest


func test_unstyled_label_and_loading_cover_follow_locale() -> void:
	var original := UiSkinHd.locale
	var ui := GameUi.new()
	var box := GameTextBox.new()
	var coordinator := GameUiCoordinator.new()
	add_child_autofree(ui)
	add_child_autofree(box)
	add_child_autofree(coordinator)
	coordinator.set_process(false)
	var store := AppSettings.new(MemorySaveBackend.new())
	var settings := store.load_settings()
	settings["locale"] = "zh_hans"
	coordinator.configure(ui, box, store, settings, "res://data", ArtResolver.new())
	var layer := CanvasLayer.new()
	add_child_autofree(layer)
	var ports := Hd2dSeaPortLabels.new()
	layer.add_child(ports)
	var port := ports._plate(0).get_child(0) as Label
	port.text = "里斯本"
	var label := Label.new()
	label.text = "里斯本"
	layer.add_child(label)
	var cover := Hd2dSeaLoadingCover.new()
	layer.add_child(cover)
	cover.set_text("正在载入")
	_check_font(label, cover, port)
	settings["locale"] = "zh_hant"
	coordinator._save_preferences(settings)
	await wait_process_frames(2)
	assert_eq(UiSkinHd.locale, &"zh_Hant")
	_check_font(label, cover, port)
	for locale: StringName in [&"en", &"ja", &"zh_Hans"]:
		UiSkinHd.set_locale(locale)
		await wait_process_frames(2)
		_check_font(label, cover, port)
	UiSkinHd.set_locale(original)


func _check_font(label: Label, cover: Hd2dSeaLoadingCover, port: Label) -> void:
	var project := ThemeDB.get_project_theme()
	assert_not_null(project)
	if project == null:
		return
	var expected := UiSkinHd.font()
	assert_not_null(expected)
	assert_true(expected.has_char("里".unicode_at(0)))
	assert_same(project.default_font, expected)
	var port_font := port.get_theme_font(&"font")
	assert_ne(port_font, ThemeDB.fallback_font)
	for code: int in port.text.to_utf32_buffer().to_int32_array():
		assert_true(port_font.has_char(code))
	for item: Label in [label, cover.label]:
		var actual := item.get_theme_font(&"font")
		assert_same(actual, expected, str(UiSkinHd.locale, item.name))
		assert_ne(actual, ThemeDB.fallback_font)
