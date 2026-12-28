# Sprint 2A 海图速查。港口身份只在本次 SeaChartSpec 中有效，绝不反查港口表。
extends Control

const Touch = preload("res://game/ui/hud/sea_chart_touch.gd")
const PAPER := Color("d6c298")

var survey := preload("sea_chart_survey.gd").new()
var entry := Button.new()
var legend := Control.new()
var mask := ColorRect.new()
var edit := LineEdit.new()
var back := Button.new()
var scroll := ScrollContainer.new()
var rows := VBoxContainer.new()
var highlighted := -1
var _view: SeaChartView
var _paper := Panel.new()
var _empty := Label.new()
var _names: Array[String] = []
var _height: float
var _legend_font: int
var _pointer := -1
var _target: Button
var _start: Vector2
var _offset: int
var _dragged := false
var _editing_mouse := false


func _ready() -> void:
	_view = get_parent() as SeaChartView
	name = "ChartDrawer"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(survey)
	survey.setup(_view)
	entry.name = "PortLookup"
	entry.focus_mode = Control.FOCUS_NONE
	entry.pressed.connect(_open)
	add_child(entry)
	legend.name = "Legend"
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend.draw.connect(_draw_legend)
	add_child(legend)
	mask.name = "Scrim"
	mask.color = Color(0.12, 0.07, 0.03, 0.38)
	mask.mouse_filter = Control.MOUSE_FILTER_STOP
	mask.mouse_force_pass_scroll_events = false
	mask.gui_input.connect(_scrim_input)
	add_child(mask)
	mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mask.hide()
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mask.add_child(_paper)
	_paper.add_child(edit)
	edit.clear_button_enabled = true
	edit.add_theme_constant_override(&"minimum_character_width", 1)
	edit.add_theme_color_override(&"clear_button_color", ParchmentSkin.MUTED)
	edit.add_theme_color_override(&"clear_button_color_pressed", ParchmentSkin.INK)
	edit.draw.connect(_draw_search)
	edit.text_changed.connect(_filter)
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(_close)
	_paper.add_child(back)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_force_pass_scroll_events = false
	_paper.add_child(scroll)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override(&"separation", 0)
	scroll.add_child(rows)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper.add_child(_empty)


func reset() -> void:
	mask.hide()
	highlighted = -1
	edit.clear()
	_names.clear()
	for child: Node in rows.get_children():
		rows.remove_child(child)
		child.queue_free()


func reset_pointer() -> void:
	MenuPress.end(_target)
	_pointer = -1
	_target = null
	_dragged = false
	_editing_mouse = false


func _scrim_input(event: InputEvent) -> void:
	mask.accept_event()
	if UiScale.mobile_layout or not event is InputEventMouseButton:
		return
	var click := event as InputEventMouseButton
	if click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		if not _paper.get_rect().has_point(click.position):
			_close()


## 桌面沿用情报键（键盘 /、手柄 Back），不抢占海图的选格与缩放键。
func _shortcut_input(event: InputEvent) -> void:
	if UiScale.mobile_layout or not is_visible_in_tree() or mask.visible:
		return
	if _view.host != null and _view.host.active and GameInputActions.pressed(event, &"app_info"):
		get_viewport().set_input_as_handled()
		_open()


func _open() -> void:
	if _view._touch.blocked or not entry.is_visible_in_tree():
		return
	_view._end_map_drag()
	_view._back.release_focus()
	if _names.is_empty():
		_build_rows()
	_filter(edit.text)
	mask.show()
	if not UiScale.mobile_layout:
		NameText.focus(edit, true)


func _close() -> void:
	reset_pointer()
	mask.hide()
	_view._back.grab_focus()


func handle_input(event: InputEvent) -> bool:
	# GameUi 在原生输入框之前接管菜单键，空格仍属于港名。
	var key := event as InputEventKey
	if edit.has_focus() and key != null and key.pressed and key.keycode == KEY_SPACE:
		edit.insert_text_at_caret(" ")
	elif GameInputActions.pressed(event, &"app_cancel"):
		_close()
	elif UiScale.mobile_layout:
		if edit.has_focus() and GameInputActions.pressed(event, &"app_confirm"):
			edit.release_focus()
	elif GameInputActions.pressed(event, &"app_down", true):
		_step(1)
	elif GameInputActions.pressed(event, &"app_up", true):
		_step(-1)
	elif not event is InputEventMouse and GameInputActions.pressed(event, &"app_confirm"):
		var focused := get_viewport().gui_get_focus_owner()
		if focused != null and focused.get_parent() == rows:
			_locate(focused.get_index())
		else:
			for row: Button in rows.get_children():
				if row.visible:
					_locate(row.get_index())
					break
	return true


func _step(delta: int) -> void:
	var focused := get_viewport().gui_get_focus_owner()
	var index := -1 if delta > 0 else rows.get_child_count()
	if focused != null and focused.get_parent() == rows:
		index = focused.get_index()
	index += delta
	while index >= 0 and index < rows.get_child_count():
		var row := rows.get_child(index) as Button
		if row.visible:
			row.grab_focus()
			scroll.ensure_control_visible(row)
			return
		index += delta
	NameText.focus(edit)


func _build_rows() -> void:
	var counts: Dictionary[String, int] = {}
	for i: int in _view._spec.ports.size():
		var text := _view._port_name(i)
		_names.append(text)
		counts[text] = counts.get(text, 0) + 1
	for i: int in _names.size():
		var button := Button.new()
		button.name = "Port%d" % i
		button.focus_mode = Control.FOCUS_NONE
		button.text = _names[i]
		if counts[_names[i]] > 1 or _names[i].is_empty():
			var spot: Vector2i = _view._spec.ports[i]
			button.text += "  ·  %d,%d" % [spot.x, spot.y]
		button.pressed.connect(_locate.bind(i))
		rows.add_child(button)
		_style_row(button)


func _filter(query: String) -> void:
	var found := false
	for i: int in _names.size():
		var button := rows.get_child(i) as Button
		button.visible = query.is_empty() or _names[i].findn(query) >= 0
		found = found or button.visible
	_empty.visible = not found
	scroll.scroll_vertical = 0


func _locate(index: int) -> void:
	if not mask.visible or _view._touch.blocked:
		return
	highlighted = index
	# 与图上港点用同一投影。相机平移自行回绕经度、钳制极区，不移动选格光标。
	var point := SeaChartLabels.port_point(_view, _view._spec.ports[index])
	var area := _view._overlay.size
	_view.camera.pan(area * 0.5 - point, area)
	_view._refresh_camera()
	_close()


func draw_highlight(points: Array[Vector2], unit: float) -> void:
	if highlighted < 0 or highlighted >= points.size() or not visible:
		return
	var at := points[highlighted]
	var phase := Time.get_ticks_msec() * TAU / (1000.0 * SeaChartView.PULSE_SECONDS)
	var radius := (12.0 + 2.0 * sin(phase)) * maxf(unit, UiScale.device_factor)
	var layer := _view._overlay
	layer.draw_arc(at, radius, 0, TAU, 48, SeaChartView.FRAME_SHADOW, 4 * unit, true)
	layer.draw_arc(at, radius, 0, TAU, 48, SeaChartView.FRAME, 2.5 * unit, true)


## 原生编辑框保留软键盘与选区。其余按钮用真实触点的完整按放判定，避免滚动时触发模拟鼠标。
func consume_pointer(event: InputEvent) -> bool:
	if not is_visible_in_tree():
		return false
	if Touch.echo(event):
		return _consume_echo(event as InputEventMouse)
	if event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index != _pointer:
			return false
		_move(drag.position)
		return true
	return event is InputEventScreenTouch and _contact(event as InputEventScreenTouch)


func _consume_echo(event: InputEventMouse) -> bool:
	var at := event.position
	if not mask.visible:
		return _button_at(at) != null
	# 从输入框拖出时也把松开交还原控件，免得选区一直跟随指针。
	if event is InputEventMouseButton:
		if event.is_pressed():
			_editing_mouse = edit.get_global_rect().has_point(at)
		elif _editing_mouse:
			_editing_mouse = false
			return false
	return not _editing_mouse


func _contact(touch: InputEventScreenTouch) -> bool:
	if touch.pressed and not touch.canceled:
		if _view._touch.blocked:
			return mask.visible
		_target = _button_at(touch.position)
		if (
			_target == null
			and not (mask.visible and scroll.get_global_rect().has_point(touch.position))
		):
			return false
		MenuPress.begin(_target)
		_pointer = touch.index
		_start = touch.position
		_offset = scroll.scroll_vertical
		return true
	if touch.index != _pointer:
		return false
	_move(touch.position)
	if _dragged and mask.visible and _target != back:
		# 视口随地图裁切，末页可能差半行。到底后不能再吸回上一行。
		var bar := scroll.get_v_scroll_bar()
		if bar.value < bar.max_value - bar.page:
			scroll.scroll_vertical = roundi(snappedf(scroll.scroll_vertical, _height))
	var button := _target
	var clean := not _dragged and not touch.canceled and not _view._touch.blocked
	reset_pointer()
	if clean and button != null and button == _button_at(touch.position):
		if button == entry:
			_open()
		elif button == back:
			_close()
		elif button == survey.grid or button == survey.sea:
			survey.toggle(button)
		else:
			_locate(button.get_index())
	return true


func _move(at: Vector2) -> void:
	_dragged = _dragged or at.distance_to(_start) > 6 * UiScale.device_factor
	if _dragged:
		MenuPress.end(_target)
	if _dragged and mask.visible and _target != back and not _view._touch.blocked:
		if edit.has_focus():
			edit.release_focus()
		scroll.scroll_vertical = _offset + roundi(_start.y - at.y)


func _button_at(at: Vector2) -> Button:
	if not mask.visible:
		for button: Button in [entry, survey.grid, survey.sea]:
			if button.get_global_rect().has_point(at):
				return button
		return null
	if back.get_global_rect().has_point(at):
		return back
	if scroll.get_global_rect().has_point(at):
		for button: Button in rows.get_children():
			if button.visible and button.get_global_rect().has_point(at):
				return button
	return null


## 预留双线框、三枚缩放钮和返回钮之后的净宽；窄屏另起一排，仍按物理点计热区。
func extra_height(k: float) -> float:
	if _view.is_detail():
		return 0.0
	_height = maxf(Touch.minimum(), SeaChartView.BUTTON.size.y * k)
	_legend_font = TextFit.readable(28, _height / 100.0)
	var width := (SeaChartView.MAP.size.x + 2 * SeaChartView.FRAME_OUT) * k
	var zoom := 3 * _height + 2 * SeaChartView.ZOOM_GAP * k
	var back_width := maxf(ceilf(2.2 * _height), SeaChartView.BUTTON.size.x * k)
	if width - zoom - back_width >= _strip_width() + _height * 0.25:
		return 0.0
	return _height * 1.1


func _strip_width() -> float:
	return ceilf(2.2 * _height) + 16 * _legend_font


## 无宿主或旧语言包会返回键名，避免长键名撑开速查按钮和刻度。
static func _label(view: SeaChartView, ref: TextRef, fallback: String) -> String:
	var value := view._text(ref)
	return fallback if value.is_empty() or value == String(ref.id) else value


func layout(map_rect: Rect2) -> void:
	visible = not _view.is_detail()
	if not visible:
		mask.hide()
		return
	survey.layout(map_rect)
	var top := _view._back.position.y
	var left := map_rect.position.x - SeaChartView.FRAME_OUT * _view._scale
	if UiScale.mobile_layout:
		var start := _view._zoom_buttons[-1].get_rect().end.x
		var center := (start + _view._back.position.x) * 0.5
		if _view._touch.row_y > Touch.ROW_Y:
			center = map_rect.get_center().x
			top -= 1.1 * _height
		left = center - _strip_width() * 0.5
	else:
		_height = SeaChartView.BUTTON.size.y * _view._scale
		_legend_font = TextFit.readable(32, _height / 100.0)
		# 桌面按地图设计坐标排，避开动态缩放给返回钮扩大的热区。
		top = (
			map_rect.end.y
			+ (SeaChartView.BUTTON.position.y - SeaChartView.MAP.end.y) * _view._scale
		)
	entry.text = _label(_view, TextRef.ui("chart.lookup"), "查港")
	_empty.text = _label(_view, TextRef.ui("chart.lookup.empty"), "无结果")
	entry.position = Vector2(left, top)
	_style_button(entry, "primary")
	entry.size = UiScale.pill_minimum(_height)
	legend.position = Vector2(entry.get_rect().end.x + _legend_font, top)
	legend.size = Vector2(15 * _legend_font, _height)
	_layout_legend()
	legend.queue_redraw()
	_layout_panel(map_rect)


func _layout_panel(map_rect: Rect2) -> void:
	var gap := ceilf(_height * 0.16)
	# 贴地图左、上、下三边，双墨线完整留在抽屉外。窄屏优先给搜索和返回留足宽度。
	var wide := minf(map_rect.size.x * 0.90, maxf(map_rect.size.x * 0.46, _height * 7))
	_paper.position = map_rect.position
	_paper.size = Vector2(wide, map_rect.size.y)
	_paper.clip_contents = true
	if _view._art != null:
		_paper.add_theme_stylebox_override(
			&"panel", HdPaper.panel(_view._art, _view._scale, Vector2.ZERO)
		)
		var box := HdPaper.nine(_view._art, "parchment.field", HdPaper.PANEL, _view._scale)
		box.set_content_margin_all(gap)
		box.content_margin_left = _height * 0.73
		for state: StringName in [&"normal", &"focus"]:
			edit.add_theme_stylebox_override(state, box)
		edit.add_theme_color_override(&"font_color", ParchmentSkin.INK)
		edit.add_theme_color_override(&"caret_color", ParchmentSkin.INK)
		edit.add_theme_color_override(&"font_placeholder_color", ParchmentSkin.MUTED)
	back.text = _label(_view, TextRef.ui("common.back"), "返回")
	_style_button(back, "primary")
	back.size = UiScale.pill_minimum(_height)
	back.position = Vector2(wide - gap - back.size.x, gap)
	edit.placeholder_text = _label(_view, TextRef.ui("world.command.search"), "搜索")
	edit.add_theme_font_override(&"font", UiSkinHd.font(true))
	_font(edit)
	edit.position = Vector2.ONE * gap
	edit.size = Vector2(back.position.x - 2 * gap, _height)
	# 初次建树可能还没有设备倍率，重排时按实际物理点重设铜色细条。
	FrameScrollController.enable_touch_bar(scroll)
	if not UiScale.mobile_layout:
		scroll.get_v_scroll_bar().mouse_filter = Control.MOUSE_FILTER_STOP
	scroll.position = Vector2(gap, _height + 2 * gap)
	scroll.size = _paper.size - scroll.position - Vector2.ONE * gap
	ParchmentSkin.text(_empty, ParchmentSkin.MUTED, _legend_font)
	_font(_empty, 0.32)
	_empty.position = scroll.position
	_empty.size = Vector2(scroll.size.x, _height)
	for button: Button in rows.get_children():
		_style_row(button)


func _draw_search() -> void:
	var center := Vector2(_height * 0.36, edit.size.y * 0.46)
	var radius := _height * 0.14
	var stroke := maxf(1.5, _height * 0.035)
	var ink := ParchmentSkin.MUTED
	edit.draw_arc(center, radius, 0, TAU, 32, ink, stroke, true)
	var diagonal := Vector2.ONE * radius
	edit.draw_line(center + diagonal * 0.7, center + diagonal * 1.65, ink, stroke, true)


func _font(control: Control, ratio: float = 0.35) -> void:
	if UiScale.mobile_layout:
		Touch.font(control, _height * ratio)
	else:
		# 全局重排会给输入框及按钮补 44 点下限，海图按自己的等比行高重设。
		control.custom_minimum_size = Vector2.ZERO
		_view._set_font(control, 14)


func _style_button(button: Button, kind: String) -> void:
	if _view._art != null:
		ParchmentSkin.button(button, _view._art, kind, _legend_font)
	_font(button)


func _style_row(button: Button) -> void:
	var index := button.get_index()
	var emblems: Array[StringName] = _view._spec.port_emblems
	var key: StringName = emblems[index] if index < emblems.size() else &"status.port"
	if _view._art != null:
		button.icon = (
			UiSkinHd.icon(_view._art, String(key))
			if key == &"status.port"
			else UiSkinHd.texture(_view._art, String(key))
		)
	button.expand_icon = true
	button.add_theme_constant_override(&"icon_max_width", roundi(_height * 0.68))
	button.add_theme_constant_override(&"h_separation", roundi(_height * 0.23))
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	# 纸面留白代替逐行框线。悬停和按压时才铺淡铜色。
	var plain := StyleBoxEmpty.new()
	var active := StyleBoxFlat.new()
	active.bg_color = Color(ParchmentSkin.LINE, 0.24)
	for style: StyleBox in [plain, active]:
		style.content_margin_left = _height * 0.23
		style.content_margin_right = _height * 0.18
	button.add_theme_stylebox_override(&"normal", plain)
	if not UiScale.mobile_layout:
		button.focus_mode = Control.FOCUS_ALL
		button.add_theme_stylebox_override(&"focus", active)
		button.add_theme_color_override(&"font_focus_color", ParchmentSkin.INK)
	for state: StringName in [&"hover", &"pressed", &"hover_pressed"]:
		button.add_theme_stylebox_override(state, active)
	for color: StringName in [
		&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color"
	]:
		button.add_theme_color_override(color, ParchmentSkin.INK)
	button.add_theme_font_override(&"font", UiSkinHd.font(true))
	_font(button)
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.custom_minimum_size.y = _height


func _layout_legend() -> void:
	var labels: Array[String] = [
		_label(_view, TextRef.ui("chart.legend.flagship"), "舰"),
		_label(_view, TextRef.ui("chart.legend.known_port"), "港"),
		_label(_view, TextRef.ui("chart.legend.uncharted"), "?"),
	]
	var em := float(_legend_font)
	var widths: Array[float] = []
	var total := 0.0
	for caption: String in labels:
		var width := ceilf(
			(
				UiSkinHd
				. font(true)
				. get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, _legend_font)
				. x
			)
		)
		widths.append(width)
		total += width
	# 先为各枚图标留宽，按译文字宽分配余量。短译文的空余均分到图标间。
	var room := legend.size.x - 1.6 * em * labels.size()
	var scale_x := minf(1.0, room / maxf(total, 1.0))
	var gap := maxf(0, room - total) / labels.size()
	var x := em * 0.5
	for i: int in labels.size():
		var tag := legend.get_child(i) as Label if i < legend.get_child_count() else Label.new()
		if tag.get_parent() == null:
			legend.add_child(tag)
		tag.text = labels[i]
		tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ParchmentSkin.text(tag, ParchmentSkin.INK, _legend_font, true)
		TextFit.fit_line(tag, _legend_font)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag.position = Vector2(x + em * 0.7, 0)
		tag.size = Vector2(widths[i] * scale_x, legend.size.y)
		x += tag.size.x + 1.6 * em + gap


func _draw_legend() -> void:
	var em := float(_legend_font)
	var y := legend.size.y * 0.5

	for i: int in legend.get_child_count():
		var tag := legend.get_child(i) as Label
		var at := Vector2(tag.position.x - em * 0.7, y)
		if i == 0:
			var dx := Vector2.RIGHT * em * 0.36
			var dy := Vector2.DOWN * em * 0.5
			legend.draw_colored_polygon(
				PackedVector2Array([at - dy, at + dx, at + dy, at - dx]), SeaChartView.FLEET
			)
		elif i == 1:
			legend.draw_circle(at, em * 0.32, SeaChartView.PORT, true, -1, true)
		else:
			var block := Rect2(at - Vector2.ONE * em * 0.44, Vector2.ONE * em * 0.88)
			legend.draw_rect(block, PAPER)
			legend.draw_rect(block, SeaChartView.PORT, false, maxf(1, em * 0.06))


## 与细图同宽，刻度间距严格等于一个测绘格；南北或跨经度时均不换算距离。
static func add_ruler(view: SeaChartView, origin: Vector2) -> void:
	var ticks: Array[String] = [
		_label(view, TextRef.ui("chart.ruler.start"), "0"),
		_label(view, TextRef.ui("chart.ruler.middle"), "1"),
		_label(view, TextRef.ui("chart.ruler.end"), "2 格"),
	]
	var ruler := Control.new()
	ruler.name = "ChartRuler"
	ruler.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view._under.add_child(ruler)
	var k := view._scale
	var em := ceili(maxf(12 * UiScale.device_factor if UiScale.mobile_layout else 12.0, 26 * k))
	var width := SeaChartView.DETAIL.size.x * k
	var start := origin.x + SeaChartView.DETAIL.position.x * k
	var top := origin.y + Touch.ROW_Y * k
	if UiScale.mobile_layout:
		start = minf(
			start,
			(
				origin.x
				+ (SeaChartView.MAP.end.x + SeaChartView.FRAME_OUT) * k
				- ceilf(Touch.minimum() * 2.2)
				- width
				- 2 * em
			)
		)
	ruler.position = Vector2(start, top)
	ruler.size = Vector2(width, em * 1.9)
	ruler.draw.connect(_draw_ruler.bind(ruler, em))
	for i: int in ticks.size():
		var tick := Label.new()
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tick.text = ticks[i]
		tick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ParchmentSkin.text(tick, ParchmentSkin.INK, em, true)
		tick.set_meta(&"ui_logical_font", em / UiScale.factor)
		tick.position = Vector2(width * i * 0.5 - em * 1.5, em * 0.48)
		tick.size = Vector2(3 * em, 1.4 * em)
		ruler.add_child(tick)


## 铜墨相间，每格四分。两端与中央的菱钉精确落在三个数字中心线上。
static func _draw_ruler(ruler: Control, em: int) -> void:
	var stroke := maxf(1, em * 0.05)
	var ink := ParchmentSkin.INK
	var band := Rect2(0, em * 0.16, ruler.size.x, em * 0.16)
	var step := band.size.x / 8
	ruler.draw_rect(band, SeaChartView.PORT_RING)
	for i: int in range(0, 8, 2):
		ruler.draw_rect(
			Rect2(band.position + Vector2.RIGHT * i * step, Vector2(step, band.size.y)),
			ParchmentSkin.MUTED
		)
	ruler.draw_rect(band, ink, false, stroke)
	for i: int in 3:
		var at := Vector2(i * step * 4, band.get_center().y)
		var dx := Vector2.RIGHT * em * 0.16
		var dy := Vector2.DOWN * em * 0.23
		var pin := PackedVector2Array([at - dy, at + dx, at + dy, at - dx])
		ruler.draw_colored_polygon(pin, SeaChartView.FRAME)
		pin.append(at - dy)
		ruler.draw_polyline(pin, ink, stroke, true)
