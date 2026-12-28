# A3 名单与详情共用工作台。大屏并排联动，手机点行压盖详情，动作值沿用 PickListSpec。
class_name HdPickList
extends UiScreen

const WARN_INK: Color = Color("a02416")
const REPAIR_SHIP: StringName = &"shipyard.repair.ship"
const SELL_SHIP: StringName = &"shipyard.sell.ship"
## A3 船-13（定稿帧 26）：船首像名单选定后同卖船名单垫在购买确认卡下面。
const FIGUREHEAD: StringName = &"shipyard.figurehead"
const TEACHING: StringName = &"world.teaching"
const SELL_FLAGSHIP: StringName = &"shipyard.sell.flagship"

## detail → func(card: HdPickCard, option: MenuOption, ui: GameUi) -> void
static var _fills: Dictionary[StringName, Callable] = {}

var stack := HdModalStack.new()
var _back: Button
var _art_scale: float = 1.0
var _spec: PickListSpec
var _art: ArtResolver
var _panel: PanelContainer
var _scroll: ScrollContainer
var _frame_scroll: FrameScrollController
var _list: VBoxContainer
var _card: HdPickCard
var _rows: Array[Button] = []
var _action_buttons: Array[Button] = []
var _current: int = -1
## 悬停不换卡，点选已锁定的行才提交。
var _armed: int = -1
## 作答后留在画面上（lingers）期间为真：不重建、不抢焦点。
var _held: bool = false
## 打开时要预选的行（PickListSpec.focus_value 对应的下标，-1 为第一可选行）；首次排版时用。
var _preselect: int = -1
## A3 船-11：卖旗舰时先选新旗舰，那张名单换掉了卖船名单；这里记下卖船名单与选中行，选完换回来垫在清单卡下。
var _behind: PickListSpec
var _behind_row: int = -1


static func register(detail: StringName, fill: Callable) -> void:
	_fills[detail] = fill


## GameUi.choose 按名单分配提示与输入。
static func kind_of(menu: MenuSpec) -> StringName:
	return &"pick" if menu is PickListSpec else &"menu"


static func unregister(detail: StringName) -> void:
	_fills.erase(detail)


## 原生滚条处理桌面拖动。说明区不是等高菜单行，滚轮交给 ScrollContainer 连续滚动。
class PageScroll:
	extends FrameScrollController

	var text_page: bool = false

	## 正文可能只有一个超过整屏的段落，不按菜单整行隐藏或吸附。
	func refresh(value: float = 0.0) -> void:
		if not text_page:
			super.refresh(value)
		elif is_instance_valid(scroll):
			_refresh_hints()

	func _snap(value: float) -> int:
		return roundi(value) if text_page else super._snap(value)

	func handle_event(event: InputEvent) -> bool:
		if event is InputEventMouseButton:
			var mouse := event as InputEventMouseButton
			var bar := scroll.get_v_scroll_bar()
			if (
				mouse.pressed
				and bar.is_visible_in_tree()
				and bar.get_global_rect().has_point(mouse.position)
			):
				return false
			if text_page:
				return false
		return super.handle_event(event)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(stack)
	stack.rejected.connect(func() -> void: host.ui_sound.emit(&"reject"))
	UiScale.listen(_rescale)
	hide()


func _build_scroll() -> void:
	if stack.depth():
		stack.clear()
		_back = null
	elif is_instance_valid(_panel):
		remove_child(_panel)
		_panel.queue_free()
		remove_child(_card)
		_card.queue_free()
	_card = null
	_action_buttons.clear()
	if UiScale.is_compact():
		if is_instance_valid(_back):
			_back.queue_free()
		var sheet := HdOverlayCard.new(
			_art,
			_title(),
			host.label(TextRef.ui("common.back")),
			HdOverlayCard.Role.OVERVIEW,
			_spec.cancellable
		)
		stack.facility = host.facility_view
		sheet.slim = true
		sheet.long_list = _spec.options.size() >= 4
		sheet.preferred_units = 440
		_panel = sheet
		_scroll = sheet.scroll
		_list = sheet.content_root
		_back = sheet.close_button
	else:
		_panel = PanelContainer.new()
		add_child(_panel)
		_scroll = ScrollContainer.new()
		_panel.add_child(_scroll)
		_list = VBoxContainer.new()
		_list.name = "Rows"
		_scroll.add_child(_list)
		dress_scroll(_scroll, _list, _art, false)
		_card = HdPickCard.new()
		add_child(_card)
		_card.minimum_size_changed.connect(_layout, CONNECT_DEFERRED)
		_card.body.minimum_size_changed.connect(_layout, CONNECT_DEFERRED)
		_panel.minimum_size_changed.connect(_layout, CONNECT_DEFERRED)
		_list.minimum_size_changed.connect(_layout, CONNECT_DEFERRED)
	_panel.name = "PickPanel"
	_frame_scroll = PageScroll.new()
	_frame_scroll.use_bar_only = true
	_frame_scroll.focus_on_hover = false
	_scroll.add_child(_frame_scroll)
	_frame_scroll.bind(
		_scroll,
		_list,
		_panel,
		HdMenuLayout.art,
		func() -> bool: return not _held and host.active and stack.depth() < 2
	)
	FrameScrollController.dress_bar(_scroll.get_v_scroll_bar(), _art)


func _title() -> String:
	if _spec.title != null:
		return host.label(_spec.title)
	if _spec.hint_pick != null:
		return host.label(_spec.hint_pick)
	if _spec.id == SELL_FLAGSHIP:
		return "選擇新旗艦" if UiSkinHd.locale == &"zh_Hant" else "选择新旗舰"
	if _spec.id in [&"pub.person", &"lodge.person"]:
		return "航海者名單" if UiSkinHd.locale == &"zh_Hant" else "航海者名单"
	if _spec.id == TEACHING and not _spec.actions.is_empty():
		return host.label(_spec.actions[0].label)
	var key := "shipyard.pick.move" if _spec.detail == &"ship" else "hud.hint.select"
	if _spec.id == FIGUREHEAD:
		key = "modern.figurehead"
	elif _spec.id == &"fortune.mates":
		key = "facility.fortune.mates"
	return host.label(TextRef.ui(key))


## 直接子列保留原坐标，滚条出现时从列宽中额外扣掉净沟槽。
static func dress_scroll(
	scroll: ScrollContainer, column: VBoxContainer, art: ArtResolver, bind_input: bool = true
) -> void:
	if bind_input:
		var controller := PageScroll.new()
		controller.text_page = true
		controller.use_bar_only = true
		controller.focus_on_hover = false
		scroll.add_child(controller)
		controller.bind(scroll, column, scroll, art, Callable())
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	var bar := scroll.get_v_scroll_bar()
	FrameScrollController.dress_bar(bar, art)
	column.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var fit := func() -> void:
		var reserve := (
			bar.get_combined_minimum_size().x + UiScale.ui_px(ParchmentSkin.GUTTER)
			if bar.visible
			else 0.0
		)
		column.custom_minimum_size.x = maxf(0, floorf(scroll.size.x - reserve))
	bar.visibility_changed.connect(fit)
	scroll.resized.connect(fit)
	fit.call()


static func whole_rows(column: VBoxContainer, available: float) -> float:
	var used := 0.0
	for row: Control in column.get_children():
		if not row.visible:
			continue
		var next := used + row.get_combined_minimum_size().y
		if used > 0:
			next += column.get_theme_constant(&"separation")
			if next > available:
				break
		used = next
	return used


## 工作台按真实顶栏与立绘排。方形胸像左侧是透明边，给肩线留出 8 单位。
static func work_area(ui: GameUi) -> Rect2:
	var view := ui.facility_view
	var safe := DisplayLayout.control_safe_rect(ui.get_viewport().get_visible_rect().size)
	var gap := UiScale.ui_px(8)
	var room := safe.grow(-gap)
	var bottom := room.end.y
	if not UiScale.mobile_layout:
		bottom -= UiScale.ui_px(56)
	if view.visible:
		if view.hd_bar.visible:
			room.position.y = maxf(room.position.y, view.hd_bar.get_global_rect().end.y + gap)
		if view.clerk.visible and view.clerk.texture != null:
			var bust := view.clerk.get_global_rect()
			room.end.x = minf(room.end.x, bust.position.x + bust.size.x * 0.135 - gap)
	room.end.y = bottom
	return Rect2(room.position.ceil(), room.end.floor() - room.position.ceil())


static func dress_hints(hints: HdKeyHints, art: ArtResolver) -> void:
	if UiScale.mobile_layout or not hints.visible:
		return
	HdWidgets.dress_key_strip(hints, art)
	var strip := hints.get_theme_stylebox(&"panel") as HdSurface
	strip.body.bg_color = Color(ParchmentSkin.BODY_INK, 0.94)
	for label: Label in hints.find_children("*", "Label", true, false):
		label.add_theme_color_override(&"font_color", ParchmentSkin.CREAM)


static func place_back(ui: GameUi, button: Button, crumb: String) -> void:
	var safe := DisplayLayout.control_safe_rect(ui.get_viewport().get_visible_rect().size)
	button.clip_text = true
	button.theme_type_variation = &"HdFramedButton"
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.text = "← " + ui.label(TextRef.ui("common.back"))
	button.focus_mode = Control.FOCUS_NONE
	button.size = Vector2(
		UiScale.ui_px(84), maxf(ceilf(48 * UiScale.device_factor), UiScale.ui_px(44))
	)
	button.global_position = safe.position
	var facility := ui.facility_view
	dress_hints.call_deferred(facility.key_hints, HdMenuLayout.art)
	if facility.visible and facility.hd_bar.visible:
		facility.hd_bar.place_back(button, crumb)
	else:
		HdWidgets.dress_action(button, HdMenuLayout.art, &"wood", ParchmentSkin.type_px(15))
		for pair: Array in ParchmentSkin.STATES:
			var state: StringName = pair[0]
			var surface := button.get_theme_stylebox(state) as HdSurface
			surface.inset_skin(Vector2(0, (button.size.y - UiScale.ui_px(32)) / 2))
	ui._facility_back = button


func present(menu: MenuSpec) -> bool:
	if not menu is PickListSpec or HdMenuLayout.art == null:
		return false
	var next: PickListSpec = menu as PickListSpec
	_behind = null
	if _spec != null and _spec.id == SELL_SHIP and next.id == SELL_FLAGSHIP:
		_behind = _spec
		_behind_row = _current
	_spec = next
	_art = HdMenuLayout.art
	_held = false
	_current = -1
	_preselect = -1
	for index: int in _spec.options.size():
		if _spec.focus_value >= 0 and _spec.options[index].value == _spec.focus_value:
			_preselect = index
	show()
	_rebuild()
	return true


func covers_dialogue() -> bool:
	return not _held


func hides_dialogue() -> bool:
	return covers_dialogue()


## RC-239：规格要求选后留着时，名单与卡不收起，但不再接焦点和鼠标（下一句提示的确认键不被行按钮吃掉）。
func lingers(choice: Choice) -> bool:
	if _held or choice.cancelled or _spec == null or not _spec.hold_after_pick:
		return false
	# 卖旗舰时先收起名单，解除对白遮挡，让工匠说完 210。原名单和选中行仍供 present 恢复。
	if _spec.id == SELL_SHIP and choice.value == _spec.context.get("flagship_uid", -1):
		return false
	if stack.depth() == 2:
		# 完好船没有报价确认，工匠直接说话；小屏不能把名单留在对白上。
		if _spec.id == REPAIR_SHIP and _spec.row(_current).get("muted", false):
			return false
		_close_detail()
	if _behind != null:
		# 新旗舰选好了：换回卖船名单（原尺寸、原选中行），接着的清单卡压在它上面（定稿帧 22）。
		_spec = _behind
		_behind = null
		_current = -1
		_preselect = _behind_row
		_rebuild()
		_layout.call_deferred()
	_held = true
	# 进入只读状态后 UiScreen 不再管理本页的对白遮挡登记。
	var covers := host.facility_view.covers.duplicate()
	covers.erase(self)
	host.facility_view.covers = covers
	_freeze()
	return true


## 留着的名单不接焦点和鼠标（下一句提示的确认键不被行按钮吃掉）。
func _freeze() -> void:
	_panel.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_panel.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	if is_instance_valid(_back):
		_back.hide()
	for button: Button in _rows + _action_buttons:
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_theme_stylebox_override(&"hover", button.get_theme_stylebox(&"normal"))
	_paint_rows()
	if is_inside_tree():
		get_viewport().gui_release_focus()


## 换窗口尺寸：留着的名单也要按新比例重排（帧 22 名单垫在卡下时，换档后行高还停在旧比例）；
## 重排后照旧不接焦点，收起的船况卡仍收着。
func _rescale() -> void:
	if not visible:
		return
	if not _held:
		var detail := stack.depth() == 2
		_rebuild()
		if visible and detail and stack.depth() == 1:
			_open_detail(_current)
		return
	var confirming := stack.veil.visible
	var card_shown := is_instance_valid(_card) and _card.visible
	_held = false
	_rebuild()
	_held = true
	if _card != null:
		_card.visible = card_shown
	_freeze()
	if confirming:
		keeps_for(&"confirm")


## A3 船-11（定稿帧 22）：卖船名单选完留着时，清单确认卡出来也不收名单，名单垫在卡下、不重排；
## 手机修理报价同样以只读名单为底，完好船的对白单独显示。
func keeps_for(kind: StringName) -> bool:
	if not (_held and kind == &"confirm" and _spec != null):
		return false
	if _spec.id not in [SELL_SHIP, FIGUREHEAD] and not (stack.depth() and _spec.id == REPAIR_SHIP):
		return false
	if _card != null:
		_card.hide()
	else:
		# 清单确认由 GameUi 接管，复用同一枚幕，置于冻结名单之上。
		stack.veil.move_to_front()
		stack.veil.show()
	return true


func spec() -> PickListSpec:
	return _spec


func current() -> int:
	return _current


func card() -> HdPickCard:
	return _card


func rows() -> Array[Button]:
	return _rows


func action_buttons() -> Array[Button]:
	return _action_buttons


func handle_input(event: InputEvent) -> bool:
	if _held:
		return false
	if stack.handle_input(event):
		return true
	if stack.depth() == 2:
		return _detail_input(event)
	return _list_input(event) if not _rows.is_empty() else false


func _list_input(event: InputEvent) -> bool:
	if _frame_scroll != null and _frame_scroll.page_key(event):
		return true
	for action: StringName in [&"app_up", &"app_down"]:
		if GameInputActions.pressed(event, action, true):
			_step(-1 if action == &"app_up" else 1)
			return true
	for action: StringName in [&"app_left", &"app_right"]:
		if GameInputActions.pressed(event, action, true):
			if stack.depth() == 1 and action == &"app_right":
				_open_detail(_current)
			else:
				_toggle_side(action == &"app_right")
			return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		var focused: Button = get_viewport().gui_get_focus_owner() as Button
		if stack.depth() == 1:
			_open_detail(_current)
		elif focused in _action_buttons:
			if not focused.disabled:
				focused.pressed.emit()
		else:
			_submit_row(_current)
		return true
	return false


func _k() -> float:
	return _art_scale


func _rebuild() -> void:
	if not visible or _spec == null or _held:
		return
	HdNumberGhost.release(host)
	var room := work_area(host)
	_art_scale = minf(UiScale.ui_unit() / 1.5, room.size.x / 980)
	var k := _k()
	var keep: int = _current if _current >= 0 else _preselect
	_build_scroll()
	_rows.clear()
	var gap := UiScale.ui_px(2 if UiScale.is_compact() else 4)
	var single := UiScale.ui_px(48)
	# 桌面单行名单只在整组能多放下时收缝，再按需收行高。触屏仍保留 48dp。
	if not UiScale.mobile_layout:
		var safe := DisplayLayout.control_safe_rect(get_viewport_rect().size)
		var cap := UiScale.popup_limit(HdOverlayCard.Role.OVERVIEW, safe.size, room.size)
		var available := cap.y - 2 * UiScale.popup_pad()
		var count := maxi(1, _spec.options.size())
		var dense_gap := UiScale.ui_px(1)
		var fit := floori((available + dense_gap) / count) - dense_gap
		var minimum := maxf(UiScale.ui_px(44), UiScale.target())
		if UiScale.touch_probe.call():
			minimum = maxf(minimum, ceili(48 * UiScale.device_factor))
		if count * (single + gap) - gap > available and fit >= minimum:
			gap = dense_gap
			single = mini(single, fit)
	_list.add_theme_constant_override(&"separation", gap)
	for index: int in _spec.options.size():
		var row: Button = _row(index, k, single)
		_list.add_child(row)
		_rows.append(row)
	_current = -1
	var first: int = keep if keep >= 0 and keep < _rows.size() else _first_enabled()
	if _panel is HdOverlayCard:
		var sheet := _panel as HdOverlayCard
		if not _rows.is_empty():
			sheet.initial_focus = _rows[first]
		stack.push(sheet, host.cancel)
		stack.veil.hide()
		_scroll.follow_focus = false
		_focus_row(first)
		_layout()
		_layout.call_deferred()
		return
	var paper := ParchmentSkin.panel(_art, k)
	paper.set_content_margin_all(UiScale.popup_pad())
	_panel.add_theme_stylebox_override(&"panel", paper)
	if not is_instance_valid(_back) or _back.get_parent() != self:
		_back = Button.new()
		_back.name = "PickBack"
		_back.pressed.connect(host.cancel)
		add_child(_back)
	_back.visible = _spec.cancellable
	if _back.visible:
		place_back(host, _back, host.label(_spec.title) if _spec.title != null else "")
	_card.dress(_art, k)
	_card.labeler = host.label
	_focus_row(first)
	_layout()
	if not _rows.is_empty():
		_frame_scroll.reveal_later(_rows[first])


func _first_enabled() -> int:
	for index: int in _spec.options.size():
		if _spec.options[index].enabled:
			return index
	return 0


func _row(index: int, k: float, single: int) -> Button:
	var option: MenuOption = _spec.options[index]
	var data: Dictionary = _spec.row(index)
	if UiScale.is_compact():
		return _mobile_row(index, option, data)
	var room_width := work_area(host).size.x
	var stacked := (
		data.has("value")
		and (
			room_width < UiScale.ui_px(540) or (data.has("ship_type") and UiScale.user_factor > 1.0)
		)
		and not data.has("sub")
	)
	var tall: bool = stacked or data.has("sub") or data.has("bar") or data.has("tag")
	var row: HdListRow = HdListRow.make(_art, "", k)
	row.name = "Row%d" % index
	var height := UiScale.ui_px(60) if tall else single
	row.custom_minimum_size.y = maxf(height, UiScale.target())
	row.disabled = false
	var box: HBoxContainer = row.get_child(0)
	box.offset_left = UiScale.ui_px(8)
	box.offset_right = -UiScale.ui_px(6)
	box.add_theme_constant_override(&"separation", UiScale.ui_px(6))
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()
	var picture: Texture2D = _row_picture(data)
	var narrow := room_width < UiScale.ui_px(420)
	if narrow or (data.has("person") and room_width < UiScale.ui_px(540)):
		picture = null
	if picture != null and data.get("person") != null:
		# 定稿帧 05：名单行首的小头像也带方框。
		var face: Control = HdPickCard.framed(
			_art, picture, Vector2.ONE * minf(UiScale.ui_px(38), 64 * k)
		)
		face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.add_child(face)
	elif picture != null:
		var rect: TextureRect = TextureRect.new()
		rect.name = "Picture"
		rect.texture = picture
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.custom_minimum_size = Vector2.ONE * minf(UiScale.ui_px(38), 64 * k)
		rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(rect)
	var text: VBoxContainer = VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.add_theme_constant_override(&"separation", roundi(4 * k))
	box.add_child(text)
	var ink: Color = ParchmentSkin.INK if option.enabled else ParchmentSkin.MUTED
	var head: HBoxContainer = HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_child(head)
	var title: Label = HdWidgets.line(head, host.label(option.label), 28, ink, k, true)
	title.name = "Name"
	title.add_theme_font_size_override(
		&"font_size", ParchmentSkin.type_px(13 if narrow and data.has("person") else 15)
	)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TextFit.apply(title, TextFit.Mode.ELLIPSIS)
	var tight := room_width < UiScale.ui_px(355) or UiScale.user_factor > 1
	if data.has("person") and (not data.has("sub") or tight):
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title.max_lines_visible = 2
		if tight:
			row.custom_minimum_size.y = UiScale.ui_px(72)
			title.max_lines_visible = 2 if data.has("sub") else 3
			title.add_theme_font_size_override(&"font_size", UiScale.ui_px(13 if narrow else 15))
	elif tight:
		TextFit.fit_line(title, ParchmentSkin.type_px(15))
	var lower := HBoxContainer.new() if stacked else null
	if stacked:
		lower.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lower.add_theme_constant_override(&"separation", UiScale.ui_px(4))
		text.add_child(lower)
	if data.has("value"):
		var warn: bool = data.get("warn", false) == true
		var tone: Color = ParchmentSkin.MUTED if data.get("muted", false) == true else ink
		var value: Label = HdWidgets.line(
			lower if stacked else head,
			_text(data["value"]),
			26,
			WARN_INK if warn else tone,
			k,
			true
		)
		value.name = "Value"
		value.add_theme_font_size_override(
			&"font_size", ParchmentSkin.type_px(13 if stacked else 15)
		)
		if stacked:
			value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			TextFit.apply(value, TextFit.Mode.SHRINK)
	if data.has("sub") or data.has("bar"):
		var line := lower if stacked else HBoxContainer.new()
		if not stacked:
			line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			line.add_theme_constant_override(&"separation", roundi(16 * k))
			text.add_child(line)
			var sub: Label = HdWidgets.line(
				line, _text(data.get("sub", "")), 22, ParchmentSkin.MUTED, k
			)
			sub.name = "Sub"
			sub.add_theme_font_size_override(&"font_size", ParchmentSkin.type_px(13))
			if _spec.id == TEACHING and option.enabled:
				sub.add_theme_color_override(&"font_color", ParchmentSkin.INK)
			sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			TextFit.apply(sub, TextFit.Mode.ELLIPSIS)
		if data.has("bar"):
			line.add_child(_ship_bar(data, k, float(UiScale.ui_px(25)) if stacked else 96 * k))
	if data.has("tag"):
		var tags: HBoxContainer = HBoxContainer.new()
		tags.name = "Tag"
		tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
		HdWidgets.tag(tags, _art, _text(data["tag"]), &"paper", k)
		text.add_child(tags)
	# HdListRow 的墨色跟随读 _name/_trail：换成这里新建的标签（原标签已删）。不可选的行（船-13“已装备”）
	# 名字保持淡墨，不交给行改回深墨（主导 11-21：定稿帧 25 整行淡墨）。
	row._name = title if option.enabled else null
	# 淡墨数值（“完好”）不交给行去改墨色。
	row._trail = (
		(
			null
			if data.get("muted", false) == true
			else (lower if stacked else head).get_node_or_null(^"Value")
		)
		as Label
	)
	row.focus_entered.connect(_show_if_moved.bind(index))
	row.pressed.connect(
		func() -> void:
			if _armed == index:
				_submit_row(index)
			else:
				_focus_row(index)
	)
	return row


func _row_picture(data: Dictionary) -> Texture2D:
	if _art == null:
		return null
	var person: Person = data.get("person")
	if person != null:
		var face: StringName = PortraitIds.person(person, PortraitIds.nation(person, Callable()))
		var found: Texture2D = DialogMedallion.face_for(_art, face)
		if found != null:
			return found
	if data.has("ship_type"):
		var type_id: int = data.ship_type
		return ShipArt.thumbnail(_art, type_id)
	var icon: String = str(data.get("icon", ""))
	return UiSkinHd.texture(_art, icon) if not icon.is_empty() else null


func _focus_row(index: int) -> void:
	if index < 0 or index >= _rows.size():
		return
	_armed = index
	_rows[index].grab_focus()
	_frame_scroll.reveal_later(_rows[index])
	# 无头或没进树时 grab_focus 不发信号，直接换卡。
	if _current != index:
		_show(index)


func _show_if_moved(index: int) -> void:
	if is_instance_valid(_spec) and _current != index and index < _rows.size():
		_show(index)


func _step(delta: int) -> void:
	if _rows.is_empty():
		return
	_focus_row(clampi(_current + delta, 0, _rows.size() - 1))


## 在名单与卡内动作钮之间切换；没有动作钮时不动。
func _toggle_side(to_card: bool) -> void:
	var enabled: Array[Button] = _action_buttons.filter(
		func(b: Button) -> bool: return not b.disabled
	)
	if to_card and not enabled.is_empty():
		enabled[0].grab_focus()
	elif not to_card:
		_focus_row(_current)


func _show(index: int) -> void:
	_current = index
	_paint_rows()
	if _card == null:
		return
	var option: MenuOption = _spec.options[index]
	_card.clear()
	var fill: Callable = _fills.get(_spec.detail, Callable())
	if fill.is_valid():
		fill.call(_card, option, host)
	else:
		_card.heading(host.label(option.label), null, &"picture")
		if option.note != null:
			_card.lines([host.label(option.note)], true)
	if _panel is HdOverlayCard:
		return
	_build_actions(option)
	_layout.call_deferred()
	_settle()


## 折行标签要等一帧拿到宽度才算出行数，卡的最小高度随后才变：下一帧再按最小高度摆一次。
func _settle() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if visible:
		_layout()


func _build_actions(option: MenuOption, detail: HdOverlayCard = null) -> void:
	for button: Button in _action_buttons:
		button.get_parent().remove_child(button)
		button.queue_free()
	_action_buttons.clear()
	var actions := _spec.actions
	if detail != null and actions.is_empty():
		var pick := (
			_spec.hint_pick if _spec.hint_pick != null else TextRef.ui("shipyard.material.pick")
		)
		actions = [MenuOption.make(-1, pick)]
	for action: MenuOption in actions:
		var button: Button = Button.new()
		button.name = "Action%d" % action.value
		button.text = host.label(action.label)
		button.disabled = not option.enabled or not action.enabled
		var value: int = action.value
		button.pressed.connect(func() -> void: _submit_row(_current, value))
		MenuFocus.follow_pointer(button)
		var style := &"brass" if _action_buttons.is_empty() else &"ivory"
		if detail != null:
			detail.add_action(button, style)
			if not button.disabled and detail.initial_focus == null:
				detail.initial_focus = button
		else:
			HdWidgets.dress_action(button, _art, style, ParchmentSkin.type_px(16))
			_card.actions.add_child(button)
		_action_buttons.append(button)
	_card.actions.visible = detail == null and not _action_buttons.is_empty()


func _paint_rows() -> void:
	for i: int in _rows.size():
		var selected := i == _current
		if _rows[i].get_meta(&"picked", not selected) != selected:
			_rows[i].set_meta(&"picked", selected)
			HdWidgets.dress_row(_rows[i], _art, selected)


func on_card() -> bool:
	var focused: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	return focused != null and focused in _action_buttons


## 提示条（FacilityChrome 用）：换行、选行的动作名按名单给，有卡内动作钮时加“←→ 按钮”。
func hint_words(word: Callable) -> Array[String]:
	var move: String = (
		host.label(_spec.hint_move)
		if _spec != null and _spec.hint_move != null
		else word.call("hud.hint.select")
	)
	var pick: String = (
		host.label(_spec.hint_pick)
		if _spec != null and _spec.hint_pick != null
		else word.call("hud.hint.confirm")
	)
	var buttons: String = word.call("hud.hint.buttons") if not _action_buttons.is_empty() else ""
	return [move, pick, buttons]


func _submit_row(index: int, action: int = -1) -> void:
	if _held or not host.active or index < 0 or index >= _spec.options.size():
		return
	var option: MenuOption = _spec.options[index]
	if not option.enabled:
		return
	host.submit(PickListSpec.answer(option.value, action))


func _layout() -> void:
	if not visible or _spec == null:
		return
	var area := work_area(host)
	if _panel is HdOverlayCard:
		stack.layout()
		return
	if _back != null and _back.visible:
		var bottom := area.end.y
		area.position.y = maxf(area.position.y, _back.get_global_rect().end.y + UiScale.ui_px(4))
		area.end.y = bottom
	# 桌面提示带随字号一起增高，工作区已经留过基准的 56 单位。
	if not UiScale.mobile_layout and UiScale.user_factor > 1.0:
		area.size.y -= UiScale.ui_px(56 * (UiScale.user_factor - 1.0))
	var gap := UiScale.ui_px(8)
	var safe := DisplayLayout.control_safe_rect(get_viewport_rect().size)
	var cap := UiScale.popup_limit(HdOverlayCard.Role.OVERVIEW, safe.size, area.size)
	area.size.y = cap.y
	var width := cap.x - gap
	var card_width := roundf(width * 0.54)
	if _spec.id == TEACHING and width < UiScale.ui_px(400):
		# 单钮仍保留 2.8 倍牌高，腾出左列放长姓名与学习状态。
		card_width = maxf(UiScale.ui_px(164), roundf(width * 0.46))
	if _action_buttons.size() >= 2:
		var need := _card.action_minimum(_action_buttons.size())
		var columns := _action_buttons.size() if width - need >= UiScale.ui_px(170) else 2
		card_width = maxf(card_width, _card.action_minimum(columns))
	_card.fit(card_width, area.size.y, _action_buttons)
	var list_width := width - _card.size.x
	var frame := _panel.get_theme_stylebox(&"panel").get_minimum_size()
	var limit := area.size.y - frame.y
	_scroll.custom_minimum_size = Vector2(0, whole_rows(_list, limit))
	_panel.size = Vector2(list_width, 0)
	_panel.global_position = area.position
	_card.global_position = area.position + Vector2(_panel.size.x + gap, 0)


func _text(value: Variant) -> String:
	if value is TextRef:
		var ref: TextRef = value
		return host.label(ref)
	return str(value)


func _ship_bar(data: Dictionary, k: float, width: float) -> HdProgressBar:
	var amount: Vector2i = data.bar
	var bar := HdProgressBar.new()
	bar.name = "Bar"
	# 普通名单仍按耐久过半判断，酒馆只按必要水手分级。
	var color := "red" if amount.x * 2 < amount.y else "green"
	if data.has("crew_max"):
		color = ShipPickCard.crew_color(data)
		bar.empty_warn = true
	bar.set_art(_art, color)
	bar.fit(k)
	bar.bar_width(width)
	bar.value_label.visible = data.has("crew_max")
	if bar.value_label.visible:
		bar.warn_low = false
		bar.ink = HdPickCard.WARN_INK if amount.x == 0 else ParchmentSkin.INK
		bar.value_label.add_theme_font_size_override(&"font_size", ParchmentSkin.type_px(13))
		bar.value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		bar.value_label.custom_minimum_size.x = UiScale.ui_px(52)
	bar.set_value(amount.x, amount.y)
	return bar


## 紧凑名单只占立绘肩线左侧的整幅工作区。价格、状态、耐久始终同行。
func _mobile_row(index: int, option: MenuOption, data: Dictionary) -> Button:
	var row := Button.new()
	row.name = "Row%d" % index
	row.custom_minimum_size.y = maxf(UiScale.ui_px(48), UiScale.target())
	row.set_meta(&"focus_key", StringName(str(option.value)))
	var box := HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = UiScale.ui_px(8)
	box.offset_right = -UiScale.ui_px(8)
	box.add_theme_constant_override(&"separation", UiScale.ui_px(8))
	var picture := _row_picture(data)
	if picture != null:
		var side := Vector2.ONE * UiScale.ui_px(44)
		var face: Control
		if data.has("person"):
			face = HdPickCard.framed(_art, picture, side)
		else:
			var icon := TextureRect.new()
			icon.name = "Picture"
			icon.texture = picture
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.custom_minimum_size = side
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			face = icon
		face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.add_child(face)
	var ink := ParchmentSkin.INK if option.enabled else ParchmentSkin.NOTE
	var title := _cell(box, "Name", host.label(option.label), ink, 16)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TextFit.fit_line(title, ParchmentSkin.type_px(16))
	# 矮屏大字优先保证头像、全名、价格和学习条件，次要信息仍可在详情查看。
	var tight := work_area(host).size.x < UiScale.ui_px(340 * UiScale.user_factor)
	if data.has("sub") and (not tight or not data.has("ship_type")):
		var sub := _cell(box, "Sub", _text(data.sub), ink, 14)
		if data.has("ship_type"):
			sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			TextFit.apply(sub, TextFit.Mode.ELLIPSIS)
	elif data.has("tag"):
		_cell(box, "Tag", _text(data.tag), ParchmentSkin.NOTE, 14)
	elif data.has("tags") and not tight:
		var tags: Array = data.tags
		if not tags.is_empty():
			_cell(box, "Level", _text(tags[-1]), ParchmentSkin.NOTE, 14)
	if data.has("bar") and (not tight or data.has("crew_max")):
		box.add_child(_ship_bar(data, UiScale.ui_unit() / 1.5, UiScale.ui_px(54)))
	if data.has("value"):
		var tone := ParchmentSkin.NOTE if data.get("muted", false) else ink
		var value := _text(data.value)
		# 船名和报价同排时用精确金币，卖船详情仍保留完整收购说明。
		if data.has("ship_type") and data.value is TextRef:
			var ref: TextRef = data.value
			if ref.id in [&"ui:trade.coins", &"ui:shipyard.sell.offer"] and not ref.args.is_empty():
				var price: int = ref.args[0]
				value = (
					DisplayFormat.money(price) + (" 金幣" if UiSkinHd.locale == &"zh_Hant" else " 金币")
				)
		_cell(box, "Value", value, WARN_INK if data.get("warn", false) else tone, 15)
	row.focus_entered.connect(_show_if_moved.bind(index))
	row.pressed.connect(_open_detail.bind(index))
	return row


func _cell(box: HBoxContainer, key: String, text: String, ink: Color, units: int) -> Label:
	var label := Label.new()
	label.name = key
	label.text = text
	ParchmentSkin.text(label, ink, ParchmentSkin.type_px(units), units >= 15)
	box.add_child(label)
	return label


func _open_detail(index: int) -> void:
	if _held or not host.active or stack.depth() != 1 or index < 0 or index >= _rows.size():
		return
	_focus_row(index)
	var option := _spec.options[index]
	var data := _spec.row(index)
	var title := host.label(option.label) if _spec.detail == &"ship" else _title()
	var detail := HdOverlayCard.new(_art, title, host.label(TextRef.ui("common.back")))
	detail.name = "PickDetail"
	detail.slim = true
	detail.preferred_units = 396
	_card = HdPickCard.new()
	detail.content_root.add_child(_card)
	_card.dress(_art, UiScale.ui_unit() / 1.5)
	_card.labeler = host.label
	_show(index)
	if data.has("sub"):
		_card.lines([_text(data.sub)])
	elif data.has("tag"):
		_card.lines([_text(data.tag)])
	# 卖船、船首像的详情已有价格行。已装备等状态仍需另列。
	if data.has("value") and (not _card.body.has_node(^"Total") or data.get("muted", false)):
		_card.lines([_text(data.value)])
	_card.embed()
	detail.footer_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_build_actions(option, detail)
	stack.push(detail, _close_detail, str(option.value))


func _close_detail() -> void:
	_action_buttons.clear()
	_card = null
	stack.pop()
	stack.veil.hide()


func _detail_input(event: InputEvent) -> bool:
	var focused := get_viewport().gui_get_focus_owner() as Button
	var scroll := stack.top().scroll
	for action: StringName in [&"app_up", &"app_down"]:
		if GameInputActions.pressed(event, action, true):
			scroll.scroll_vertical += UiScale.ui_px(-48 if action == &"app_up" else 48)
			return true
	for action: StringName in [&"app_left", &"app_right"]:
		if GameInputActions.pressed(event, action, true):
			var index := _action_buttons.find(focused)
			for step: int in _action_buttons.size():
				index = posmod(index + (-1 if action == &"app_left" else 1), _action_buttons.size())
				if not _action_buttons[index].disabled:
					_action_buttons[index].grab_focus()
					break
			return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		if focused in _action_buttons and not focused.disabled:
			focused.pressed.emit()
		return true
	return false
