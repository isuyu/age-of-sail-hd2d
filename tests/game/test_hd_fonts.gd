# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# HD-2D 界面字库（ui-hd2d.md §3）：简繁各有 Medium/Bold，覆盖游戏文字，缺字按平台回退。
extends GutTest


func test_hd_fonts_resolve_per_locale_and_weight() -> void:
	var resolver: FontResolver = FontResolver.new()
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		for bold: bool in [false, true]:
			var font: Font = resolver.resolve_hd(locale, bold)
			assert_not_null(font, "%s %s" % [locale, bold])
			assert_true(font.has_char("航".unicode_at(0)))
			assert_eq(font.fallbacks.size(), 1)
			assert_eq(font.fallbacks[0] is SystemFont, OS.get_name() != "iOS")
	var hans: Font = resolver.resolve_hd(&"zh_Hans")
	var hant: Font = resolver.resolve_hd(&"zh_Hant")
	assert_ne(hans.resource_path, hant.resource_path, "简体用 SC、繁体用 TC")
	assert_true(hant.has_char("時".unicode_at(0)))
	assert_true(hans.has_char("Ⅱ".unicode_at(0)), "繁体游戏名用罗马数字 Ⅱ")


func test_ios_sans_and_serif_keep_locale_and_cover_extra_glyphs() -> void:
	var resolver: FontResolver = FontResolver.new()
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		var region: String = "_tc_" if locale == &"zh_Hant" else "_sc_"
		for section: String in ["hd", "hd_serif"]:
			var primary: Font = resolver.resolve_hd(locale, true, section)
			assert_true(primary.resource_path.contains(region))
			# 不改动 ResourceLoader 和皮肤共用的字库。
			var font: FontFile = primary.duplicate() as FontFile
			resolver._set_ios_fallback(font, locale)
			assert_true(font.allow_system_fallback)
			assert_eq(font.fallbacks.size(), 1)
			assert_eq(font.fallbacks[0], resolver.resolve(locale))
			assert_false(font.fallbacks[0] is SystemFont)
			assert_true(font.has_char("曌".unicode_at(0)), "扩展姓名用字由包内备份提供")
			assert_gt(font.get_height(24), 0.0)


func test_missing_fonts_do_not_leave_invalid_fallbacks() -> void:
	var resolver: FontResolver = FontResolver.new()
	assert_null(FontResolver._load_font("res://content/fonts/missing.otf"))
	assert_null(resolver.resolve_hd(&"zh_Hans", false, "missing"))
	var font: FontFile = FontFile.new()
	font.fallbacks = [resolver.resolve(&"zh_Hans")]
	font.allow_system_fallback = false
	resolver._set_ios_fallback(font, &"missing")
	assert_true(font.fallbacks.is_empty())
	assert_true(font.allow_system_fallback)
