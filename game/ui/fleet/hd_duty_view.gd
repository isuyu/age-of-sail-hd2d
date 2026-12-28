# 水手比例与粮食分配共用两种操作：选行和调节。每次交回原选项，下一张纸沿用刚才的行。
class_name HdDutyView
extends UiScreen

const SystemPage = preload("res://game/ui/system_page.gd")
const CREW: StringName = &"fleet.crew.ratio"
const RATIONS: StringName = &"city.sidebar.rations"
var sheet: HdArchiveSheet
var _spec: InfoPanelSpec
var _row: int = 0
var _body: Rect2
var _balance: Button
var _balance_next := -1
var _balance_ship: Array
var _expected: Array[int] = []
var _hud: GameHud
var _port_overlay: String = ""
var _side: float
var _again: bool = false
var _selected: Panel
var _areas: Array[Rect2] = []
var _crew_sliders: Array[HdStepper] = []
var _crew_percents: Array[Label] = []
var _crew_counts: Array[Label] = []
var _crew_ratios: Array[int] = []
var _crew_drag_base: Array[int] = []
var _crew_drag_row: int = -1
var _crew_syncing: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	UiScale.listen(_build)
	visibility_changed.connect(_restore_overlay)
	tree_exiting.connect(_restore_overlay.bind(true))
	hide()


func owns_hints() -> bool:
	return visible


func present(menu: MenuSpec) -> bool:
	if HdMenuLayout.art == null or not menu is InfoPanelSpec or menu.id not in [CREW, RATIONS]:
		_again = false
		_balance_next = -1
		return false
	var spec: InfoPanelSpec = menu as InfoPanelSpec
	if spec.fields.is_empty():
		return false
	for field: Dictionary in spec.fields:
		if not field.has("minus") or not field.has("plus"):
			return false
		# 纯步进和可设百分比各自成列。混合输入保留 InfoWindow 的逐项编辑契约。
		if (
			menu.id == RATIONS
			and (
				field.has("set") != spec.fields[0].has("set")
				or not (field.has("set") or field.has("value"))
			)
		):
			return false
	if not _again or _spec == null or menu.id != _spec.id:
		_row = 0
	_spec = spec
	show()
	_build()
	if _balance_next >= 0:
		var next := _balance_next
		_balance_next = -1
		if menu.id == CREW and _expected == _crew_ratios and _balance_ship == spec.title.args:
			_finish_balance.call_deferred(spec, next)
	return true


func _draw() -> void:
	if _spec != null and _spec.id == CREW:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))


func _build() -> void:
	if not visible or _spec == null:
		return
	if is_instance_valid(sheet):
		remove_child(sheet)
		sheet.queue_free()
	queue_redraw()
	sheet = HdArchiveSheet.new()
	add_child(sheet)
	var crew: bool = _spec.id == CREW
	var select: String = host.label(TextRef.ui("archive.choose"))
	var adjust: String = host.label(TextRef.ui("archive.adjust"))
	var actions: Array = [["", "↑ ↓", select], ["", "← →", adjust]]
	var title: String = host.label(TextRef.ui("archive.ratio" if crew else "archive.rations"))
	var hints: Dictionary = {&"keyboard": actions, &"controller": actions}
	if crew:
		_crew_sheet(hints)
	else:
		if UiScale.mobile_layout:
			_mobile_sheet(title, hints)
		else:
			sheet.setup(host, Vector2(1220, 716), title, hints)
		_header(title)
	_areas.clear()
	_crew_sliders.clear()
	_crew_percents.clear()
	_crew_counts.clear()
	_crew_ratios.clear()
	_crew_drag_base.clear()
	_crew_drag_row = -1
	_crew_syncing = false
	_selected = Panel.new()
	_selected.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_selected.add_theme_stylebox_override(&"panel", ParchmentSkin.well(sheet.art, true))
	sheet.add_child(_selected)
	if crew:
		for field: Dictionary in _spec.fields:
			var initial: int = field.get("current", 0)
			_crew_ratios.append(initial)
	for i: int in _spec.fields.size():
		if crew:
			_crew(i, _spec.fields[i])
		else:
			_rations(i, _spec.fields[i])
	_focus(_row)
	_again = false


func _watch_hud() -> void:
	if not is_instance_valid(_hud):
		_port_overlay = ""
		for node: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
			if node is GameHud:
				_hud = node as GameHud
				_hud.top_bar.visibility_changed.connect(_build, CONNECT_DEFERRED)
				_hud.top_bar.item_rect_changed.connect(_build, CONNECT_DEFERRED)
				break
	# 港内沿用舰队页的整屏状态，暂收目标条和后台命令列。已有的其他标题归原界面管理。
	if (
		is_instance_valid(_hud)
		and not _hud.is_sea()
		and _hud.top_bar.is_visible_in_tree()
		and _hud.overlay_title.is_empty()
	):
		_port_overlay = _hud.port_scene()
		_hud.set_overlay(_port_overlay)


func _restore_overlay(leaving: bool = false) -> void:
	if (not leaving and visible) or _port_overlay.is_empty():
		return
	if is_instance_valid(_hud) and _hud.overlay_title == _port_overlay:
		_hud.set_overlay("")
	_port_overlay = ""


func _port_button() -> Rect2:
	if is_instance_valid(_hud) and not _hud.is_sea() and _hud.city_menu.button.is_visible_in_tree():
		return _hud.city_menu.button.get_global_rect()
	return Rect2()


# 切换输入时保持纸面不动。按手柄键帽、上下纸边与 fit 的底边距给提示条留位。
func _mobile_room(safe: Rect2, k: float) -> Rect2:
	var hint_scale: float = maxf(k, ceilf(12 * UiScale.device_factor) / HdKeyHints.SIZE)
	var strip: float = (HdKeyHints.CAP_HEIGHT + HdKeyHints.PAD.y * 2 + 20) * hint_scale
	var pad: float = ceilf(maxf(safe.size.y * 0.08, strip + 10 * k))
	var room: Rect2 = safe.grow_individual(0, -pad, 0, -pad)
	if is_instance_valid(_hud) and _hud.top_bar.is_visible_in_tree():
		var below: float = ceilf(_hud.top_bar.get_global_rect().end.y + 10 * k)
		room = room.grow_individual(0, -maxf(0, below - room.position.y), 0, 0)
	return room


# 手机横向展开两列，平板收窄纸面。高度从实际按钮边长推算，余量分给行内和页边。
func _mobile_sheet(title: String, hints: Dictionary) -> void:
	var safe: Rect2 = DisplayLayout.control_safe_rect(get_viewport_rect().size)
	var phone: bool = UiScale.is_compact()
	var width: float = 1460 if phone else 1280
	# 大倍率下纸面右上角仍须让开常驻设置按钮。
	var limit: Vector2 = safe.size * Vector2(0.82, 0.84 if phone else 0.78)
	limit.x = minf(limit.x, safe.size.x - 2 * PreferenceGear.slot_width())
	_watch_hud()
	var menu: Rect2 = _port_button()
	var clearance: float = ceilf(4 * UiScale.device_factor)
	if menu.has_area():
		var inset: float = safe.size.x * (0.055 if phone else 0.08)
		limit.x = minf(limit.x, menu.position.x - clearance - safe.position.x - inset)
	var rows: int = _spec.fields.size()
	var target: float = ceilf(48 * UiScale.device_factor)
	# 先扣去每行和返回的热区，再缩放标题与间距。小倍率下保留滑条和两档预设所需的宽度。
	var free_height: float = limit.y - (rows + 1) * target
	var fixed_height: float = 206 + 14 * (rows - 1)
	var k: float = minf(UiScale.factor / 1.5, limit.y / 760)
	k = minf(k, free_height / (fixed_height + 16 * rows))
	k = minf(limit.x / width, maxf(k, target / (162 if phone else 128)))
	var room: Rect2 = _mobile_room(safe, k)
	limit.y = minf(limit.y, room.size.y)
	# 配给页的返回键独占一行。按顶栏和提示之间的净高收紧纸边，保持横向可用宽度。
	var pixels := k * width
	var free := limit.y - target * (rows + 1)
	k = minf(k, maxf(target / 216, free / (fixed_height + 8 * rows)))
	width = pixels / k
	_side = maxf(80, target / k)
	var row_height: float = _side + 66
	var body_height: float = row_height * rows + 14 * (rows - 1)
	# 保留纸面页眉、分隔线和页脚空间。
	var minimum: float = (_side + 8) * rows + 14 * (rows - 1)
	var available: float = limit.y / k - 206 - _side
	body_height = clampf(available, minimum, body_height)
	_body = Rect2(60, 88, width - 120, body_height)
	var back_width: float = maxf(186, 1.6 * _side)
	var back: Rect2 = Rect2(_body.end.x - back_width, _body.end.y + 52, back_width, _side)
	var extent: Vector2 = Vector2(width, back.end.y + 40)
	# 只在纸面右下角会压住港内入口时左移，保留两边页边与原触控尺寸。
	var bottom: float = room.get_center().y + (extent.y + 26) * k / 2
	if menu.has_area() and bottom + clearance > menu.position.y:
		var right: float = room.get_center().x + width * k / 2
		room.position.x -= maxf(0, right + clearance - menu.position.x)
	sheet.setup(host, extent, title, hints, k, back, room)


func _header(title: String) -> void:
	var old := sheet.get_node_or_null("HdTitle") as Control
	if old != null:
		old.hide()
	var paper := sheet.paper
	var header := Label.new()
	header.text = title
	header.name = "DutyTitle"
	ParchmentSkin.text(
		header, ParchmentSkin.INK, ParchmentSkin.type_px(15 if UiScale.is_compact() else 20), true
	)
	header.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var pad := UiScale.ui_px(14 if UiScale.is_compact() else 26)
	var top := 0 if UiScale.is_compact() else UiScale.ui_px(6)
	header.position = paper.position + Vector2(pad, top)
	header.size = Vector2(paper.size.x - 2 * pad, UiScale.ui_px(21 if UiScale.is_compact() else 36))
	sheet.add_child(header)
	if not UiScale.mobile_layout:
		FleetPanelShell.dress_hints(sheet.hints, sheet.art)
	var back := sheet.back
	var side := (
		ceilf(48 * UiScale.device_factor) if UiScale.mobile_layout else HdNumberInput.touch_side()
	)
	var end := back.get_rect().end
	back.custom_minimum_size = Vector2(side * 2.2, side)
	back.size = back.custom_minimum_size
	back.position = end - back.size
	HdWidgets.dress_action(back, sheet.art, &"ivory", ParchmentSkin.type_px(15))
	HdNumberInput.inset(back, side, false)


func _mobile_area(i: int) -> Rect2:
	var pitch: float = (_body.size.y + 14) / _spec.fields.size()
	var x: float = _body.position.x
	return Rect2(x, _body.position.y + pitch * i, _body.end.x - x, pitch - 14)


## 三行联动采用视口像素排版。标题、总人数和均衡紧邻，轨道独占中间余宽。
func _crew_sheet(hints: Dictionary) -> void:
	_watch_hud()
	sheet.host = host
	sheet.art = HdMenuLayout.art
	sheet.k = 1.0
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var safe := DisplayLayout.control_safe_rect(get_viewport_rect().size)
	var small := UiScale.is_compact()
	var room := HdModalStack.stage(safe)
	sheet.hints = HdKeyHints.new()
	sheet.hints.steady = true
	sheet.hints.follows_input = true
	sheet.hints.min_width = 0
	sheet.add_child(sheet.hints)
	sheet.hints.set_art(sheet.art)
	var back := sheet.word("common.back")
	var keyboard: Array = hints[&"keyboard"]
	var pad_keys: Array = hints[&"controller"]
	if not small:
		sheet.hints.show_hints(
			{
				&"touch": [],
				&"mouse": [["mouse_right", sheet.word("preferences.hint.right_click"), back]],
				&"keyboard": keyboard + [["esc", "Esc", back]],
				&"controller": pad_keys + [["b", "B", back]]
			}
		)
	FleetPanelShell.dress_hints(sheet.hints, sheet.art)
	sheet.hints.fit(safe, UiScale.ui_unit() / 1.5)
	if small:
		sheet.hints.hide()
	elif sheet.hints.visible:
		room = HdModalStack.stage(safe, null, safe.end.y - sheet.hints.position.y)
	var pad := UiScale.popup_pad()
	var gap := UiScale.popup_gap()
	_side = maxf(HdNumberInput.touch_side(), UiScale.target())
	var head := _side + gap
	var cap := UiScale.popup_limit(HdOverlayCard.Role.OVERVIEW, safe.size, room.size)
	var width := cap.x
	var menu := _port_button()
	if menu.has_area():
		width = minf(width, 2 * (menu.position.x - safe.get_center().x - UiScale.ui_px(3)))
	width = minf(width, safe.size.x - 2 * PreferenceGear.slot_width())
	var rows := _spec.fields.size()
	var free := floorf((cap.y - 2 * pad - head) / rows)
	var pitch := clampf(free, _side + gap, _side + UiScale.ui_px(16 if small else 32))
	var extent := Vector2(width, 2 * pad + head + pitch * rows)
	sheet.origin = (room.get_center() - extent / 2).round()
	sheet.paper = Panel.new()
	sheet.paper.name = "Paper"
	sheet.paper.add_theme_stylebox_override(
		&"panel", ParchmentSkin.panel(sheet.art, UiScale.ui_unit() / 1.5)
	)
	sheet.put(sheet.paper, Rect2(Vector2.ZERO, extent))
	_body = Rect2(pad, pad + head, width - 2 * pad, rows * pitch)
	var band := Panel.new()
	band.add_theme_stylebox_override(
		&"panel", HdSurface.new(Color("382418"), ParchmentSkin.GOLD, ceili(UiScale.ui_unit()))
	)
	var inset := floorf((head - UiScale.ui_px(38)) * 0.5)
	sheet.put(band, Rect2(pad, pad + inset, _body.size.x, head - 2 * inset))
	sheet.back = Button.new()
	sheet.back.name = "Close"
	sheet.back.accessibility_name = back
	sheet.back.focus_mode = Control.FOCUS_NONE
	HdWidgets.dress_close(sheet.back, sheet.art, true)
	sheet.back.pressed.connect(host.cancel)
	sheet.put(sheet.back, Rect2(_body.end.x - _side - gap, pad + floorf(gap / 2.0), _side, _side))
	var right := sheet.back.position.x - sheet.origin.x - gap
	if _spec.fields.size() == 3 and _spec.fields[0].has("ratio_set"):
		_balance = Button.new()
		_balance.name = "Balance"
		_balance.text = "均衡"
		HdWidgets.dress_action(_balance, sheet.art, &"ivory", ParchmentSkin.type_px(15))
		HdWidgets.popup_actions([_balance], width, gap)
		var width_button := _balance.custom_minimum_size.x
		right -= width_button
		sheet.put(_balance, Rect2(right, pad + floorf(gap / 2.0), width_button, _side))
		_balance.pressed.connect(_balance_crew)
	var title := _ship_name()
	if _spec.context.has("crew"):
		title += (
			(" · 總水手 %d 人" if UiSkinHd.locale == &"zh_Hant" else " · 总水手 %d 人") % _spec.context.crew
		)
	var label := sheet.line(
		title,
		Rect2(2 * pad, pad, right - 3 * pad, head),
		mini(ParchmentSkin.type_px(20), floori((right - 3 * pad) / 14.0)),
		true,
		HORIZONTAL_ALIGNMENT_LEFT,
		ParchmentSkin.CREAM
	)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.name = "CrewHeading"


func _ship_name() -> String:
	var value: Variant = _spec.context.get("ship_name", _spec.title)
	if value is TextRef:
		var ref: TextRef = value
		return host.label(ref)
	return str(value)


func _crew(i: int, field: Dictionary) -> void:
	var has_slider := field.has("ratio_set")
	var value: TextRef = field["value"]
	var counts := value.args.size() == 2
	var pitch := _body.size.y / _spec.fields.size()
	var gap := UiScale.ui_px(6 if UiScale.is_compact() else 12)
	var area := Rect2(_body.position.x, _body.position.y + pitch * i + 2, _body.size.x, pitch - 2)
	var top := floorf(area.get_center().y - _side / 2)
	var x := area.position.x + gap
	var size_px := ParchmentSkin.type_px(16)
	# 窄屏大字先按三列数字的实际预算封顶，保证滑轨仍有两个触点的行程。
	var space := area.size.x - UiScale.ui_px(24) - 8 * gap - 4 * _side
	size_px = mini(size_px, maxi(ceili(12 * UiScale.device_factor), floori(space / 10.4)))
	var units := maxi(size_px, UiScale.ui_px(15))
	var icon := Rect2(x, top, UiScale.ui_px(24), _side)
	var caption := Rect2(icon.end.x + gap, top, 2.4 * units, _side)
	var minus := Rect2(caption.end.x + gap, top, _side, _side)
	var people := Rect2(area.end.x - gap - 4.2 * units, top, 4.2 * units, _side)
	var amount := Rect2(
		(people.position.x if counts else area.end.x) - gap - 3.8 * units, top, 3.8 * units, _side
	)
	var plus := Rect2(amount.position.x - gap - _side, top, _side, _side)
	var track := Rect2(minus.end.x + gap, top, plus.position.x - minus.end.x - gap * 2, _side)
	_areas.append(area)
	var icons: Array[String] = ["command.sail", "sail.delegate", "personnel.crew"]
	sheet.badge("icon." + icons[i], icon)
	var label: TextRef = field["label"]
	var tag := sheet.line(host.label(label), caption, size_px, true)
	tag.name = "DutyLabel%d" % i
	tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var percent_label: Label = null
	var count_label: Label = null
	if counts:
		percent_label = sheet.line(
			"%s%%" % str(value.args[0]), amount, size_px + 3, true, HORIZONTAL_ALIGNMENT_CENTER
		)
		percent_label.name = "DutyPercent%d" % i
		percent_label.add_theme_stylebox_override(&"normal", ParchmentSkin.well(sheet.art))
		count_label = sheet.line(
			sheet.word("archive.people", [value.args[1]]),
			people,
			size_px + 1,
			true,
			HORIZONTAL_ALIGNMENT_RIGHT
		)
		count_label.name = "DutyCount%d" % i
		count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		percent_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	else:
		sheet.line(host.label(value), amount, size_px - 1, true, HORIZONTAL_ALIGNMENT_CENTER).name = (
			"DutyValue%d" % i
		)
	_crew_percents.append(percent_label)
	_crew_counts.append(count_label)
	_step(i, field, false, minus)
	_step(i, field, true, plus)
	if not has_slider:
		_crew_sliders.append(null)
		return
	var base: int = field["ratio_set"]
	var current: int = field.get("current", 0)
	var stepper: HdStepper = HdStepper.make(sheet.art, sheet.k, 0, 100, current)
	stepper.name = "RatioStepper_%d" % i
	stepper.slider.scrollable = false
	(stepper.get_child(0) as Control).hide()
	# 先改默认的 260 宽热区，再让 VBox 进树定尺寸，避免它把短滑条撑出预留列。
	stepper.slider.custom_minimum_size = track.size * sheet.k
	sheet.put(stepper, track)
	stepper.slider.drag_started.connect(_begin_crew_drag.bind(i))
	stepper.changed.connect(_preview_crew_drag.bind(i))
	stepper.slider.drag_ended.connect(_commit_crew_drag.bind(i, base, current, stepper))
	_crew_sliders.append(stepper)


## 均衡是现有调量动作的快捷组合。先用规则预演，第二步只在同船重问且第一步已经写回时提交。
func _balance_crew() -> void:
	var goal: Array[int] = [34, 33, 33]
	if _crew_ratios == goal or _crew_drag_row >= 0:
		return
	for first: int in 3:
		var result := CrewRules.preview_set_ratio(_crew_ratios, first, goal[first])
		if result == _crew_ratios:
			continue
		for second: int in 3:
			if CrewRules.preview_set_ratio(result, second, goal[second]) == goal:
				_expected = result
				_balance_ship = _spec.title.args
				_balance_next = second if result != goal else -1
				_send(first, CrewAssignFlow.RATIO_SET_BASE[first] + goal[first])
				return


func _finish_balance(spec: InfoPanelSpec, index: int) -> void:
	if visible and host.active and _spec == spec:
		_send(index, CrewAssignFlow.RATIO_SET_BASE[index] + (34 if index == 0 else 33))


func _begin_crew_drag(index: int) -> void:
	_crew_drag_row = index
	_crew_drag_base = _crew_ratios.duplicate()
	_focus(index)


func _preview_crew_drag(amount: int, index: int) -> void:
	if _crew_syncing or _crew_ratios.size() != 3:
		return
	var origin: Array[int] = _crew_drag_base if _crew_drag_row == index else _crew_ratios
	var preview: Array[int] = CrewRules.preview_set_ratio(origin, index, amount)
	_apply_crew_preview(preview)


func _commit_crew_drag(
	_moved: bool, index: int, base: int, original: int, stepper: HdStepper
) -> void:
	_crew_drag_row = -1
	_crew_drag_base.clear()
	if stepper.value != original:
		_send(index, base + stepper.value)
	else:
		_apply_crew_preview(_crew_ratios)


func _apply_crew_preview(ratios: Array[int]) -> void:
	if ratios.size() != 3:
		return
	var crew_total: int = _spec.context.get("crew", 0)
	var counts: Array[int] = CrewRules.split(crew_total, ratios[0], ratios[1])
	_crew_syncing = true
	for j: int in 3:
		if j < _crew_sliders.size() and is_instance_valid(_crew_sliders[j]):
			_crew_sliders[j].set_value(ratios[j])
		if j < _crew_percents.size() and is_instance_valid(_crew_percents[j]):
			_crew_percents[j].text = "%d%%" % ratios[j]
		if j < _crew_counts.size() and is_instance_valid(_crew_counts[j]):
			_crew_counts[j].text = sheet.word("archive.people", [counts[j]])
	_crew_syncing = false


func _rations(i: int, field: Dictionary) -> void:
	var y: int = 114 + i * 220
	var base: int = field.get("set", -1)
	var current: int = field.get("current", 0)
	var presets: Array = field.get("presets", [])
	var area: Rect2 = Rect2(54, y - 9, 1114, 198)
	var icon: Rect2 = Rect2(108, y + 14, 94, 94)
	var caption_box: Rect2 = Rect2(228, y + 12, 147, 94)
	var amount_box: Rect2 = Rect2(378, y + 12, 155, 94)
	var track: Rect2 = Rect2(529, 46, 578, 50)
	var preset_box: Rect2 = Rect2(596, y + 111, 181, 64)
	var minus: Rect2 = Rect2(989, y + 111, 75, 64)
	var plus: Rect2 = Rect2(1081, y + 111, 75, 64)
	if UiScale.mobile_layout:
		area = _mobile_area(i)
		var center: float = area.get_center().y
		var top: float = center - _side / 2
		var phone: bool = UiScale.is_compact()
		icon = Rect2(area.position.x + 52, center - 40, 80, 80)
		caption_box = Rect2(icon.end.x + 14, top, 112 if phone else 84, _side)
		minus = Rect2(caption_box.end.x + 16, top, _side, _side)
		amount_box = Rect2(minus.end.x, top, 162 if phone else 136, _side)
		plus = Rect2(amount_box.end.x, top, _side, _side)
		var preset_width: float = maxf(_side, 156 if phone else 132)
		var first: float = area.end.x - 36 - (preset_width + 13) * presets.size() + 13
		preset_box = Rect2(first, top, preset_width, _side)
		# 滑条挂在可闪烁行下，转为行内坐标。
		track = Rect2(plus.end.x + 26, top, first - plus.end.x - 52, _side)
		track.position -= area.position
	_areas.append(area)
	var row: Control = Control.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.put(row, area)
	if _again and i == _row:
		HdRationRow.flash(row, sheet.k)
	var stamp: TextureRect = sheet.badge(
		"notice.seal.water" if base == RationFlow.SET_WATER else "notice.seal.food", icon
	)
	stamp.name = "RowIcon%d" % i
	var caption: TextRef = field["label"]
	sheet.line(host.label(caption), caption_box, 42 if UiScale.is_compact() else 37, true)
	if not field.has("set"):
		var value: TextRef = field["value"]
		if not UiScale.mobile_layout:
			minus = Rect2(520, y + 24, 66, 66)
			amount_box = Rect2(596, y + 24, 216, 66)
			plus = Rect2(822, y + 24, 66, 66)
		var amount := sheet.line(
			host.label(value), amount_box, 36, true, HORIZONTAL_ALIGNMENT_CENTER
		)
		amount.add_theme_stylebox_override(&"normal", ParchmentSkin.well(sheet.art))
		_step(i, field, false, minus)
		_step(i, field, true, plus)
		return
	var percent: Label = sheet.line(
		"%d%%" % current,
		amount_box,
		45 if UiScale.is_compact() else 41,
		true,
		HORIZONTAL_ALIGNMENT_CENTER if UiScale.mobile_layout else HORIZONTAL_ALIGNMENT_RIGHT
	)
	percent.add_theme_stylebox_override(&"normal", ParchmentSkin.well(sheet.art))
	var stepper: HdStepper = HdStepper.make(sheet.art, sheet.k, 0, 100, current)
	stepper.name = "Stepper_%d" % base
	# 只用 A0 滑条，数值在刻度左面，微调和预设在下面。
	(stepper.get_child(0) as Control).hide()
	if UiScale.mobile_layout:
		stepper.slider.custom_minimum_size = track.size * sheet.k
	row.add_child(stepper)
	stepper.position = track.position * sheet.k
	stepper.size = track.size * sheet.k
	stepper.changed.connect(func(amount: int) -> void: percent.text = "%d%%" % amount)
	stepper.slider.drag_ended.connect(func(_moved: bool) -> void: _send(i, base + stepper.value))
	for n: int in presets.size():
		var value: int = presets[n]
		var key: String = HdRationRow.NAMES.get(value, "")
		var text: String = sheet.word(key) if not key.is_empty() else "%d%%" % value
		var rect: Rect2 = preset_box
		rect.position.x += n * (preset_box.size.x + 13)
		var preset: Button = sheet.button(text, rect, value == current)
		HdWidgets.dress_action(
			preset, sheet.art, &"wood" if value == current else &"ivory", ParchmentSkin.type_px(15)
		)
		HdNumberInput.inset(preset, preset.size.y, false)
		preset.name = "preset_%d" % (base + value)
		preset.pressed.connect(_send.bind(i, base + value))
	_step(i, field, false, minus)
	_step(i, field, true, plus)


func _step(i: int, field: Dictionary, positive: bool, rect: Rect2) -> void:
	var key: String = "plus" if positive else "minus"
	var value: int = field[key]
	var button: Button = sheet.button("+" if positive else "−", rect)
	var side := _side if _spec.id == CREW else HdNumberInput.touch_side()
	var center := button.position + rect.size * sheet.k * 0.5
	HdNumberInput.square(button, sheet.art, side)
	button.custom_minimum_size = Vector2.ONE * side
	button.size = Vector2.ONE * side
	button.position = center - button.size * 0.5
	button.name = "%s_%d" % [key, value]
	for option: MenuOption in _spec.options:
		if option.value == value:
			button.tooltip_text = host.label(option.label)
			break
	button.pressed.connect(_send.bind(i, value))
	HdHoldRepeat.watch(button, _send.bind(i, value))


func _send(index: int, value: int) -> void:
	if not visible or not host.active:
		return
	_row = index
	_again = true
	host.submit(Choice.answer(value))


func _focus(index: int) -> void:
	_row = wrapi(index, 0, _areas.size())
	sheet.put(_selected, _areas[_row])


func _input(event: InputEvent) -> void:
	if (
		not visible
		or _crew_drag_row >= 0
		or not event is InputEventMouseMotion
		or not is_instance_valid(sheet)
	):
		return
	var point: Vector2 = (get_local_mouse_position() - sheet.origin) / sheet.k
	for i: int in _areas.size():
		if _areas[i].has_point(point):
			_focus(i)


func handle_input(event: InputEvent) -> bool:
	if _spec.id == CREW and is_instance_valid(_balance):
		if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
			if _balance.has_focus():
				_balance_crew()
			else:
				host.cancel()
			return true
		if GameInputActions.pressed(event, &"app_up") and _row == 0 and not _balance.has_focus():
			_balance.grab_focus()
			return true
		if (
			_balance.has_focus()
			and (
				GameInputActions.pressed(event, &"app_up")
				or GameInputActions.pressed(event, &"app_down")
			)
		):
			_balance.release_focus()
			_focus(0 if GameInputActions.pressed(event, &"app_down") else 2)
			return true
	if HdEditableNumber.digit_char(event) == "0":
		return true
	for key: StringName in [&"app_up", &"app_down", &"app_left", &"app_right"]:
		if not GameInputActions.pressed(event, key, true):
			continue
		if key in [&"app_up", &"app_down"]:
			_focus(_row + (-1 if key == &"app_up" else 1))
		else:
			var value: int = _spec.fields[_row]["minus" if key == &"app_left" else "plus"]
			_send(_row, value)
		return true
	return false
