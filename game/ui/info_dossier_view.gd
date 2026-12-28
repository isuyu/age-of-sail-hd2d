# 羊皮纸档案（用户 2026-11-05 定版式 B，效果图 local/menu-audit/info/b_*）：接管人物、舰船、
# 势力状况。舰队、积载、主公与海战只读页由 HdDossierPages 排版，作答仍经 GameUi 交回规则层。
# 坐标按 1920×1080 效果图。
class_name InfoDossierView
extends UiScreen

const SystemPage = preload("res://game/ui/system_page.gd")

const PEOPLE: StringName = &"fleet.information.people"
const PERSON: StringName = &"fleet.information.person"
const SHIP: StringName = &"fleet.information.ship"
const LORD: StringName = &"fleet.information.lord"
const POWER: StringName = &"palace.power"
const PORTS: StringName = &"palace.power.ports"
const SKILL_LABEL: StringName = &"dos-zh:MESSAGE.DAT:byte:0000669F"
const ROW_SIZE: int = 30
const TITLE_SIZE: int = 44
const EMPTY: Color = Color8(150, 50, 36)
## RC-139：原版文字色号在羊皮纸上的换法。原版颜色 2（主公情报里关系低于 100 的国家）在深色底上是红字，
## 羊皮纸上换成看得清的红褐色，整行（标签、点线、数值）一起染；表外色号照常墨色。
const INKS: Dictionary[int, Color] = {2: EMPTY}
const ROW_KEYS: Dictionary[StringName, int] = {&"app_up": -1, &"app_down": 1}
## 港口多时键盘、手柄翻表格，一次三行。
const SCROLL_KEYS: Dictionary[StringName, int] = {
	&"app_left": -3, &"app_right": 3, &"app_page_up": -3, &"app_page_down": 3
}

## 势力板独立居中，其余设施信息卡仍按原有约定保留根菜单快照。
var keeps_ghost: bool = false

var _sheet: Control
var _portrait: Rect2
var _body_width: float
var _menu: MenuSpec
var _art: ArtResolver
var _k: float = 1.0
var _power_detail := false
var _ports: VBoxContainer
var _region_scroll: ScrollContainer
var _board: Control
var _veil: ColorRect
var _choice_veil: ColorRect
var _from_information: bool = false
var _skip_people_once: bool = false
var _pending_people: MenuSpec
var _table: ScrollContainer
var _page: int = 0
var _region: int = 0
var _regions: Array[Button] = []
var _dialogue_alpha: float = -1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiScale.listen(_rebuild)
	if host != null:
		host.menu_requested.connect(
			func(menu: MenuSpec) -> void:
				keeps_ghost = not menu is PowerBoardSpec and HdNumberGhost.beside_menu(menu)
				# menu_requested 先于 _begin，此时仍能辨认上一级，独立打开名单时不代选。
				_from_information = host.menu_id == &"fleet.information"
				_pending_people = null
				if menu.id not in [PERSON, PEOPLE]:
					_skip_people_once = false
		)
	hide()


## InfoMenuFlow._child 关闭卡片后会重建一次名单。仅在直接入卡的这次往返代答。
func _single_person(menu: MenuSpec) -> bool:
	var returning: bool = _skip_people_once
	_skip_people_once = false
	if not returning and not _from_information:
		return false
	var single: MenuOption
	for option: MenuOption in menu.options:
		if option.enabled:
			if single != null:
				return false
			single = option
	if single == null or not menu.cancellable:
		return false
	# 等 GameUi.choose 挂上 answered 再应答，避免同步丢信号或误答后来的菜单。
	_pending_people = menu
	_answer_people.call_deferred(menu, single.value, returning)
	return true


func _answer_people(menu: MenuSpec, value: int, returning: bool) -> void:
	if _pending_people != menu or not host.active or host.menu_id != PEOPLE:
		return
	_pending_people = null
	_skip_people_once = not returning
	host.submit(Choice.cancel() if returning else Choice.answer(value))


## 港内仍有命令列锚点，名单重排后要按暗幕内的安全区重新居中。
func _center_people() -> void:
	if not is_instance_valid(_choice_veil) or not _choice_veil.is_visible_in_tree():
		return
	var panel: Control = _choice_veil.get_parent().get_node_or_null(^"ChoicePanel")
	if panel == null:
		return
	var safe: Rect2 = DisplayLayout.control_safe_rect(get_viewport_rect().size)
	var center: Vector2 = (safe.get_center() - panel.size * 0.5).round()
	var choice := _choice_veil.get_parent() as HdChoiceView
	if choice._hints.visible:
		center.y = panel.global_position.y
	if not panel.global_position.is_equal_approx(center):
		panel.global_position = center
	if not panel.item_rect_changed.is_connected(_center_people):
		panel.item_rect_changed.connect(_center_people, CONNECT_DEFERRED)


## 多人选人页由后面的 HdChoiceView 接管。暗幕随实际宿主显隐。
func _backdrop(parent: Control) -> ColorRect:
	var veil := ColorRect.new()
	veil.name = "DossierVeil"
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	veil.color = Color("160f0beb")
	parent.add_child(veil)
	parent.move_child(veil, 0)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return veil


func present(menu: MenuSpec) -> bool:
	if host != null:
		if menu.id == PEOPLE and _single_person(menu):
			return true
		var people: bool = UiScale.mobile_layout and menu.id == PEOPLE
		if people:
			_center_people.call_deferred()
		if people and not is_instance_valid(_choice_veil):
			_choice_veil = _backdrop(A3Screens.of(host).choice)
		if is_instance_valid(_choice_veil):
			_choice_veil.visible = people
	if HdMenuLayout.art == null:
		return false
	if menu.id == PORTS and _menu is PowerBoardSpec:
		# 这一地域的港口已列在窗里，规则层的逐页只读表不用再画一遍。
		show()
		_answer_page.call_deferred()
		return true
	if not (
		menu.id in [PERSON, SHIP] and menu is InfoPanelSpec
		or menu is PowerBoardSpec
		or HdDossierPages.accepts(menu)
	):
		return false
	_page = 0
	_power_detail = false
	if menu is PowerBoardSpec:
		_region = 0
	_menu = menu
	_art = HdMenuLayout.art
	show()
	_rebuild()
	return true


## A3 ⑥ 王-05（主导 11-16）：看势力板时藏起设施对白框（同签文卡），板下不重复占屏。
func covers_dialogue() -> bool:
	return _menu is PowerBoardSpec


## 当前是势力板（提示条按定稿帧 03 写“换地域／翻页／收起”）。
func showing_power() -> bool:
	return visible and _menu is PowerBoardSpec


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and is_instance_valid(_veil) and is_inside_tree():
		var area: Rect2 = get_global_transform().affine_inverse() * get_viewport_rect()
		_veil.offset_left = area.position.x
		_veil.offset_top = area.position.y
		_veil.offset_right = area.end.x - size.x
		_veil.offset_bottom = area.end.y - size.y
	if what != NOTIFICATION_VISIBILITY_CHANGED or host == null:
		return
	var view: FacilityView = host.facility_view
	if not is_instance_valid(view) or not is_instance_valid(view.dialogue):
		return
	if is_visible_in_tree() and covers_dialogue():
		if _dialogue_alpha < 0.0:
			_dialogue_alpha = view.dialogue.modulate.a
		view.dialogue.modulate.a = 0.0
	elif not is_visible_in_tree() and _dialogue_alpha >= 0.0:
		view.dialogue.modulate.a = _dialogue_alpha
		_dialogue_alpha = -1.0


func owns_hints() -> bool:
	return showing_power() or (visible and (_board is HdDossierPages or _menu is InfoPanelSpec))


func turn_page(delta: int) -> void:
	var pages: HdDossierPages = _board as HdDossierPages
	if not visible or pages == null:
		return
	var target: int = clampi(_page + delta, 0, pages.page_count - 1)
	if target != _page:
		_page = target
		_rebuild()


func _turn_input(event: InputEvent) -> bool:
	if _menu is InfoPanelSpec and (_menu as InfoPanelSpec).can_switch:
		for action: StringName in ROW_KEYS:
			if GameInputActions.pressed(event, action, true):
				host.submit(
					Choice.answer(
						InfoPanelSpec.PREVIOUS if ROW_KEYS[action] < 0 else InfoPanelSpec.NEXT
					)
				)
				return true
	if _menu is InfoPanelSpec and is_instance_valid(_table):
		for key: StringName in SCROLL_KEYS:
			if GameInputActions.pressed(event, key, true):
				_table.scroll_vertical += signi(SCROLL_KEYS[key]) * roundi(_table.size.y * 0.8)
				return true
	if _board is HdDossierPages:
		for key: StringName in SCROLL_KEYS:
			if GameInputActions.pressed(event, key, true):
				turn_page(signi(SCROLL_KEYS[key]))
				return true
		var mouse: InputEventMouseButton = event as InputEventMouseButton
		if (
			mouse != null
			and mouse.pressed
			and mouse.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]
		):
			turn_page(-1 if mouse.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
			return true
	return false


func handle_input(event: InputEvent) -> bool:
	if _turn_input(event):
		return true
	if not _menu is PowerBoardSpec:
		if GameInputActions.pressed(event, &"app_confirm"):
			_back()
			return true
		return false
	return _power_input(event)


func _power_input(event: InputEvent) -> bool:
	var stack := _board as HdModalStack
	if stack.handle_input(event):
		return true
	for action: StringName in ROW_KEYS:
		if not _regions.is_empty() and GameInputActions.pressed(event, action, true):
			if _power_detail:
				_table.scroll_vertical += ROW_KEYS[action] * _port_height()
			else:
				_pick(wrapi(_region + ROW_KEYS[action], 0, _regions.size()))
				_regions[_region].grab_focus()
			return true
	for action: StringName in SCROLL_KEYS:
		if _table != null and GameInputActions.pressed(event, action, true):
			_table.scroll_vertical += (SCROLL_KEYS[action] * _port_height())
			return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		if UiScale.is_compact() and not _power_detail:
			_choose(_region)
		return true
	return false


func _answer_page() -> void:
	host.submit(Choice.cancel())
	show()


func _back() -> void:
	if visible and host.active:
		_region = 0
		_menu = null
		host.cancel()


func _rebuild() -> void:
	# RC-452（用户 12-05）：放不下就整屏等比缩小到放得下；先撤销上次缩放，排完（各出口）再按需缩。
	PanelFit.reset(self)
	if not visible or _menu == null:
		return
	if is_instance_valid(_board):
		remove_child(_board)
		_board.queue_free()
	if _menu is PowerBoardSpec:
		if _veil != null:
			_veil.hide()
		_regions.clear()
		_table = null
		_build_power(_menu as PowerBoardSpec)
		return
	var dim := UiScale.mobile_layout or _menu.id in [PERSON, SHIP]
	if dim and _veil == null:
		_veil = _backdrop(self)
		# 高倍率时仅卡片跟随 PanelFit，暗幕始终覆盖整个视口。
		set_notify_transform(true)
	if _veil != null:
		_veil.visible = dim
	if HdDossierPages.accepts(_menu) and not HdDossierPages.needs_person_card(_menu):
		var pages: HdDossierPages = HdDossierPages.new()
		_board = pages
		add_child(_board)
		pages.build(self, _menu, _page)
		if UiScale.mobile_layout:
			_fit_page_buttons(pages)
		return
	_sheet = null
	_board = Control.new()
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_board)
	_regions.clear()
	_region_scroll = null
	_table = null
	_build_card(_menu as InfoPanelSpec)


func _fit_page_buttons(pages: HdDossierPages) -> void:
	var safe: Rect2 = DisplayLayout.control_safe_rect(get_viewport_rect().size)
	var side := maxf(UiScale.target(), ceilf(48 * UiScale.device_factor))
	var bottom: float = pages.paper.position.y + pages.paper.size.y
	var extra: float = minf(maxf(0, side - 88 * pages.k), maxf(0, safe.end.y - bottom))
	pages.paper.size.y += extra
	for child: Node in pages.get_children():
		var button: Button = child as Button
		if button == null:
			continue
		var old: Vector2 = button.size
		button.size = old.max(Vector2.ONE * side)
		if button.text == "◀":
			button.position.x -= button.size.x - old.x
		button.position.y = bottom + extra - button.size.y - 18 * pages.k


func _build_card(spec: InfoPanelSpec) -> void:
	var safe: Rect2 = DisplayLayout.control_safe_rect(get_viewport_rect().size)
	_k = UiScale.ui_unit() / 2
	var compact := UiScale.is_compact()
	var pad := UiScale.ui_px(14 if compact else 22)
	var w := minf(safe.size.x * 0.86, UiScale.ui_px(860))
	var h := minf(safe.size.y * (0.74 if compact else 0.84), UiScale.ui_px(382))
	_board.size = Vector2(w, h).round()
	_board.position = (safe.get_center() - _board.size / 2).round()
	if compact:
		var top := (
			safe.position.y
			+ ceilf(maxf(PreferenceGear.bottom(), GameHud.TOP_BAR.end.y * UiScale.factor / 1.5))
			+ 1
		)
		_board.position.y = maxf(_board.position.y, top)
		_board.size.y = minf(
			_board.size.y, safe.end.y - ceilf(safe.size.y * 0.1) - _board.position.y
		)
	_panel(Rect2(Vector2.ZERO, _board.size / _k))
	var inner := Rect2(Vector2.ZERO, _board.size).grow(-pad)
	var side := maxf(UiScale.target(), ceilf(48 * UiScale.ui_unit()))
	var picture_w := floorf(minf(inner.size.x * 0.30, inner.size.y * 0.88))
	_portrait = Rect2(inner.position, Vector2(picture_w, inner.size.y))
	var x := _portrait.end.x + pad
	var title := _label(host.label(spec.title), Rect2(), ParchmentSkin.INK, TITLE_SIZE, true)
	title.position = Vector2(x, pad)
	title.size = Vector2(inner.end.x - x - side, side)
	_back_button(Rect2(inner.end.x - side, pad, side, side))
	var y := pad + side + UiScale.ui_px(4)
	_rule(Rect2(x / _k, y / _k, (inner.end.x - x) / _k, 1))
	_table = ScrollContainer.new()
	_table.name = "Attributes"
	_table.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_table.position = Vector2(x, y + UiScale.ui_px(8))
	_table.size = inner.end - _table.position
	_board.add_child(_table)
	var bar := _table.get_v_scroll_bar()
	FrameScrollController.dress_bar(bar, _art)
	_sheet = Control.new()
	_sheet.mouse_filter = Control.MOUSE_FILTER_PASS
	_table.add_child(_sheet)
	_body_width = (_table.size.x - bar.custom_minimum_size.x - UiScale.ui_px(8)) / _k
	_sheet.custom_minimum_size.x = _body_width * _k
	var fields: Dictionary[StringName, Array] = {}
	for field: Dictionary in spec.fields:
		var key: StringName = field.get("key", &"")
		if not fields.has(key):
			fields[key] = []
		fields[key].append(field)
	if spec.id == SHIP:
		_ship(spec, fields)
	else:
		_person(spec, fields)
	var switch_key := "goal.switch_ship" if spec.id == SHIP else "goal.switch_person"
	var sets: Dictionary = HdKeyHints.detail_sets(host, switch_key if spec.can_switch else "")
	sets[&"touch"] = []  # 纸内已有返回钮，触屏不再从鼠标提示推导第二个。
	var hints: HdKeyHints = HdKeyHints.new()
	hints.follows_input = true
	hints.steady = true
	hints.min_width = 0
	hints.set_art(_art)
	hints.show_hints(sets)
	HdWidgets.dress_key_strip(hints, _art)
	_board.add_child(hints)
	safe.position -= _board.position
	hints.fit(safe, minf(_k, safe.size.y / 1080))


func _person(spec: InfoPanelSpec, fields: Dictionary[StringName, Array]) -> void:
	var nation: int = PortraitIds.nation(spec.person, Callable())
	_picture(_resolved(PortraitIds.person(spec.person, nation)), _portrait, true)
	var facts: Array[String] = []
	for key: StringName in [&"age", &"nation", &"post"]:
		facts.append_array(_values(fields, key))
	for field: Dictionary in _of(fields, &"rank"):
		# 没有爵位时原版写“没有”，头部单写这两个字看不出是什么，不写。
		if field.get("titled", false):
			facts.append(_plain(field))
	var lines: Array[String] = [" · ".join(facts)]
	lines.append_array(_texts(fields, &"ship"))
	var skills: Array[String] = []
	for field: Dictionary in _of(fields, &"skill"):
		if field.get("active", true):
			skills.append(_plain(field))
	if not skills.is_empty():
		lines.append(host.label(TextRef.of(SKILL_LABEL)) + "  " + " · ".join(skills))
	var top := _heading(lines)
	var abilities: Array[Dictionary] = []
	for key: StringName in InformationProjection.ABILITIES:
		abilities.append_array(_of(fields, key))
	var career: Array[Dictionary] = []
	for key: StringName in [&"nav_level", &"nav_exp", &"battle_level", &"battle_exp", &"wage"]:
		career.append_array(_of(fields, key))
	_columns(abilities, career, top)


func _ship(spec: InfoPanelSpec, fields: Dictionary[StringName, Array]) -> void:
	_picture(_resolved(spec.picture), _portrait, false)
	var lines: Array[String] = _texts(fields, &"type")
	lines.append_array(_texts(fields, &"captain"))
	var motion: Array[String] = _texts(fields, &"speed")
	motion.append_array(_texts(fields, &"load_percent"))
	lines.append(" · ".join(motion))
	var top := _heading(lines)
	var left: Array[Dictionary] = []
	for index: int in InformationText.SHIP_LABELS.size():
		left.append_array(_of(fields, StringName("stat_%d" % index)))
	left.append_array(_of(fields, &"minimum_crew"))
	var right: Array[Dictionary] = []
	for key: StringName in [&"supply", &"crew_roles", &"cannon_type", &"cannons", &"figurehead"]:
		right.append_array(_of(fields, key))
	_columns(left, right, top)


func _heading(lines: Array[String]) -> float:
	var y := 0.0
	for line: String in lines:
		if line.is_empty():
			continue
		var label := Label.new()
		label.text = line
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ParchmentSkin.text(label, ParchmentSkin.NOTE, ParchmentSkin.type_px(14))
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_sheet.add_child(label)
		label.position.y = y * _k
		label.size.x = _sheet.custom_minimum_size.x
		label.size.y = label.get_minimum_size().y
		y += label.size.y / _k + 6
	return y + 10


func _columns(left: Array[Dictionary], right: Array[Dictionary], top: float) -> void:
	var pixels := ParchmentSkin.type_px(ROW_SIZE / 2.0)
	var pitch := maxf(46, UiSkinHd.font(true).get_height(pixels) / _k + 4)
	var mid := _body_width / 2
	var n := maxi(left.size(), right.size())
	# 两栏等宽，按最宽一行的常规标签、点线留白和粗体数值决定是否合栏。
	var single := mid < 440 * UiScale.user_factor
	if _menu.id != SHIP:
		# 首屏按整行分配余高，避免滚区下沿露出下一行字头。
		var room := _table.size.y / _k - top
		var rows := floorf(room / pitch)
		if rows > 0 and rows < n:
			pitch = room / rows
		single = false
		for field: Dictionary in left + right:
			var parts := _split(field)
			var width := UiSkinHd.font().get_string_size(parts[0], 0, -1, pixels).x
			var value := UiSkinHd.font(true).get_string_size(parts[1], 0, -1, pixels).x
			if width + 28 * _k + ceilf(value) + 1 > (mid - 18) * _k:
				single = true
				break
	if single:
		_rows(left + right, Vector2(0, _body_width), top, pitch)
		n = left.size() + right.size()
	else:
		_rows(left, Vector2(0, mid - 18), top, pitch)
		_rows(right, Vector2(mid + 18, _body_width), top, pitch)
	_sheet.custom_minimum_size.y = ceilf((top + n * pitch) * _k)


func _build_power(spec: PowerBoardSpec) -> void:
	var stack := HdModalStack.new()
	stack.facility = host.facility_view
	_board = stack
	add_child(stack)
	stack.rejected.connect(func() -> void: host.ui_sound.emit(&"reject"))
	var card := HdOverlayCard.new(
		_art,
		host.label(spec.title),
		host.label(TextRef.ui("common.back")),
		HdOverlayCard.Role.OVERVIEW,
		spec.cancellable
	)
	card.name = "PowerBoard"
	card.slim = true
	card.long_list = true
	card.preferred_units = (
		(590 if UiScale.user_factor > 1 else 490) if UiScale.is_compact() else 760
	)
	card.subtitle.text = host.label(TextRef.ui("palace.power.total", [_port_total(spec)]))
	var list := card.content_root
	_region_scroll = card.scroll
	_region = clampi(_region, 0, maxi(0, spec.options.size() - 1))
	if not UiScale.is_compact():
		var columns := HBoxContainer.new()
		columns.add_theme_constant_override(&"separation", UiScale.ui_px(14))
		card.content_root.add_child(columns)
		# 双栏共用一张纸，超长地域与港口各自滚动，表头、月收益不随表滚。
		card.scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var safe := DisplayLayout.control_safe_rect(get_viewport_rect().size)
		var height := minf(UiScale.ui_px(370), safe.size.y * 0.72 - UiScale.ui_px(106))
		var gap := UiScale.ui_px(3)
		var pitch := maxf(UiScale.target(), UiScale.ui_px(44)) + gap
		var count := maxi(1, floori((height + gap) / pitch))
		columns.custom_minimum_size.y = count * pitch - gap
		_region_scroll = _power_scroll(columns)
		_region_scroll.custom_minimum_size.x = UiScale.ui_px(218)
		_region_scroll.size_flags_horizontal = SIZE_FILL
		list = _power_list(_region_scroll)
		_ports = VBoxContainer.new()
		_ports.size_flags_horizontal = SIZE_EXPAND_FILL
		columns.add_child(_ports)
	list.add_theme_constant_override(&"separation", UiScale.ui_px(3))
	for index: int in spec.options.size():
		var button := Button.new()
		button.name = "Region%d" % index
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.mouse_filter = MOUSE_FILTER_PASS
		button.custom_minimum_size.y = maxf(UiScale.target(), UiScale.ui_px(44))
		button.pressed.connect(_choose.bind(index))
		list.add_child(button)
		_regions.append(button)
		var row := HBoxContainer.new()
		row.mouse_filter = MOUSE_FILTER_IGNORE
		row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		row.offset_left = UiScale.ui_px(12)
		row.offset_right = -UiScale.ui_px(12)
		row.add_theme_constant_override(&"separation", UiScale.ui_px(10))
		button.add_child(row)
		var region := _power_label(row, host.label(spec.options[index].label), true)
		region.size_flags_horizontal = SIZE_EXPAND_FILL
		TextFit.fit_line(region, ParchmentSkin.type_px(16))
		var count := _power_label(row, _count_text(spec, index))
		count.custom_minimum_size.x = UiScale.ui_px(54)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.name = "RegionCount%d" % index
		if UiScale.is_compact():
			var status := _income(spec, index, row)
			status.size_flags_horizontal = SIZE_EXPAND_FILL
			status.size_flags_stretch_ratio = 2.3
			status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			var px := ParchmentSkin.type_px(15)
			var floor_px := maxi(16, ceili(12 * UiScale.device_factor))
			TextFit.apply(status, TextFit.Mode.SHRINK, minf(1, (floor_px + 0.01) / px), px)
	if not _regions.is_empty():
		_pick(_region)
		card.initial_focus = _regions[_region]
	stack.push(card, host.cancel)
	if not UiScale.mobile_layout:
		var hints := HdKeyHints.new()
		hints.steady = true
		hints.follows_input = true
		hints.drawn_caps = true
		hints.min_width = 0
		stack.add_child(hints)
		hints.set_art(_art)
		hints.show_hints(FacilityChrome.hints(host))
		hints.resized.connect(_place_hints.bind(hints), CONNECT_DEFERRED)
		_place_hints(hints)
	if _power_detail and UiScale.is_compact():
		_choose(_region)
	else:
		_power_detail = false


func _place_hints(hints: HdKeyHints) -> void:
	if not showing_power() or not is_instance_valid(hints) or hints.get_parent() != _board:
		return
	var stack := _board as HdModalStack
	var safe := DisplayLayout.control_safe_rect(get_viewport_rect().size)
	var k := UiScale.factor / 1.5
	hints.fit(safe, k)
	FleetPanelShell.dress_hints(hints, _art)
	hints.get_theme_stylebox(&"panel").set_content_margin_all(UiScale.ui_px(8))
	hints.fit(safe, k)
	stack.bottom_reserved = safe.end.y - hints.position.y + UiScale.ui_px(8)
	stack.layout()


func _power_scroll(parent: Control) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = UiScale.ui_px(6)
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	parent.add_child(scroll)
	FrameScrollController.dress_bar(scroll.get_v_scroll_bar(), _art)
	return scroll


func _power_list(scroll: ScrollContainer) -> VBoxContainer:
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = SIZE_EXPAND_FILL
	margin.add_theme_constant_override(&"margin_right", UiScale.ui_px(ParchmentSkin.GUTTER))
	scroll.add_child(margin)
	var list := VBoxContainer.new()
	list.add_theme_constant_override(&"separation", 0)
	margin.add_child(list)
	return list


func _power_label(parent: Control, text: String, bold := false) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ParchmentSkin.text(
		label,
		ParchmentSkin.INK if bold else ParchmentSkin.NOTE,
		ParchmentSkin.type_px(16 if bold else 15),
		bold
	)
	parent.add_child(label)
	return label


func _count_text(spec: PowerBoardSpec, index: int) -> String:
	return host.label(TextRef.ui("palace.power.count", [_region_count(spec, index)]))


func _choose(region: int) -> void:
	if not visible or not host.active or _regions.is_empty():
		return
	_pick(region)
	if not UiScale.is_compact():
		return
	var spec := _menu as PowerBoardSpec
	var title := "%s · %s" % [host.label(spec.options[region].label), _count_text(spec, region)]
	var card := HdOverlayCard.new(_art, title, host.label(TextRef.ui("common.back")))
	card.name = "PowerDetail"
	card.slim = true
	card.preferred_units = 520
	card.content_root.add_theme_constant_override(&"separation", 0)
	_power_detail = true
	_table = card.scroll
	_port_rows(spec, card.content_root)
	card.grid_row_height = _port_height()
	card.initial_focus = card.content_root.get_child(0) as Control
	card.initial_focus.focus_mode = FOCUS_ALL
	_income(spec, region, card.footer_bar)
	var stack := _board as HdModalStack
	stack.push(card, _close_ports)


func _close_ports() -> void:
	_power_detail = false
	_table = null
	(_board as HdModalStack).pop()


func _pick(region: int) -> void:
	_region = region
	var spec := _menu as PowerBoardSpec
	for index: int in _regions.size():
		HdWidgets.dress_row(_regions[index], _art, index == region)
	_region_scroll.ensure_control_visible.call_deferred(_regions[region])
	if UiScale.is_compact():
		return
	for child: Node in _ports.get_children():
		_ports.remove_child(child)
		child.queue_free()
	_table = _power_scroll(_ports)
	_port_rows(spec, _power_list(_table))
	var income := _income(spec, region, _ports)
	income.name = "PowerIncome"
	var available := (_ports.get_parent() as Control).custom_minimum_size.y
	available -= income.get_combined_minimum_size().y + _ports.get_theme_constant(&"separation")
	var pitch := _port_height()
	_table.size_flags_vertical = SIZE_SHRINK_BEGIN
	_table.custom_minimum_size.y = maxi(1, floori(available / pitch)) * pitch


func _port_height() -> int:
	var line := ceili(UiSkinHd.font(true).get_height(ParchmentSkin.type_px(16)))
	return maxi(line, UiScale.ui_px(39 if UiScale.is_compact() else 35))


func _port_rows(spec: PowerBoardSpec, parent: VBoxContainer) -> void:
	var header := host.label(spec.header).replace("　", " ").split(" ", false)
	_port_line(parent, header, true)
	if _region >= spec.regions.size():
		return
	for cells: Array in spec.regions[_region]:
		_port_line(
			parent, [_port_name(cells[0]), "%d%%" % cells[1], str(cells[2]), str(cells[3])], false
		)


func _port_line(parent: Control, cells: PackedStringArray, heading: bool) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", UiScale.ui_px(8))
	row.custom_minimum_size.y = _port_height()
	parent.add_child(row)
	for i: int in 4:
		var label := _power_label(row, cells[i] if i < cells.size() else "", heading)
		label.size_flags_horizontal = SIZE_EXPAND_FILL
		label.size_flags_stretch_ratio = (1.5 if UiScale.is_compact() else 2.2) if i == 0 else 1.0
		label.horizontal_alignment = (
			HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		)
		TextFit.fit_line(label, ParchmentSkin.type_px(16))
	if heading:
		row.draw.connect(
			func() -> void:
				var left := Vector2(0, row.size.y - 1)
				row.draw_line(
					left, left + Vector2(row.size.x, 0), ParchmentSkin.COPPER, UiScale.ui_px(1)
				)
		)


func _income(spec: PowerBoardSpec, region: int, parent: Control) -> Label:
	var value: int = (
		spec.incomes[region] if region < spec.incomes.size() else PowerBoardSpec.NO_PORTS
	)
	var ref := DisplayFormat.purse(value)
	if value == PowerBoardSpec.NO_PORTS:
		ref = TextRef.ui("palace.power.none")
	elif value < 0:
		ref = TextRef.ui("palace.power.broken")
	var text := host.label(ref)
	if value >= 0:
		text = ("月貿易收益　" if UiSkinHd.locale == &"zh_Hant" else "月贸易收益　") + text
	var label := _power_label(parent, text, value >= 0)
	if value < 0 and value != PowerBoardSpec.NO_PORTS:
		label.add_theme_color_override(&"font_color", EMPTY)
		label.size_flags_vertical = SIZE_SHRINK_CENTER
		var status := HdSurface.new(Color(EMPTY, 0.08), Color(EMPTY, 0.45))
		status.content_margin_left = UiScale.ui_px(6)
		status.content_margin_right = UiScale.ui_px(6)
		label.add_theme_stylebox_override(&"normal", status)
	return label


func _region_count(spec: PowerBoardSpec, region: int) -> int:
	return spec.regions[region].size() if region < spec.regions.size() else 0


## 本国港总数：规则层 883 句的参数（原版普通港计数），没有时按各地域港数合计。
func _port_total(spec: PowerBoardSpec) -> int:
	if spec.summary != null and not spec.summary.args.is_empty() and spec.summary.args[0] is int:
		var counted: int = spec.summary.args[0]
		return counted
	var total: int = 0
	for region: int in spec.regions.size():
		total += _region_count(spec, region)
	return total


## 改过名的港是字符串，其他是文字引用。
func _port_name(name: Variant) -> String:
	if name is TextRef:
		var ref: TextRef = name
		return host.label(ref)
	return str(name)


## 两栏里一列字段：标签靠左，数值靠右，中间点线。
func _rows(fields: Array[Dictionary], column: Vector2, top: float, pitch: float) -> void:
	for index: int in fields.size():
		var field: Dictionary = fields[index]
		var parts := _split(field)
		var left := Rect2(column.x, top + pitch * index, column.y - column.x, pitch)
		var ink: int = _ink_of(field)
		var row_color: Color = INKS.get(ink, ParchmentSkin.INK)
		var dots: Color = INKS.get(ink, ParchmentSkin.LINE)
		var caption: Label = _label(parts[0], left, row_color, ROW_SIZE)
		var none: bool = field.get("key") == &"supply" and parts[1] == "0"
		var color: Color = EMPTY if none else row_color
		var value := _label(parts[1], left, color, ROW_SIZE, true, HORIZONTAL_ALIGNMENT_RIGHT)
		caption.reparent(_sheet, false)
		value.reparent(_sheet, false)
		if INKS.has(ink):
			caption.set_meta(&"ink", ink)
			value.set_meta(&"ink", ink)
		# 数值右对齐并优先保留足够列宽，不让长标签穿过点线。
		if not parts[1].is_empty():
			var span := left.size.x * _k
			var gap := ceilf(14 * _k)
			var limit := span * 0.62 if _menu.id == SHIP else span - gap
			value.size.x = minf(ceilf(_width(value)) + 1, limit)
			value.position.x += span - value.size.x
			caption.size.x = span - value.size.x - gap
			_leader(caption, value, _k, dots)


## 行上的原版色号；没有或不是整数时为 -1。
static func _ink_of(field: Dictionary) -> int:
	var ink: Variant = field.get("ink", -1)
	if ink is int:
		var number: int = ink
		return number
	return -1


static func _leader(caption: Label, value: Label, k: float, tint: Color) -> void:
	var from := _width(caption) + 12 * k
	var to := value.position.x + value.size.x - caption.position.x - _width(value) - 12 * k
	if value.text.is_empty() or to <= from:
		return
	var line := Control.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.position = caption.position
	line.size = Vector2(to, caption.size.y)
	caption.get_parent().add_child(line)
	var y := line.size.y * 0.5 + ROW_SIZE * 0.3 * k
	line.draw.connect(
		func() -> void:
			line.draw_dashed_line(Vector2(from, y), Vector2(to, y), tint, maxf(1.0, k), 3.0 * k)
	)


static func _width(label: Label) -> float:
	var font: Font = label.get_theme_font(&"font")
	var size: int = label.get_theme_font_size(&"font_size")
	return font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## 原版一条文字写成“标签 数值”或“标签: 数值”，拆成两栏；“80/ 80”这类去掉对齐用的空格。
func _split(field: Dictionary) -> PackedStringArray:
	var key: StringName = field.get("key", &"")
	var ref: TextRef = field.get("value")
	if ref != null:
		# 0x47ADC 的三个汉字和三位数会占满定宽，之间没有补齐空格。
		var args := ref.args
		if key in InformationProjection.ABILITIES and args.size() == 2 and args[1] is int:
			var name_ref: TextRef = args[0] if args[0] is TextRef else null
			var title := host.label(name_ref) if name_ref != null else str(args[0])
			return PackedStringArray([title.strip_edges(), str(args[1])])
		if key in [&"age", &"wage", &"nav_level", &"battle_level", &"nav_exp", &"battle_exp"]:
			return HdDossierPages.person_parts(host, key, ref)
	var caption: TextRef = field.get("label")
	if caption != null:
		var shown: String = host.label(caption).strip_edges().trim_suffix(":").trim_suffix("：")
		return PackedStringArray([shown.strip_edges(), _tidy(_plain(field))])
	return split_row(_plain(field))


static func split_row(text: String) -> PackedStringArray:
	var pattern: RegEx = RegEx.create_from_string("^(.+?)[^\\p{L}\\p{N}/]+(\\S.*)$")
	var found: RegExMatch = pattern.search(text.strip_edges())
	if found == null:
		return PackedStringArray([text.strip_edges(), ""])
	return PackedStringArray([found.get_string(1), _tidy(found.get_string(2))])


static func _tidy(text: String) -> String:
	var parts: PackedStringArray = text.strip_edges().split("/")
	for index: int in parts.size():
		parts[index] = parts[index].strip_edges()
	return " / ".join(parts)


func _plain(field: Dictionary) -> String:
	var value: TextRef = field.get("value")
	return host.label(value).strip_edges()


func _of(fields: Dictionary[StringName, Array], key: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if fields.has(key):
		result.assign(fields[key])
	return result


func _texts(fields: Dictionary[StringName, Array], key: StringName) -> Array[String]:
	var result: Array[String] = []
	for field: Dictionary in _of(fields, key):
		var caption: TextRef = field.get("label")
		var head: String = host.label(caption).strip_edges() + " " if caption != null else ""
		result.append(head + _plain(field))
	return result


## 只要数值部分：头部写“18岁 · 葡萄牙”，不重复标签。
func _values(fields: Dictionary[StringName, Array], key: StringName) -> Array[String]:
	var result: Array[String] = []
	for field: Dictionary in _of(fields, key):
		var parts: PackedStringArray = _split(field)
		var shown: String = parts[1] if not parts[1].is_empty() else parts[0]
		if not shown.is_empty():
			result.append(shown)
	return result


func _resolved(key: StringName) -> Texture2D:
	if key.is_empty() or not FacilityView.indexed(_art, key):
		return null
	return _art.resolve(key, &"shared") as Texture2D


func _picture(texture: Texture2D, rect: Rect2, cover: bool) -> void:
	var frame: Panel = Panel.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override(
		&"panel", HdSurface.new(Color.TRANSPARENT, ParchmentSkin.MUTED, 2)
	)
	var picture: TextureRect = TextureRect.new()
	picture.texture = texture
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if cover:
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.clip_contents = true
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for node: Control in [picture, frame]:
		node.position = rect.position
		node.size = rect.size
	_board.add_child(picture)
	_board.add_child(frame)


func _panel(rect: Rect2) -> void:
	var panel: Panel = Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override(&"panel", ParchmentSkin.panel(_art, _k))
	_put(panel, rect)
	_board.add_child(panel)


func _rule(rect: Rect2) -> void:
	var line: ColorRect = ColorRect.new()
	line.color = ParchmentSkin.LINE
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_put(line, rect)
	line.size.y = maxf(1.0, _k)
	_board.add_child(line)


func _back_button(rect: Rect2) -> void:
	var button: Button = Button.new()
	button.name = "Back"
	button.text = host.label(TextRef.ui("common.back"))
	button.focus_mode = Control.FOCUS_NONE
	HdWidgets.dress_close(button, _art)
	button.position = rect.position
	button.size = rect.size
	for pair: Array in ParchmentSkin.STATES:
		var state: StringName = pair[0]
		var style := button.get_theme_stylebox(state) as HdSurface
		style.inset_skin((rect.size - Vector2.ONE * UiScale.ui_px(40)) / 2)
	_board.add_child(button)
	button.pressed.connect(_back)


func _label(
	text: String, rect: Rect2, color: Color, size: int, bold: bool = false, align: int = 0
) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = align as HorizontalAlignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pixels := (
		ParchmentSkin.type_px(size / 2.0) if _menu is InfoPanelSpec else TextFit.readable(size, _k)
	)
	ParchmentSkin.text(label, color, pixels, bold)
	TextFit.fit_line(label, pixels)
	label.set_meta(&"ui_logical_font", pixels / UiScale.factor)
	_put(label, rect)
	_board.add_child(label)
	return label


func _put(control: Control, rect: Rect2) -> void:
	control.position = rect.position * _k
	control.size = rect.size * _k
