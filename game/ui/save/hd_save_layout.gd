# 存读档图 13：非港内居中纸面，整行点选，固定返回。港内仍用城市 16 的窄版。
# 选槽、作答、取消语义仍由 SaveSlotList 与 GameUi 负责。
class_name HdSaveLayout
extends RefCounted

const SystemPage = preload("res://game/ui/system_page.gd")
const PANEL: Rect2 = Rect2(312, 133, 1296, 810)
const LIST: Vector2 = Vector2(864, 376)
const ROWS: int = 4
const DIM: float = 0.5
## 港内纸面列表一屏整行数（两行字加缩略图，行高 104）。
const PAPER_ROWS: int = 4
## 标题画面只能读档（U2），模式由宿主给定。
static var load_only: bool = false


## A2 城市 16：港内（系统 → 储存档案 / 取出存档）存档列表换羊皮纸，摆在子菜单左侧，不压暗、不画页签。
static func paper() -> bool:
	return (
		not UiScale.is_compact()
		and HdMenuLayout.bottom_align
		and HdMenuLayout.anchor.has_area()
		and HdMenuLayout.art != null
		and HdWidgets.has_cut(HdMenuLayout.art, "parchment.panel")
	)


static func fit(ui: GameUi) -> bool:
	if not is_instance_valid(ui._slot_list):
		return false
	var k: float = UiScale.factor / 1.5
	var safe: Rect2 = DisplayLayout.safe_rect(ui.get_viewport().get_visible_rect().size)
	if paper():
		_fit_paper(ui, k, safe)
		return true
	_dim(ui, safe)
	if UiScale.is_compact():
		# 手机沿用独立选槽页，港内窄表的行高不足，收起被遮罩盖住的父菜单快照。
		HdNumberGhost.release_port(ui)
		safe = DisplayLayout.control_safe_rect(ui.get_viewport().get_visible_rect().size)
		# 港内会在排序后再次按顶栏限高。居中前扣掉这段，避免整张纸和触点再次被缩小。
		var top: float = ceilf(safe.size.y * 0.08)
		if HdMenuLayout.bottom_align:
			top = maxf(top, ceilf((GameHud.TOP_BAR.end.y + PanelFit.MARGIN) * k) + 2)
		safe = safe.grow_individual(0, -top, 0, -ceilf(safe.size.y * 0.08))
	var list: SaveSlotList = ui._slot_list
	var art: ArtResolver = list.art
	ui._panel.theme = null
	var style: StyleBoxTexture = HdWidgets.panel_style(art, &"l", k)
	style.content_margin_left = 54 * k
	style.content_margin_right = 54 * k
	style.content_margin_top = 0.0
	style.content_margin_bottom = (22 if UiScale.mobile_layout else 36) * k
	ui._panel.add_theme_stylebox_override(&"panel", style)
	if not list.tree_exiting.is_connected(_clear_style.bind(ui._panel)):
		list.tree_exiting.connect(_clear_style.bind(ui._panel))
	ui._list.add_theme_constant_override(&"separation", 0)
	ui._menu_column.add_theme_constant_override(&"separation", roundi(8 * k))
	HdMenuLayout.hide_hint(ui)
	UiSkinHd.lift_title(ui._title, ui._menu_column)
	ui._title.show()
	SystemPage.title(ui._title, art, k)
	if UiScale.mobile_layout:
		var title_size := maxi(TextFit.readable(38, k), ceili(15 * UiScale.device_factor))
		ui._title.add_theme_font_size_override(&"font_size", title_size)
	_buttons(ui, k)
	_ending_note(ui, k)
	var bare: StyleBoxEmpty = StyleBoxEmpty.new()
	var gap := float(UiScale.ui_px(8))
	bare.content_margin_top = gap
	bare.content_margin_bottom = gap
	list._frame.add_theme_stylebox_override(&"panel", bare)
	list._row_scroll.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	var rows: int = ROWS if list._spec.note == null else ROWS - 1
	if UiScale.mobile_layout:
		# 翻页热区整段留在纸里，扣掉标题、说明和固定返回后，剩余空间只放完整档位。
		var chrome: float = (
			style.get_minimum_size().y
			+ ui._menu_column.get_combined_minimum_size().y
			- ui._scroll.get_combined_minimum_size().y
		)
		var room: float = safe.size.y - chrome - 2 * gap
		rows = clampi(floori(room / roundi(HdSaveRow.height() * k)), 1, rows)
	if UiScale.mobile_layout:
		rows = mini(rows, maxi(1, list._spec.options.size()))
		# 读档按首尾有效存档之间的行数收紧纸面。保存时保留全部空槽。
		if not list._spec.saving:
			rows = _load_height_rows(list, rows)

	var height: float = rows * roundi(HdSaveRow.height() * k) + bare.get_minimum_size().y
	ui._scroll.custom_minimum_size.y = height
	var width := PANEL.size.x * k
	if UiScale.mobile_layout:
		width = clampf(width, safe.size.x * 0.72, safe.size.x * 0.88)
	list.fit_area(Vector2(width - 108 * k, height))
	_load_rows(ui, k)
	var hints: HdKeyHints = list.get_node_or_null(^"HintBar") as HdKeyHints
	if hints == null:
		var action: String = ""
		for index: int in list._all_buttons.size():
			# 桌面保留原有手柄说明，移动端全空只提示返回。
			var enabled: bool = list._spec.options[index].enabled
			if not list._all_buttons[index].disabled or (not UiScale.mobile_layout and enabled):
				var key: String = (
					"save.tab_load" if load_only or not list._spec.saving else "save.tab_save"
				)
				action = ui.label(TextRef.ui(key))
				break
		hints = SystemPage.hints(list, art, ui.text_service, action)
	var hint_scale: float = minf(k, safe.size.y / 960.0)
	hints.fit(safe, hint_scale)
	if UiScale.is_compact():
		ui._panel.size = Vector2(width, 0)
		ui._panel.position = (safe.get_center() - ui._panel.size * 0.5).round()
		return true
	ui._panel.size = Vector2(width, 0) if UiScale.is_tablet() else PANEL.size * k
	ui._panel.position = safe.get_center() - ui._panel.size * 0.5
	# RC-452：高倍率整块收进底条以上，避免按钮被盖住。
	var bounds: Rect2 = PanelFit.bounds(ui.get_viewport().get_visible_rect().size)
	bounds.end.y = minf(bounds.end.y, hints.position.y - 8 * hint_scale)
	PanelFit.fit(ui._panel, Rect2(Vector2.ZERO, ui._panel.size), bounds)
	return true


static func _load_height_rows(list: SaveSlotList, capacity: int) -> int:
	var first := -1
	var last := -1
	for index: int in list._spec.slots.size():
		if list._spec.slots[index].valid and list._spec.options[index].enabled:
			if first < 0:
				first = index
			last = index
	return capacity if first < 0 else mini(capacity, last - first + 1)


## 只在表现层屏蔽空槽。重排会重建所有行，入树时就禁用，避免首次聚焦又选中空槽。
static func _load_rows(ui: GameUi, k: float) -> void:
	var list := ui._slot_list
	if list._spec.saving or list._spec.id == &"app.save":
		return
	var mute := _mute_empty.bind(list)
	var initial := not list._rows.child_entered_tree.is_connected(mute)
	if initial:
		list._rows.child_entered_tree.connect(mute)
	var first: Button
	for row: Button in list._all_buttons:
		if initial:
			_mute_empty(row, list)
		if first == null and not row.disabled:
			first = row
	if first == null:
		# 城内窄版通常只有操作提示。没有可选行时也给触屏和手柄一个实际返回目标。
		if paper():
			(ui._menu_column.get_node(^"HdSaveFooter") as Label).hide()
			_buttons(ui, k)
		first = ui._facility_back
	# 取消读档确认后保留原来选中的有效槽；首次打开时允许跳过整页空档。
	if not initial or first == null or not ui.active:
		return
	if list._restore < 0 or list._all_buttons[list._restore].disabled:
		list._restore = list._all_buttons.find(first)
		first.grab_focus()
		if list._restore >= 0:
			# 首帧滚动范围尚未算好；等容器排完，按实际行坐标置顶一次，之后让玩家自由滚动。
			list._rows.sort_children.connect(
				_align_first.bind(list.get_instance_id(), list._restore),
				CONNECT_ONE_SHOT | CONNECT_DEFERRED
			)
			list._rows.queue_sort()


static func _align_first(list_id: int, index: int) -> void:
	var list := instance_from_id(list_id) as SaveSlotList
	if not is_instance_valid(list) or not list.is_inside_tree() or list._restore != index:
		return
	var row := list._all_buttons[index]
	if row.has_focus():
		list._row_scroll.scroll_vertical = roundi(row.position.y)
		list._frame_scroll.refresh()


static func _mute_empty(node: Node, list: SaveSlotList) -> void:
	var row := node as Button
	if row == null or list._spec.slots[row.get_index()].valid:
		return
	# 通用选择列表也复用 SaveMenuSpec；只有读档页或明确标为「空存档」的行才算空槽。
	var label := list._spec.options[row.get_index()].label
	if list._spec.id != &"app.load" and (label == null or label.id != &"ui:save.empty_slot"):
		return
	row.disabled = true
	row.focus_mode = Control.FOCUS_NONE
	var dim := HdSurface.new(Color(ParchmentSkin.MUTED, 0.07))
	for state: StringName in [&"disabled", &"focus", &"hover"]:
		row.add_theme_stylebox_override(state, dim)
	var cells := row.get_node_or_null(^"HdRow")
	if cells != null:
		for cell: Node in cells.get_children():
			if cell is Label:
				(cell as Label).add_theme_color_override(&"font_color", ParchmentSkin.OFF)


static func _clear_style(panel: PanelContainer) -> void:
	if is_instance_valid(panel):
		panel.remove_theme_stylebox_override(&"panel")


## 压暗层放在界面根的最底层，随面板显隐。
static func _dim(ui: GameUi, safe: Rect2) -> void:
	var dim: ColorRect = ui._root.get_node_or_null(^"HdDim") as ColorRect
	if dim == null:
		dim = ColorRect.new()
		dim.name = "HdDim"
		dim.color = Color(0, 0, 0, DIM)
		dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ui._root.add_child(dim)
		ui._root.move_child(dim, 0)
		var panel: PanelContainer = ui._panel
		panel.visibility_changed.connect(
			func() -> void:
				dim.visible = panel.visible and is_instance_valid(ui._slot_list) and not paper()
		)
	dim.visible = true
	dim.position = Vector2.ZERO
	var port := (
		UiScale.is_compact()
		and HdMenuLayout.bottom_align
		and HdMenuLayout.anchor.has_area()
		and not load_only
	)
	dim.size = ui.get_viewport().get_visible_rect().size if port else safe.end + safe.position
	dim.color.a = 0.45 if port else DIM
	dim.mouse_filter = Control.MOUSE_FILTER_STOP if port else Control.MOUSE_FILTER_IGNORE
	dim.mouse_force_pass_scroll_events = not port


## 单击或确认键直接选槽，只有返回钮留在滚动区域外。
static func _buttons(ui: GameUi, _k: float) -> void:
	var row: HBoxContainer = ui._menu_column.get_node_or_null(^"HdSaveButtons") as HBoxContainer
	if row == null:
		row = HBoxContainer.new()
		row.name = "HdSaveButtons"
		row.alignment = BoxContainer.ALIGNMENT_END
		ui._menu_column.add_child(row)
	ui._menu_column.move_child(row, ui._menu_column.get_child_count() - 1)
	row.show()
	var back: Button = ui._facility_back
	if not is_instance_valid(back):
		return
	var ending := ui._slot_list._spec.note != null
	row.visible = ending
	var holder: Control = row if ending else ui._title
	if back.get_parent() != holder:
		var focused := back.has_focus()
		back.reparent(holder, false)
		if focused:
			back.grab_focus()
	back.name = "Back"
	back.show()
	if ending:
		# 跳过结局存档会继续游戏，必须直接写明后果。
		back.text = ui.label(TextRef.ui("ending.save.skip"))
		HdWidgets.dress_action(back, ui._slot_list.art, &"ivory", ParchmentSkin.type_px(16))
		var h := ceili(maxf(UiScale.target(), UiScale.ui_px(44)))
		back.custom_minimum_size = Vector2(
			ParchmentSkin.action_width(back, h, Vector2(2.2, 3.2)), h
		)
		return
	back.accessibility_name = ui.label(TextRef.ui("common.back"))
	HdWidgets.dress_close(back, ui._slot_list.art)
	# 分数像素锚点回算全局矩形时可能损失一个尾数。
	back.custom_minimum_size += Vector2.ONE
	ui._title.size_flags_horizontal = Control.SIZE_FILL
	ui._title.custom_minimum_size = Vector2(0, back.custom_minimum_size.y + UiScale.ui_px(12))
	ui._title.add_theme_stylebox_override(&"normal", StyleBoxEmpty.new())
	ParchmentSkin.text(ui._title, ParchmentSkin.HEADING, ParchmentSkin.type_px(20), true)
	if (
		UiScale.is_compact()
		and HdMenuLayout.bottom_align
		and HdMenuLayout.anchor.has_area()
		and not load_only
	):
		var context := "系統" if UiSkinHd.locale == &"zh_Hant" else "系统"
		var page := ui.label(
			TextRef.ui("save.tab_save" if ui._slot_list._spec.saving else "save.tab_load")
		)
		ui._title.text = context + " · " + page
		var wood := HdSurface.new(Color("382418"), ParchmentSkin.GOLD, ceili(UiScale.ui_unit()))
		wood.content_margin_left = UiScale.ui_px(12)
		wood.content_margin_right = back.custom_minimum_size.x + UiScale.ui_px(8)
		ui._title.add_theme_stylebox_override(&"normal", wood)
		ParchmentSkin.text(ui._title, ParchmentSkin.CREAM, ParchmentSkin.type_px(20), true)
	back.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	back.offset_left = -back.custom_minimum_size.x
	back.offset_right = 0
	back.offset_top = -back.custom_minimum_size.y / 2
	back.offset_bottom = back.custom_minimum_size.y / 2


static func _fit_paper(ui: GameUi, k: float, safe: Rect2) -> void:
	ui._slot_list._frame_scroll.side_hints = false
	var dim: Control = ui._root.get_node_or_null(^"HdDim") as Control
	if dim != null:
		dim.hide()
	ui._panel.theme = null
	ui._list.add_theme_constant_override(&"separation", 0)
	ui._menu_column.add_theme_constant_override(&"separation", roundi(12 * k))
	if is_instance_valid(ui._hint):
		ui._hint.hide()
	# 卷轴标题与“系统”子菜单里所选项同名（“储存档案”“取出存档”），规则层标题是“保存进度”。
	if not HdSubPanel.leaf_title.is_empty():
		ui._title.text = HdSubPanel.leaf_title
	HdSubPanel.dress_paper(ui, HdMenuLayout.art, k)
	_buttons(ui, k)
	HdSaveRowPaper.footer(ui, k)
	_ending_note(ui, k)
	# 港内外共用独立滚槽。
	var bare: StyleBoxEmpty = StyleBoxEmpty.new()
	bare.content_margin_top = UiScale.ui_px(8)
	bare.content_margin_bottom = UiScale.ui_px(8)
	ui._slot_list._frame.add_theme_stylebox_override(&"panel", bare)
	# 行距与列表同一取整（SaveSlotList._resize），否则 1280 档向上取整后只放得下三行。
	var pitch: int = roundi(HdSaveRow.height() * k)
	var rows: float = PAPER_ROWS * pitch + bare.get_minimum_size().y
	ui._scroll.custom_minimum_size.y = rows
	ui._slot_list.fit_area(Vector2(LIST.x * k, rows))
	_load_rows(ui, k)
	var size: Vector2 = Vector2(LIST.x + 2.0 * HdSubPanel.PAD.x, 0.0) * k
	size.y = ui._panel.get_combined_minimum_size().y
	var rect: Rect2 = HdSubPanel.beside_sub(ui, Rect2(Vector2.ZERO, size), safe)
	ui._panel.position = rect.position
	ui._panel.size = rect.size


## A4 结-02 结局前保存的独立说明，返回键仍是“不保存，继续”。
static func _ending_note(ui: GameUi, k: float) -> void:
	var spec: SaveMenuSpec = ui._slot_list._spec
	var note: TextRef = spec.note if spec != null else null
	var line: Label = ui._menu_column.get_node_or_null(^"HdSaveNote") as Label
	if note == null:
		if line != null:
			line.hide()
		return
	if line == null:
		line = Label.new()
		line.name = "HdSaveNote"
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		# 一句短说明，不自动换行：自动换行的 Label 在量最小高度时按零宽排，会把面板撑得过高。
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ui._menu_column.add_child(line)
	var footer: Node = ui._menu_column.get_node_or_null(^"HdSaveButtons")
	if footer == null or not (footer as Control).visible:
		footer = ui._menu_column.get_node_or_null(^"HdSaveFooter")
	var at: int = footer.get_index() if footer != null else ui._menu_column.get_child_count()
	ui._menu_column.move_child(line, maxi(0, at - (1 if line.get_index() < at else 0)))
	line.text = ui.label(note)
	line.show()
	var rule := HdSurface.new()
	rule.body.border_width_top = maxi(1, roundi(2 * k))
	rule.content_margin_top = 16 * k
	rule.content_margin_bottom = 8 * k
	line.add_theme_stylebox_override(&"normal", rule)
	ParchmentSkin.text(line, ParchmentSkin.MUTED, TextFit.font_size(24, k))
	rule.body.border_color = Color(ParchmentSkin.MUTED, 0.5)
