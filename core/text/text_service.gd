# K04：从只读语言包加载；缺译逐级记录，格式化不调用表现节点。
class_name TextService
extends RefCounted

## #220：剧情改写文本包（现代改写与回想画廊标题），与原版文本、界面包分开存放。
const STORY_DIRECTORY: String = "story_modern"
## 剧情改写文本包只收此前缀的键，不能覆盖原版文本或界面键。
const STORY_PREFIX: String = "story:"
const KNOWN_FILES: Dictionary[String, String] = {
	"zh_hans.json": "zh_Hans",
	"zh_hant.json": "zh_Hant",
	"zh_hant_original.json": "zh_Hant_original"
}

## RC-135：数字与量词间插 U+2060，只给要上屏自动换行的服务打开（界面层装配时设）。
## 剧情原生流程拿格式化结果做比对（如 activate_gift），这里默认关，保持原样。
var join_units: bool = false
var _packages: Dictionary = {}
## 移动端只常驻当前语言。目录保留原文、界面、改写的顺序，扩展键最后叠加。
var _sources: Dictionary[String, Array] = {}
var _extensions: Dictionary = {}
var _names: Dictionary = {}
var _fallbacks: Dictionary = {}
var _locale: StringName = &"zh_Hans"
var _format_depth: int = 0
var _missing_titles: Dictionary[StringName, bool] = {}


## 文本包（text_zh_hans.nkp 等，nkp-format.md）与数据表包同在上一级的 packs.json，root 为 text；
## 读文件经 PackFiles：包里有就读包，没有就读散放 JSON，调用方的目录与文本 ID 不变。
static func load_from(
	directory: String, lazy: bool = OS.has_feature("mobile"), setting: String = "zh_hans"
) -> TextService:
	var service: TextService = TextService.new()
	var has_ui: bool = has_ui_package(directory)
	service._load_directory(directory, false, "", lazy)
	if has_ui:
		service._load_directory(directory.path_join("ui"), true, "", lazy)
	if PackFiles.dir_exists(directory.path_join(STORY_DIRECTORY)):
		service._load_directory(directory.path_join(STORY_DIRECTORY), false, STORY_PREFIX, lazy)
	if lazy:
		service._activate(service.package_for(setting))
	service._report_unresolved_controls()
	return service


## 目录里有界面包（散放的 ui/ 或文本包里的 ui/ 条目）；先挂载上一级的包清单。
static func has_ui_package(directory: String) -> bool:
	PackFiles.mount_catalog(directory.get_base_dir())
	return PackFiles.dir_exists(directory.path_join("ui"))


func _report_unresolved_controls() -> void:
	var counts: Dictionary = {}
	for code: String in _packages:
		var count: int = 0
		var entries: Dictionary = _packages[code]
		for identifier: String in entries:
			var entry: Dictionary = entries[identifier]
			for raw: Variant in entry["controls"]:
				if not raw is Dictionary:
					continue
				var control: Dictionary = raw
				if control.get("kind", "OTHER") == "OTHER":
					count += 1
		if count > 0:
			counts[code] = count
	if not counts.is_empty():
		# TODO(needs-research): 具体消费者语义仍保留在源控制元数据；加载时汇总一次。
		Diagnostics.warn(&"text.control_needs_research", {"counts_by_locale": counts})


## prefix 非空时只收该前缀的键（剧情改写文本包）；ui 包固定要求 ui: 前缀。
func _load_directory(directory: String, ui: bool, prefix: String = "", lazy: bool = false) -> void:
	if not PackFiles.dir_exists(directory):
		Diagnostics.warn(&"text.directory_missing", {"directory": directory})
		return
	for filename: String in PackFiles.files_at(directory):
		if not filename.ends_with(".json") or filename == "index.json":
			continue
		var path: String = directory.path_join(filename)
		# 已知文件名无需解析大表。新语言的大小写由包内 locale 决定。
		var package: Dictionary = {} if lazy and KNOWN_FILES.has(filename) else _read_package(path)
		var code: String = package.get("locale", KNOWN_FILES.get(filename, "") if lazy else "")
		if code.is_empty():
			continue
		if lazy:
			if not _sources.has(code):
				_sources[code] = []
			_sources[code].append([path, ui, prefix])
		else:
			if not _packages.has(code):
				_packages[code] = {}
			var entries: Dictionary = _packages[code]
			_merge_entries(entries, package, ui, prefix)


func _read_package(path: String) -> Dictionary:
	var filename: String = path.get_file()
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	if not parsed is Dictionary:
		Diagnostics.warn(&"text.invalid_package", {"file": filename})
		return {}
	var package: Dictionary = parsed
	if not package.get("locale") is String or not package.get("entries") is Dictionary:
		Diagnostics.warn(&"text.invalid_package", {"file": filename})
		return {}
	var code: String = package["locale"]
	if filename != code.to_lower() + ".json":
		Diagnostics.warn(&"text.filename_mismatch", {"file": filename})
		return {}
	return package


func _merge_entries(
	entries: Dictionary, package: Dictionary, ui: bool, prefix: String, skip: Dictionary = {}
) -> void:
	for identifier: String in package["entries"]:
		if skip.has(identifier):
			continue
		var candidate: Variant = package["entries"][identifier]
		if ui and not identifier.begins_with("ui:"):
			Diagnostics.warn(&"text.invalid_ui_key", {"id": identifier})
			continue
		if not prefix.is_empty() and not identifier.begins_with(prefix):
			Diagnostics.warn(&"text.invalid_pack_key", {"id": identifier, "prefix": prefix})
			continue
		if not candidate is Dictionary:
			Diagnostics.warn(&"text.invalid_entry", {"id": identifier})
			continue
		var entry: Dictionary = candidate
		if ui and (entry.get("text_id") is String or entry.get("variants") is Dictionary):
			# 界面键只引用原文身份；仍走当前语言和既有回退链。
			entry = entry.duplicate(true)
			entry["text"] = ""
			entry["controls"] = []
		if not entry.get("text") is String or not entry.get("controls") is Array:
			Diagnostics.warn(&"text.invalid_entry", {"id": identifier})
			continue
		entries[identifier] = entry


func _read_locale(code: String, missing_only: bool = false) -> Dictionary:
	var entries: Dictionary = {}
	var active: Dictionary = _packages.get(String(_locale), {})
	for source: Array in _sources.get(code, []):
		var package: Dictionary = _read_package(str(source[0]))
		if package.get("locale") != code:
			continue
		# 回退包整包解码一次，仅保留当前语言缺少的键。
		var ui: bool = source[1]
		_merge_entries(entries, package, ui, str(source[2]), active if missing_only else {})
	var extra: Dictionary = _extensions.get(code, {})
	entries.merge(extra, true)
	return entries


func _activate(code: StringName) -> void:
	_fallbacks.clear()
	_packages.clear()
	_locale = code
	if _sources.has(String(code)):
		_packages[String(code)] = _read_locale(String(code))


func _lookup(code: String) -> Dictionary:
	if _packages.has(code):
		return _packages[code]
	if not _sources.has(code):
		return {}
	if not _fallbacks.has(code):
		_fallbacks[code] = _read_locale(code, true)
	return _fallbacks[code]


## 只挂接通过包清单校验的文本。扩展包的键以包名为前缀。
func add_pack_texts(catalogs: Dictionary) -> void:
	for locale_code: String in catalogs:
		if not _packages.has(locale_code) and not _sources.has(locale_code):
			continue
		if _sources.has(locale_code):
			if not _extensions.has(locale_code):
				_extensions[locale_code] = {}
			_fallbacks.erase(locale_code)
			_names.erase(locale_code)
		var entries: Dictionary = _packages.get(locale_code, {})
		var catalog: Dictionary = catalogs[locale_code]
		for key: String in catalog:
			entries[key] = {"text": catalog[key], "controls": []}
			if _sources.has(locale_code):
				_extensions[locale_code][key] = entries[key]


func available_locales() -> Array[StringName]:
	var result: Array[StringName] = []
	for code: String in _sources if not _sources.is_empty() else _packages:
		if code != "zh_Hant_original":
			result.append(StringName(code))
	result.sort()
	return result


## CONTENT-3：偏好里存小写语言码（如 zh_hans），按已加载的语言包找对应代码；
## 新增语言包不改代码。找不到就退回简体。
func package_for(setting: String) -> StringName:
	for code: StringName in available_locales():
		if String(code).to_lower() == setting:
			return code
	return &"zh_Hans"


## 语言包的自称（ui:locale.self_name，用该语言书写），供偏好的语言列表显示；没有就显示代码。
func self_name(code: StringName) -> String:
	var key: String = String(code)
	if not _packages.has(key) and _sources.has(key):
		if not _names.has(key):
			var names: Dictionary = {}
			for source: Array in _sources[key]:
				if source[1]:
					var ui: Dictionary = _read_package(str(source[0]))
					if not ui.is_empty():
						var items: Dictionary = ui["entries"]
						if items.get("ui:locale.self_name") is Dictionary:
							names["ui:locale.self_name"] = items["ui:locale.self_name"]
			var extra: Dictionary = _extensions.get(key, {})
			names.merge(extra, true)
			var name_entry: Dictionary = names.get("ui:locale.self_name", {})
			_names[key] = name_entry.get("text", key)
		return _names[key]
	var package: Dictionary = _packages.get(key, {})
	var entry: Dictionary = package.get("ui:locale.self_name", {})
	return entry.get("text", String(code))


func set_locale(code: StringName) -> void:
	if (
		code == &"zh_Hant_original"
		or not (_packages.has(String(code)) or _sources.has(String(code)))
	):
		Diagnostics.warn(&"text.locale_unavailable", {"locale": code})
		return
	if code != _locale and _sources.has(String(code)):
		_activate(code)
		_report_unresolved_controls()
	else:
		_locale = code


func locale() -> StringName:
	return _locale


## 这条文案有没有定稿；可选文案（道具说明）没有就不显示。
func has(identifier: StringName) -> bool:
	for package: Dictionary in _packages.values():
		if package.has(String(identifier)):
			return true
	for code: String in _sources:
		if _lookup(code).has(String(identifier)):
			return true
	return false


func _entry(identifier: StringName) -> Dictionary:
	var order: Array[StringName] = [_locale]
	for code: StringName in [&"zh_Hant", &"zh_Hant_original"]:
		if not order.has(code):
			order.append(code)
	for index: int in range(order.size()):
		var package: Dictionary = _lookup(String(order[index]))
		if package.has(String(identifier)):
			return package[String(identifier)]
		if index + 1 < order.size() and not String(identifier).begins_with("ui:menu."):
			Diagnostics.warn(
				&"text.fallback", {"id": identifier, "from": order[index], "to": order[index + 1]}
			)
	if String(identifier).begins_with("ui:menu."):
		if not _missing_titles.has(identifier):
			_missing_titles[identifier] = true
			Diagnostics.warn(&"text.menu_title_missing", {"id": identifier})
		return {"text": "", "controls": []}
	Diagnostics.warn(&"text.missing", {"id": identifier})
	return {"text": String(identifier), "controls": []}


## 一条文案的原始模板（占位 {0:s} 等不替换；别名条目跟到原文）；查不到时返回空串。
## 给自己拼参数的调用方（单挑甲板读招内容表）用。
func template(identifier: StringName) -> String:
	if not has(identifier):
		return ""
	var entry: Dictionary = _entry(identifier)
	if entry.get("text_id") is String:
		return template(StringName(str(entry["text_id"])))
	return str(entry.get("text", ""))


func format(ref: TextRef) -> FormattedText:
	if _format_depth >= 16:
		Diagnostics.warn(&"text.reference_cycle", {"id": ref.id})
		return FormattedText.new()
	_format_depth += 1
	var entry: Dictionary = _entry(ref.id)
	if entry.get("variants") is Dictionary:
		var variants: Dictionary = entry["variants"]
		var selector: String = str(ref.args[0]) if not ref.args.is_empty() else ""
		# 内容包可新增选择器；显式other只作缺项回落，精确引用与参数切片保持原义。
		if not variants.get(selector) is String and variants.get("other") is String:
			selector = "other"
		if not variants.get(selector) is String:
			Diagnostics.warn(&"text.variant_missing", {"id": ref.id, "selector": selector})
			_format_depth -= 1
			return FormattedText.new()
		entry = {"text_id": variants[selector], "drop_args": 1}
	if entry.get("text_id") is String:
		var original: String = entry["text_id"]
		var drop_value: float = entry.get("drop_args", 0)
		var alias: TextRef = TextRef.of(StringName(original), ref.args.slice(int(drop_value)))
		alias.line = ref.line
		var resolved: FormattedText = format(alias)
		_format_depth -= 1
		return resolved
	var result: FormattedText = FormattedText.new()
	var source: String = entry["text"]
	var template: String = DisplayFormat.halfwidth_digits(source)
	var expression: RegEx = RegEx.new()
	expression.compile("\\{([0-9]+):([^{}]+)\\}")
	var cursor: int = 0
	var shifts: Array[Dictionary] = []
	# NEG仅在本次格式化的参数副本内可见，不修改调用方的TextRef。
	var arguments: Array = ref.args.duplicate()
	for found: RegExMatch in expression.search_all(template):
		result.text += template.substr(cursor, found.get_start() - cursor)
		var index: int = int(found.get_string(1))
		if index < arguments.size() and arguments[index] is TextRef:
			var nested: TextRef = arguments[index]
			arguments[index] = format(nested).text
		# 格式说明以“,”开头（现代排版键 {0:,d}）：不论前后文字，一律加千分位。
		var spec: String = found.get_string(2)
		var grouped: bool = spec.begins_with(",")
		# RC-222：格式说明以“~”开头（{0:~s}）：这个参数是一个词，上屏时不在词内断行。
		var whole: bool = spec.begins_with("~")
		var replacement: String = TextFormat.argument(
			spec.trim_prefix(",").trim_prefix("~"), arguments, index
		)
		if whole and join_units:
			replacement = DisplayFormat.join_word(replacement)
		var end: int = found.get_end()
		# 金额占位（前后紧挨“金币”）加千分位；“{0:d}000枚金币”的字面零并入同一个数。
		var zeros: int = DisplayFormat.money_zeros(
			result.text, _text_after(template, end, arguments)
		)
		if zeros < 0 and (grouped or DisplayFormat.is_market_price(ref.id, index)):
			zeros = 0
		if zeros >= 0 and index < arguments.size() and arguments[index] is int:
			end += zeros
			replacement += "0".repeat(zeros)
			# 先按原占位的有符号位宽和字面零还原金币，再展开本地化单位。
			# 单位也算在本次替换内，后续换行和控制符沿用同一份位移。
			var suffix: int = DisplayFormat.coin_suffix(
				ref.id, index, template.substr(end), replacement
			)
			if suffix >= 0 and has(&"ui:money.purse"):
				replacement = purse(int(replacement))
				end += suffix
			else:
				replacement = DisplayFormat.group_digits(replacement, money_separator())
		if (
			spec.ends_with("s")
			and DisplayFormat.repeats_ship_suffix(replacement, template.substr(end, 1))
		):
			end += 1
		result.text += replacement
		shifts.append({"end": end, "delta": replacement.length() - (end - found.get_start())})
		cursor = end
	result.text += template.substr(cursor)
	for candidate: Variant in entry["controls"]:
		if not candidate is Dictionary:
			Diagnostics.warn(&"text.invalid_control", {"id": ref.id})
			continue
		var raw: Dictionary = candidate
		if not raw.get("at") is float and not raw.get("at") is int:
			Diagnostics.warn(&"text.invalid_control", {"id": ref.id})
			continue
		var control: TextControl = TextControl.new()
		var at_value: float = raw["at"]
		control.at = int(at_value)
		if control.at < 0 or control.at > template.length():
			Diagnostics.warn(&"text.control_out_of_range", {"id": ref.id})
			continue
		for shift: Dictionary in shifts:
			var end: int = shift["end"]
			var delta: int = shift["delta"]
			if end <= int(at_value):
				control.at += delta
		control.kind = TextControl.Kind.get(raw.get("kind", "OTHER"), TextControl.Kind.OTHER)
		var raw_value: Variant = raw.get("value", 0)
		if raw_value is int or raw_value is float:
			var number: float = raw_value
			control.value = int(number)
		control.metadata = raw.duplicate(true)
		result.controls.append(control)
	if join_units:
		_join_units(result)
	_format_depth -= 1
	return _line_view(result, ref.line) if ref.line >= 0 else result


## RC-135：数字与量词间插 U+2060，控制位置随插入顺移（插在控制位置及之前的都算）。
## RC-171：中文与数字之间的半角空格同时换成不断行空格（一换一，控制位置不动）。
func _join_units(result: FormattedText) -> void:
	result.text = DisplayFormat.bind_digit_spaces(result.text)
	var joins: Array[int] = DisplayFormat.unit_joins(result.text)
	if joins.is_empty():
		return
	result.text = DisplayFormat.join_units(result.text, joins)
	for control: TextControl in result.controls:
		var moved: int = 0
		for position: int in joins:
			if position <= control.at:
				moved += 1
		control.at += moved


## 占位之后的文字；若紧接的是 {n:s} 参数，先展开该参数（“{0:s}{1:ld}{2:s}”这类拼接）。
func _text_after(template: String, end: int, arguments: Array) -> String:
	var after: String = template.substr(end)
	var next: RegExMatch = RegEx.create_from_string("^\\{([0-9]+):[^{}]*s\\}").search(after)
	if next == null:
		return after
	var index: int = int(next.get_string(1))
	if index >= arguments.size():
		return after
	if arguments[index] is TextRef:
		var nested: TextRef = arguments[index]
		arguments[index] = format(nested).text
	return str(arguments[index])


func plain(ref: TextRef) -> String:
	return format(ref).text


## 当前语言的千分位分隔符（DisplayFormat.MONEY_SEPARATOR_KEY），缺项时用英文逗号。
func money_separator() -> String:
	var package: Dictionary = _packages.get(String(_locale), {})
	var entry: Dictionary = package.get(String(DisplayFormat.MONEY_SEPARATOR_KEY), {})
	var raw: Variant = entry.get("text")
	var text: String = raw if raw is String else ""
	return text if not text.is_empty() else ","


## 界面层显示金额的统一入口：与消息里的金额同一套千分位。
func money(value: int) -> String:
	return DisplayFormat.money(value, money_separator())


## 界面层显示持有金钱的统一入口（金块、金币，见 DisplayFormat.purse）。
func purse(value: int) -> String:
	return plain(DisplayFormat.purse(value))


## K11 C9：先格式化占位符再按控制位置取一行，保持两语言共用text_id。
func _line_view(full: FormattedText, line: int) -> FormattedText:
	var starts: Array[int] = [0]
	for control: TextControl in full.controls:
		if control.kind == TextControl.Kind.NEWLINE:
			starts.append(control.at)
	var result: FormattedText = FormattedText.new()
	if line >= starts.size():
		Diagnostics.error(&"text.line_out_of_range", {"line": line})
		return result
	var start: int = starts[line]
	var end: int = starts[line + 1] if line + 1 < starts.size() else full.text.length()
	result.text = full.text.substr(start, end - start)
	for control: TextControl in full.controls:
		if control.kind != TextControl.Kind.NEWLINE and control.at >= start and control.at < end:
			var copy: TextControl = TextControl.new()
			copy.kind = control.kind
			copy.at = control.at - start
			copy.value = control.value
			copy.metadata = control.metadata.duplicate(true)
			result.controls.append(copy)
	return result
