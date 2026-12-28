# 批准的OFL字体。繁体“原版点阵字形”选项不做（DEC-NO-ORIGINAL-GLYPHS，用户 2026-11-18 定）。
class_name FontResolver
extends RefCounted


func resolve(locale: StringName) -> Font:
	var raw: Variant = JSON.parse_string(
		PackFiles.read_text("res://content/fonts/font_config.json")
	)
	if not raw is Dictionary:
		return null
	var config: Dictionary = raw
	var path: String = config.get(String(locale), "")
	return _load_font(path)


static func _load_font(path: String) -> Font:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as Font


## HD-2D 界面字库（ui-hd2d.md §3）：简体 SC、繁体 TC，Medium 正文、Bold 标题。
## section 为 font_config.json 的段名：hd 为思源黑体子集，hd_serif 为羊皮纸卡片用的思源宋体子集。
## 子集只含游戏现有文字；扩展包新增的字由回退字库补齐。
func resolve_hd(locale: StringName, bold: bool = false, section: String = "hd") -> Font:
	var raw: Variant = JSON.parse_string(
		PackFiles.read_text("res://content/fonts/font_config.json")
	)
	if not raw is Dictionary:
		return null
	var config: Dictionary = raw
	var hd: Dictionary = config.get(section, {})
	var weights: Dictionary = hd.get(String(locale), hd.get("zh_Hans", {}))
	var path: String = weights.get("bold" if bold else "medium", "")
	var font: FontFile = _load_font(path) as FontFile
	if font == null:
		return null
	if OS.get_name() == "iOS":
		_set_ios_fallback(font, locale)
		return font
	var fallback: SystemFont = SystemFont.new()
	fallback.font_names = (
		["Songti SC", "SimSun", "Noto Serif CJK SC"]
		if section == "hd_serif"
		else ["PingFang SC", "Microsoft YaHei", "Noto Sans CJK SC"]
	)
	font.fallbacks = [fallback]
	return font


## Godot 4.7.2 的 SystemFont 可能保留 FreeType 打不开的系统字面，量行高时每次都会重试。
## iOS 只显式挂包内同语种的完整字库；两者都缺的字仍让 TextServer 按需找系统字体并验证。
func _set_ios_fallback(font: FontFile, locale: StringName) -> void:
	var bundled: Font = resolve(locale)
	var fallbacks: Array[Font] = []
	if bundled != null and bundled != font:
		fallbacks.append(bundled)
	font.fallbacks = fallbacks
	font.allow_system_fallback = true
