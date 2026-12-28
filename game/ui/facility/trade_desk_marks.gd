# 单货柜台的小标记：行情三角、读数闪金，以及短讯避让用的柜台范围。只画、只读，不改状态。
# 闪金同港内顶栏（#1480，HdTopBar）：亮暖淡金光斑垫在字下、四边羽化，0.4 秒渐隐，字保持墨色。
class_name TradeDeskMarks
extends RefCounted

const SystemPage = preload("res://game/ui/system_page.gd")


## 涨跌三角：rect 为 1920 设计像素（相对 parent），k 为界面倍率；change 为 0 不画。
static func triangle(parent: Control, rect: Rect2, k: float, change: int, color: Color) -> void:
	if change == 0:
		return
	var mark: Control = Control.new()
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.position = rect.position * k
	mark.size = rect.size * k
	parent.add_child(mark)
	mark.draw.connect(
		func() -> void:
			var size: Vector2 = mark.size
			var points: PackedVector2Array = (
				PackedVector2Array([Vector2(0, 0), Vector2(size.x, 0), Vector2(size.x / 2, size.y)])
				if change < 0
				else PackedVector2Array(
					[Vector2(0, size.y), Vector2(size.x, size.y), Vector2(size.x / 2, 0)]
				)
			)
			mark.draw_colored_polygon(points, color)
	)


## 读数刚变：在 label 底下垫一块闪金光斑（排在 label 之前，字画在上面），渐隐后自删；start 为起始强度（接着闪时小于 1）。
static func flash(label: Label, start: float = 1.0) -> Control:
	var glow: Control = Control.new()
	glow.name = "Flash"
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 光斑只盖住字（左对齐读数），两头各留半个字高。
	var font: Font = label.get_theme_font(&"font")
	var em: int = label.get_theme_font_size(&"font_size")
	var wide: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, em).x
	var pad: float = label.size.y * 0.5
	glow.position = label.position - Vector2(pad, 0)
	glow.size = Vector2(minf(label.size.x, wide) + pad * 2, label.size.y)
	var parent: Node = label.get_parent()
	parent.add_child(glow)
	parent.move_child(glow, label.get_index())
	var level: Array[float] = [start]
	glow.draw.connect(
		func() -> void:
			var area: Rect2 = Rect2(Vector2.ZERO, glow.size)
			var feather: float = area.size.y * HdTopBar.FLASH_FEATHER
			var steps: int = HdTopBar.FLASH_FEATHER_STEPS
			var alpha: float = 1.0 - pow(1.0 - HdTopBar.FLASH_ALPHA * level[0], 1.0 / steps)
			for layer: int in steps:
				var inner: Rect2 = area.grow(-feather / steps * layer)
				if inner.size.x <= 0.0 or inner.size.y <= 0.0:
					break
				glow.draw_rect(inner, Color(HdTopBar.FLASH_COLOR, alpha))
	)
	if glow.is_inside_tree():
		var tween: Tween = glow.create_tween()
		tween.tween_method(
			func(value: float) -> void:
				level[0] = value
				glow.queue_redraw(),
			start,
			0.0,
			HdTopBar.FLASH_SECONDS * start
		)
		tween.finished.connect(glow.queue_free)
	return glow


## 短讯要避开的菜单矩形：单货柜台在场取柜台板，否则取菜单面板；都不在为空。
static func menu_rect(ui: GameUi) -> Rect2:
	var desk: TradeDeskView = ui.trade_desk
	if ui.active and is_instance_valid(desk) and desk.visible and is_instance_valid(desk._board):
		var area: Rect2 = Rect2()
		for child: Node in desk._board.get_children():
			if child is Panel:
				var rect: Rect2 = (child as Panel).get_global_rect()
				area = rect if not area.has_area() else area.merge(rect)
		return area
	var panel: bool = ui.active and ui._panel.visible
	return Rect2(ui._panel.position, ui._panel.size) if panel else Rect2()


## 道具店同种道具只画一行，仍选原始首行且每次只卖一件。其余柜台保留分组与数量操作。
static func build_rows(desk: TradeDeskView) -> Control:
	var spec := desk._spec
	var scroll := desk._scroll
	var sell := spec.mode == &"shop_sell"
	var counts: Dictionary[int,int] = {}
	if sell:
		for line: TradeDeskRow in spec.rows:
			counts[line.key] = counts.get(line.key, 0) + 1

	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.add_theme_constant_override(&"separation", 0)
	rows.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var bar := scroll.get_v_scroll_bar()
	var resize_rows := func() -> void:
		var gutter := UiScale.ui_px(ParchmentSkin.GUTTER) if bar.visible else 0
		var width := bar.get_combined_minimum_size().x if bar.visible else 0.0
		rows.custom_minimum_size.x = floorf(scroll.size.x - width - gutter)
	bar.visibility_changed.connect(resize_rows)
	scroll.resized.connect(resize_rows)
	scroll.add_child(rows)
	var chosen: Control
	var indices: Array[int] = []
	for index: int in spec.rows.size():
		var line := spec.rows[index]
		if sell and not counts.has(line.key):
			continue
		if line.group != null:
			rows.add_child(desk._group_row(line))
		var count: int = counts.get(line.key, 1)
		var row := desk._goods_row(index, line, count)
		rows.add_child(row)
		counts.erase(line.key)
		indices.append(index)
		if index == spec.selected:
			chosen = row
	if not indices.is_empty():
		scroll.set_meta(&"shop_indices", indices)
		var controller := FrameScrollController.new()
		controller.name = "ShopScroll"
		controller.focus_on_hover = false
		controller.use_bar_only = true
		scroll.add_child(controller)
		controller.bind(
			scroll,
			rows,
			scroll,
			desk._art,
			func() -> bool: return desk.host.active and desk._ship_stack.depth() == 0
		)
		var first := rows.get_child(0) as Control
		# 卖出含不同高度的船名分组，按真实行位置处理吸附。
		controller.layout(desk._k, 0.0 if spec.market() else first.custom_minimum_size.y)
	FrameScrollController.dress_bar(bar, desk._art)
	resize_rows.call()
	return chosen


static func shop_navigation(desk: TradeDeskView, event: InputEvent) -> bool:
	if (
		desk._spec.market()
		or desk._spec.stage != &"trade"
		or not desk._scroll.has_meta(&"shop_indices")
	):
		return false
	var indices: Array[int] = desk._scroll.get_meta(&"shop_indices")
	for action: StringName in [&"app_up", &"app_down", &"app_page_up", &"app_page_down"]:
		if not GameInputActions.pressed(event, action, true):
			continue
		var step := -1 if action in [&"app_up", &"app_page_up"] else 1
		var at := indices.find(desk._spec.selected)
		if action in [&"app_page_up", &"app_page_down"]:
			var scroll := desk._scroll.get_node(^"ShopScroll") as FrameScrollController
			scroll.turn_page(step)
			at = roundi(float(desk._scroll.scroll_vertical) / scroll.pitch)
		else:
			at = posmod(at + step, indices.size())
		desk._pick(indices[at], true)
		return true
	return false


## 键盘换行或初开时把选中行滚进视野；鼠标点击刷新保留原滚动位置，避免滚轮列表跳回顶部。
static func restore_scroll(
	scroll: ScrollContainer, chosen: Control, list_top: int, ensure_visible: bool
) -> void:
	scroll.scroll_vertical = list_top
	if chosen != null and ensure_visible:
		scroll.ensure_control_visible.call_deferred(chosen)
	elif list_top > 0:
		scroll.set_deferred(&"scroll_vertical", list_top)


static func button_font(size: int, k: float) -> int:
	var px := ceili(size * k)
	return maxi(px, ceili(12 * UiScale.device_factor)) if UiScale.mobile_layout else px


static func item_kind(view: TradeDeskView, line: TradeDeskRow) -> String:
	var kind: String = view.host.label(line.category)
	if line.grade == null:
		return kind
	return kind + "　" + view._ui("item.grade") + " " + view.host.label(line.grade)


## 详情卡在价格下方的空白处展示同槽装备，保留说明文字的完整高度。
static func item_detail(view: TradeDeskView, line: TradeDeskRow) -> void:
	if line.category == null:
		return
	var board: Control = view._board
	var muted: Color = ParchmentSkin.MUTED
	view._label(board, item_kind(view, line), Rect2(922, 234, 328, 38), muted, 26).name = "ItemKind"
	if line.comparison == null:
		return
	var info: String = view.host.label(line.comparison)
	if line.current != null:
		info += "　" + view.host.label(line.current)
	view._label(board, info, Rect2(922, 428, 328, 58), ParchmentSkin.INK, 24).name = "GearCompare"


static func _unit_price(desk: TradeDeskView, coins: int) -> String:
	var service: TextService = desk.host.text_service
	return service.money(coins) if service != null else DisplayFormat.money(coins)


static func shop_price(desk: TradeDeskView, coins: int) -> void:
	var value: String = desk.host.label(DisplayFormat.purse(coins))
	var price: Label = desk._label(
		desk._board, value, Rect2(950, 356, 300, 66), ParchmentSkin.INK, 56, true, 2
	)
	TextFit.apply(price, TextFit.Mode.SHRINK, 0.45)
	price.name = "TradePrice"
	price.size.x = 300 * desk._k


## 中栏只留商品、持仓、单价和相对涨跌。
static func header(desk: TradeDeskView, line: TradeDeskRow) -> void:
	var board := desk._board
	var k := desk._k
	var top := 104.0 + UiScale.ui_px(5 if UiScale.is_compact() else 17) / k
	var room := TradeDeskNumber.ship_y(desk) / k - top
	var tight := room < 102
	var single := room * k < UiScale.ui_px(40 * maxf(1, UiScale.user_factor))
	var h := room if single else minf(59, room * 0.49)
	var side := minf(room, 54 if tight else 78)
	desk._icon(board, line, Rect2(613, top, side, side))
	var title := desk._label(
		board, desk.host.label(line.name), Rect2(704, top, 262, h), ParchmentSkin.INK, 39, true
	)
	title.name = "TradeTitle"
	TextFit.apply(title, TextFit.Mode.SHRINK, 0.55)
	title.size.x = 262 * k
	var key := "trade.unit_price" if desk._spec.buying() else "trade.port_price"
	var caption := desk._label(
		board, desk._ui(key), Rect2(968, top, 110, h), ParchmentSkin.NOTE, 24, false, 2
	)
	var price := desk._label(
		board,
		_unit_price(desk, line.price),
		Rect2(1080, top, 174, h),
		ParchmentSkin.INK,
		42,
		true,
		2
	)
	price.name = "TradePrice"
	TextFit.apply(price, TextFit.Mode.SHRINK)
	var font := price.get_theme_font(&"font")
	var amount := (
		font
		. get_string_size(
			price.text, HORIZONTAL_ALIGNMENT_LEFT, -1, price.get_theme_font_size(&"font_size")
		)
		. x
	)
	price.size.x = minf(amount + 1, 174 * k)
	price.position.x = 1254 * k - price.size.x
	caption.name = "TradeUnit"
	caption.position.x = price.position.x - caption.size.x - UiScale.ui_px(6)
	var held := desk._ui("trade.fleet_held", [line.held])
	if not desk._spec.buying():
		var ship := desk._spec.find_ship(line.ship_uid)
		held = desk._ui("trade.on_ship", [desk.host.label(ship.name), line.amount])
	var stock := desk._label(board, held, Rect2(704, top + h + 2, 310, h), ParchmentSkin.MUTED, 24)
	stock.visible = not single
	stock.name = "TradeStock"
	TextFit.apply(stock, TextFit.Mode.SHRINK)
	stock.size.x = 310 * k
	if single:
		return
	var change := line.rate - TradeDeskSpec.NORMAL_RATE
	var delta := desk._ui(
		"trade.vs_normal_up" if change >= 0 else "trade.vs_normal_down", [absi(change)]
	)
	delta = delta.replace("+", "▲").replace("−", "▼") if change != 0 else delta.replace("+", "")
	desk._label(
		board, delta, Rect2(1018, top + h + 2, 236, h), desk._change_color(change), 25, true, 2
	)


static func ship_labels(
	desk: TradeDeskView, card: Button, ship: TradeDeskShip, width: float, ink: Color
) -> void:
	var h := card.custom_minimum_size.y / desk._k
	var name: Label = desk._label(
		card, desk.host.label(ship.name), Rect2(14, h * 0.05, width - 28, h * 0.45), ink, 25, true
	)
	TextFit.apply(name, TextFit.Mode.SHRINK, 0.65)
	name.size.x = (width - 28) * desk._k
	# 720p 平铺三船时，两列四位数和货槽各需约 62 像素，优先收窄纸边而非缩字。
	var narrow := width * desk._k < 150
	var pad := 5.0 if narrow else 14.0
	var gap: float = 6.0 if narrow else (22.0 if UiScale.is_compact() else 8.0)
	var left: float = (width - 2 * pad - gap) * (0.5 if narrow else 0.48)
	var right: float = width - 2 * pad - gap - left
	var free: String = desk._ui("trade.ship_free", [ship.free])
	var used: String = desk._ui("trade.ship_slots", [ship.goods.size(), ship.slots])
	var space: Label = desk._label(card, free, Rect2(pad, h * 0.5, left, h * 0.43), ink, 24)
	var slots: Label = desk._label(
		card, used, Rect2(pad + gap + left, h * 0.5, right, h * 0.43), ink, 24, false, 2
	)
	if UiScale.is_tablet() and not ship.enabled:
		if ship.free <= 0:
			space.add_theme_color_override(&"font_color", TradeDeskView.BAD)
		if ship.goods.size() >= ship.slots:
			slots.add_theme_color_override(&"font_color", TradeDeskView.BAD)
	TextFit.apply(space, TextFit.Mode.SHRINK)
	TextFit.apply(slots, TextFit.Mode.SHRINK)
	space.size.x = left * desk._k
	slots.size.x = right * desk._k


## 从货单实际行宽排右侧两列，滚动条出现时一起内收。
static func row_text(
	desk: TradeDeskView, row: Button, line: TradeDeskRow, height: float, ink: Color, count: int
) -> void:
	if not desk._spec.market():
		preload("res://game/ui/facility/item_shop_shelf.gd").populate(desk, row, line, ink, count)
		return
	var title := desk.host.label(line.name)
	if line.amount >= 0:
		title = desk._ui("trade.row_amount", [title, line.amount])
	var k := desk._k
	var name_box := desk._label(row, title, Rect2(), ink, 31, true)
	name_box.name = "GoodsName"
	var price := desk._label(row, _unit_price(desk, line.price), Rect2(), ink, 32, true, 2)
	price.name = "GoodsPrice"
	var change := line.rate - TradeDeskSpec.NORMAL_RATE
	var color := desk._change_color(change)
	var text := desk._ui("trade.percent", [absi(change)]) if line.rate >= 0 else ""
	var rate := desk._label(row, text, Rect2(), color, 28, true, 2)
	rate.name = "GoodsRate"
	var arrow := Control.new()
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(arrow)
	if line.rate >= 0:
		triangle(arrow, Rect2(0, -8, 16, 16), k, change, color)
	for label: Label in [price, rate]:
		TextFit.apply(label, TextFit.Mode.SHRINK, 0.72)
	var badge: Control
	if line.tag != null:
		desk._tag(row, line, Rect2(0, 0, 86, 36))
		badge = row.get_child(-1) as Control
	elif _specialty(desk._spec, line):
		var tag := desk._label(
			row, desk._ui("trade.specialty"), Rect2(0, 0, 70, 36), UiSkinHd.CREAM, 22, true, 1
		)
		tag.name = "Specialty"
		HdWidgets.dress_seal(tag, desk._art, &"crimson")
		tag.size = Vector2(42, 20) * UiScale.ui_unit()
		badge = tag
	var place := func() -> void:
		if row.size.x < 1:
			return
		var h := height * k
		var right := row.size.x - 10 * k
		var lead := 80 * k
		var column := minf(96 * k, row.size.x * 0.17)
		rate.position = Vector2(right - 68 * k, 0)
		rate.size = Vector2(68 * k, h)
		arrow.position = Vector2(rate.position.x - 20 * k, h * 0.5)
		price.position = Vector2(right - 104 * k - column, 0)
		price.size = Vector2(column, h)
		var end := price.position.x - 6 * k
		name_box.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if badge != null and end - lead - badge.size.x < 32 * k * title.length():
			badge.position = Vector2(lead, h * 0.5)
			name_box.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		elif badge != null:
			end -= badge.size.x
			badge.position = Vector2(end, (h - badge.size.y) * 0.5)
			end -= 4 * k
		# 滚动条出现前后会分配两次行宽，重新从标准字号排起。
		TextFit.apply(name_box, TextFit.Mode.SHRINK, 0.72, ceili(31 * k))
		name_box.position = Vector2(lead, 0)
		name_box.size = Vector2(
			maxf(1, end - lead), h * 0.5 if badge != null and badge.position.x == lead else h
		)
		for label: Label in [price, rate]:
			TextFit.refresh(label)
		# 极长货名到缩字下限才换两行，保留统一的比价列。
		if name_box.size.x > 2 * 23 * k and TextFit.overflows(name_box):
			var px := maxi(16, floori(minf(23 * k, h / 3.2)))
			var font := name_box.get_theme_font(&"font")
			var wrapped := font.get_multiline_string_size(
				title, HORIZONTAL_ALIGNMENT_LEFT, name_box.size.x, px
			)
			if wrapped.y <= h and wrapped.x <= name_box.size.x:
				TextFit.apply(name_box, TextFit.Mode.WRAP)
				name_box.add_theme_font_size_override(&"font_size", px)
				name_box.size.y = h
	row.resized.connect(place)
	place.call()


static func _specialty(spec: TradeDeskSpec, line: TradeDeskRow) -> bool:
	for note: TextRef in spec.note:
		if note.id == &"ui:market.specialty" and note.args.size() >= 2:
			return note.args[0] == 5 and note.args[1] == line.goods_id
	return false


static func _short(desk: TradeDeskView) -> bool:
	return desk._card_rect.size.y * desk._k < UiScale.ui_px(260)


static func _summary_top(desk: TradeDeskView) -> float:
	if _short(desk):
		return (TradeDeskNumber.action_y(desk) - UiScale.ui_px(23)) / desk._k
	var height := UiScale.ui_px(40 if UiScale.is_compact() else 50)
	return (TradeDeskNumber.action_y(desk) - height) / desk._k


static func market_summary(desk: TradeDeskView) -> void:
	var base := _summary_top(desk)
	var pitch := (TradeDeskNumber.action_y(desk) / desk._k - base) / 2
	var after := "trade.after_buy" if desk._spec.buying() else "trade.after_sell"
	if _short(desk):
		var height := pitch * 2
		desk._label(
			desk._board,
			desk._ui("trade.total"),
			Rect2(605, base, 84, height),
			ParchmentSkin.NOTE,
			24
		)
		desk._total = desk._label(
			desk._board, "", Rect2(688, base, 162, height), TradeDeskView.AMOUNT, 26, true, 2
		)
		desk._label(
			desk._board, desk._ui(after), Rect2(874, base, 166, height), ParchmentSkin.NOTE, 24
		)
		desk._balance = desk._label(
			desk._board, "", Rect2(1036, base, 232, height), ParchmentSkin.INK, 26, true, 2
		)
		return
	for i in 2:
		var y := base + i * pitch
		var caption := desk._label(
			desk._board,
			desk._ui("trade.total" if i == 0 else after),
			Rect2(622, y, 172, pitch),
			ParchmentSkin.MUTED,
			26
		)
		var amount := desk._label(
			desk._board,
			"",
			Rect2(800, y, 450, pitch),
			TradeDeskView.AMOUNT if i == 0 else ParchmentSkin.INK,
			30 if i == 0 else 26,
			true,
			2
		)
		for label: Label in [caption, amount]:
			var font := label.get_theme_font(&"font")
			var px := label.get_theme_font_size(&"font_size")
			while px > 12 and ceilf(font.get_height(px)) > floorf(pitch * desk._k):
				px -= 1
			label.add_theme_font_size_override(&"font_size", px)
			label.size.y = floorf(pitch * desk._k)
		if i == 0:
			desk._total = amount
		else:
			desk._balance = amount


## 以成交卡为基准。手机优先留足两行触点，平板限制纸高，折叠屏保留右侧独立立绘列。
static func layout(desk: TradeDeskView) -> void:
	var safe := DisplayLayout.control_safe_rect(desk.get_viewport_rect().size)
	var bar := desk.host.facility_view.hd_bar
	var dpi := UiScale.device_factor
	var k := desk._k
	var top := safe.position.y
	if bar.is_visible_in_tree():
		top = bar.get_global_rect().end.y
	if UiScale.mobile_layout:
		var margin := ceilf(safe.size.x * (0.012 if UiScale.is_compact() else 0.024))
		top = ceilf(maxf(safe.position.y + 45 * dpi, top + 3 * dpi))
		var room := safe.end.y - top - ceilf(4 * dpi)
		var width := safe.size.x - margin * 2
		k = minf(width * 0.415 / TradeDeskView.CARD.size.x, room / 790)
		var h := minf(room, 1090 * k)
		var left := floorf(width * 0.32)
		var gap := roundf(12 * k)
		var center := safe.position.x + margin + left + gap
		desk._k = k
		# 宽手机让出足够空间给六个触点，窄屏优先保留店员独立列。
		var card := TradeDeskView.CARD
		if UiScale.is_compact() and desk._spec.market():
			var desired := minf(width * 0.398, 6 * ceilf(44 * dpi) + 90 * k)
			var extra := maxf(0, desired / k - card.size.x) * 0.5
			card = card.grow_individual(extra, 0, extra, 0)
		card.size.y = h / k
		desk._card_rect = card
		desk._board.position = (Vector2(center, top + (room - h) * 0.5) - card.position * k).round()
		desk._shelf_rect = Rect2(card.position.x - (left + gap) / k, 104, left / k, h / k)
	elif desk._board.position.y + 104 * k < top:
		desk._board.position.y = top - 104 * k + 5 * k
	# 货架可继续增行，操作卡按内容封顶。两者共用顶边。
	var max_height := (
		UiScale.ui_px(336) if desk._spec.market() else ceili(635 * k + UiScale.ui_px(60))
	)
	if not UiScale.is_compact():
		desk._card_rect.size.y = minf(desk._card_rect.size.y, max_height / k)
	var back := Button.new()
	back.name = "TradeBack"
	back.text = "← " + desk._ui("trade.back")
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(desk._give_up)
	var side := ceilf(44 * UiScale.ui_unit())
	back.size = Vector2(UiScale.ui_px(84), side)
	back.position = safe.position - desk._board.position
	back.add_theme_font_override(&"font", UiSkinHd.font(true))
	back.add_theme_font_size_override(&"font_size", button_font(26, k))

	desk._board.add_child(back)
	bar.place_back(
		back,
		desk._ui(
			(
				"trade.haggle"
				if desk._spec.stage == &"haggle"
				else ("trade.buy" if desk._spec.buying() else "trade.sell")
			)
		)
	)


static func notes(desk: TradeDeskView, bottom: float) -> float:
	var parts := PackedStringArray()
	for note: TextRef in desk._spec.note:
		parts.append(desk.host.label(note).strip_edges().replace("\n", " "))
	var width := desk._shelf_rect.size.x - 96
	var slot := Rect2(desk._shelf_rect.position.x + 48, bottom - 36, width, 36)
	var text := desk._label(desk._board, " · ".join(parts), slot, ParchmentSkin.NOTE, 26, false, 1)
	text.name = "TradeStatus"
	TextFit.apply(text, TextFit.Mode.SHRINK, 0.65)
	text.size.x = width * desk._k
	return bottom - 38


static func list_area(desk: TradeDeskView, buy: Button, sell: Button, end: float) -> void:
	var k := desk._k
	var scroll := desk._scroll
	var mobile := UiScale.mobile_layout
	var left := desk._shelf_rect.position.x + 32
	var width := desk._shelf_rect.size.x - 64
	var side := ceilf(44 * UiScale.ui_unit())
	var gap := UiScale.ui_px(6)
	for tab: Button in [buy, sell]:
		var chosen := (tab == buy) == desk._spec.buying()
		HdWidgets.dress_action(
			tab, desk._art, &"wood" if chosen else &"ivory", ParchmentSkin.type_px(15)
		)
		tab.size = Vector2(floorf((width * k - gap) * 0.5), side)
		tab.position = (
			Vector2(
				left * k + (tab.size.x + gap if tab == sell else 0.0),
				(106 if UiScale.is_compact() else 114) * k
			)
			. round()
		)
		for pair: Array in ParchmentSkin.STATES:
			var state: StringName = pair[0]
			var surface := tab.get_theme_stylebox(state) as HdSurface
			surface.inset_skin(Vector2(0, UiScale.ui_px(3)))
	var y := ceilf(buy.get_rect().end.y + (0.0 if mobile else 16 * k))
	scroll.position = Vector2(roundf(left * k), y)
	scroll.size = Vector2(floorf(width * k), floorf(end * k - y))
	scroll.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())


static func row_height(desk: TradeDeskView) -> float:
	var unit := UiScale.ui_unit()
	if not desk._spec.market():
		return ceilf(56 * unit)
	var room := desk._scroll.size.y
	var minimum := ceilf(44 * unit)
	var count := maxi(1, floori(room / minimum))
	return clampf(floorf(room / count), minimum, ceilf(48 * unit))


static func action(desk: TradeDeskView, button: Button, primary: bool) -> void:
	var h := TradeDeskNumber.action_height(desk._k)
	var pad := UiScale.ui_px(10 if UiScale.is_compact() else 20)
	var gap := UiScale.ui_px(8)
	var room := desk._card_rect.size.x * desk._k - pad * 2
	var compact := room < h * 5.2 + gap
	var band := Vector2(2.2, 3) if compact else Vector2(2.6, 3.6)
	var ideal := ParchmentSkin.action_width(button, roundi(h), band)
	var width := floorf(minf(ideal, (room - gap) * 0.5))
	var center := desk._card_rect.get_center().x * desk._k
	button.position = Vector2(
		center + (gap * 0.5 if primary else -gap * 0.5 - width), TradeDeskNumber.action_y(desk)
	)
	button.size = Vector2(width, h)


## 两格图例各自先留出完整数量，再把剩余空间给货名。
static func compact_legend(desk: TradeDeskView, line: TradeDeskRow, x: float, y: float) -> void:
	var ink: Color = ParchmentSkin.INK
	var number: String = desk._ui("trade.legend", ["", line.amount]).strip_edges()
	var amount: Label = desk._label(desk._board, number, Rect2(x, y, 0, 36), ink, 24, false, 2)
	amount.name = "LegendAmount%d" % line.key
	amount.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	amount.size.x = ceilf(amount.get_minimum_size().x)
	amount.position.x = (x + 156) * desk._k - amount.size.x
	var title: String = desk.host.label(line.name)
	var caption: Label = desk._label(desk._board, title, Rect2(x, y, 156, 36), ink, 24)
	caption.name = "LegendName%d" % line.key
	caption.size.x = maxf(0, 148 * desk._k - amount.size.x)
	TextFit.apply(caption, TextFit.Mode.ELLIPSIS)


## 实物小卡：卡底和实物图未入库时画纸底空卡，只显示名称。
static func thumbnail(
	desk: TradeDeskView, parent: Control, line: TradeDeskRow, rect: Rect2
) -> void:
	var card := Panel.new()
	card.name = "ItemCard"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var key := &"ui:hd2d.parchment.item_card_s"
	if FacilityView.indexed(desk._art, key):
		card.add_theme_stylebox_override(&"panel", ParchmentSkin.box(desk._art, "item_card_s"))
	else:
		card.add_theme_stylebox_override(&"panel", ParchmentSkin.well(desk._art))
	desk._put(card, rect)
	parent.add_child(card)
	var meta := {"item_id": line.key, "image_selector": line.image_selector}
	var image := ItemBagView.picture_for(desk._art, meta, false)
	var area := Rect2(Vector2.ZERO, card.size).grow(-ceilf(7 * desk._k))
	preload("res://game/ui/hud/item_book_skin.gd").picture(card, image, area)
