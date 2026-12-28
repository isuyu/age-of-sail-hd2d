# 港内外道具同类合并，保留首槽与动作两步。酒馆送礼仍点卡即答。
class_name ItemBagView
extends UiScreen

const BookSkin = preload("res://game/ui/hud/item_book_skin.gd")
const LIFT := 3.0
const COLUMNS := 5

var _back: Button
var _art: ArtResolver
var _pick: ItemMenuSpec
var _action: ItemMenuSpec
var _slot := -1
var _panel: Panel
var _cards: Array[Button] = []
var _groups: Array[Array] = []
var _all: Array[Array] = []
var _tab := 0
var _tabs: Array[int] = []
var _big: TextureRect
var _name: Label
var _kind: Label
var _body: Label
var _stat: Label
var _buttons: HBoxContainer
var _clip: ScrollContainer
var _scroll: FrameScrollController
var _page: Label
var _built_k := 0.0
var _built_safe := Rect2()
var _columns := COLUMNS
var _rows := 4
var _pitch: int
var _select: Button
var _selected := -1
var _port: GameHud
var _owned_title: String
var _sea := false
var _k: float
var _hot: float
var _direct := -1
var _remember_id := -1
var _scroll_top := 0
var _keys := RivetInput.new()


func _init() -> void:
	name = "ItemBag"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


func _ready() -> void:
	UiScale.listen(_rescale)
	visibility_changed.connect(_rescale)
	tree_exiting.connect(_restore_title)


func _exit_tree() -> void:
	UiScale.unlisten(_rescale)


func _rescale() -> void:
	if not visible:
		_restore_title()
	elif _pick != null and is_instance_valid(_panel):
		var safe := DisplayLayout.control_safe_rect(get_viewport_rect().size)
		if _built_k != UiScale.factor or safe != _built_safe:
			_scroll_top = _clip.scroll_vertical
			_build()


static func applies(art: ArtResolver) -> bool:
	return (
		HdMenuLayout.bottom_align
		and HdMenuLayout.anchor.has_area()
		and art != null
		and HdWidgets.has_cut(art, "parchment.item_card_s")
	)


func owns_hints() -> bool:
	return visible


func covers_dialogue() -> bool:
	return _sea


func hides_dialogue() -> bool:
	return _sea


func _ctx() -> FlowContext:
	var coordinator := host.navigation.coordinator
	if is_instance_valid(coordinator) and coordinator.session != null:
		return coordinator.session.ctx
	return null


func present(menu: MenuSpec) -> bool:
	if not menu is ItemMenuSpec:
		return false
	_art = HdMenuLayout.art
	_sea = (
		HdMenuLayout.hide_back and not HdMenuLayout.bottom_align and not host.facility_view.visible
	)
	if _art == null or (not _sea and not applies(_art)):
		return false
	if menu.id == &"item.pick" or (not _sea and menu.id == PubWaitressFlow.GIFT_MENU):
		_pick = menu as ItemMenuSpec
		_action = null
		_all = item_groups(_pick)
		_tabs = [0]
		for group: Array in _all:
			var index: int = group[0]
			var category := BookSkin.category(_meta(index))
			if category not in _tabs:
				_tabs.append(category)
			if _remember_id >= 0 and _meta(index).get("item_id") == _remember_id:
				_slot = _pick.options[index].value
		_tabs.sort()
		if _tab not in _tabs or _gift():
			_tab = 0
			_scroll_top = 0
		if menu.initial_focus >= 0 and _remember_id < 0:
			_slot = menu.initial_focus
	elif menu.id == &"item.action" and _pick != null and _slot >= 0:
		_action = menu as ItemMenuSpec
	else:
		return false
	mouse_filter = Control.MOUSE_FILTER_STOP if _sea else Control.MOUSE_FILTER_IGNORE
	if UiScale.mobile_layout and not _gift() and not _sea:
		_port = GameHud._current
		if (
			is_instance_valid(_port)
			and _port.visible
			and not _port.is_sea()
			and _port.overlay_title.is_empty()
		):
			_owned_title = FacilityChrome._port_heading(
				_port.port_scene(), host.label(_pick.title), host.label
			)
			_port.set_overlay(_owned_title)
	_build()
	show()
	return true


func lingers(choice: Choice) -> bool:
	if (_action == null and choice.cancelled) or _gift():
		_tab = 0
		_slot = -1
		_remember_id = -1
		_scroll_top = 0
		_pick = null
	return false


func _restore_title() -> void:
	if (
		is_instance_valid(_port)
		and is_instance_valid(_port.top_bar)
		and is_instance_valid(_port.city_menu.button)
		and not _owned_title.is_empty()
		and _port.overlay_title == _owned_title
	):
		_port.set_overlay("")
	_port = null
	_owned_title = ""


func _meta(index: int) -> Dictionary:
	return _pick.row_metadata[index] if index >= 0 and index < _pick.row_metadata.size() else {}


func handle_input(event: InputEvent) -> bool:
	if (
		event.is_action_pressed(&"ui_cancel")
		or GameInputActions.pressed(event, &"app_cancel")
		or _right_click(event)
	):
		host.cancel()
		return true
	# 右键取消已处理。左键（含触屏模拟）只交给 GUI，不用来确认焦点项。
	if event is InputEventMouseButton or event is InputEventMouseMotion:
		return false
	var step := 0
	if event is InputEventJoypadButton and event.is_pressed():
		var code := (event as InputEventJoypadButton).button_index
		step = int(code == JOY_BUTTON_RIGHT_SHOULDER) - int(code == JOY_BUTTON_LEFT_SHOULDER)
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		step = int(key.keycode == KEY_E) - int(key.keycode == KEY_Q)
	if step != 0 and _tabs.size() > 1:
		_filter(_tabs[posmod(_tabs.find(_tab) + step, _tabs.size())])
		return true
	if _cards.is_empty():
		if GameInputActions.pressed(event, &"app_confirm"):
			host.cancel()
			return true
		return false
	return _action_input(event) if _action != null else _grid_input(event)


func _action_input(event: InputEvent) -> bool:
	if not GameInputActions.pressed(event, &"app_confirm"):
		return false
	var focus := get_viewport().gui_get_focus_owner() as Button
	if focus != null and focus.get_parent() == _buttons and not focus.disabled:
		_pressed(_action.options[focus.get_index()].value)
	else:
		host.cancel()
	return true


func _grid_input(event: InputEvent) -> bool:
	var at := maxi(0, _group_of(_slot))
	if GameInputActions.pressed(event, &"app_confirm"):
		var focused := get_viewport().gui_get_focus_owner()
		if focused != null and focused == _back:
			host.cancel()
		elif _direct >= 0:
			if not _select.disabled:
				_choose_selected()
			else:
				host.ui_sound.emit(&"reject")
		else:
			_pressed(_pick.options[_groups[at][0]].value)
		return true
	var jump := _keys.jump(event)
	if jump != 0:
		_move(0 if jump < 0 else _cards.size() - 1)
		return true
	for action: StringName in [
		&"app_up", &"app_down", &"app_left", &"app_right", &"app_page_up", &"app_page_down"
	]:
		if not GameInputActions.pressed(event, action, true):
			continue
		var step := -1 if action in [&"app_up", &"app_left", &"app_page_up"] else 1
		if action in [&"app_page_up", &"app_page_down"]:
			_scroll.turn_page(step)
			at = roundi(float(_clip.scroll_vertical) / _pitch) * _columns
			_move(at)
		else:
			if action in [&"app_up", &"app_down"]:
				step *= _columns
			_move(at + step)
		return true
	return false


func _move(at: int) -> void:
	var card := _cards[clampi(at, 0, _cards.size() - 1)]
	card.grab_focus()
	_scroll.reveal(card.get_parent_control())


func _right_click(event: InputEvent) -> bool:
	var click := event as InputEventMouseButton
	return click != null and click.pressed and click.button_index == MOUSE_BUTTON_RIGHT


func _filter(index: int) -> void:
	if _tab == index or _gift():
		return
	_tab = index
	_remember_id = -1
	_scroll_top = 0
	_slot = -1
	if _action != null:
		host.cancel()
	else:
		_build()


func _build() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_cards.clear()
	_groups.clear()
	_select = null
	_direct = -1
	_built_k = UiScale.factor
	for group: Array in _all:
		var first: int = group[0]
		if _tab == 0 or BookSkin.category(_meta(first)) == _tab:
			_groups.append(group)
	if _sea:
		var shade := ColorRect.new()
		shade.name = "ChartCover"
		shade.color = Color("1c2b30")
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(shade)
	_panel = Panel.new()
	_panel.name = "Paper"
	add_child(_panel)
	_layout()
	_panel.add_theme_stylebox_override(&"panel", ParchmentSkin.panel(_art, _k))
	var narrow := _panel.size.x < UiScale.ui_px(600)
	var gap := UiScale.ui_px(3 if narrow else 6)
	var rail := UiScale.ui_px(68 if narrow else 76) if not _gift() else 0
	var band := Rect2(0, 0, _panel.size.x, _hot + UiScale.ui_px(2))
	BookSkin.surface(_panel, band, HdSurface.new(Color("382418"), ParchmentSkin.GOLD, ceili(_k)))
	var title := HdWidgets.line(_panel, host.label(_pick.title), 36, ParchmentSkin.CREAM, _k, true)
	title.name = "Title"
	title.reset_size()
	title.position = (band.get_center() - title.size * 0.5).round()
	for direction: int in [-1, 1]:
		BookSkin.ornament(
			_panel,
			band.get_center() + Vector2(direction * (title.size.x * 0.5 + gap * 5), 0),
			gap * 3,
			_k,
			BookSkin.GOLD
		)
	_back = Button.new()
	_back.name = "Back"
	_back.accessibility_name = host.label(TextRef.ui("common.back"))
	_back.pressed.connect(host.cancel)
	_panel.add_child(_back)
	HdWidgets.dress_close(_back, _art)
	_back.custom_minimum_size = _back.custom_minimum_size.max(Vector2.ONE * _hot)
	_back.size = _back.custom_minimum_size
	_back.position = Vector2(band.end.x - _back.size.x - gap, (band.size.y - _back.size.y) * 0.5)
	_back.visible = (_action if _action != null else _pick).cancellable
	for pair: Array in ParchmentSkin.STATES:
		var state: StringName = pair[0]
		var skin := _back.get_theme_stylebox(state) as HdSurface
		skin.inset_skin((_back.size - Vector2.ONE * UiScale.ui_px(40)) / 2)
	var body := Rect2(0, band.end.y, _panel.size.x, _panel.size.y - band.end.y)
	if not _gift():
		_header(Rect2(body.position, Vector2(rail, body.size.y)))
	body = body.grow_side(SIDE_LEFT, -rail).grow(-gap)
	var n := _action.options.size() if _action != null else 1
	var reserve := maxf(
		UiScale.ui_px(154 if narrow else 196), _hot * (3.2 if n == 1 else 2.2 * n) + (n + 1) * gap
	)
	var span := minf(body.size.x * 0.66, body.size.x - reserve - gap)
	var gutter := UiScale.ui_px(8)
	var track := UiScale.ui_px(10)
	var air := UiScale.ui_px(2 if narrow else 4)
	var room := span - gutter - track - 2 * gap
	var step := _hot + air
	_columns = clampi(floori(room / step), 1, _columns)
	_rows = clampi(floori((body.size.y - 2 * gap) / step), 1, _rows)
	_pitch = floori(minf(room / _columns, (body.size.y - 2 * gap) / _rows))
	var left := Rect2(
		body.position, Vector2(_columns * _pitch + gutter + track + 2 * gap, body.size.y)
	)
	var right := Rect2(
		left.end.x + gap, body.position.y, body.end.x - left.end.x - gap, body.size.y
	)
	var tray := BookSkin.surface(
		_panel, left, HdSurface.new(Color("503421"), BookSkin.COPPER, ceili(_k))
	)
	tray.name = "Tray"
	BookSkin.surface(_panel, right, ParchmentSkin.well(_art))
	BookSkin.corners(_panel, _art, right, ceilf(28 * _k))
	_grid(left.grow(-gap), air)
	_detail(right.grow(-gap))
	if not UiScale.mobile_layout:
		_footer(_k)
	if _cards.is_empty():
		var empty := HdWidgets.line(
			_panel, host.label(_pick.empty_text), 28, ParchmentSkin.MUTED, _k
		)
		empty.position = left.get_center() - empty.get_minimum_size() * 0.5
		return
	var start := maxi(0, _group_of(_slot))
	var first: int = _groups[start][0]
	_show_detail(first)
	_restore.call_deferred(_clip, start)


func _restore(clip: ScrollContainer, start: int) -> void:
	if not is_instance_valid(clip) or clip != _clip or not is_visible_in_tree():
		return
	_clip.scroll_vertical = _scroll_top
	if _action == null:
		_cards[start].grab_focus()
	_scroll.reveal(_cards[start].get_parent_control())


## 桌面避开命令列和顶栏；横屏按安全区和 HUD 实际占用计算。所有触点在最终像素空间排版。
func _layout() -> void:
	var safe := DisplayLayout.control_safe_rect(get_viewport_rect().size)
	_built_safe = safe
	var design := UiScale.factor / 1.5
	_hot = maxf(ceilf(48 * UiScale.device_factor), UiScale.target())
	var area := safe
	var edge := 24 * design
	if UiScale.mobile_layout:
		var margin := 0.07 if safe.size.x < UiScale.ui_px(920) else 0.12
		var ratio := Vector2(0.05, 0.07) if UiScale.is_compact() else Vector2(margin, 0.08)
		var pad := (safe.size * ratio).ceil()
		if _sea and safe.size.x < UiScale.ui_px(620):
			pad.x = maxf(0, pad.x - UiScale.ui_px(20))
		area = Rect2(safe.position + pad, safe.size - pad * 2)
	else:
		var top := (24.0 if _sea else GameHud.TOP_BAR.end.y + PanelFit.MARGIN) * design
		area = safe.grow_individual(-edge, -top, -edge, -48 * design - UiScale.ui_px(38))
	if not _sea:
		for used: Rect2 in GameHud.reserved_rects(true):
			if used.position.y < safe.position.y + safe.size.y * 0.2:
				area = area.grow_side(SIDE_TOP, minf(0, area.position.y - used.end.y - 8))
			elif UiScale.mobile_layout and used.position.x > safe.get_center().x:
				area.size.x = minf(area.size.x, used.position.x - area.position.x - 8)
		if UiScale.mobile_layout:
			area.size.x = minf(
				area.size.x, safe.end.x - PreferenceGear.slot_width() - area.position.x
			)
		else:
			var columns := get_tree().get_nodes_in_group(GameHud.COMMAND_GROUP)
			columns.append(HdNumberGhost.port_ghost(host))
			for column: Control in columns:
				if is_instance_valid(column) and column.is_visible_in_tree():
					area.size.x = minf(
						area.size.x, column.global_position.x - area.position.x - 12 * design
					)
	_k = UiScale.ui_unit() * 0.5
	_panel.size = area.size.floor().min(
		Vector2(960, clampf(area.size.x / UiScale.ui_unit() * 0.55, 392, 500)) * UiScale.ui_unit()
	)
	_panel.position = (area.get_center() - _panel.size * 0.5).round()
	if not UiScale.mobile_layout and not _sea:
		_panel.position.x = minf(area.end.x, safe.end.x - 360 * design) - _panel.size.x
	_columns = COLUMNS
	_rows = 3 if UiScale.is_compact() else 4


func _header(area: Rect2) -> void:
	var ctx := _ctx()
	var capacity := (
		ctx.services.economy.bag_capacity() if ctx != null else InventoryRules.ORIGINAL_SLOTS
	)
	var used := _pick.options.size()
	var prefix := HdWidgets.line(_panel, "行囊容量", 26, ParchmentSkin.WOOD_TEXT, _k, true)
	prefix.reset_size()
	prefix.position = Vector2(UiScale.ui_px(10), (area.position.y - prefix.size.y) * 0.5)
	var label := HdWidgets.line(_panel, "%d / %d" % [used, capacity], 26, BookSkin.GOLD, _k, true)
	label.name = "Capacity"
	var stamp := HdSurface.new(Color("21140c"), BookSkin.GOLD, ceili(_k))
	stamp.set_content_margin_all(UiScale.ui_px(3))
	label.add_theme_stylebox_override(&"normal", stamp)
	label.reset_size()
	label.position = Vector2(
		prefix.get_rect().end.x + UiScale.ui_px(6), (area.position.y - label.size.y) * 0.5
	)
	BookSkin.surface(_panel, area, HdSurface.new(Color("392518"), BookSkin.COPPER, ceili(_k)))
	var rail := ScrollContainer.new()
	rail.name = "Bookmarks"
	rail.position = area.position
	rail.size = area.size
	rail.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rail.follow_focus = true
	_panel.add_child(rail)
	FrameScrollController.dress_bar(rail.get_v_scroll_bar(), _art)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.add_theme_constant_override(&"separation", 0)
	rail.add_child(stack)
	for index: int in _tabs:
		var tab := Button.new()
		tab.text = host.label(TextRef.ui(BookSkin.TABS[index]))
		tab.name = "Tab%d" % index
		tab.custom_minimum_size.y = maxf(
			_hot, minf(UiScale.ui_px(60), floorf(area.size.y / float(_tabs.size())))
		)
		stack.add_child(tab)
		var active := index == _tab
		HdWidgets.dress_action(
			tab, _art, &"brass" if active else &"wood", ParchmentSkin.type_px(14)
		)
		if active:
			var marker := ColorRect.new()
			marker.color = ParchmentSkin.CREAM
			marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
			marker.size = Vector2(UiScale.ui_px(3), tab.custom_minimum_size.y)
			tab.add_child(marker)
			rail.ensure_control_visible.call_deferred(tab)
		tab.pressed.connect(_filter.bind(index))


func _grid(area: Rect2, gap: int) -> void:
	_clip = ScrollContainer.new()
	_clip.name = "CardsClip"
	_clip.position = area.position + Vector2(0, floorf((area.size.y - _rows * _pitch) * 0.5))
	_clip.size = Vector2(floorf(area.size.x), _rows * _pitch)
	_clip.focus_mode = Control.FOCUS_NONE
	_panel.add_child(_clip)
	var list := VBoxContainer.new()
	list.add_theme_constant_override(&"separation", 0)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clip.add_child(list)
	_scroll = FrameScrollController.new()
	_scroll.use_bar_only = true
	_scroll.focus_on_hover = false
	_clip.add_child(_scroll)
	_scroll.bind(_clip, list, _clip, _art, _can_scroll)
	_scroll.layout(_k, _pitch)
	_scroll.set_process_input(false)
	var bar := _clip.get_v_scroll_bar()
	FrameScrollController.dress_bar(bar, _art)
	var rail := bar.get_combined_minimum_size().x + UiScale.ui_px(ParchmentSkin.GUTTER)
	_clip.size.x = _columns * _pitch - gap + rail
	var row: HBoxContainer
	for i: int in _groups.size():
		if i % _columns == 0:
			row = HBoxContainer.new()
			row.custom_minimum_size.y = _pitch
			row.add_theme_constant_override(&"separation", roundi(gap))
			list.add_child(row)
		_card(row, _groups[i], Vector2.ONE * (_pitch - gap))
	_page = HdWidgets.line(_panel, "", 18, ParchmentSkin.MUTED, _k, true)
	_page.name = "Pages"
	_page.visible = _cards.size() > _rows * _columns
	bar.value_changed.connect(_position)
	_position(0)


func _can_scroll() -> bool:
	return (
		_pick != null
		and is_visible_in_tree()
		and host.active
		and host.menu_id in [_pick.id, &"item.action"]
	)


func _input(event: InputEvent) -> void:
	if (
		not visible
		or not is_instance_valid(_scroll)
		or not (
			event is InputEventMouse
			or event is InputEventScreenTouch
			or event is InputEventScreenDrag
		)
	):
		return
	var viewport := get_viewport()
	if _scroll.handle_event(event):
		viewport.set_input_as_handled()


func _position(value: float) -> void:
	if not is_instance_valid(_page):
		return
	var pages := ceili(float(_cards.size()) / (_columns * _rows))
	var page := 1 + floori(value / (_pitch * _rows))
	if value > 0 and value + _clip.size.y >= _clip.get_v_scroll_bar().max_value - 1:
		page = pages
	_page.text = host.label(TextRef.ui("log.page", [page, maxi(1, pages)]))
	_page.reset_size()
	_page.add_theme_color_override(&"font_color", BookSkin.GOLD)
	_page.position = Vector2(
		_back.position.x - _page.size.x - UiScale.ui_px(8),
		_back.get_rect().get_center().y - _page.size.y * 0.5
	)


func _card(row: HBoxContainer, group: Array, extent: Vector2) -> void:
	var index: int = group[0]
	var option: MenuOption = _pick.options[index]
	var card := Button.new()
	card.name = "Card_%d" % option.value
	card.custom_minimum_size = extent
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.focus_mode = Control.FOCUS_ALL if _action == null else Control.FOCUS_NONE
	var icon := _picture(_meta(index), true)
	if icon == null:
		icon = _picture(_meta(index), false)
	card.disabled = not option.enabled
	card.tooltip_text = _caption(index)
	row.add_child(card)
	var equipped := (
		host.label(TextRef.ui("item.equipped")).left(1) if _group_equipped(group) else ""
	)
	card.accessibility_name = card.tooltip_text
	var resting := HdSurface.new(Color("332218"), Color("b3864c"), ceili(_k))
	var chosen := HdSurface.new(Color("edc679"), ParchmentSkin.INK, ceili(4 * _k))
	chosen.inner_line(ParchmentSkin.CREAM, ceili(_k))
	for pair: Array in ParchmentSkin.STATES:
		var state: StringName = pair[0]
		card.add_theme_stylebox_override(
			state, chosen if state in [&"pressed", &"hover_pressed"] else resting
		)
	card.add_theme_stylebox_override(&"focus", chosen)
	var image := BookSkin.picture(card, icon, Rect2(extent * 0.12, extent * 0.76))
	image.name = "ItemIcon"
	var qty := HdWidgets.line(card, "×%d" % group.size(), 22, ParchmentSkin.HEADING, _k, true)
	qty.name = "Quantity"
	var chip := HdSurface.new(Color("f6e4b9"), BookSkin.COPPER, ceili(_k))
	chip.set_content_margin_all(ceilf(_k * 2))
	qty.add_theme_stylebox_override(&"normal", chip)
	qty.reset_size()
	qty.position = extent - qty.size - Vector2.ONE * ceilf(3 * _k)
	if not equipped.is_empty():
		var badge := HdWidgets.line(card, equipped, 22, ParchmentSkin.CREAM, _k, true)
		badge.name = "EquippedLabel"
		HdWidgets.dress_seal(badge, _art)
		badge.reset_size()
		badge.position = Vector2.ONE * ceilf(3 * _k)
	var rim := HdSurface.new(Color.TRANSPARENT, BookSkin.GOLD, ceili(3 * _k))
	rim.body.shadow_color = Color("ffce67aa")
	rim.body.shadow_size = ceili(5 * _k)
	var glow := BookSkin.surface(card, Rect2(Vector2.ZERO, extent), rim)
	glow.name = "Highlight"
	var y := image.position.y
	card.mouse_entered.connect(func() -> void: image.position.y = y - LIFT * _k)
	card.mouse_exited.connect(func() -> void: image.position.y = y)
	if _action == null:
		card.focus_entered.connect(_show_detail.bind(index))
		card.pressed.connect(_select_card.bind(index))
	elif option.value != _slot:
		card.pressed.connect(host.navigation.select_parent.bind(_pick.id, option.value))
	_cards.append(card)


func _select_card(index: int) -> void:
	_show_detail(index)
	if _gift() or _direct < 0:
		_pressed(_pick.options[index].value)


func _gift() -> bool:
	return _pick != null and _pick.id == PubWaitressFlow.GIFT_MENU


func _verb() -> TextRef:
	if _gift():
		return TextRef.ui("pub.waitress.gift_give")
	return TextRef.ui("hud.hint.confirm" if _action != null else "hud.hint.select")


func _footer(k: float) -> void:
	var line := HdWidgets.line(_panel, "", 20, ParchmentSkin.MUTED, k)
	line.name = "Footer"
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var keys := "↑↓←→"
	if not _gift() and _tabs.size() > 1 and host.current_device() != &"controller":
		keys += "　Q/E " + host.label(TextRef.ui("hud.hint.tab"))
	HdKeyHints.paper_footer(host, line, host.label(_verb()), _page.visible, keys)
	line.size = Vector2(_panel.size.x, 32 * k)
	line.position = Vector2(0, _panel.size.y + 16 * k)
	var strip := HdSurface.new(Color("301e13ed"), BookSkin.COPPER, ceili(k))
	strip.content_margin_left = UiScale.ui_px(8)
	strip.content_margin_right = UiScale.ui_px(8)
	line.add_theme_stylebox_override(&"normal", strip)
	line.add_theme_color_override(&"font_color", ParchmentSkin.CREAM)
	line.reset_size()
	line.position.x = (_panel.size.x - line.size.x) * 0.5


func _detail(area: Rect2) -> void:
	var side := VBoxContainer.new()
	side.name = "Detail"
	side.position = area.position
	side.size = area.size
	side.add_theme_constant_override(&"separation", roundi(4 * _k))
	_panel.add_child(side)
	var compact := UiScale.is_compact() or area.size.y < 420 * _k
	var header: BoxContainer = HBoxContainer.new() if compact else VBoxContainer.new()
	header.add_theme_constant_override(&"separation", roundi(10 * _k))
	side.add_child(header)
	var display := Control.new()
	var edge := floorf(
		minf(area.size.x * 0.33, area.size.y * 0.32) if compact else area.size.y * 0.42
	)
	display.custom_minimum_size = Vector2.ONE * edge
	display.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	header.add_child(display)
	var dial := BookSkin.picture(
		display,
		UiSkinHd.texture(_art, "chart.compass_rose"),
		Rect2(Vector2.ZERO, Vector2.ONE * edge)
	)
	dial.modulate.a = 0.5
	_big = BookSkin.picture(display, null, dial.get_rect().grow(-edge * 0.035))
	_big.name = "BigCard"
	if compact and _action != null and area.size.y < UiScale.ui_px(200):
		display.hide()
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override(&"separation", roundi(3 * _k))
	header.add_child(info)
	_name = HdWidgets.line(info, "", 30 if compact else 34, ParchmentSkin.INK, _k, true)
	_kind = HdWidgets.line(info, "", 23, ParchmentSkin.MUTED, _k)
	_stat = HdWidgets.line(info, "", 25, ParchmentSkin.INK, _k, true)
	_stat.name = "Comparison"
	_name.add_theme_font_override(&"font", UiSkinHd.serif(true))
	_kind.add_theme_font_override(&"font", UiSkinHd.serif(true))
	if area.size.y > 300 * _k and _action == null:
		var divider := Control.new()
		divider.custom_minimum_size.y = ceilf(16 * _k)
		side.add_child(divider)
		BookSkin.ornament(
			divider, Vector2(area.size.x * 0.5, 8 * _k), area.size.x * 0.42, _k, BookSkin.COPPER
		)
	_stat.hide()
	for line: Label in [_name, _kind, _stat]:
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if not compact:
			line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var scroll := ScrollContainer.new()
	scroll.name = "Description"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	FrameScrollController.enable_touch_bar(scroll)
	FrameScrollController.dress_bar(scroll.get_v_scroll_bar(), _art)
	side.add_child(scroll)
	_body = HdWidgets.line(scroll, "", 24, ParchmentSkin.INK, _k)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not compact:
		_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_buttons = HBoxContainer.new()
	_buttons.name = "Actions"
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override(&"separation", roundi(10 * _k))
	side.add_child(_buttons)
	if _action != null:
		for option: MenuOption in _action.options:
			var btn := _button("Action_%d" % option.value, option.label)
			btn.disabled = not option.enabled
			btn.pressed.connect(_pressed.bind(option.value))
		_reasons()
	elif not _groups.is_empty() and (not _gift() or UiScale.mobile_layout):
		_select = _button("Select", _verb())
		_select.pressed.connect(_choose_selected)
	if _action != null or _groups.is_empty():
		for button: Button in _buttons.get_children():
			if not button.disabled:
				_focus_action.call_deferred(button)
				return
		if _back.visible:
			_back.grab_focus.call_deferred()


func _focus_action(button: Button) -> void:
	if (
		is_instance_valid(button)
		and button.is_visible_in_tree()
		and button.get_parent() == _buttons
	):
		button.grab_focus()


func _button(id: String, ref: TextRef) -> Button:
	var button := Button.new()
	button.name = id
	button.text = UiSkinHd.tighten(host.label(ref))
	var primary := _buttons.get_child_count() == 0
	_buttons.add_child(button)
	HdWidgets.dress_action(
		button, _art, &"brass" if primary else &"ivory", ParchmentSkin.type_px(16)
	)
	var height := ceili(
		maxf(UiScale.target(), _hot if UiScale.mobile_layout else float(UiScale.ui_px(44)))
	)
	var pair := _action != null and _action.options.size() > 1
	var ratio := Vector2(2.2, 2.2) if pair else Vector2(3.1, 3.4)
	button.custom_minimum_size = Vector2(ParchmentSkin.action_width(button, height, ratio), height)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return button


func _reasons() -> void:
	var lines: PackedStringArray = []
	for option: MenuOption in _action.options:
		if not option.enabled and not option.hint.is_empty():
			lines.append(host.label(option.hint[0]))
	if lines.is_empty():
		return
	var side := _buttons.get_parent_control()
	var why := HdWidgets.line(side, "　".join(lines), 20, ParchmentSkin.INK, _k)
	why.name = "DisabledReason"
	why.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if UiScale.mobile_layout:
		side.move_child(why, _buttons.get_index())


## 一键操作仍经原流程逐步校验。只续答本次槽位同步返回的同件道具、同一启用动作；
## 若已切换会话、弹出确认、或等待其他菜单，不持有待执行命令。
func _choose_selected() -> void:
	if _selected < 0 or _selected >= _pick.options.size() or not _pick.options[_selected].enabled:
		return
	var value := _direct
	var ctx := _ctx()
	var title := _pick.options[_selected].label
	_pressed(_pick.options[_selected].value)
	if (
		value < 0
		or ctx == null
		or _ctx() != ctx
		or not visible
		or not host.active
		or host.menu_id != &"item.action"
	):
		return
	if _action == null or _action.title == null or _action.title.id != title.id:
		return
	for option: MenuOption in _action.options:
		if option.value == value and option.enabled:
			host.submit(Choice.answer(value))
			return


func _action_preview(meta: Dictionary) -> void:
	_stat.hide()
	_direct = -1
	var ctx := _ctx()
	if ctx == null or _gift() or not meta.has("item_id"):
		return
	var id: int = meta.item_id
	var definition := ctx.data.item(id)
	var item := ItemUseRules.item_state(ctx.state, id)
	if definition == null or item == null:
		return
	var group := ItemUseRules.equipment_group(definition.category)
	if group >= 0:
		_compare(ctx, group, item)
	if _action != null:
		return
	var blocked := ItemUseRules.use_refusal(
		definition.category, ctx.data.key_of(&"items", id), not _sea
	)
	_direct = 0 if group >= 0 else 1
	var verb := "item.use" if group < 0 else "supply.dump" if item.equipped else "item.equipped"
	_select.text = host.label(TextRef.ui(verb))
	_select.disabled = _select.disabled or (group < 0 and blocked != null)
	_select.tooltip_text = host.label(blocked) if _select.disabled and blocked != null else ""
	if not _select.tooltip_text.is_empty():
		_body.text = (_body.text + "\n" + _select.tooltip_text).strip_edges()


## 道具店同源的装备强度，只有同佩戴组才可比较；不把地图发现物编号当作威力。
func _compare(ctx: FlowContext, group: int, item: ItemState) -> void:
	_stat.show()
	var ink := ParchmentSkin.INK
	var label := "battle.hud.action.attack" if group == 0 else "item.defense"
	_stat.text = "%s  %d" % [host.label(TextRef.ui(label)), item.rating_or_discovery]
	if not item.equipped:
		for row: Array in _all:
			var index: int = row[0]
			var other := _meta(index)
			var category: int = other.get("category", -1)
			if not other.get("equipped", false) or ItemUseRules.equipment_group(category) != group:
				continue
			var id: int = other.item_id
			var worn := ItemUseRules.item_state(ctx.state, id)
			if worn == null:
				continue
			var delta := item.rating_or_discovery - worn.rating_or_discovery
			ink = Color("235d3e") if delta > 0 else BookSkin.WAX if delta < 0 else ParchmentSkin.INK
			var arrow := "▲" if delta > 0 else "▼" if delta < 0 else "="
			_stat.text += "  %s %+d" % [arrow, delta]
			break
	_stat.add_theme_color_override(&"font_color", ink)
	_stat.add_theme_stylebox_override(&"normal", HdSurface.new(Color(ink, 0.09)))


func _show_detail(index: int) -> void:
	if index < 0 or index >= _pick.options.size() or not is_instance_valid(_name):
		return
	var meta: Dictionary = _pick.row_metadata[index] if index < _pick.row_metadata.size() else {}
	_selected = index
	_slot = _pick.options[index].value
	if is_instance_valid(_select):
		_select.disabled = not _pick.options[index].enabled
	_big.texture = _picture(meta, true)
	_name.text = _caption(index)
	var cells: Array = _pick.cells[index] if index < _pick.cells.size() else []
	var kind: Object = cells[1] if cells.size() > 1 and cells[1] is TextRef else null
	var kind_parts: Array[String] = []
	if kind != null:
		kind_parts.append(host.label(kind as TextRef).strip_edges())
	var group_at: int = _group_of(_slot)
	# 描边跟随已选道具，焦点移到右栏时仍标出动作对象。悬停只抬图。
	for at: int in _cards.size():
		(_cards[at].get_node(^"Highlight") as Panel).visible = at == group_at
	var equipped: bool = (
		meta.get("equipped", false) == true
		if _action != null and _pick.options[index].value == _slot
		else (group_at >= 0 and _group_equipped(_groups[group_at]))
	)
	if equipped:
		kind_parts.append(host.label(TextRef.ui("trade.equipped")).strip_edges())
	var grade_raw: Variant = meta.get("grade")
	if grade_raw is TextRef:
		var grade_ref: TextRef = grade_raw
		var grade_text: String = host.label(grade_ref).strip_edges()
		if not grade_text.is_empty():
			kind_parts.append(grade_text)
	_kind.text = " · ".join(kind_parts)
	_body.text = _description(meta)
	_action_preview(meta)
	if _body.get_parent() is ScrollContainer:
		(_body.get_parent() as ScrollContainer).scroll_vertical = 0
	if _action != null and _pick.options[index].value == _slot:
		for field: Dictionary in _action.fields:
			var label: TextRef = field.get("label")
			if label != null and label.id == &"ui:item.description":
				var value: TextRef = field.get("value")
				_body.text = host.label(value).strip_edges()


func _group_equipped(group: Array) -> bool:
	for idx: int in group:
		if idx >= 0 and idx < _pick.row_metadata.size():
			if _pick.row_metadata[idx].get("equipped", false) == true:
				return true
	return false


## 挑卡时右栏也写说明（主导 11-12：缺说明是信息缺失）：现代改写键优先，否则原版 ITEM.MES 描述。
func _description(meta: Dictionary) -> String:
	var key: String = meta.get("desc_key", "")
	if (
		not key.is_empty()
		and host.text_service != null
		and host.text_service.has(StringName("ui:" + key))
	):
		return host.label(TextRef.ui(key)).strip_edges()
	var original: Variant = meta.get("desc")
	if original is TextRef:
		var ref: TextRef = original
		return host.label(ref).strip_edges()
	return ""


func _pressed(value: int) -> void:
	if _action == null:
		_slot = value
		var group := _group_of(value)
		if group < 0:
			return
		var index: int = _groups[group][0]
		_remember_id = _meta(index).get("item_id", -1)
		_scroll_top = _clip.scroll_vertical
	host.submit(Choice.answer(value))


## 港内、海上共用首槽顺序。无物品编号的行保持独立。
static func item_groups(menu: ItemMenuSpec) -> Array[Array]:
	var groups: Array[Array] = []
	var seen: Dictionary = {}
	for index: int in menu.options.size():
		var meta: Dictionary = menu.row_metadata[index] if index < menu.row_metadata.size() else {}
		if not meta.has("item_id"):
			groups.append([index])
			continue
		var id: int = meta["item_id"]
		if not seen.has(id):
			seen[id] = groups.size()
			groups.append([])
		groups[seen[id]].append(index)
	return groups


func _group_of(slot: int) -> int:
	for at: int in _groups.size():
		for index: int in _groups[at]:
			if _pick.options[index].value == slot:
				return at
	return -1


## 名称加数量“×N”（同种合并后的件数）。
func _caption(index: int) -> String:
	var count: int = 1
	for group: Array in _groups:
		if group.has(index):
			count = group.size()
	return "%s ×%d" % [host.label(_pick.options[index].label), count]


## 先查道具专属图，再查 image_selector 共用图（同交易柜台）；大卡、小卡各一张。
func _picture(meta: Dictionary, big: bool) -> Texture2D:
	return picture_for(_art, meta, big)


static func picture_for(art: ArtResolver, meta: Dictionary, big: bool) -> Texture2D:
	var size: String = "" if big else ":small"
	var keys: Array[String] = []
	if meta.has("item_id"):
		var id: int = meta["item_id"]
		keys.append("item.id_%d" % id)
	if meta.has("image_selector"):
		var selector: int = meta["image_selector"]
		keys.append("item.sel_%d" % selector)
	for key: String in keys:
		var resource: StringName = StringName("ui:hd2d." + key + size)
		if FacilityView.indexed(art, resource):
			return art.resolve(resource, &"shared") as Texture2D
	return null
