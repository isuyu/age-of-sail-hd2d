# A2 海战子层帧 09（定稿 local/ui-spec/a2-battle/final/09_道具.png，用户 11-11 选 B）：海战道具面板。
# 指令面板原位换成“道具”面板（同位置同宽，海图纸与黄铜铭牌）：每种道具一行“实物小图 名称 ×N”，
# 海战中用不上的行灰显、不可点；行下一句灰色说明，底部“返回”。只是画面：作答交回视图（行号、BACK）。
class_name HdBattleItems
extends Control

signal picked(value: int)

const BACK: int = -1
## 版式（1920 像素，定稿帧 09：与指令面板同位置 (1564,96)，宽 346，高 664）。
const PANEL: Rect2 = Rect2(1564, 96, 346, 664)
const TITLE: Vector2 = Vector2(214, 46)
const TITLE_TEXT: float = 26.0
const ROW: Vector2 = Vector2(300, 60)
const ROW_GAP: float = 12.0
const ICON: float = 44.0
const NAME_TEXT: float = 26.0
const NOTE_TEXT: float = 20.0
const BUTTON: Vector2 = Vector2(266, 54)
const BUTTON_TEXT: float = 28.0
## 小图底色与细金线边。
const TILE_COLOR: Color = HdBattleSkin.WALNUT
const TILE_EDGE: Color = Color(0.72, 0.58, 0.3, 0.7)
## 只用于压暗灰行图标和空舰队肖像，纸面文字另取淡墨。
const TEXT_DISABLED: Color = Color(0.62, 0.58, 0.5, 0.8)

## 宿主面板：偏好打开时（paused）不接键。
var host: HdCombatHud
var panel: PanelContainer
var title: Label
var list: VBoxContainer
var scroll: ScrollContainer
var rows: Array[Button] = []
var note: Label
var back_button: Button
var open: bool = false
var _heading: String
var _shown: int
var _pitch: float
var _k: float = 1.0
## 主界面给的倍率；_k 只在面板放不下时比它小。
var _host_k: float = 1.0
var _art: ArtResolver
var _styles: Dictionary[StringName, StyleBox] = {}


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel = PanelContainer.new()
	panel.hide()
	add_child(panel)
	var column: VBoxContainer = VBoxContainer.new()
	panel.add_child(column)
	list = VBoxContainer.new()
	if UiScale.mobile_layout:
		scroll = ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.follow_focus = true
		scroll.scroll_ended.connect(_align_rows)
		scroll.get_v_scroll_bar().value_changed.connect(_range_changed)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_child(scroll)
		scroll.add_child(list)
	else:
		column.add_child(list)
	note = Label.new()
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(note)
	var spacer: Control = Control.new()
	spacer.visible = not UiScale.mobile_layout
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	back_button = Button.new()
	back_button.focus_mode = Control.FOCUS_ALL
	MenuFocus.follow_pointer(
		back_button, func() -> bool: return open and (host == null or not host.paused)
	)
	back_button.pressed.connect(_emit.bind(BACK))
	column.add_child(back_button)
	title = Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.hide()
	add_child(title)


func set_art(art: ArtResolver, k: float) -> void:
	_art = art
	_host_k = k
	_restyle(k)
	_layout()


## 按倍率 k 换样式；放不下时 _fit_height 用较小的 k 重排（规划 C3）。
func _restyle(k: float) -> void:
	_k = k
	if _art == null:
		return
	var art: ArtResolver = _art
	var frame: StyleBox = HdBattleSkin.frame(k)
	frame.set_content_margin(SIDE_LEFT, 22.0 * k)
	frame.set_content_margin(SIDE_RIGHT, 22.0 * k)
	frame.set_content_margin(SIDE_TOP, 52.0 * k)
	frame.set_content_margin(SIDE_BOTTOM, 26.0 * k)
	panel.add_theme_stylebox_override(&"panel", frame)
	var plaque := HdBattleSkin.plaque(art)
	title.add_theme_stylebox_override(&"normal", plaque)
	title.add_theme_font_override(&"font", UiSkinHd.font(true))
	title.add_theme_font_size_override(&"font_size", ceili(TITLE_TEXT * k))
	title.add_theme_color_override(&"font_color", ParchmentSkin.INK)
	_styles = HdBattleSkin.rows(art, k, 12 * k)
	(panel.get_child(0) as VBoxContainer).add_theme_constant_override(
		&"separation", roundi(ROW_GAP * k)
	)
	list.add_theme_constant_override(&"separation", roundi(ROW_GAP * k))
	note.add_theme_font_override(&"font", UiSkinHd.font(false))
	note.add_theme_font_size_override(&"font_size", ceili(NOTE_TEXT * k))
	note.add_theme_color_override(&"font_color", ParchmentSkin.MUTED)
	back_button.custom_minimum_size = BUTTON * k
	HdBattleSkin.action(back_button, art, false, k)
	for row: Button in rows:
		_style_row(row)


## 打开或刷新：heading 为标题；entries 每行 {name, count, icon（可空）, enabled}；
## note 为灰行说明（无灰行时空）。
func show_items(
	heading: String, entries: Array[Dictionary], note_text: String, back: String
) -> void:
	var was_open: bool = open
	open = true
	_heading = heading
	title.text = heading
	back_button.text = back
	note.text = note_text
	note.visible = not note_text.is_empty()
	for row: Button in rows:
		list.remove_child(row)
		row.queue_free()
	rows.clear()
	for index: int in entries.size():
		rows.append(_row(index, entries[index]))
	if scroll != null and not was_open:
		scroll.scroll_vertical = 0
	panel.show()
	title.show()
	_layout()
	if not was_open or not _has_focus():
		var first: Control = back_button
		for row: Button in rows:
			if not row.disabled:
				first = row
				break
		first.grab_focus.call_deferred()


func close() -> void:
	open = false
	panel.hide()
	title.hide()


func _row(index: int, entry: Dictionary) -> Button:
	var row: Button = Button.new()
	row.name = "Item%d" % index
	row.focus_mode = Control.FOCUS_ALL
	var enabled: Variant = entry.get("enabled", true)
	var usable: bool = true
	if enabled is bool:
		usable = enabled
	row.disabled = not usable
	row.pressed.connect(_emit.bind(index))
	list.add_child(row)
	var line: HBoxContainer = HBoxContainer.new()
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
	# 实物小图垫深色圆角小底、细金线边（定稿帧 09，用户 11-16 定）。
	var tile: PanelContainer = PanelContainer.new()
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(tile)
	var icon: TextureRect = TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var picture: Variant = entry.get("icon")
	if picture is Texture2D:
		icon.texture = picture
	tile.add_child(icon)
	var count: Variant = entry.get("count", 1)
	for text: String in [str(entry.get("name", "")), "×%s" % str(count)]:
		var cell: Label = Label.new()
		cell.text = text
		cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(cell)
	(line.get_child(1) as Label).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	MenuFocus.follow_pointer(row, func() -> bool: return open and (host == null or not host.paused))
	row.focus_entered.connect(_tint.bind(row))
	row.focus_exited.connect(_tint.bind(row))
	row.mouse_entered.connect(_tint.bind(row))
	row.mouse_exited.connect(_tint.bind(row))
	_style_row(row)
	return row


func _style_row(row: Button) -> void:
	row.custom_minimum_size = ROW * _k
	if scroll != null:
		row.custom_minimum_size = Vector2(0, HdCombatHud.touch_action_size(ROW.y * _k).y)
	_style(row, NAME_TEXT)
	if scroll != null and UiScale.is_compact():
		HdBattleHud.inset_touch_skin(row)
	var line: HBoxContainer = row.get_child(0) as HBoxContainer
	line.offset_left = 10.0 * _k
	line.offset_right = -16.0 * _k
	line.add_theme_constant_override(&"separation", roundi(14.0 * _k))
	var tile: PanelContainer = line.get_child(0) as PanelContainer
	tile.add_theme_stylebox_override(&"panel", _tile_box())
	(tile.get_child(0) as TextureRect).custom_minimum_size = Vector2.ONE * ICON * _k
	var name_size: int = ceili(NAME_TEXT * _k)
	if scroll != null:
		name_size = maxi(name_size, ceili(13 * UiScale.device_factor))
	for index: int in [1, 2]:
		var cell: Label = line.get_child(index) as Label
		cell.add_theme_font_override(&"font", UiSkinHd.font(true))
		cell.add_theme_font_size_override(&"font_size", name_size)
	# 规划 C3：道具名放不下先缩字（不低于 16 像素），再放不下加省略号；不再把“×数量”挤出行外。
	var name_cell: Label = line.get_child(1) as Label
	var limit := TextFit.shrink_floor(name_size)
	if scroll != null:
		limit = ceili(12 * UiScale.device_factor) / float(name_size)
	TextFit.apply(name_cell, TextFit.Mode.SHRINK, limit, name_size)
	_tint(row)


## 行内标签不继承按钮字色，随悬停与焦点同步朱墨。
func _tint(row: Button) -> void:
	if not is_instance_valid(row) or row.get_child_count() == 0:
		return
	var lit: bool = not row.disabled and (row.has_focus() or row.is_hovered())
	var ink: Color = HdBattleSkin.SEAL if lit else ParchmentSkin.INK
	if row.disabled:
		ink = HdBattleSkin.FADED
	var line: HBoxContainer = row.get_child(0) as HBoxContainer
	(line.get_child(0) as Control).modulate = TEXT_DISABLED if row.disabled else Color.WHITE
	for index: int in [1, 2]:
		(line.get_child(index) as Label).add_theme_color_override(&"font_color", ink)


## 小图底：深色圆角、细金线边，内边距 4（1920 像素）。
func _tile_box() -> StyleBoxFlat:
	var box := HdSurface.new(TILE_COLOR, TILE_EDGE, maxi(1, roundi(_k))).body
	box.set_content_margin_all(4.0 * _k)
	return box


func _style(button: Button, text_size: float) -> void:
	button.add_theme_font_override(&"font", UiSkinHd.font(true))
	button.add_theme_font_size_override(&"font_size", ceili(text_size * _k))
	HdBattleSkin.dress(button, _styles)


func _layout() -> void:
	if scroll != null:
		if open:
			_layout_mobile()
		return
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport_rect().size)
	_fit_height(safe)
	title.size = TITLE * _k
	var rect: Rect2 = HdBattleHud.side_panel(safe, _k, PANEL, title.size.y * 0.3)
	panel.size = rect.size
	panel.position = rect.position
	title.position = Vector2(
		panel.position.x + (panel.size.x - title.size.x) * 0.5,
		panel.position.y - title.size.y * 0.3
	)


## 只滚动持有物，说明与返回始终可见。按完整行收口，短名单不留空槽。
func _layout_mobile() -> void:
	var safe := DisplayLayout.control_safe_rect(get_viewport_rect().size)
	var room := HdBattleHud._inner(safe)
	var dpi := UiScale.device_factor
	var k := clampf(UiScale.factor / 1.5, 0.46 * dpi, 0.74 * dpi)
	if UiScale.is_compact():
		k = clampf(UiScale.factor / 1.5, 0.36 * dpi, 0.44 * dpi)
	_restyle(k)
	scroll.scroll_deadzone = ceili(6 * dpi)
	var font := ceili(maxf(14 * dpi, TITLE_TEXT * k))
	title.add_theme_font_size_override(&"font_size", font)
	title.size = TITLE * k
	note.add_theme_font_size_override(&"font_size", ceili(maxf(12 * dpi, NOTE_TEXT * k)))
	back_button.add_theme_font_size_override(&"font_size", font)
	back_button.custom_minimum_size = HdCombatHud.touch_action_size()
	var hud := host as HdBattleHud
	var gap := ceilf(HdBattleHud.GAP * k)
	var top := maxf(room.position.y, HdBattleHud.right_top(safe, k))
	var bottom := room.end.y
	if UiScale.is_compact():
		# 说明和返回留在底部，列表尽量一次呈现两个完整触点。
		bottom = safe.end.y - ceilf(safe.size.y * 0.07)
		title.size = Vector2(114, 21) * dpi
		var padding := ceili(2 * dpi)
		(panel.get_child(0) as VBoxContainer).add_theme_constant_override(&"separation", padding)
		list.add_theme_constant_override(&"separation", padding)
		if panel.has_theme_stylebox_override(&"panel"):
			var frame := panel.get_theme_stylebox(&"panel")
			frame.set_content_margin_all(ceilf(4 * dpi))
			frame.content_margin_top = ceilf(title.size.y * 0.7) + padding
		HdBattleHud.inset_touch_skin(back_button)
	var docked := hud != null and UiScale.is_tablet() and hud.command_dock.has_area()
	if hud != null:
		top = maxf(top, hud.message.get_rect().end.y + gap)
		if docked:
			# 与主指令共用右下角和列宽，短名单向下收口，长名单只滚动整行。
			room = hud.command_dock
			bottom = room.end.y
			top = maxf(top, room.position.y)
		elif UiScale.is_tablet():
			bottom = minf(bottom, hud.enemy_panel.position.y - gap)
	top += ceilf(title.size.y * 0.3)
	scroll.custom_minimum_size.y = 0
	var spare := bottom - top - panel.get_combined_minimum_size().y
	_shown = 0
	if not rows.is_empty():
		var step := rows[0].get_combined_minimum_size().y
		var sep := list.get_theme_constant(&"separation")
		_pitch = step + sep
		_shown = clampi(floori((spare + sep) / _pitch), 1, rows.size())
		scroll.custom_minimum_size.y = _shown * _pitch - sep
	_range_changed(scroll.scroll_vertical)
	if rows.size() > _shown:
		title.size.x = maxf(156 * dpi, title.size.x)
	var width := room.size.x if docked else maxf(212 * dpi, PANEL.size.x * k)
	if UiScale.is_compact():
		width = ceilf(174 * dpi)
	panel.size = Vector2(width, panel.get_combined_minimum_size().y)
	if docked or UiScale.is_compact():
		top = bottom - panel.size.y
	panel.position = Vector2(room.end.x - panel.size.x, top)
	title.position = Vector2(
		panel.get_rect().get_center().x - title.size.x / 2, top - title.size.y * 0.3
	)


## 规划 C3：界面放大（如 150%）后可用高度不够放下全部行与按钮时，整面板按比例缩小到刚好放下，
## 不让“返回”掉出窗口；放得下时用主界面倍率（100% 画面不变）。内容高按倍率线性换算。
func _fit_height(safe: Rect2) -> void:
	if _art == null or not panel.visible or _k <= 0.0:
		return
	var need: float = panel.get_combined_minimum_size().y * _host_k / _k
	var room: float = HdBattleHud.side_panel(safe, _host_k, PANEL, TITLE.y * _host_k * 0.3).size.y
	var target: float = _host_k * minf(1.0, room / need) if need > 0.0 else _host_k
	if absf(target - _k) > 0.001:
		_restyle(target)


func _range_changed(offset: float) -> void:
	if _shown == 0 or _shown >= rows.size():
		title.text = _heading
		return
	var first := clampi(roundi(offset / _pitch), 0, rows.size() - _shown)
	title.text = "%s  %d–%d/%d" % [_heading, first + 1, first + _shown, rows.size()]


func _align_rows() -> void:
	if rows.size() > 1:
		var pitch := roundi(rows[1].position.y - rows[0].position.y)
		if pitch > 0:
			scroll.scroll_vertical = snappedi(scroll.scroll_vertical, pitch)


func _has_focus() -> bool:
	var owner: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	return owner != null and panel.is_ancestor_of(owner)


func _emit(value: int) -> void:
	if not open or (value >= 0 and value < rows.size() and rows[value].disabled):
		return
	picked.emit(value)


func _input(event: InputEvent) -> void:
	if not open or (host != null and host.paused):
		return
	if GameInputActions.pressed(event, &"app_cancel", false):
		get_viewport().set_input_as_handled()
		_emit(BACK)
		return
	if event is InputEventMouse:
		return
	var buttons: Array[Button] = []
	for row: Button in rows:
		if not row.disabled:
			buttons.append(row)
	buttons.append(back_button)
	var focused: int = -1
	for index: int in buttons.size():
		if buttons[index].has_focus():
			focused = index
	if GameInputActions.pressed(event, &"app_confirm", false):
		get_viewport().set_input_as_handled()
		if focused >= 0:
			buttons[focused].pressed.emit()
		return
	var delta: int = 0
	if GameInputActions.pressed(event, &"app_up", true):
		delta = -1
	elif GameInputActions.pressed(event, &"app_down", true):
		delta = 1
	if delta != 0:
		get_viewport().set_input_as_handled()
		buttons[posmod(maxi(focused, 0) + delta, buttons.size())].grab_focus()
