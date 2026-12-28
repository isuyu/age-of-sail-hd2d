# 现代显示偏好独立于原版五项设置；不经规则交互、不产生随机。
# 固定标题、竖排页签与工具栏。只有右侧行卡参与滚动。
class_name PreferencesPanel
extends PanelContainer
signal changed(values: Dictionary)
signal closed
signal fullscreen_requested
signal help_requested
## 主导 10-27：游戏中齿轮菜单的“返回标题画面”“退出游戏”（各自弹居中是/否确认，由宿主处理）。
signal return_title_requested
signal quit_requested
signal ui_sound(kind: StringName)
const SystemPage = preload("res://game/ui/system_page.gd")
const QUALITY_LABELS: Array[String] = [
	"preferences.quality.low", "preferences.quality.medium", "preferences.quality.high"
]
const PAGES: Array[String] = ["game", "sound", "screen", "controls", "extended"]
## 恢复默认时每页恢复哪些键（window、volume 为嵌套键，操作页恢复按键设置）。
const PAGE_KEYS: Array[Array] = [
	["locale", "text_speed", "anim_speed"],
	["volume", "music_pack", "original_sfx", "haptics"],
	[
		"window",
		"ui_scale_percent",
		"quality_tier",
		"storm_shake",
		"sea_chart_grid",
		"sea_survey_fog"
	],
	["city_default_run", "sea_steering", "touch_mode", "keymaps"],
	["extended_shipyard_rare", "extended_officer_skills", "extended_item_bag_200"],
]
## 背后画面：取屏幕的低一级 mipmap（相当于降采样）再九点平均，压暗到四成多（定稿：背景模糊压暗）。
## 只在开着设置时画一层全屏，代价是一次屏幕拷贝。
const BLUR_SHADER: String = """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float lod = 3.0;
uniform float dim = 0.45;
void fragment() {
	vec2 step = SCREEN_PIXEL_SIZE * exp2(lod) * 1.5;
	vec3 sum = vec3(0.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			sum += textureLod(screen, SCREEN_UV + vec2(float(x), float(y)) * step, lod).rgb;
		}
	}
	COLOR = vec4(sum / 9.0 * dim, 1.0);
}
"""
## 宿主在打开前设定：show 为真时底部按钮行加“返回标题画面”“退出游戏”；allowed 为假时两项灰掉，
## 悬停或聚焦时在按钮行上方写 reason（甲规则：海战、单挑、剧情演出、结局中不能中途离开）。
var leave: Dictionary = {}
## 仅局内显示背景音乐开关。镜头跟船和航行延迟保留在存档中，面板不读写。
var save_source: Callable
var save_apply: Callable
var save_settings: SessionSettings
var platform: PlatformServices
var text_service: TextService
var values: Dictionary
var page: int = 0
var _area: Rect2
## 从帮助页回来时宿主重新 open：回到原来那一页、焦点回到“现代帮助”。
var _resume: String = ""
var _resume_page: int = 0
var _art: ArtResolver
var _built_scale: float = 0.0
var _built_compact: bool = false
var _built_short: bool = false
var _built_density: float = 0.0
var _shade: ColorRect
var _hints: HdKeyHints
var _body: VBoxContainer
var _tabs: Array[Button] = []
var _scroll_panel: PanelContainer
var _scroll: ScrollContainer
var _column: VBoxContainer
var _subtitle: Label
var _back: Button
var _restore: Button
var _restore_prompt: QuitPrompt
## 按键设置页（A4 键-1 A）：整屏羊皮纸面板，盖在本面板之上；本面板只留背后的模糊压暗。
var _hd_bindings: HdBindingPage
var _bindings_button: Button
var _frame_scroll: FrameScrollController
var _first: Button


func open(document: Dictionary, text: TextService) -> void:
	values = document.duplicate(true)
	text_service = text
	save_settings = null
	var current: Variant = save_source.call() if save_source.is_valid() else null
	if current is SessionSettings:
		save_settings = current
	var resume: String = _resume
	_resume = ""
	page = _resume_page if not resume.is_empty() else 0
	if is_instance_valid(_restore_prompt):
		_restore_prompt.hide()
	if is_instance_valid(_hd_bindings):
		_hd_bindings.hide()
		_show_frame(true)
	_build()
	show()
	var again: Button = find_child(resume, true, false) as Button if not resume.is_empty() else null
	(again if again != null else _first).grab_focus()


func _label(key: String, args: Array = []) -> String:
	return text_service.plain(TextRef.ui(key, args))


func back_button() -> Button:
	return _back


func _short_screen() -> bool:
	if not UiScale.is_compact():
		return false
	var safe := DisplayLayout.control_safe_rect(get_viewport_rect().size)
	return safe.size.y <= SettingsRows.unit(300)


func _build() -> void:
	for old: Node in [_frame_scroll, _body, _hints]:
		if is_instance_valid(old):
			if old.get_parent() != null:
				old.get_parent().remove_child(old)
			old.queue_free()
	if _art == null:
		_art = HdMenuLayout.art if HdMenuLayout.art != null else ArtResolver.new()
	_built_scale = UiScale.factor
	_built_compact = UiScale.is_compact()
	_built_short = _short_screen()
	_built_density = UiScale.device_factor
	var k: float = UiScale.factor / 1.5
	var paper := ParchmentSkin.panel(_art, k)
	var pad := SettingsRows.unit(10 if _built_short else (14 if _built_compact else 24))
	paper.content_margin_left = pad
	paper.content_margin_right = pad
	paper.content_margin_top = SettingsRows.unit(8 if _built_compact else 18)
	paper.content_margin_bottom = paper.content_margin_top
	add_theme_stylebox_override(&"panel", paper)
	if not is_instance_valid(_shade):
		# 让背景先于纸面渲染，跟随设置页显隐和释放。隔一层 Node2D 避免参与面板的容器排版。
		var background: Node2D = Node2D.new()
		background.show_behind_parent = true
		add_child(background)
		_shade = ColorRect.new()
		_shade.name = "Shade"
		_shade.color = Color(0, 0, 0, 0.55)
		var shader: Shader = Shader.new()
		shader.code = BLUR_SHADER
		var blur: ShaderMaterial = ShaderMaterial.new()
		blur.shader = shader
		_shade.material = blur
		_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		background.add_child(_shade)
	_body = VBoxContainer.new()
	var gap := UiScale.ui_px(0 if _built_compact else 7)
	_body.add_theme_constant_override(&"separation", gap)
	add_child(_body)
	_body.minimum_size_changed.connect(_refit, CONNECT_DEFERRED)
	# 扣除系统手势区后，高度不足以在标题下再放五个 44dp 热区时，标题移入右栏。
	if not _built_compact:
		_body.add_child(_header())
		_body.add_child(SettingsRows.rule(_art))
	var spread := HBoxContainer.new()
	spread.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spread.add_theme_constant_override(
		&"separation", roundi(SettingsRows.unit(8 if _built_short else 12))
	)
	_body.add_child(spread)
	var tabs := _tab_column()
	# 获准四个操作时，窄屏页脚跨全窗，左侧书签单独滚动。
	var wide_footer: bool = (
		_built_compact
		and leave.get("show", false) == true
		and (platform == null or platform.supports_quit())
	)
	if wide_footer:
		var nav := ScrollContainer.new()
		nav.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		nav.custom_minimum_size.x = tabs.get_combined_minimum_size().x + UiScale.ui_px(16)
		spread.add_child(nav)
		nav.add_child(tabs)
		FrameScrollController.dress_bar(nav.get_v_scroll_bar(), _art)
	else:
		spread.add_child(tabs)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override(&"separation", gap)
	spread.add_child(right)
	if _built_compact:
		right.add_child(_header())
		right.add_child(SettingsRows.rule(_art))
	_scroll_panel = PanelContainer.new()
	_scroll_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll_panel.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	right.add_child(_scroll_panel)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	_scroll_panel.add_child(_scroll)
	_column = VBoxContainer.new()
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var gutter := MarginContainer.new()
	gutter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gutter.add_theme_constant_override(&"margin_right", UiScale.ui_px(ParchmentSkin.GUTTER))
	_scroll.add_child(gutter)
	gutter.add_child(_column)
	# 切页后列高才更新，按新尺寸重排，避免细条仍沿用上一页的滚动范围。
	gutter.minimum_size_changed.connect(_scroll.update_minimum_size, CONNECT_DEFERRED)
	gutter.minimum_size_changed.connect(_scroll.queue_sort, CONNECT_DEFERRED)
	_rows()
	# 320dp 矮屏让左栏用足五个触控位，工具栏与它并排。
	var footer := right if _built_compact and not wide_footer else _body
	footer.add_child(SettingsRows.rule(_art))
	footer.add_child(_button_row())
	_scroll.resized.connect(_fit_rows)
	_hints = SystemPage.hints(self, _art, text_service, _label("preferences.hint.adjust"), true)
	_hints.blocked = UiScale.mobile_layout
	_hints._row.child_order_changed.connect(_dress_hints, CONNECT_DEFERRED)
	_dress_hints()
	if not is_instance_valid(_restore_prompt):
		_restore_prompt = QuitPrompt.new()
		_restore_prompt.name = "RestorePrompt"
		_restore_prompt.top_level = true
		add_child(_restore_prompt)
		_restore_prompt.ui_sound.connect(func(kind: StringName) -> void: ui_sound.emit(kind))
		_restore_prompt.answered.connect(_restore_answered)
	_frame_scroll = FrameScrollController.new()
	add_child(_frame_scroll)
	_frame_scroll.use_bar_only = true
	_frame_scroll.bind(_scroll, _column, _scroll_panel, _art, _frame_scroll_live)
	_frame_scroll.layout(UiScale.factor, 0)
	FrameScrollController.dress_bar(_scroll.get_v_scroll_bar(), _art)
	if UiScale.mobile_layout:
		SettingsRows._bind_compass(self)
	_show_page(page, false)
	# 切语言、恢复默认也会重建，首帧直接用已知区域排版，不等容器的延迟通知。
	if _area.has_area():
		_layout_area(_area)
	else:
		_place_overlays()


## 整列滚动只在本页可操作时接鼠标；按键页、恢复默认问句（RC-299）在场时让给它们。
func _frame_scroll_live() -> bool:
	if not visible or _bindings_open():
		return false
	return not (is_instance_valid(_restore_prompt) and _restore_prompt.visible)


func _header() -> HBoxContainer:
	var header := HBoxContainer.new()
	header.name = "Header"
	header.add_theme_constant_override(&"separation", roundi(SettingsRows.unit(14)))
	var title := SettingsRows.label(_label("preferences.title"), 22, true)
	title.name = "Title"
	header.add_child(title)
	_subtitle = SettingsRows.label("", 15)
	_subtitle.name = "Subtitle"
	_subtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var diamond := Control.new()
	diamond.custom_minimum_size.x = UiScale.ui_px(6)
	diamond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	diamond.draw.connect(
		func() -> void:
			var c := diamond.size * 0.5
			var r := diamond.size.x * 0.5
			diamond.draw_colored_polygon(
				PackedVector2Array(
					[
						c + Vector2.UP * r,
						c + Vector2.RIGHT * r,
						c + Vector2.DOWN * r,
						c + Vector2.LEFT * r
					]
				),
				ParchmentSkin.COPPER
			)
	)
	header.add_child(diamond)
	header.add_child(_subtitle)
	_back = _footer_button(header, "Done", "preferences.close", _close)
	return header


func _tab_column() -> VBoxContainer:
	var row := VBoxContainer.new()
	row.name = "Tabs"
	row.add_theme_constant_override(&"separation", UiScale.ui_px(2 if _built_compact else 8))
	_tabs.clear()
	for index: int in PAGES.size():
		var tab: Button = Button.new()
		tab.name = "Tab_" + PAGES[index]
		tab.text = _label("preferences.tab." + PAGES[index])
		tab.pressed.connect(_turn_to.bind(index))
		SettingsRows.setup_tab(tab, index)
		row.add_child(tab)
		_tabs.append(tab)
	return row


func _rows() -> void:
	# CONTENT-3：语言列表取已加载的语言包，新增语言包不改代码。
	var locales: Array = []
	for code: StringName in text_service.available_locales():
		locales.append(String(code).to_lower())
	_first = _cycle("locale", locales, 0)
	_first.name = "Locale"
	_cycle("text_speed", [0, 1, 2, 4], 0).name = "TextSpeed"
	_cycle("anim_speed", [0, 1, 2, 4], 0).name = "AnimSpeed"
	_music_switch()
	_nested_cycle(
		"volume", "music", "MusicVolume", "preferences.music_volume", range(0, 101, 10), 1
	)
	_nested_cycle("volume", "sfx", "SfxVolume", "preferences.sfx_volume", range(0, 101, 10), 1)
	_cycle("music_pack", ["remaster", "neon_remix"], 1).name = "MusicPack"
	if UiScale.mobile_layout:
		_cycle("haptics", [false, true], 1).name = "Haptics"
	_cycle("original_sfx", [false, true], 1).name = "OriginalSfx"
	if platform != null and platform.supports_window_settings():
		_nested_cycle(
			"window", "mode", "WindowMode", "preferences.window_mode", ["windowed", "fullscreen"], 2
		)
		var sizes: Array = [null]
		for preset: Vector2i in platform.window_presets():
			sizes.append([preset.x, preset.y])
		# 全屏时窗口尺寸灰显、不隐藏，免得行位跳动。
		var size_row: Button = _nested_cycle(
			"window", "size", "WindowSize", "preferences.window_size", sizes, 2
		)
		size_row.disabled = values["window"]["mode"] != "windowed"
		SettingsRows.update_disabled(size_row)
	_cycle("ui_scale_percent", [80, 90, 100, 125, 150], 2).name = "UiScalePercent"
	# M7-25 / hd2d.md §7：画质档位，未设置（自动）时用平台 device_tier()。
	_cycle("quality_tier", [null, "low", "medium", "high"], 2).name = "QualityTier"
	# DEC-HD2D-DETAILS 第 5 条：暴风镜头摇晃默认关，只影响 HD-2D 海上视图。
	_cycle("storm_shake", [false, true], 2).name = "StormShake"
	# 沿用总海图开关及其说明，在设置页补上作用范围。
	var fog := _label("bindings.group.sea") + _label("sea_chart.survey.sea_fog")
	var grid := _label("hud.chart") + _label("sea_chart.survey.grid")
	var cells := "%d × %d" % [SeaChartRules.COLUMNS, SeaChartRules.ROWS]
	var uncharted := _label("chart.legend.uncharted")
	_cycle("sea_survey_fog", [false, true], 2, fog, uncharted).name = "SeaSurveyFog"
	_cycle("sea_chart_grid", [false, true], 2, grid, cells).name = "SeaChartGrid"
	if UiScale.mobile_layout:
		_cycle("touch_mode", ["both", "tap", "stick"], 3).name = "TouchMode"
	else:
		_cycle("city_default_run", [false, true], 3).name = "CityDefaultRun"
	_cycle("sea_steering", [false, true], 3).name = "SeaSteering"
	for key: String in PAGE_KEYS[4]:
		_cycle(key, [false, true], 4).name = key.to_pascal_case()
	_bindings_button = null
	if not UiScale.mobile_layout:
		_bindings_button = _entry("InputBindings", "bindings.title", "bindings", _open_bindings)


## 关闭帮助时恢复原页和底栏焦点。
func _ask_help() -> void:
	ui_sound.emit(&"confirm")
	_resume = "HelpFooter"
	_resume_page = page
	help_requested.emit()


## 退出和返回标题沿用宿主提供的平台与场面限制。
func _button_row() -> VBoxContainer:
	var holder: VBoxContainer = VBoxContainer.new()
	holder.name = "Footer"
	var reason: Label = Label.new()
	reason.name = "LeaveReason"
	reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reason.text = leave.get("reason", "")
	ParchmentSkin.text(reason, ParchmentSkin.MUTED, TextFit.font_size(24, UiScale.factor / 1.5))
	reason.hide()
	holder.add_child(reason)
	var line: HBoxContainer = HBoxContainer.new()
	line.name = "LeaveRow"
	line.add_theme_constant_override(&"separation", roundi(SettingsRows.unit(8)))
	holder.add_child(line)
	_restore = _footer_button(line, "Restore", "preferences.restore", _ask_restore)
	# 各页共用底栏唯一的帮助入口。
	_footer_button(line, "HelpFooter", "preferences.help", _ask_help)
	line.add_spacer(false)
	if not leave.get("show", false):
		return holder
	# RC-261：两项分开放行。“返回标题”照 10-27 规则，场面结束才放行；“退出游戏”随时可用。
	var rows: Array[Array] = [
		[
			"ReturnTitle",
			"preferences.return_title",
			return_title_requested,
			leave.get("title_allowed", true)
		],
	]
	if platform == null or platform.supports_quit():
		rows.append(
			["QuitGame", "preferences.quit_game", quit_requested, leave.get("quit_allowed", true)]
		)
	for row: Array in rows:
		var request: Signal = row[2]
		var node: String = row[0]
		var key: String = row[1]
		var allowed: bool = row[3] == true
		var button: Button = _footer_button(
			line,
			node,
			key,
			func() -> void:
				ui_sound.emit(&"confirm")
				request.emit()
		)
		button.disabled = not allowed
		if not allowed:
			# 灰项仍可悬停、聚焦，好让鼠标、键盘、手柄都能看到原因。
			button.focus_mode = Control.FOCUS_ALL
			for shown: Signal in [button.mouse_entered, button.focus_entered]:
				shown.connect(reason.show)
			for gone: Signal in [button.mouse_exited, button.focus_exited]:
				gone.connect(reason.hide)
	return holder


func _footer_button(line: HBoxContainer, node: String, key: String, action: Callable) -> Button:
	var button: Button = Button.new()
	button.name = node
	button.text = _label(key)
	MenuFocus.follow_pointer(button, _frame_scroll_live)
	button.pressed.connect(action)
	_watch_cursor(button)
	line.add_child(button)
	SettingsRows.action(button, _art)
	return button


func _close() -> void:
	ui_sound.emit(&"cancel")
	hide()
	closed.emit()


## 一行设置：按下进下一档，左右键前后调，分段按钮直达。
func _cycle(
	key: String, choices: Array, on_page: int, caption: String = "", detail: String = ""
) -> Button:
	var button: Button = _row(key, on_page, &"cycle", caption, detail)
	var labels: Array[String] = []
	for option: Variant in choices:
		var text := _display_value(key, option)
		labels.append(_value_text(key, text))
	SettingsRows.segments(button, labels)
	var refresh: Callable = func() -> void:
		var shown: String = _display_value(key, values[key])
		button.text = (
			_label("preferences." + key, [shown]) if caption.is_empty() else caption + "：" + shown
		)
		SettingsRows.select(button, choices.find(values[key]), _value_text(key, shown))
	var adjust: Callable = func(delta: int, _wrap: bool) -> void:
		ui_sound.emit(&"confirm")
		values[key] = choices[posmod(choices.find(values[key]) + delta, choices.size())]
		changed.emit(values.duplicate(true))
		if key == "locale":
			# RC-047：宿主收到 changed 后已切换语言；整页按新语言重建，其余选项和说明不等关掉重开才换。
			_build()
			(_column.get_node(^"Locale") as Button).grab_focus()
		else:
			refresh.call()
	_bind(button, adjust)
	refresh.call()
	return button


func _nested_cycle(
	group: String, key: String, node_name: String, label_key: String, choices: Array, on_page: int
) -> Button:
	var volume: bool = group == "volume"
	var note: String = key + "_volume" if volume else group + "_" + key
	var button: Button = _row(note, on_page, &"volume" if volume else &"cycle")
	button.name = node_name
	if not volume:
		var labels: Array[String] = []
		for option: Variant in choices:
			labels.append(_nested_display(key, option))
		SettingsRows.segments(button, labels, key == "size")
	var refresh: Callable = func() -> void:
		var shown: String = _nested_display(key, values[group][key])
		button.text = _label(label_key, [shown])
		if volume:
			var percent: int = values[group][key]
			SettingsRows.volume(button, _label("preferences.value.percent", [shown]), percent)
		else:
			SettingsRows.select(button, choices.find(values[group][key]), shown)
	var adjust: Callable = func(delta: int, wrap: bool) -> void:
		ui_sound.emit(&"confirm")
		var index: int = choices.find(values[group][key]) + delta
		# 音量用左右键调到两端停住；按下整行（回车、点击）仍循环，只用键盘也能调到每一档。
		var wrapped: int = (
			clampi(index, 0, choices.size() - 1)
			if volume and not wrap
			else posmod(index, choices.size())
		)
		values[group][key] = choices[wrapped]
		changed.emit(values.duplicate(true))
		if key == "mode":
			_build()
			(_column.get_node(^"WindowMode") as Button).grab_focus()
		else:
			refresh.call()
	button.set_meta(&"refresh", refresh)
	_bind(button, adjust)
	var track: Control = button.get_node_or_null(^"SettingsRow/Value/Hit") as Control
	if track != null:
		track.gui_input.connect(
			func(event: InputEvent) -> void:
				var click: InputEventMouseButton = event as InputEventMouseButton
				var drag := event as InputEventMouseMotion
				if click != null and click.button_index == MOUSE_BUTTON_LEFT and click.pressed:
					track.set_meta(&"sliding", true)
				elif (
					drag == null
					or not drag.button_mask & MOUSE_BUTTON_MASK_LEFT
					or not track.get_meta(&"sliding", false)
				):
					track.set_meta(&"sliding", false)
					return
				var mouse := event as InputEventMouse
				var fraction := clampf(mouse.position.x / maxf(track.size.x, 1.0), 0.0, 1.0)
				var amount := roundi(fraction * 10.0) * 10
				if values[group][key] == amount:
					return
				values[group][key] = amount
				ui_sound.emit(&"confirm")
				changed.emit(values.duplicate(true))
				refresh.call()
				button.grab_focus()
				track.accept_event()
		)
	refresh.call()
	return button


func _music_switch() -> void:
	if save_settings == null:
		return
	var button := _row("music_switch", 1, &"cycle")
	button.name = "MusicSwitch"
	SettingsRows.segments(button, [_label("preferences.off"), _label("preferences.on")])
	var refresh: Callable = func() -> void:
		button.text = _label(
			"preferences.on" if save_settings.enabled_option_2 else "preferences.off"
		)
		SettingsRows.select(button, int(save_settings.enabled_option_2), button.text)
	var adjust: Callable = func(_delta: int, _wrap: bool) -> void:
		ui_sound.emit(&"confirm")
		if save_apply.is_valid():
			save_apply.call("enabled_option_2", not save_settings.enabled_option_2)
		refresh.call()
	_bind(button, adjust)
	refresh.call()


## 入口型行（按键设置、现代帮助）：右端写“›”。
func _entry(node: String, key: String, note: String, action: Callable) -> Button:
	var button: Button = _row(note, 3, &"entry", _label(key))
	button.name = node
	button.text = _label(key)
	button.pressed.connect(action)
	return button


func _row(
	note: String, on_page: int, kind: StringName, title: String = "", detail: String = ""
) -> Button:
	var button: Button = Button.new()
	button.set_meta(&"page", on_page)
	var description: String = "preferences.desc." + note
	if UiScale.mobile_layout and note == "sea_steering":
		description += ".touch"
	button.set_meta(&"note", description if detail.is_empty() else note)
	var caption := title if not title.is_empty() else _label("preferences.name." + note)
	if detail.is_empty():
		detail = _label(description).trim_prefix(caption + "：")
	if note == "music_volume" and save_settings == null:
		detail = detail.get_slice("，", 0)
	SettingsRows.dress(button, caption, detail, kind, _art)
	# 整行悬停由 FrameScrollController 统一处理，恢复默认等弹窗在场时不接管。
	_watch_cursor(button)
	_column.add_child(button)
	return button


func _bind(button: Button, adjust: Callable) -> void:
	button.set_meta(&"adjust", adjust)
	button.pressed.connect(adjust.bind(1, true))


func _value_text(key: String, shown: String) -> String:
	if key == "anim_speed":
		return _label("sea.speed.instant") if shown == "0" else shown + "×"
	if key == "ui_scale_percent":
		return _label("preferences.value.percent", [shown])
	return shown


func _display_value(key: String, value: Variant) -> String:
	if key == "sea_steering":
		return _label("preferences.steering." + ("gradual" if value == true else "classic"))
	if value is bool:
		return _label("preferences.on" if value == true else "preferences.off")
	if key == "locale":
		return text_service.self_name(text_service.package_for(str(value)))
	if key == "quality_tier":
		if value == null:
			var tier: int = platform.device_tier() if platform != null else Hd2dStage.TIER_HIGH
			return _label("preferences.quality.auto", [_label(QUALITY_LABELS[tier])])
		return _label(QUALITY_LABELS[Hd2dStage.TIER_NAMES[value]])
	var localized: bool = key in ["touch_mode", "music_pack"]
	return _label("preferences.%s.%s" % [key, value]) if localized else str(value)


## 切到第 index 页：页签换样子，只显示这一页的行；focus 为真时焦点落到本页第一行。
func _show_page(index: int, focus: bool = true) -> void:
	_frame_scroll.reset_pointer()
	page = posmod(index, PAGES.size())
	for tab_index: int in _tabs.size():
		SettingsRows.dress_tab(_tabs[tab_index], tab_index == page, _art)
	var nav := _tabs[page].get_parent().get_parent() as ScrollContainer
	if nav != null:
		nav.ensure_control_visible.call_deferred(_tabs[page])
	_subtitle.text = _tabs[page].text
	var first: Button = null
	for row: Button in _column.get_children():
		row.visible = row.get_meta(&"page", 0) == page
		if row.visible and first == null and not row.disabled:
			first = row
	_fit_rows()
	_scroll.scroll_vertical = 0
	_frame_scroll.refresh.call_deferred()
	if first != null and focus:
		first.grab_focus()


func _turn_to(index: int) -> void:
	if index == page:
		return
	ui_sound.emit(&"cursor")
	_show_page(index)


func _ask_restore() -> void:
	ui_sound.emit(&"confirm")
	_restore_prompt.open(text_service, TextRef.ui("preferences.restore_confirm"))
	# 复用模态挡板的层级和显隐，压暗纸面，避免深色确认框和下方设置项混在一起。
	var blocker: Control = _restore_prompt._blocker
	if is_instance_valid(blocker) and not blocker.has_node(^"Veil"):
		var veil: ColorRect = ColorRect.new()
		veil.name = "Veil"
		veil.color = Color(0, 0, 0, 0.35)
		veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		blocker.add_child(veil)
		veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_place_overlays()


## 恢复默认只恢复当前页。
func _restore_answered(yes: bool) -> void:
	if not yes:
		_restore.grab_focus()
		return
	var defaults: Dictionary = AppSettings.defaults()
	for key: String in PAGE_KEYS[page]:
		if UiScale.mobile_layout and key in ["city_default_run", "keymaps"]:
			continue
		if not UiScale.mobile_layout and key == "haptics":
			continue
		values[key] = defaults[key]
	changed.emit(values.duplicate(true))
	_build()
	_restore.grab_focus()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _bindings_open():
		return
	if _restore_prompt.visible:
		return
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		_unhandled_input(event)
		if (
			GameInputActions.matches(event, &"ui_accept")
			or GameInputActions.matches(event, &"ui_up")
			or GameInputActions.matches(event, &"ui_down")
			or GameInputActions.matches(event, &"ui_left")
			or GameInputActions.matches(event, &"ui_right")
		):
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _bindings_open():
		return
	if _restore_prompt.visible:
		return
	var typed: InputEventKey = event as InputEventKey
	var key: Key = typed.keycode if typed != null else KEY_NONE
	var fresh: bool = typed != null and typed.pressed and not typed.echo
	if GameInputActions.pressed(event, &"app_cancel"):
		_close()
	elif (
		(fresh and key in [KEY_TAB, KEY_Q, KEY_E])
		or (
			GameInputActions.pressed(event, &"app_page_up")
			or GameInputActions.pressed(event, &"app_page_down")
		)
	):
		var back: bool = (
			key == KEY_Q
			or (key == KEY_TAB and typed.shift_pressed)
			or GameInputActions.pressed(event, &"app_page_up")
		)
		ui_sound.emit(&"cursor")
		_show_page(page + (-1 if back else 1))
	elif fresh and key == KEY_R:
		_ask_restore()
	elif not event is InputEventMouse and GameInputActions.pressed(event, &"app_confirm"):
		# GameInputActions的手柄A不属于引擎ui_accept；只补未消费的手柄事件。
		var focus: Control = get_viewport().gui_get_focus_owner()
		if focus is Button and is_ancestor_of(focus) and not (focus as Button).disabled:
			(focus as Button).pressed.emit()
	elif (
		GameInputActions.pressed(event, &"app_left", true)
		or GameInputActions.pressed(event, &"app_right", true)
	):
		var focus: Control = get_viewport().gui_get_focus_owner()
		var left: bool = GameInputActions.pressed(event, &"app_left", true)
		if focus is Button and _column.is_ancestor_of(focus) and focus.has_meta(&"adjust"):
			if not (focus as Button).disabled:
				var adjust: Callable = focus.get_meta(&"adjust")
				adjust.call(-1 if left else 1, false)
		elif focus is Button and focus.get_parent() is HBoxContainer:
			_step_footer(focus as Button, -1 if left else 1)
		else:
			return
	elif (
		GameInputActions.pressed(event, &"app_up", true)
		or GameInputActions.pressed(event, &"app_down", true)
	):
		_step_rows(-1 if GameInputActions.pressed(event, &"app_up", true) else 1)
	else:
		return
	get_viewport().set_input_as_handled()


## 上下移焦点：本页各行之后接底部按钮行，首尾相接。
func _step_rows(delta: int) -> void:
	var available: Array[Button] = []
	for row: Button in _column.get_children():
		if row.visible and not row.disabled:
			available.append(row)
	available.append(_restore)
	var index: int = available.find(get_viewport().gui_get_focus_owner())
	if index < 0 and get_viewport().gui_get_focus_owner() is Button:
		index = available.size() - 1
	available[posmod(index + delta, available.size())].grab_focus()


func _step_footer(from: Button, delta: int) -> void:
	var line: Node = from.get_parent()
	var buttons: Array[Button] = []
	for child: Node in line.get_children():
		if child is Button and (child as Button).focus_mode != Control.FOCUS_NONE:
			buttons.append(child as Button)
	buttons[posmod(buttons.find(from) + delta, buttons.size())].grab_focus()


## G9：平台回退窗口设置后同步面板值与尺寸按钮文字；不重建、不移动焦点。
func sync_window(window: Dictionary) -> void:
	if not values.has("window"):
		return
	values["window"] = window.duplicate(true)
	if not is_instance_valid(_column):
		return
	var button: Button = _column.get_node_or_null("WindowSize") as Button
	if button != null and button.has_meta(&"refresh"):
		var refresh: Callable = button.get_meta(&"refresh")
		refresh.call()


func _nested_display(key: String, value: Variant) -> String:
	if key == "mode":
		return _label("preferences." + str(value))
	if value == null:
		# 未指定尺寸时写当前实际分辨率（全屏时为屏幕分辨率），不写“工程默认”。
		var window: Dictionary = values.get("window", {})
		var current: Vector2i = (
			DisplayServer.screen_get_size()
			if window.get("mode", "windowed") != "windowed"
			else (get_window().size if is_inside_tree() else Vector2i.ZERO)
		)
		if current != Vector2i.ZERO:
			return "%d × %d" % [current.x, current.y]
		return _label("preferences.window_default")
	if value is Array:
		var dimensions: Array = value
		return "%s × %s" % [dimensions[0], dimensions[1]]
	return str(value)


## 各页同一基准行高，余白保留在末行之后。
func _fit_rows() -> void:
	_column.add_theme_constant_override(&"separation", UiScale.ui_px(2 if _built_compact else 8))
	# 按内容定高。文字折行时由行卡补足所需高度，不回分空白。
	for row: Control in _frame_scroll.rows():
		if row.custom_minimum_size.y <= SettingsRows.hit():
			row.custom_minimum_size.y = SettingsRows.row_height()


## 宿主通知尺寸变化时保留当前页与焦点，重新计算安全区。
func fit_area(area: Rect2) -> void:
	_area = area
	if (
		visible
		and is_instance_valid(_body)
		and (
			_built_compact != UiScale.is_compact()
			or _built_short != _short_screen()
			or not is_equal_approx(_built_density, UiScale.device_factor)
			or not is_equal_approx(_built_scale, UiScale.factor)
		)
		and _frame_scroll_live()
	):
		var focus: Control = get_viewport().gui_get_focus_owner()
		var previous: String = str(focus.name) if focus != null and is_ancestor_of(focus) else ""
		_build()
		var again: Button = (
			find_child(previous, true, false) as Button if not previous.is_empty() else null
		)
		if again != null:
			again.grab_focus()
	_layout_area(area)


func _layout_area(area: Rect2) -> void:
	if UiScale.mobile_layout and is_inside_tree():
		area = DisplayLayout.control_safe_rect(get_viewport().get_visible_rect().size)
	var room := area.size
	var wanted := Vector2(800, 492) * UiScale.ui_unit()
	if UiScale.is_compact():
		wanted = room * Vector2(0.87, 0.875 if _built_short else 0.855)
	elif UiScale.is_tablet():
		wanted = room * Vector2(0.81, 0.80)
		wanted = wanted.min(Vector2(860, 512) * UiScale.ui_unit() * maxf(1, UiScale.user_factor))
	else:
		room.y -= SettingsRows.px(86)
		wanted *= clampf(UiScale.user_factor, 1.0, 1.32)
	size = wanted.min(room).round()
	position = (
		(area.position + ((area.size - size) * 0.5).min(room - size).max(Vector2.ZERO)).round()
	)
	if is_instance_valid(_frame_scroll):
		_frame_scroll.refresh.call_deferred()
	_place_overlays()


## 建行时最小高度一度很大，控件被撑高后不会自己缩回；页签收起其余行后要再摆一次（RC-050）。
func _refit() -> void:
	if _area.has_area():
		fit_area(_area)


func _place_overlays() -> void:
	if not is_inside_tree():
		return
	var screen: Rect2 = get_viewport().get_visible_rect()
	if is_instance_valid(_shade):
		_shade.global_position = screen.position
		_shade.size = screen.size
	if is_instance_valid(_hints):
		var safe := DisplayLayout.control_safe_rect(screen.size)
		_hints.fit(safe, UiScale.ui_unit() / 1.5)
		_dress_hints()
	if is_instance_valid(_restore_prompt) and _restore_prompt.visible:
		_restore_prompt.fit_area(screen)
	if is_instance_valid(_hd_bindings) and _hd_bindings.visible:
		_hd_bindings.fit_area(_binding_area())


## HdKeyHints 换设备时重建内容和底板，重新套用暗木且保持在纸框之外。
func _dress_hints() -> void:
	if not is_instance_valid(_hints) or UiScale.mobile_layout or not is_inside_tree():
		return
	if not _hints.get_theme_stylebox(&"panel") is HdSurface:
		HdWidgets.dress_key_strip(_hints, _art)
		var skin := _hints.get_theme_stylebox(&"panel")
		skin.set_content_margin_all(UiScale.ui_px(6))
	for group: Node in _hints._row.get_children():
		var words := group.get_node_or_null(^"Words") as Label
		if words != null:
			words.add_theme_color_override(&"font_color", ParchmentSkin.CREAM)
	_hints.position.y = get_global_rect().end.y + UiScale.ui_px(18)


func _watch_cursor(button: Button) -> void:
	button.focus_entered.connect(func() -> void: ui_sound.emit(&"cursor"))


func _bindings_open() -> bool:
	return is_instance_valid(_hd_bindings) and _hd_bindings.visible


## 按键设置页开着时本面板收起（保持 visible，背后的模糊压暗层照留）。
func _show_frame(on: bool) -> void:
	self_modulate.a = 1.0 if on else 0.0


func _open_bindings() -> void:
	ui_sound.emit(&"confirm")
	_body.hide()
	_hints.hide()
	_show_frame(false)
	if not is_instance_valid(_hd_bindings):
		_hd_bindings = HdBindingPage.new()
		_hd_bindings.name = "HdBindingPage"
		add_child(_hd_bindings)
		_hd_bindings.changed.connect(_keymaps_changed)
		_hd_bindings.ui_sound.connect(func(kind: StringName) -> void: ui_sound.emit(kind))
		_hd_bindings.closed.connect(
			func() -> void:
				_show_frame(true)
				_body.show()
				SystemPage.update_hints(
					_hints, text_service, _label("preferences.hint.adjust"), true
				)
				_hints.visible = not UiScale.mobile_layout and not _hints.items().is_empty()
				(_bindings_button if is_instance_valid(_bindings_button) else _first).grab_focus()
				_refit()
		)
	_hd_bindings.open(values.get("keymaps"), text_service, _binding_area())


func _binding_area() -> Rect2:
	var screen: Rect2 = get_viewport().get_visible_rect()
	return DisplayLayout.control_safe_rect(screen.size) if UiScale.mobile_layout else screen


func _keymaps_changed(keymaps: Dictionary) -> void:
	values["keymaps"] = keymaps.duplicate(true)
	changed.emit(values.duplicate(true))
