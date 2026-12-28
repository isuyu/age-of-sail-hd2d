# 单货柜台（用户 2026-11-05 选买卖方向 B，效果图 local/trade-ui/b_*）：HD 皮肤下接管 TradeDeskSpec。
# 左货单、中成交卡，店员留在画面；选货、选船、定量只改 spec，按下成交、讲价等才交回规则层。
# 坐标按 1920×1080 效果图，原点与倍率跟 FacilityView 同一套；每次收到规格或换货时重排。
class_name TradeDeskView
extends UiScreen

const ItemShopShelf = preload("res://game/ui/facility/item_shop_shelf.gd")
const LEFT: Rect2 = Rect2(16, 104, 540, 916)
const CARD: Rect2 = Rect2(568, 104, 738, 916)
const INNER_LEFT: float = 622.0
const INNER_RIGHT: float = 1250.0
const LIST: Rect2 = Rect2(54, 218, 464, 640)
const ROW_HEIGHT: float = 74.0
const SELL_ROW_HEIGHT: float = 60.0
const GROUP_HEIGHT: float = 44.0
const TAB: Vector2 = Vector2(130, 52)
const SHIP_GAP: float = 12.0
const GOOD: Color = Color8(62, 104, 58)
const BAD: Color = Color8(150, 50, 36)
const AMOUNT: Color = Color("7a4a12")
const NEUTRAL_TAG: Color = Color8(92, 80, 66)
## 实物小卡（用户 11-05 选样式 1，美术规格）：大卡放成交卡左上，小卡放货单行。
const ITEM_CARD: Rect2 = Rect2(622, 156, 270, 330)
const ITEM_ROW_HEIGHT: float = 86.0
const ITEM_THUMB: Rect2 = Rect2(8, 9, 68, 68)
const ITEM_NAME_X: float = 92.0
const CARD_PAPER: Color = Color8(214, 192, 146)
const CARD_EDGE: Color = Color8(112, 78, 40)
const SEG_SUPPLY: Color = Color8(160, 138, 104)
const SEG_GOODS: Array[Color] = [Color8(122, 74, 34), Color8(176, 116, 48)]
const SEG_ADD: Color = Color8(226, 170, 44)
const SEG_FREE: Color = Color8(236, 224, 196)
const ROW_KEYS: Dictionary[StringName, int] = {&"app_up": -1, &"app_down": 1}
const AMOUNT_KEYS: Dictionary[StringName, int] = {
	&"app_left": -1, &"app_right": 1, &"app_page_up": -10, &"app_page_down": 10
}

var _spec: TradeDeskSpec
var _art: ArtResolver
var _k: float = 1.0
var _board: Control
var _shelf_rect: Rect2
var _card_rect: Rect2
var _scroll: ScrollContainer
var _number: SpinBox
var _slider: HSlider
var _deal: Button
var _haggle: Button
var _total: Label
var _balance: Label
var _gap: Label
var _bars: Array[Control] = []
var _trigger: bool = false
var _list_top: int = 0
var _ship_stack := HdModalStack.new()
var _selector: ShipSelector
var _last_mode: StringName = &""
var _kept_top: bool = false
var _ensure_visible: bool = true
## 上次画背包读数时的柜台、件数与闪金开始的毫秒：件数变了就闪金。
var _bag_seen: Array = [null, -1, -100000]


func covers_dialogue() -> bool:
	return true


func hides_dialogue() -> bool:
	return true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ship_stack)
	UiScale.listen(_rebuild.bind(true))
	hide()


func present(menu: MenuSpec) -> bool:
	if menu.id != TradeDeskSpec.MENU or not menu is TradeDeskSpec or HdMenuLayout.art == null:
		return false
	var next: TradeDeskSpec = menu as TradeDeskSpec
	var keep: bool = (_kept_top or visible) and next.mode == _last_mode
	_kept_top = false
	_ensure_visible = not keep
	if not keep:
		_list_top = 0
	_last_mode = next.mode
	_spec = next
	_art = HdMenuLayout.art
	show()
	_rebuild()
	return true


func spec() -> TradeDeskSpec:
	return _spec


func _input(event: InputEvent) -> void:
	if _ship_stack.depth():
		return
	if event is InputEventScreenDrag and is_visible_in_tree() and is_instance_valid(_board):
		if host.facility_view.dialogue.handle_scroll(_board, event):
			get_viewport().set_input_as_handled()


## ↑↓ 切货；←→、LB/RB 调数量；0–9 直接输入数量；LT/RT（键盘 Q/E）切买卖；X 讲价；Y 换船、全卖或换装备。
func handle_input(event: InputEvent) -> bool:
	if _spec == null:
		return false
	var haggling: bool = _spec.stage == &"haggle"
	if not haggling and _selector != null:
		if _selector.opened() or GameInputActions.pressed(event, &"app_menu"):
			return _selector.handle_input(event)
	if HdEditableNumber.handle_digit(event, _number):
		return true
	if _switch_pressed(event):
		if not haggling:
			_answer(TradeDeskSpec.SWITCH)
		return true
	if (
		TradeDeskMarks.shop_navigation(self, event)
		or host.facility_view.dialogue.handle_scroll(_board, event)
	):
		return true
	return _move_input(event, haggling) or _action_input(event)


func _move_input(event: InputEvent, haggling: bool) -> bool:
	for action: StringName in ROW_KEYS:
		if GameInputActions.pressed(event, action, true):
			if not haggling:
				HdEditableNumber.release_focus(_number)
				var next: int = _spec.selected + ROW_KEYS[action]
				_pick(wrapi(next, 0, maxi(1, _spec.rows.size())), true)
			return true
	if HdEditableNumber.is_editing(_number):
		return false
	for action: StringName in AMOUNT_KEYS:
		if GameInputActions.pressed(event, action, true):
			if _number != null:
				_commit_amount_edit()
				_number.value += AMOUNT_KEYS[action]
			return true
	return false


func _action_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		return false
	var handled: bool = false
	if GameInputActions.pressed(event, &"app_confirm"):
		if not _commit_amount_edit():
			_press(_deal)
		handled = true
	elif GameInputActions.pressed(event, &"app_destination") or _key(event, KEY_X):
		if not _commit_amount_edit():
			_press(_haggle)
		handled = true
	elif GameInputActions.pressed(event, &"app_stop") or _key(event, KEY_Y):
		_commit_amount_edit()
		_side_action()
		handled = true
	return handled


func _switch_pressed(event: InputEvent) -> bool:
	if _key(event, KEY_Q) or _key(event, KEY_E):
		return true
	if not event is InputEventJoypadMotion:
		return false
	var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
	if motion.axis != JOY_AXIS_TRIGGER_LEFT and motion.axis != JOY_AXIS_TRIGGER_RIGHT:
		return false
	var down: bool = motion.axis_value > 0.5
	var fresh: bool = down and not _trigger
	_trigger = down
	return fresh


static func _key(event: InputEvent, code: Key) -> bool:
	var key: InputEventKey = event as InputEventKey
	return key != null and key.pressed and not key.echo and key.keycode == code


func _side_action() -> void:
	if _spec.stage != &"trade":
		return
	var line: TradeDeskRow = _spec.row()
	match _spec.mode:
		&"market_buy":
			_next_ship()
		&"market_sell":
			if line != null:
				_answer(TradeDeskSpec.ALL)
		&"shop_sell":
			if line != null and line.tag_good:
				_answer(TradeDeskSpec.EQUIP)


func _next_ship() -> void:
	if _selector != null:
		_selector.advance()
		return
	var usable: Array[int] = []
	for ship: TradeDeskShip in _spec.ships:
		if ship.enabled:
			usable.append(ship.uid)
	if usable.size() > 1:
		_pick_ship(usable[wrapi(usable.find(_spec.ship) + 1, 0, usable.size())])


func _press(button: Button) -> void:
	if is_instance_valid(button) and not button.disabled:
		button.pressed.emit()


func _pick(index: int, ensure_visible: bool = false) -> void:
	if index >= _spec.rows.size() or _spec.stage != &"trade":
		return
	if index == _spec.selected:
		if _spec.just_dealt:
			_spec.just_dealt = false
			_rebuild()
		return
	_ensure_visible = ensure_visible
	_spec.selected = index
	_spec.quantity = -1
	_spec.say = null
	_spec.just_dealt = false
	_rebuild()


func _pick_ship(uid: int) -> void:
	_spec.ship = uid
	_spec.quantity = -1
	_spec.just_dealt = false
	_rebuild()


func _answer(value: int) -> void:
	if visible and host != null:
		var submit_amount: bool = value in [TradeDeskSpec.DEAL, TradeDeskSpec.HAGGLE]
		if submit_amount and HdEditableNumber.consume_or_commit(_number, _slider, _apply_amount):
			return
		_spec.just_dealt = false
		if is_instance_valid(_scroll):
			_list_top = _scroll.scroll_vertical
		_kept_top = value != TradeDeskSpec.SWITCH
		host.submit(Choice.answer(value))


func _give_up() -> void:
	if visible and host != null:
		_kept_top = false
		_list_top = 0
		host.submit(Choice.cancel())


func _rebuild(resized: bool = false) -> void:
	if not visible or _spec == null:
		return
	if is_instance_valid(_scroll):
		_list_top = _scroll.scroll_vertical
	_ship_stack.clear()
	_selector = null
	if is_instance_valid(_board):
		remove_child(_board)
		_board.queue_free()
	if resized:
		_ensure_visible = true
	_board = Control.new()
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_board)
	move_child(_ship_stack, -1)
	var facility: FacilityView = host.facility_view
	_k = facility.layout_scale() / 1.5
	_board.position = facility.design_area().position
	_shelf_rect = LEFT
	_card_rect = CARD
	TradeDeskMarks.layout(self)
	_bars.clear()
	_number = null
	_slider = null
	_deal = null
	_haggle = null
	_total = null
	_balance = null
	_gap = null
	_build_left()
	var panel: Panel = _panel(_card_rect)
	panel.name = "DealCard"
	var line: TradeDeskRow = _spec.row()
	if line != null:
		if _spec.market():
			_build_market(line)
		else:
			_build_shop(line)
		if _spec.stage == &"haggle":
			_refresh_totals(roundi(_number.value))
			_build_haggle()
		else:
			_refresh_amount()
			TradeDeskDialog.build(self, line)
	if not _spec.market() and _spec.stage == &"trade":
		ItemShopShelf.finish(self)


func _build_left() -> void:
	var shelf: Panel = _panel(_shelf_rect)
	shelf.name = "TradeShelf"
	var buy: Button = _button(
		Rect2(Vector2(66, 150), TAB), "trade.buy", "primary" if _spec.buying() else "quiet", 26
	)
	var sell: Button = _button(
		Rect2(Vector2(208, 150), TAB), "trade.sell", "quiet" if _spec.buying() else "primary", 26
	)
	buy.name = "TradeBuy"
	sell.name = "TradeSell"
	var other: Button = sell if _spec.buying() else buy
	other.pressed.connect(_answer.bind(TradeDeskSpec.SWITCH))
	other.disabled = _spec.stage != &"trade"
	_scroll = ScrollContainer.new()
	_scroll.name = "TradeRows"
	_scroll.focus_mode = Control.FOCUS_NONE
	_put(_scroll, LIST)
	_board.add_child(_scroll)
	var bottom := _shelf_rect.end.y - UiScale.ui_px(10 if UiScale.is_compact() else 14) / _k
	var list_end := bottom
	if _spec.bag_size > 0:
		list_end = bottom - 50
		var bag: String = _ui("trade.bag", [_spec.bag_used, _spec.bag_size])
		var held: Label = _label(
			_board,
			bag,
			Rect2(_shelf_rect.position.x + 48, bottom - 40, 340, 40),
			ParchmentSkin.MUTED,
			24
		)
		# 买卖成交后背包读数当帧更新并闪金（用户 11-26：买了要看得出成了）；同一张柜台内才比。
		var began: int = _bag_seen[2]
		if _bag_seen[0] == _spec and _bag_seen[1] != _spec.bag_used:
			began = Time.get_ticks_msec()
		# 成交后柜台可能再重建一两次：光斑按开始时刻接着闪，不随旧板一起删掉。
		var left: float = 1.0 - (Time.get_ticks_msec() - began) / (HdTopBar.FLASH_SECONDS * 1000)
		if left > 0.0:
			TradeDeskMarks.flash(held, left)
		_bag_seen = [_spec, _spec.bag_used, began]
	if not _spec.note.is_empty():
		list_end = TradeDeskMarks.notes(self, bottom)
	TradeDeskMarks.list_area(self, buy, sell, list_end)
	var chosen := TradeDeskMarks.build_rows(self)
	TradeDeskMarks.restore_scroll(_scroll, chosen, _list_top, _ensure_visible)
	_ensure_visible = false


func _group_row(line: TradeDeskRow) -> Control:
	var row: Control = _fixed_row(GROUP_HEIGHT)
	var width := _scroll.size.x / _k - ceilf(8 * UiScale.device_factor / _k)
	_label(row, host.label(line.group), Rect2(12, 4, width - 230, 38), ParchmentSkin.MUTED, 24)
	var free: String = _ui("trade.group_free", [line.group_free])
	_label(row, free, Rect2(width - 212, 6, 200, 38), ParchmentSkin.MUTED, 24, false, 2)
	return row


func _goods_row(index: int, line: TradeDeskRow, count: int = 1) -> Button:
	var row: Button = Button.new()
	row.name = "TradeRow%d" % index
	var item: bool = line.goods_id < 0
	var height: float = SELL_ROW_HEIGHT if line.amount >= 0 else ROW_HEIGHT
	if item:
		height = ITEM_ROW_HEIGHT
	height = UiScale.menu_height(height * _k) / _k
	row.custom_minimum_size = Vector2(0, height * _k)
	if UiScale.mobile_layout:
		row.custom_minimum_size.y = TradeDeskMarks.row_height(self)
		height = row.custom_minimum_size.y / _k
	if not _spec.market():
		row.custom_minimum_size.y = ceilf(row.custom_minimum_size.y)
	row.focus_mode = Control.FOCUS_NONE
	# 滚轮要穿过行交给列表。
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var chosen: bool = index == _spec.selected
	HdWidgets.dress_row(row, _art, chosen)
	row.pressed.connect(_pick.bind(index, false))
	if not chosen:
		row.draw.connect(
			func() -> void:
				var y: float = row.size.y - 1
				row.draw_line(
					Vector2(8 * _k, y), Vector2(row.size.x - 8 * _k, y), ParchmentSkin.LINE
				)
		)
	var ink: Color = ParchmentSkin.INK if line.enabled else ParchmentSkin.OFF
	if item:
		var thumb := ITEM_THUMB
		if not _spec.market():
			thumb.size = (
				Vector2.ONE * minf(height * 0.76, maxf(68, 29 * UiScale.device_factor / _k))
			)
			thumb.position.y = (height - thumb.size.y) * 0.5
		TradeDeskMarks.thumbnail(self, row, line, thumb)
	else:
		var side := minf(height * 0.64, 64)
		_icon(row, line, Rect2(8, (height - side) * 0.5, side, side))
	TradeDeskMarks.row_text(self, row, line, height, ink, count)
	return row


## 比常价便宜时绿：买入看 change < 0，卖出反过来。
func _change_color(change: int) -> Color:
	if change == 0:
		return ParchmentSkin.MUTED
	return GOOD if (change < 0) == _spec.buying() else BAD


func _build_market(line: TradeDeskRow) -> void:
	var buying: bool = _spec.buying()
	_market_header(line)
	if buying:
		if _spec.ships.size() == 1:
			_single_ship(_spec.ships[0])
		else:
			_ship_cards()
	else:
		_hold_bar(line)
	var maximum: int = _market_max(line)
	_quantity_row(0, maximum, maximum if _spec.quantity < 0 else mini(_spec.quantity, maximum))
	TradeDeskMarks.market_summary(self)
	var left_key: String = "trade.haggle" if buying else "trade.all"
	var left: Button = _button(Rect2(622, 840, 300, 72), left_key, "big", 30)
	_deal = _button(Rect2(942, 840, 308, 72), "trade.deal", "primary", 30)
	_deal.name = "TradeDeal"
	_deal.pressed.connect(_answer.bind(TradeDeskSpec.DEAL))
	if buying:
		_haggle = left
		_haggle.name = "TradeHaggle"
		_haggle.disabled = (
			not line.enabled or not line.can_haggle or not _can_load(_spec.find_ship(_spec.ship))
		)
		_haggle.pressed.connect(_answer.bind(TradeDeskSpec.HAGGLE))
	else:
		left.name = "TradeAll"
		left.pressed.connect(_answer.bind(TradeDeskSpec.ALL))
	HdEditableNumber.bind_submit(_number, _slider, _apply_amount, [_deal, _haggle] as Array[Button])
	_hint()


func _market_header(line: TradeDeskRow) -> void:
	TradeDeskMarks.header(self, line)


static func _can_load(ship: TradeDeskShip) -> bool:
	return ship != null and ship.enabled and ship.free > 0 and ship.goods.size() < ship.slots


func _market_max(line: TradeDeskRow) -> int:
	if not _spec.buying():
		return line.amount
	var ship: TradeDeskShip = _spec.find_ship(_spec.ship)
	if not _can_load(ship) or not line.enabled or line.price <= 0:
		return 0
	return mini(IntOps.div_trunc(_spec.money, line.price), ship.free)


func _single_ship(ship: TradeDeskShip) -> void:
	var data := [host.label(ship.name), ship.free, ship.goods.size(), ship.slots]
	var y := TradeDeskNumber.ship_y(self) / _k
	var label := _label(
		_board,
		_ui("trade.ship_status", data),
		Rect2(622, y, 628, TradeDeskNumber.status_height(self) / _k),
		ParchmentSkin.INK if ship.enabled else BAD,
		28,
		true,
		1
	)
	label.name = "TradeShipStatus"
	label.add_theme_stylebox_override(&"normal", ParchmentSkin.well(_art))
	TextFit.apply(label, TextFit.Mode.SHRINK, 0.67)
	label.size.x = 628 * _k


func _ship_cards() -> void:
	var origin := Vector2((_card_rect.position.x + 54) * _k, TradeDeskNumber.ship_y(self))
	var extent := Vector2(
		floorf((_card_rect.size.x - 110) * _k), TradeDeskNumber.status_height(self)
	)
	var slots := 2 if UiScale.is_compact() else 3
	if _spec.ships.size() > slots:
		var rows: Array[Dictionary] = []
		for ship: TradeDeskShip in _spec.ships:
			var detail := (
				_ui("trade.ship_free", [ship.free])
				+ " · "
				+ _ui("trade.ship_slots", [ship.goods.size(), ship.slots])
			)
			rows.append(
				{"title": host.label(ship.name), "detail": detail, "available": _can_load(ship)}
			)
		var selected := _spec.ships.find(_spec.find_ship(_spec.ship))
		_selector = ShipSelector.new(host, _ship_stack, rows, selected, true)
		_selector.chosen.connect(_choose_ship)
		_selector.position = origin
		_selector.size = extent
		_board.add_child(_selector)
		return
	var row := HBoxContainer.new()
	row.name = "TradeShips"
	row.position = origin
	row.size = extent
	var gap := roundi((6.0 if extent.x < 450 else SHIP_GAP) * _k)
	row.add_theme_constant_override(&"separation", gap)
	_board.add_child(row)
	var width := floorf((extent.x + gap) / slots) - gap
	for ship: TradeDeskShip in _spec.ships:
		row.add_child(_ship_card(ship, width))


func _choose_ship(index: int) -> void:
	_pick_ship(_spec.ships[index].uid)


func _ship_card(ship: TradeDeskShip, pixels: float) -> Button:
	var card: Button = Button.new()
	card.name = "TradeShip%d" % ship.uid
	card.custom_minimum_size = Vector2(pixels, TradeDeskNumber.status_height(self))
	card.focus_mode = Control.FOCUS_NONE
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.disabled = not ship.enabled
	var chosen: bool = ship.uid == _spec.ship
	HdWidgets.dress_row(card, _art, chosen)
	card.pressed.connect(_pick_ship.bind(ship.uid))
	var ink: Color = ParchmentSkin.INK if ship.enabled else ParchmentSkin.OFF
	var width: float = pixels / _k
	TradeDeskMarks.ship_labels(self, card, ship, width, ink)
	return card


## 舱位条：补给、各货物、这次要装的量、空舱。
func _cargo_bar(parent: Control, ship: TradeDeskShip, rect: Rect2, adding: bool) -> Control:
	var bar: Control = Control.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_put(bar, rect)
	parent.add_child(bar)
	bar.draw.connect(_draw_cargo.bind(bar, ship, adding))
	_bars.append(bar)
	return bar


func _draw_cargo(bar: Control, ship: TradeDeskShip, adding: bool) -> void:
	var total: float = maxf(1.0, ship.capacity)
	var width: float = bar.size.x
	bar.draw_rect(Rect2(Vector2.ZERO, bar.size), SEG_FREE)
	var x: float = 0.0
	var sizes: Array[int] = [ship.supplies]
	var colors: Array[Color] = [SEG_SUPPLY]
	for index: int in ship.goods.size():
		var amount: int = ship.goods[index][1]
		sizes.append(amount)
		colors.append(SEG_GOODS[index % SEG_GOODS.size()])
	if adding and _number != null and _spec.buying():
		sizes.append(roundi(_number.value))
		colors.append(SEG_ADD)
	for index: int in sizes.size():
		var length: float = width * sizes[index] / total
		bar.draw_rect(Rect2(x, 0, length, bar.size.y), colors[index])
		x += length
	bar.draw_rect(Rect2(Vector2.ZERO, bar.size), ParchmentSkin.LINE, false, 1.0)


func _hold_bar(line: TradeDeskRow) -> void:
	var ship: TradeDeskShip = _spec.find_ship(line.ship_uid)
	if ship == null:
		return
	var y := TradeDeskNumber.ship_y(self) / _k
	_cargo_bar(_board, ship, Rect2(622, y + 6, 628, 24), false)
	var x: float = 622.0
	for other: TradeDeskRow in _spec.rows:
		if other.ship_uid != ship.uid or x > 1050.0:
			continue
		_icon(_board, other, Rect2(x, y + 42, 36, 36))
		if UiScale.mobile_layout:
			TradeDeskMarks.compact_legend(self, other, x + 44, y + 42)
			x += 216.0
			continue
		var text: String = _ui("trade.legend", [host.label(other.name), other.amount])
		var shown: Label = _label(
			_board, text, Rect2(x + 44, y + 42, 200, 36), ParchmentSkin.INK, 24
		)
		x += 44.0 + shown.get_minimum_size().x / _k + 28.0
	var free: String = _ui("trade.group_free", [ship.free])
	_label(_board, free, Rect2(1050, y + 42, 200, 36), ParchmentSkin.INK, 24, false, 2)


func _quantity_row(low: int, high: int, value: int) -> void:
	var built := TradeDeskNumber.build(
		_board, _art, _k, low, high, value, _refresh_amount, _apply_amount
	)
	_number = built[0] as SpinBox
	_slider = built[1] as HSlider
	TradeDeskNumber.arrange(self)


func _commit_amount_edit() -> bool:
	return HdEditableNumber.commit_edit(_number, _slider, _apply_amount)


func _refresh_amount(_ignored: float = 0.0) -> void:
	if _number != null:
		_apply_amount(roundi(_number.value))
		return
	for bar: Control in _bars:
		bar.queue_redraw()


func _apply_amount(amount: int) -> void:
	if _spec.stage == &"haggle":
		_spec.offer = amount
		_gap.text = (
			host.label(_spec.row().name)
			+ "　"
			+ _ui("trade.asked")
			+ " "
			+ _ui("trade.coins", [_spec.asked])
			+ "　"
			+ _ui("trade.gap")
			+ " "
			+ _ui("trade.gap_value", [maxi(0, _spec.asked - amount)])
		)
		_deal.disabled = false
	else:
		_spec.quantity = amount
		_refresh_totals(amount)
	for bar: Control in _bars:
		bar.queue_redraw()


func _refresh_totals(amount: int) -> void:
	var line: TradeDeskRow = _spec.row()
	var sum: int = amount * line.price
	_total.text = host.label(DisplayFormat.purse(sum))
	var buying: bool = _spec.buying()
	_balance.text = host.label(DisplayFormat.purse(_spec.money + (-sum if buying else sum)))
	if TradeDeskMarks._short(self):
		for label: Label in [_total, _balance]:
			TextFit.apply(label, TextFit.Mode.SHRINK, 0.65, ParchmentSkin.type_px(12))
			TextFit.refresh(label)
	if buying:
		var ship: TradeDeskShip = _spec.find_ship(_spec.ship)
		_deal.disabled = amount <= 0 or not _can_load(ship) or not line.enabled


func _build_haggle() -> void:
	# 柜台只作背景。遮罩阻断指针，焦点和数量输入只指向弹窗里的控件。
	for item: Node in _board.get_children():
		item.process_mode = Node.PROCESS_MODE_DISABLED
	_haggle = null
	var modal := FacilityView.UnifiedDialogueDock.Decision.new()
	_board.add_child(modal)
	var message := host.label(_spec.say) if _spec.say != null else _ui("trade.haggle_card_lead")
	modal.begin(host, message, true)
	_gap = modal.fact("")
	var quit := Button.new()
	quit.name = "TradeGiveUp"
	quit.text = _ui("trade.give_up")
	quit.pressed.connect(_give_up)
	_deal = Button.new()
	_deal.name = "TradeOffer"
	_deal.text = _ui("trade.offer")
	_deal.pressed.connect(_answer.bind(TradeDeskSpec.DEAL))
	var side := TradeDeskNumber._side(_k)
	modal.finish([_deal, quit], side * 2)
	var start := _spec.offer if _spec.offer > 0 else _spec.asked * 85 / 100
	var built := TradeDeskNumber.build(
		modal.inputs,
		_art,
		_k,
		0,
		_spec.asked,
		mini(start, _spec.asked),
		_refresh_amount,
		_apply_amount
	)
	_number = built[0] as SpinBox
	_slider = built[1] as HSlider
	TradeDeskNumber.place_controls(self, modal.inputs, _k, 0, modal.inputs.size.x, side, 0)
	HdEditableNumber.bind_submit(_number, _slider, _apply_amount, [_deal])
	_refresh_amount()
	_deal.grab_focus()


func _build_shop(line: TradeDeskRow) -> void:
	var buying: bool = _spec.buying()
	ItemShopShelf.display(self, line)
	var heading: Label = _label(
		_board, host.label(line.name), Rect2(922, 168, 328, 64), ParchmentSkin.INK, 44, true
	)
	heading.name = "TradeTitle"
	if UiScale.mobile_layout:
		TextFit.apply(heading, TextFit.Mode.SHRINK)
		heading.size.x = 328 * _k
		TextFit.refresh(heading)
		if TextFit.overflows(heading):
			TextFit.apply(heading, TextFit.Mode.WRAP)
			heading.add_theme_font_size_override(&"font_size", ceili(28 * _k))
			heading.position.y = 144 * _k
			heading.size = Vector2(328, 84) * _k
	TradeDeskMarks.item_detail(self, line)
	if line.tag != null:
		_tag(_board, line, Rect2(922, 282, 94, 36))
	var caption: String = _ui("trade.price" if buying else "trade.quote")
	_label(_board, caption, Rect2(950, 320, 300, 34), ParchmentSkin.MUTED, 24, false, 2)
	TradeDeskMarks.shop_price(self, line.price)
	var desc_y := 498 if UiScale.is_compact() else 518
	_rule(desc_y - 10)
	var desc: String = _item_desc(line)
	if not desc.is_empty():
		var desc_h: float = 96.0 if buying else 148.0
		var body: Label = _label(
			_board, desc, Rect2(622, desc_y, 628, desc_h), ParchmentSkin.INK, 26, false, 0, true
		)
		body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	if buying:
		var bag: String = _ui("trade.bag_after", [_spec.bag_used + 1, _spec.bag_size])
		_label(
			_board,
			bag,
			Rect2(622, 602 if UiScale.is_compact() else 622, 628, 40),
			ParchmentSkin.INK,
			26
		)
	var footer := TradeDeskNumber.action_y(self) / _k - 104
	_rule(footer + 32)
	var after_key: String = "trade.after_buy" if buying else "trade.after_sell"
	_label(_board, _ui(after_key), Rect2(622, footer + 42, 300, 40), ParchmentSkin.MUTED, 26)
	var left: int = _spec.money + (-line.price if buying else line.price)
	var after: String = host.label(DisplayFormat.purse(left)) if line.enabled else "—"
	_label(_board, after, Rect2(760, footer + 42, 490, 40), ParchmentSkin.INK, 26, true, 2)
	var has_side: bool = not buying and (line.tag_good or line.enabled)
	var deal_rect: Rect2 = Rect2(1052 if has_side else 942, 840, 198 if has_side else 308, 72)
	var btn_font: int = 28 if has_side else 30
	if has_side:
		_shop_side_button(line, Rect2(822, 840, 214, 72))
	var deal_key: String = (
		"trade.purchase" if buying else ("trade.sell" if line.enabled else "trade.not_for_sale")
	)
	_deal = _button(deal_rect, deal_key, "primary", btn_font)
	_deal.name = "TradeDeal"
	_deal.disabled = not line.enabled
	_deal.pressed.connect(_answer.bind(TradeDeskSpec.DEAL))
	_hint()


## 定稿文案优先；原版 ITEM.MES 按定宽断行、尾部补空格、数字全角，整理成一段。
func _item_desc(line: TradeDeskRow) -> String:
	if _has(line.desc_key):
		return _ui(line.desc_key)
	if line.desc == null:
		return ""
	var text: String = ""
	for part: String in host.label(line.desc).split("\n"):
		text += part.strip_edges()
	return DisplayFormat.halfwidth_digits(text)


## 佩戴中给“去换装备”；能卖的道具给“嫌价低”（原版拒第一口价的二口价），放在底栏中位不压说明。
func _shop_side_button(line: TradeDeskRow, rect: Rect2) -> void:
	if line.tag_good:
		var equip: Button = _button(rect, "trade.go_equip", "big", 28)
		equip.name = "TradeEquip"
		equip.pressed.connect(_answer.bind(TradeDeskSpec.EQUIP))
	elif line.enabled:
		_haggle = _button(rect, "trade.counter", "big", 28)
		_haggle.name = "TradeHaggle"
		_haggle.disabled = not line.can_haggle
		_haggle.pressed.connect(_answer.bind(TradeDeskSpec.HAGGLE))


func _hint() -> void:
	if UiScale.mobile_layout or _spec.stage == &"haggle":
		return
	var strip := Panel.new()
	strip.name = "KeyStrip"
	HdWidgets.dress_key_strip(strip, _art)
	_board.add_child(strip)
	strip.position = (
		_card_rect.position * _k + Vector2(0, _card_rect.size.y * _k + UiScale.ui_px(6))
	)
	strip.size = Vector2(_card_rect.size.x * _k, UiScale.ui_px(26))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var update := _sync_keys.bind(row)
	host.device_changed.connect(update)
	row.tree_exiting.connect(host.device_changed.disconnect.bind(update), CONNECT_ONE_SHOT)
	update.call(host.current_device())


func _sync_keys(device: StringName, row: HBoxContainer) -> void:
	for child: Node in row.get_children():
		row.remove_child(child)
		child.queue_free()
	row.get_parent_control().visible = device != &"touch"
	var pad := device == &"controller"
	var pointer := device == &"mouse"
	if pad and not _deal.disabled and not _ship_stack.depth():
		_deal.grab_focus()
	if is_instance_valid(_haggle) and not _haggle.disabled and not pointer:
		_cap(row, "x" if pad else "", "X", _haggle.text)
	if _spec.mode == &"market_buy" and _spec.ships.size() > 1:
		_cap(row, "y" if pad else "", "Y", _ui("shipyard.detail_next"))
	if not _deal.disabled:
		_cap(
			row,
			"mouse_left" if pointer else ("a" if pad else "enter"),
			"A" if pad else "Enter",
			_deal.text
		)
	_cap(
		row,
		"mouse_right" if pointer else ("b" if pad else "esc"),
		"B" if pad else "Esc",
		_ui("trade.back")
	)


func _cap(row: HBoxContainer, id: String, key: String, word: String) -> void:
	row.add_child(HdKeycap.make(_art, id, key, UiScale.ui_px(18)))
	var label := Label.new()
	label.text = word + "  "
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ParchmentSkin.text(label, ParchmentSkin.CREAM, ParchmentSkin.type_px(12))
	row.add_child(label)


func _rule(y: float) -> void:
	var line: ColorRect = ColorRect.new()
	line.color = ParchmentSkin.LINE
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_put(line, Rect2(INNER_LEFT, y, INNER_RIGHT - INNER_LEFT, 1))
	line.size.y = 1
	_board.add_child(line)


func _panel(rect: Rect2) -> Panel:
	var panel: Panel = Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override(&"panel", ParchmentSkin.panel(_art, _k * 1.5))
	_put(panel, rect)
	_board.add_child(panel)
	return panel


func _button(rect: Rect2, key: String, kind: String, _size: int) -> Button:
	var button: Button = Button.new()
	button.text = _ui(key)
	button.focus_mode = Control.FOCUS_NONE if UiScale.mobile_layout else Control.FOCUS_ALL
	HdWidgets.dress_action(
		button, _art, &"brass" if kind == "primary" else &"ivory", ParchmentSkin.type_px(15)
	)
	_put(button, rect)
	var extra: float = UiScale.menu_height(button.size.y) - button.size.y
	button.position.y -= extra / 2
	button.size.y += extra
	if rect.position.y == 840:
		TradeDeskMarks.action(self, button, rect.position.x > 900)
	_board.add_child(button)
	return button


func _label(
	parent: Control,
	text: String,
	rect: Rect2,
	color: Color,
	size: int,
	bold: bool = false,
	align: int = 0,
	wrap: bool = false  # RC-269：换行须在定尺寸前开，否则被整行宽度撑宽、首行越出纸面
) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	label.horizontal_alignment = align as HorizontalAlignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if UiScale.is_compact() and not wrap:
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text = false
	ParchmentSkin.text(label, color, maxi(ParchmentSkin.type_px(12), ceili(size * _k)), bold)
	label.set_meta(&"ui_logical_font", ceili(size * _k) / UiScale.factor)
	_put(label, rect)
	parent.add_child(label)
	return label


func _fixed_row(height: float) -> Control:
	var row: Control = Control.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.custom_minimum_size = Vector2(0, height * _k)
	return row


func _tag(parent: Control, line: TradeDeskRow, rect: Rect2) -> void:
	var tag := _label(parent, host.label(line.tag), rect, ParchmentSkin.WOOD_TEXT, 24, true, 1)
	HdWidgets.dress_seal(tag, _art, &"crimson" if line.tag_warn else &"night")
	tag.size = Vector2(maxi(42, tag.text.length() * 14 + 8), 20) * UiScale.ui_unit()


## 商品图标。
func _icon(parent: Control, line: TradeDeskRow, rect: Rect2) -> void:
	var icon: TextureRect = TextureRect.new()
	icon.texture = UiSkinHd.goods_icon(_art, line.goods_id)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_put(icon, rect)
	parent.add_child(icon)


func _put(control: Control, rect: Rect2) -> void:
	control.position = rect.position * _k
	control.size = rect.size * _k


func _ui(key: String, args: Array = []) -> String:
	return host.label(TextRef.ui(key, args))


func _has(key: String) -> bool:
	return host.text_service != null and host.text_service.has(StringName("ui:" + key))
