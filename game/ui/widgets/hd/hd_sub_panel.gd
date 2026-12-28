# 验收：无（A2 城市 06、09、12、16 定稿帧；用户 2026-11-11 批准还原计划）
# 港内子菜单（根层命令列左侧）换羊皮纸：纸面板、顶部卷轴标题（写根层命令名）、A0 列表行
# （普通不画底、悬停浅纸金边、焦点与按下金底），字一律深墨，灰行淡墨。只换外观，行与回答不变。
# 取代 10-26 Q3“港内子菜单不带标题条”：定稿帧 06 带卷轴标题。
class_name HdSubPanel
extends RefCounted

## 1920 设计值：面板内边距（左右、上下）、标题卷轴高、标题字号、行字号、行内左让（图标前）。
const PAD: Vector2 = Vector2(20, 20)
const TITLE_HEIGHT: float = 64.0
const TITLE_SIZE: int = 30
const ROW_SIZE: int = 28
const LEAD: float = 20.0
const ROW_STATES: Array[StringName] = [
	&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"
]
## 港内根层命令直接打开的子菜单（情报、人事、指令、系统；“行动”是旧根层第四项）。
## 其余港内一般菜单是叶子（选船、选人等）：卷轴写自己的标题，摆在子菜单左侧。
const ROOTS: Array[StringName] = [
	&"fleet.information",
	&"city.sidebar.menu27",
	&"city.sidebar.fleet",
	&"city.sidebar.menu28",
	&"city.sidebar.functions",
	&"city.sidebar.options",
]
## 港内独立选船表。
const SHIP_LIST: StringName = &"city.sidebar.scrap.ship"
## 叶子与子菜单之间的空隙（1920 像素）。
const GAP: float = 16.0
## 已按纸面配好深墨字的港内叶子面板；其他表格仍是深底（行字奶油色，换纸会看不清）。
const LEAVES: Array[StringName] = [&"city.sidebar.rations"]
const INKS: Array[StringName] = [
	&"font_color",
	&"font_hover_color",
	&"font_pressed_color",
	&"font_focus_color",
	&"font_hover_pressed_color",
]

## 港内根层子菜单最近一次所选项的文字（HdNumberGhost 作答时记）；存档列表的卷轴用它，和子菜单项同名。
static var leaf_title: String = ""
## 选船预览卡的数据（uid, menu_id）→ ShipSummary 字典；协调器注入。
static var ship_summary: Callable


## 港内子菜单换装；切图不全时什么都不做（沿用现行深底）。title 为空时不显示标题。
static func dress(ui: GameUi, art: ArtResolver, k: float, title: String) -> bool:
	if art == null or not HdWidgets.has_cut(art, "parchment.panel"):
		return false
	var paper: StyleBoxTexture = HdPaper.panel(art, k, PAD)
	if UiScale.is_compact() and _command_menu(ui):
		# 翻页热区沿纸面内边缘排布，先对齐像素避免与首尾行相交。
		paper.content_margin_top = roundf(paper.content_margin_top)
		paper.content_margin_bottom = roundf(paper.content_margin_bottom)
		if ui.menu_id in SeaSubPanel.SAIL:
			# 铆扣画在纸边中点，卷轴和说明各让出半枚铆扣及 8dp。
			var edge := paper.get_texture_margin(SIDE_BOTTOM) * 0.5
			var half := FacilityScrollHint.SLOT_SIZE.y * UiScale.factor * 0.5
			var inset := ceilf(edge + half) + UiScale.ui_px(8)
			paper.content_margin_top = maxf(paper.content_margin_top, inset)
			paper.content_margin_bottom = maxf(paper.content_margin_bottom, inset)
	ui._panel.add_theme_stylebox_override(&"panel", paper)
	_title(ui, art, k, title)
	var plain: StyleBoxEmpty = StyleBoxEmpty.new()
	plain.content_margin_left = LEAD * k
	var hover: StyleBox = _row(art, "list.row.hover", plain, k)
	# 表格选中行同确认稿：浅纸面加金线框（list.row.hover），不用菜单的实心金底。
	var chosen: StyleBox = _row(art, "list.row.selected", hover, k)
	for button: Button in ui._buttons:
		# RC-411：行已在树里，逐项覆盖每次都会通知主题变更、重排整行文字（22 行几十毫秒）；
		# 一行的十多项合成一次通知，值不变、画面不变。
		button.begin_bulk_theme_override()
		for state: StringName in ROW_STATES:
			var style: StyleBox = plain
			if state in [&"pressed", &"hover_pressed", &"focus"]:
				style = chosen
			elif state == &"hover":
				style = hover
			button.add_theme_stylebox_override(state, style)
		for ink: StringName in INKS:
			button.add_theme_color_override(ink, ParchmentSkin.INK)
		button.add_theme_color_override(&"font_disabled_color", ParchmentSkin.OFF)
		button.add_theme_font_size_override(&"font_size", TextFit.font_size(ROW_SIZE, k))
		button.end_bulk_theme_override()
		# 带分列数据的叶子（选船表）：名字后排等宽列，表头写在列表上方（HdRowCells）。
		HdRowCells.dress(button, ParchmentSkin.INK, ParchmentSkin.INK, ParchmentSkin.OFF)
	_note_tags(ui._buttons, art, k)
	_ink_steppers(ui)
	if UiScale.is_compact() and _command_menu(ui):
		# 港内铜锚子菜单使用细条，复用宿主时由 GameUi._layout 重置。
		ui._frame_scroll.prefer_touch_bar = HdMenuLayout.bottom_align
		for button: Button in ui._buttons:
			button.custom_minimum_size.y = UiScale.target()
		# 通用菜单会在列表排完后重新贴边；此时以实际标题、说明行和按钮的高度为准。
		var arrange: Callable = _place_compact.bind(ui)
		if not ui._list.sort_children.is_connected(arrange):
			ui._list.sort_children.connect(arrange, CONNECT_DEFERRED)
		arrange.call_deferred()
	return true


static func _command_menu(ui: GameUi) -> bool:
	if ui.facility_view.visible or ui._kind != &"menu":
		return false
	if HdMenuLayout.bottom_align:
		return ui.menu_id in ROOTS
	return SeaSubPanel.wants(ui)


## 主命令、菜单入口留在一侧；长列表为两枚翻页铆扣各预留一个完整触点。
static func _place_compact(ui: GameUi) -> void:
	if (
		not is_instance_valid(ui)
		or not UiScale.is_compact()
		or not ui.active
		or not _command_menu(ui)
	):
		return
	var safe: Rect2 = DisplayLayout.control_safe_rect(ui.get_viewport().get_visible_rect().size)
	var k: float = UiScale.factor / 1.5
	var sea: bool = not HdMenuLayout.bottom_align
	var panel: PanelContainer = ui._panel
	var frame: StyleBox = panel.get_theme_stylebox(&"panel")
	var chrome: float = (
		frame.get_minimum_size().y
		+ ui._menu_column.get_combined_minimum_size().y
		- ui._scroll.get_combined_minimum_size().y
	)
	var top: float = safe.position.y + maxf(safe.size.y * 0.115, (GameHud.TOP_BAR.end.y + GAP) * k)
	var bottom: float = safe.end.y - safe.size.y * 0.075
	if sea:
		# 翻页钮伸出面板。整行预算先扣除仪表座和顶栏，再计算能露出的完整行数。
		var hud := GameHud._current
		if is_instance_valid(hud) and hud.is_sea():
			top = maxf(top, hud.top_bar.get_global_rect().end.y + GAP * k)
			bottom = minf(bottom, HdMenuLayout.sea_bottom(safe, k, 0))
			if ui.menu_id in SeaSubPanel.SAIL and hud.sea_menu.button.is_visible_in_tree():
				var edge := CityMenu.anchor_rect(safe, k).end.x - CityMenu.grid_width(safe, k)
				if edge - panel.size.x - 2 * GAP * k >= hud.fleet_bar.get_global_rect().end.x:
					bottom = hud.sea_menu.button.get_global_rect().end.y
	var room: float = bottom - top - chrome
	var rows: float = ui._list.get_combined_minimum_size().y
	if rows > room:
		if sea and ui.menu_id in SeaSubPanel.SAIL:
			# 翻页热区贴纸面内缘。下方按实际越界量避开仪表，上方同时保住顶栏与安全余量。
			var upper := maxf(0, UiScale.target() - frame.get_margin(SIDE_TOP))
			var lower := maxf(0, UiScale.target() - frame.get_margin(SIDE_BOTTOM))
			room -= lower + maxf(0, safe.position.y + safe.size.y * 0.07 + upper - top)
		else:
			room -= 2 * UiScale.target()
	ui._scroll.custom_minimum_size.y = minf(
		rows, RivetScroll.whole_rows(ui._list, maxf(UiScale.target(), room))
	)
	panel.scale = Vector2.ONE
	# 海上行由 HdMenuCenter 按文字收宽，不能在同一次排序后再把它撑开。
	var width: float = panel.size.x if sea else maxf(396 * k, UiScale.target() * 3.4)
	panel.size = Vector2(width, ceilf(chrome + ui._scroll.custom_minimum_size.y))
	var edge: float = safe.size.x * 0.055 + CityMenu.grid_width(safe, k) + GAP * k
	var x: float = safe.position.x + edge if sea else safe.end.x - edge - panel.size.x
	panel.position = Vector2(x, (top + bottom - panel.size.y) * 0.5).round()
	if sea:
		SeaSubPanel.place(ui, safe, k)
	ui._refresh_whole_rows.call_deferred()


## RC-311（RC13）：纸面上的加减行（水手比例“航海 50%（10 人）”等）行名与数值改深墨。信息窗只在配给这类
## 登记的叶子上自己换深墨，港内／海上子菜单换成纸面后其余加减行仍是深底用的浅字，看着像灰项。
## RC-311（RC14 RCW-0206）：GameUi.choose 先排版（这时换纸、调本函数）、后建信息窗，加减行那时还不在；
## 建完信息窗由 GameUi 再调 ink_steppers，面板已是纸面就补上深墨。
static func ink_steppers(ui: GameUi) -> void:
	if ui._panel.get_theme_stylebox(&"panel") is StyleBoxTexture:
		_ink_steppers(ui)


static func _ink_steppers(ui: GameUi) -> void:
	var column: Node = ui._list.find_child("Steppers", true, false)
	if column == null:
		return
	for label: Node in column.find_children("*", "Label", true, false):
		(label as Label).add_theme_color_override(&"font_color", ParchmentSkin.INK)


## 这个菜单此刻是港内羊皮纸叶子面板（名单内、港内、有切图）。
static func leaf(menu_id: StringName, art: ArtResolver) -> bool:
	return (
		HdMenuLayout.bottom_align
		and HdMenuLayout.anchor.has_area()
		and menu_id in LEAVES
		and art != null
		and HdWidgets.has_cut(art, "parchment.panel")
	)


## 港内叶子面板（配给、表格等，A2 城市 12）：纸面板与卷轴标题（写菜单自己的标题），行与表格样式不动。
static func dress_leaf(ui: GameUi, art: ArtResolver, k: float) -> bool:
	if ui.menu_id not in LEAVES:
		return false
	return dress_paper(ui, art, k)


## 纸面板加卷轴标题（写菜单自己的标题），名单不限；存档列表等自带版式的叶子用。
static func dress_paper(ui: GameUi, art: ArtResolver, k: float) -> bool:
	if art == null or not HdWidgets.has_cut(art, "parchment.panel"):
		return false
	ui._panel.add_theme_stylebox_override(&"panel", HdPaper.panel(art, k, PAD))
	ui._panel.custom_minimum_size.y = ParchmentSkin.MENU_MIN * k
	_title(ui, art, k, ui._title.text)
	# 定稿帧的叶子面板不放“返回”：右键、Esc 返回（同港内子菜单）。
	if is_instance_valid(ui._facility_back) and ui.menu_id in LEAVES:
		ui._facility_back.hide()
	return true


## 港内一般菜单是不是叶子（根层子菜单以外）。
static func is_leaf(ui: GameUi) -> bool:
	return ui.menu_id not in ROOTS


## 港内叶子面板的位置：有上一层子菜单快照时贴它左侧、底边对齐；没有时右缘、底边对齐港内锚点。
static func place_leaf(ui: GameUi, rect: Rect2, safe: Rect2) -> Rect2:
	var k: float = UiScale.factor / 1.5
	var anchor: Rect2 = HdMenuLayout.anchor
	rect.size.x = maxf(rect.size.x, ui._panel.get_combined_minimum_size().x)
	rect.size.y = minf(HdMenuLayout.fit_height(ui), anchor.size.y * k)
	rect.position.y = safe.end.y - (1080.0 - anchor.end.y) * k - rect.size.y
	return beside_sub(ui, rect, safe)


## 叶子贴在子菜单左侧：有快照时贴快照；没有（无头运行拍不到）时贴港内锚点左缘，底边对齐。
static func beside_sub(ui: GameUi, rect: Rect2, safe: Rect2) -> Rect2:
	var k: float = UiScale.factor / 1.5
	var anchor: Rect2 = HdMenuLayout.anchor
	rect.position.x = maxf(
		safe.position.x, safe.end.x - (1920.0 - anchor.position.x + GAP) * k - rect.size.x
	)
	rect.position.y = safe.end.y - (1080.0 - anchor.end.y) * k - rect.size.y
	return HdNumberGhost.port_beside(ui, rect, safe)


static func _title(ui: GameUi, art: ArtResolver, k: float, text: String) -> void:
	var label: Label = ui._title
	label.text = text
	label.visible = not text.is_empty()
	if text.is_empty():
		return
	UiSkinHd.lift_title(label, ui._menu_column)
	# 卷轴标题一行写完：GameUi 建标题时默认按词折行，面板窄时会折成一字一行。
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.custom_minimum_size.y = TITLE_HEIGHT * k
	if HdWidgets.has_cut(art, "panel.title_scroll"):
		label.add_theme_stylebox_override(&"normal", HdPaper.scroll(art, k))
	label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ParchmentSkin.text(label, ParchmentSkin.INK, TextFit.font_size(TITLE_SIZE, k), true)
	var mark: Node = label.get_node_or_null(^"HdTitleIcon")
	if mark != null:
		(mark as CanvasItem).hide()


static func _row(art: ArtResolver, key: String, fallback: StyleBox, k: float) -> StyleBox:
	if not HdWidgets.has_cut(art, key):
		return fallback
	return HdPaper.row(art, key, k, LEAD)


## 名字后的附注（如旗舰行“旗舰不能销毁”）画成靠右的纸签（A2 城市 09）；HD 下附注不并进名字。
## 有一行带签时，所有行的分列一起左让同样宽度，各行列位仍对齐。
static func _note_tags(buttons: Array[Button], art: ArtResolver, k: float) -> void:
	var reserve: float = 0.0
	for button: Button in buttons:
		var note: String = button.get_meta(&"note_text", "")
		if note.is_empty():
			continue
		var holder: HBoxContainer = button.get_node_or_null(^"NoteTag") as HBoxContainer
		if holder == null:
			holder = HBoxContainer.new()
			holder.name = "NoteTag"
			holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
			holder.alignment = BoxContainer.ALIGNMENT_END
			holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			holder.offset_right = -LEAD * k
			button.add_child(holder)
			var tag: PanelContainer = HdWidgets.tag(holder, art, note, &"paper", k)
			tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
			for node: Node in tag.find_children("*", "Label", true, false):
				(node as Label).add_theme_color_override(&"font_color", ParchmentSkin.OFF)
		reserve = maxf(reserve, holder.get_combined_minimum_size().x + LEAD * k)
	if reserve <= 0.0:
		return
	for button: Button in buttons:
		var cells: Control = button.get_node_or_null(^"Cells") as Control
		if cells != null:
			# HdRowCells 每次重排都把右边距设回 ROW_PADDING，这里按绝对值再让出签宽。
			cells.offset_right = -UiScale.px(UiSkinHd.ROW_PADDING.z) - reserve
		button.custom_minimum_size.x = maxf(
			button.custom_minimum_size.x, button.get_combined_minimum_size().x + reserve
		)


## 这两个末级名单复用信息卡的整屏入口，不再把通用菜单拖到主命令旁。
static func stacked(menu: MenuSpec) -> bool:
	if HdMenuLayout.bottom_align:
		return menu.id == SHIP_LIST
	return menu.id in SeaSubPanel.LEAVES


class Leaf:
	extends HdModalStack
	var menu: MenuSpec
	var loss: ConfirmCardSpec
	var ui: GameUi
	var index := -1
	var _hud: GameHud
	var _title := ""
	var _ports: AutoPortPicker

	func open(owner_ui: GameUi, spec: MenuSpec) -> void:
		ui = owner_ui
		menu = spec
		HdNumberGhost.release_port(ui)
		if menu.id in SeaSubPanel.LEAVES:
			_ports = AutoPortPicker.new(self, ui, menu)
			return
		if menu.id == SHIP_LIST:
			_hud = GameHud._current
			if is_instance_valid(_hud) and _hud.overlay_title.is_empty():
				_title = _hud.port_scene()
				_hud.set_overlay(_title)
				tree_exiting.connect(_restore_title)
		for i: int in spec.options.size():
			var option := spec.options[i]
			if option.enabled and (index < 0 or menu.initial_focus == option.value):
				index = i
		reflow_requested.connect(_build)
		_build()

	func _restore_title() -> void:
		if is_instance_valid(_hud) and _hud.overlay_title == _title:
			_hud.set_overlay("")

	func _build() -> void:
		clear()
		ui._buttons.clear()
		var art := HdMenuLayout.art
		var title := "棄船 · 選擇船隻" if UiSkinHd.locale == &"zh_Hant" else "弃船 · 选择船只"
		var card := HdOverlayCard.new(
			art,
			title,
			ui.label(TextRef.ui("common.back")),
			HdOverlayCard.Role.OVERLAY,
			menu.cancellable
		)
		card.slim = true
		card.long_list = menu.options.size() >= 4
		card.role = HdOverlayCard.Role.OVERVIEW if card.long_list else HdOverlayCard.Role.DECISION
		card.preferred_units = 504
		card.content_root.add_theme_constant_override(&"separation", UiScale.ui_px(2))
		for i: int in menu.options.size():
			var option := menu.options[i]
			var row := Button.new()
			row.name = "Row%d" % i
			row.set_meta(&"option", option)
			row.disabled = not option.enabled
			row.focus_mode = Control.FOCUS_NONE if row.disabled else Control.FOCUS_ALL
			HdShipCard.fill(ui, row, option)
			HdWidgets.dress_row(row, art, false)
			card.content_root.add_child(row)
			ui._buttons.append(row)
			row.pressed.connect(_pick.bind(i))
			row.focus_entered.connect(_focus.bind(i))
			if not UiScale.mobile_layout:
				MenuFocus.follow_pointer(row)
			if i == index:
				card.initial_focus = row
		push(card, ui.cancel)
		layout.call_deferred()
		if loss != null:
			HdShipCard.review(ui, self, loss)

	func _focus(i: int) -> void:
		index = i

	func _pick(i: int) -> void:
		if ui.active and depth() == 1 and menu.options[i].enabled:
			index = i
			ui.submit(Choice.answer(menu.options[i].value))

	func navigate(event: InputEvent) -> bool:
		if not ui.active:
			return false
		if _ports != null:
			return _ports.navigate(event)
		var card := top()
		if handle_input(event):
			return true
		for key: StringName in [&"app_up", &"app_down", &"app_left", &"app_right"]:
			if not GameInputActions.pressed(event, key, true):
				continue
			if loss != null:
				var yes := card.footer_bar.get_child(1) as Button
				(card.initial_focus if yes.has_focus() else yes).grab_focus()
			else:
				var step := -1 if key in [&"app_up", &"app_left"] else 1
				for offset: int in ui._buttons.size():
					var next := posmod(index + (offset + 1) * step, ui._buttons.size())
					if not ui._buttons[next].disabled:
						ui._buttons[next].grab_focus()
						break
			return true
		if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
			if loss != null:
				var yes := card.footer_bar.get_child(1) as Button
				ui.submit(
					Choice.answer(ConfirmCardSpec.YES if yes.has_focus() else ConfirmCardSpec.NO)
				)
			elif index >= 0:
				_pick(index)
			return true
		return false
