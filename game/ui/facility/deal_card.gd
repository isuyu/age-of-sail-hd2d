# A3 船-05 议价卡（定稿帧 23，用户 11-21 批）：子面板区的金额卡，不挂火漆。上半船图与船型、“新造　交期 N 天”，
# 细线下三行：要价（大字）、现有、付后；底部三钮：金“成交”（YES）、木“还价”（NO）、文字钮“算了”（取消）。
# 作答语义同原版：答“是”成交，答“否”进入议价；“算了”是现代新增的退出（直接退回，不说话、不付款）。
class_name DealCard
extends RefCounted

## 卡宽（1920 设计值，定稿帧 23）。
const WIDTH: float = 816.0
## 船图显示框。
const PICTURE: Vector2 = Vector2(180, 116)
const GAP: float = 16.0


## 船厂报价保留工匠对白。左栏只让顶栏，右栏还需避开齿轮。
static func _room(facility: FacilityView, safe: Rect2, right: bool) -> Rect2:
	var gap := ceilf(4 * UiScale.device_factor)
	var edge := safe.size * 0.055
	var room := Rect2(safe.position + edge, safe.size - 2 * edge)
	var top := room.position.y
	if facility.hd_bar.visible:
		top = maxf(top, facility.hd_bar.get_global_rect().end.y + gap)
	if right:
		top = maxf(top, safe.position.y + PreferenceGear.bottom() + gap)
	var bottom := room.end.y
	if facility.dialogue.visible:
		bottom = minf(bottom, facility.dialogue.get_global_rect().position.y - gap)
		if right:
			for badge: Control in [facility.nameplate, facility.medallion]:
				# PopupClearance 可暂时隐藏整层；下一轮排版仍须避开本来可见的名牌。
				if badge.visible:
					bottom = minf(bottom, badge.get_global_rect().position.y - gap)
	return Rect2(room.position.x, top, room.size.x, bottom - top)


## 狭屏的标题和操作各需一行触点，留不下三行报价时改为左右两栏。
static func _split(room: Rect2) -> bool:
	return UiScale.is_compact() and room.size.y < 3.6 * HdNumberInput.touch_side()


static func fit_scale(facility: FacilityView, safe: Rect2, requested: float) -> float:
	var room := _room(facility, safe, true)
	# 固定脚部触控高度，船图、三行金额、分隔线和内边距按设计高度收紧。
	# 标题同行的“算了”也有触控下限。船图小于该高度时，头尾要各扣一行。
	var touch := HdNumberInput.touch_side()
	var free := room.size.y - touch
	var height := minf(free / 356.0, (free - touch) / 260.0)
	if _split(room):
		# 左栏船图、三行金额和“算了”，右栏两枚按钮独立占高。
		height = free / 296.0
	var width := safe.size.x * 0.5 / WIDTH
	return minf(requested, minf(width, maxf(0.5, height)))


static func build(view: ConfirmCardView, k: float) -> void:
	var spec: ConfirmCardSpec = view._spec
	var host: GameUi = view.host
	var column: VBoxContainer = view._column
	var tight := UiScale.is_compact() and view._in_facility()
	var split: HBoxContainer
	if UiScale.mobile_layout and view._in_facility():
		var safe := DisplayLayout.control_safe_rect(view.get_viewport_rect().size)
		if _split(_room(host.facility_view, safe, true)):
			split = HBoxContainer.new()
			split.add_theme_constant_override(&"separation", ceili(26 * k))
			column.add_child(split)
			column = VBoxContainer.new()
			column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			split.add_child(column)
	var spacing := 8 if tight else 10
	column.add_theme_constant_override(&"separation", roundi((3 if split else spacing) * k))
	var head: HBoxContainer = HBoxContainer.new()
	head.name = "DealHead"
	head.add_theme_constant_override(&"separation", roundi((16 if tight else 100) * k))
	# 定稿帧 23：左上一张小船图（墨线稿），船型名与小字在它右侧；不放大（船况卡那张大图另有规格）。
	var picture: TextureRect = TextureRect.new()
	picture.name = "Picture"
	picture.texture = ShipArt.picture(view._art, spec.deal_ship_type)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = (Vector2(150, 96) if tight else PICTURE) * k
	head.add_child(picture)
	var names: VBoxContainer = VBoxContainer.new()
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var title: Label = Label.new()
	title.name = "DealTitle"
	title.text = view._name()
	ParchmentSkin.text(title, ParchmentSkin.INK, ceili(36 * k), true)
	names.add_child(title)
	if spec.deal_sub != null:
		var sub: Label = Label.new()
		sub.name = "DealSub"
		sub.text = host.label(spec.deal_sub)
		ParchmentSkin.text(sub, ParchmentSkin.MUTED, ceili(26 * k))
		names.add_child(sub)
	head.add_child(names)
	column.add_child(head)
	if split == null:
		view._rule(k)
	var asking: String = host.label(DisplayFormat.purse(spec.amount))
	_row(column, host.label(spec.caption), asking, 40, ParchmentSkin.INK, k, "DealAsking")
	_row(
		column,
		host.label(TextRef.ui("shipyard.deal.cash")),
		host.label(DisplayFormat.purse(spec.money)),
		28,
		ParchmentSkin.INK,
		k,
		"DealCash"
	)
	var after_ink: Color = ConfirmCardView.SHORT_INK if spec.money_after < 0 else ParchmentSkin.INK
	_row(
		column,
		host.label(TextRef.ui("shipyard.deal.after")),
		host.label(DisplayFormat.purse(spec.money_after)),
		28,
		after_ink,
		k,
		"DealAfter"
	)
	_footer(view, k, head if tight else null, split, column)
	if UiScale.mobile_layout and view._in_facility():
		_settle(view, head, k, asking)


## 设施按整页报价延迟撑高，等正文拿到预留后的实际宽度再收紧卡片。
static func _settle(view: ConfirmCardView, head: Control, k: float, asking: String) -> void:
	var yard := view.host.facility_view
	var box := yard._text_box
	if is_instance_valid(box) and box.active:
		box.advance_side = HdNumberInput.touch_side()
		box.keep_word = asking
		box._layout()
		box._redraw_cells()
	await view.get_tree().process_frame
	if not is_instance_valid(head) or not head.is_visible_in_tree() or not view._in_facility():
		return
	if is_instance_valid(box) and box.active and box.advance_side > 0:
		yard.fit_text(box)
	if view._k() < k - 0.001:
		view._rescale()
	else:
		view._fit()


static func _row(
	column: VBoxContainer,
	caption: String,
	value: String,
	size: int,
	ink: Color,
	k: float,
	name: String
) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = name
	var left: Label = Label.new()
	left.text = caption
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ParchmentSkin.text(left, ParchmentSkin.MUTED, ceili(28 * k))
	row.add_child(left)
	var right: Label = Label.new()
	right.text = value
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ParchmentSkin.text(right, ink, ceili(size * k), size > 28)
	row.add_child(right)
	column.add_child(row)


## 三钮：金钮“成交”、木钮“还价”固定样式（不随焦点换金钮），“算了”是带下划线的文字钮。
static func _footer(
	view: ConfirmCardView,
	k: float,
	head: HBoxContainer,
	split: HBoxContainer,
	column: VBoxContainer
) -> void:
	var spec: ConfirmCardSpec = view._spec
	var host: GameUi = view.host
	var row: BoxContainer = VBoxContainer.new() if split else HBoxContainer.new()
	row.name = "DealButtons"
	row.add_theme_constant_override(&"separation", roundi((24 if split else 40) * k))
	view._yes = view._button(host.label(spec.accept), ConfirmCardSpec.YES)
	view._yes.name = "DealYes"
	ParchmentSkin.button(view._yes, view._art, "primary", ceili(30 * k))
	var minimum: Vector2 = Vector2(190 * k, UiScale.menu_height(52 * k))
	if UiScale.mobile_layout:
		minimum = UiScale.pill_minimum(maxf(minimum.y, HdNumberInput.touch_side()), 2.2, minimum.x)
	view._yes.custom_minimum_size = minimum
	row.add_child(view._yes)
	view._no = view._button(host.label(spec.haggle), ConfirmCardSpec.NO)
	view._no.name = "DealNo"
	ParchmentSkin.button(view._no, view._art, "step", ceili(30 * k))
	view._no.custom_minimum_size = minimum
	row.add_child(view._no)
	var dismiss_row: BoxContainer = head if head != null else row
	if head != null:
		row.alignment = BoxContainer.ALIGNMENT_CENTER
	if split:
		dismiss_row = column
		split.add_child(row)
	else:
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dismiss_row.add_child(spacer)
		column.add_child(row)
	var dismiss: Button = Button.new()
	dismiss.name = "DealDismiss"
	dismiss.text = host.label(spec.dismiss)
	dismiss.flat = true
	if UiScale.is_tablet() or UiScale.is_compact():
		dismiss.custom_minimum_size = UiScale.pill_minimum(HdNumberInput.touch_side())
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus", &"hover_pressed"]:
		dismiss.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	dismiss.add_theme_font_override(&"font", UiSkinHd.font(false))
	dismiss.add_theme_font_size_override(&"font_size", ceili(30 * k))
	dismiss.add_theme_color_override(&"font_color", ParchmentSkin.MUTED)
	for state: StringName in [&"font_hover_color", &"font_focus_color", &"font_pressed_color"]:
		dismiss.add_theme_color_override(state, ConfirmCardView.AMOUNT_COLOR)
	dismiss.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	dismiss.pressed.connect(func() -> void: host.submit(Choice.cancel()))
	dismiss.mouse_entered.connect(dismiss.grab_focus)
	dismiss.draw.connect(func() -> void: _underline(dismiss))
	dismiss_row.add_child(dismiss)
	if head != null:
		dismiss.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if split:
		dismiss.size_flags_horizontal = Control.SIZE_SHRINK_CENTER


static func _underline(button: Button) -> void:
	var font: Font = button.get_theme_font(&"font")
	var size: int = button.get_theme_font_size(&"font_size")
	var width: float = font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var color: Color = button.get_theme_color(
		&"font_focus_color" if button.has_focus() else &"font_color"
	)
	var left: float = (button.size.x - width) * 0.5
	var base: float = (button.size.y + font.get_height(size)) * 0.5 - font.get_descent(size) + 3.0
	button.draw_line(
		Vector2(left, base), Vector2(left + width, base), color, maxf(1.0, size / 14.0)
	)


## 子面板区：贴在命令列快照右侧、顶边对齐（同数量卡落点规则 B）；没有快照时居中。
static func place(view: ConfirmCardView, safe: Rect2, k: float) -> void:
	HdNumberGhost.restore_root(view.host)
	var panel: PanelContainer = view._panel
	panel.size = Vector2(minf(WIDTH * k, safe.size.x), 0)
	var size: Vector2 = panel.size.max(panel.get_combined_minimum_size())
	var at: Vector2 = safe.get_center() - size * 0.5
	var facility: FacilityView = view.host.facility_view
	var ghost: Control = (
		facility.get_node_or_null(HdNumberGhost.NAME) as Control
		if is_instance_valid(facility)
		else null
	)
	if UiScale.mobile_layout and view._in_facility():
		var room := _room(facility, safe, true)
		var left := ghost.size.x + GAP * k if ghost != null else 0.0
		if _split(room):
			size.x = maxf(size.x, safe.size.x * 0.50)
		panel.size.x = minf(size.x, room.size.x - left)
		size = panel.size
		var x := roundf(room.get_center().x - (left + size.x) * 0.5)
		if ghost != null and facility.dialogue.visible and ghost.size.y > room.size.y:
			var limit := facility.dialogue.get_global_rect().position.x - ghost.size.x
			x = clampf(floorf(limit - 2), ceilf(safe.position.x + safe.size.x * 0.05), x)
		at = Vector2(x + left, room.get_center().y - size.y * 0.5).round()
		var column := _room(facility, safe, false)
		# 长报价撑高对白后，固定触点可能使卡片高于齿轮下方的空位。
		# 能排在齿轮左侧时，按实际卡高向上让开像章，底边向内取整。
		if size.y > room.size.y:
			var width := floorf(safe.end.x - PreferenceGear.slot_width() - at.x)
			if width >= panel.get_combined_minimum_size().x:
				panel.size.x = minf(size.x, width)
				at.y = maxf(ceilf(column.position.y), floorf(room.end.y - size.y))
		if ghost != null:
			# 保留已排好整行的快照。合组已按新倍率定位，阻止快照的通用监听再次等比放大。
			ghost.set_meta(&"ui_factor", UiScale.factor)
			var y := maxf(column.position.y, minf(at.y, column.end.y - ghost.size.y))
			ghost.global_position = Vector2(x, roundf(y))
	elif ghost != null:
		at = Vector2(ghost.position.x + ghost.size.x + UiScale.px(GAP), ghost.position.y)
	at.x = minf(at.x, safe.end.x - size.x)
	panel.position = Vector2(at.x, minf(at.y, safe.end.y - size.y))
