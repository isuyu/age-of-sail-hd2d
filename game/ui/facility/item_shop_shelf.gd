# 道具店买入和卖出共用货架。货行按滚动容器实际分配的宽度排版，
# 铜条及其留白不参与名称、数量、报价的测量。
extends RefCounted

const BookSkin = preload("res://game/ui/hud/item_book_skin.gd")


static func populate(
	desk: TradeDeskView, row: Button, line: TradeDeskRow, ink: Color, count: int
) -> void:
	var title := desk._label(row, desk.host.label(line.name), Rect2(), ink, 28, true)
	title.name = "ShelfName"
	title.add_theme_font_size_override(
		&"font_size", maxi(ceili(28 * desk._k), ceili(11 * UiScale.device_factor))
	)
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var grade: Label
	if line.grade != null:
		var info := TradeDeskMarks.item_kind(desk, line)
		if line.comparison != null:
			info += "　" + desk.host.label(line.comparison)
		grade = desk._label(row, info, Rect2(), ink, 22)
		grade.name = "ShelfGrade"
		grade.clip_text = true
		grade.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var price: Control
	if line.tag != null:
		desk._tag(row, line, Rect2(0, 0, 100, 40))
		price = row.get_child(-1) as Control
	else:
		var service := desk.host.text_service
		var text := (
			service.money(line.price) if service != null else DisplayFormat.money(line.price)
		)
		var label := desk._label(row, text, Rect2(), ink, 27, true, 2)
		label.clip_text = true
		label.add_theme_font_size_override(
			&"font_size", maxi(ceili(27 * desk._k), ceili(10 * UiScale.device_factor))
		)
		price = label
	price.name = "ShelfPrice"
	var qty: Label
	if count > 1:
		qty = desk._label(row, "×%d" % count, Rect2(), BookSkin.GOLD, 22, true, 1)
		qty.name = "ShelfCount"
		qty.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		qty.add_theme_font_size_override(
			&"font_size", maxi(ceili(21 * desk._k), ceili(10 * UiScale.device_factor))
		)
		qty.add_theme_stylebox_override(
			&"normal",
			BookSkin.plate(BookSkin.WALNUT, BookSkin.COPPER, ceili(5 * desk._k), ceili(desk._k))
		)
		qty.reset_size()
	var place := _layout.bind(row, title, grade, price, qty, desk._k)
	row.resized.connect(place)
	place.call()


static func _layout(
	row: Button, title: Label, grade: Label, price: Control, qty: Label, k: float
) -> void:
	if row.size.x < 1:
		return
	var h := row.size.y
	var pad := ceilf(14 * k)
	var thumb := row.get_node(^"ItemCard") as Control
	var x := ceilf(maxf(TradeDeskView.ITEM_NAME_X * k, thumb.get_rect().end.x + pad))
	var right := row.size.x - pad
	var width := price.size.x
	var plain := price is Label and not price.has_theme_stylebox_override(&"normal")
	if plain:
		var label := price as Label
		var font := label.get_theme_font(&"font")
		var px := label.get_theme_font_size(&"font_size")
		width = ceilf(font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x) + 2
	if qty != null and grade != null:
		width = maxf(width, qty.get_combined_minimum_size().x + pad)
	var space := maxf(1, right - width - pad - x)
	var sub := grade != null or qty != null
	title.position = Vector2(x, h * 0.02 if sub else 0.0)
	title.size = Vector2(space, h * 0.46 if sub else h)
	if grade != null:
		grade.position = Vector2(x, h * 0.52)
		grade.size = Vector2(
			minf(row.size.x - x - pad if qty == null else space, 258 * k), h * 0.44
		)
		TextFit.apply(grade, TextFit.Mode.SHRINK, 0.65)
	if qty != null:
		qty.size.x = maxf(qty.get_combined_minimum_size().x + pad, 70 * k)
		var start := x if grade == null else right - qty.size.x
		qty.position = Vector2(start, h * 0.75 - qty.size.y * 0.5)
	if plain:
		price.size = Vector2(width, h * 0.5 if grade != null else h)
	var middle := h * (0.27 if grade != null else 0.5)
	price.position = Vector2(right - price.size.x, middle - price.size.y * 0.5)


## 展示台沿用道具册图层。全名在右侧标题显示，不重复印在图标底下。
static func display(desk: TradeDeskView, line: TradeDeskRow) -> void:
	var k := desk._k
	var stage := Control.new()
	stage.name = "ItemCard"
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desk._put(stage, TradeDeskView.ITEM_CARD)
	desk._board.add_child(stage)
	var dial := BookSkin.picture(
		stage, UiSkinHd.texture(desk._art, "chart.compass_rose"), Rect2(Vector2.ZERO, stage.size)
	)
	dial.modulate.a = 0.25
	var art := ItemBagView.picture_for(
		desk._art, {"item_id": line.key, "image_selector": line.image_selector}, true
	)
	BookSkin.picture(stage, art, dial.get_rect().grow(-15 * k))
	BookSkin.ornament(
		stage,
		Vector2(stage.size.x * 0.5, stage.size.y - 7 * k),
		stage.size.x * 0.38,
		k,
		BookSkin.COPPER
	)


## 只有购买或不可出售时，单枚主按钮居中。
static func finish(desk: TradeDeskView) -> void:
	if not is_instance_valid(desk._deal):
		return
	if desk._haggle == null and not desk._board.has_node("TradeEquip"):
		var height := roundi(desk._deal.size.y)
		desk._deal.size.x = ParchmentSkin.action_width(desk._deal, height, Vector2(2.8, 3.8))
		desk._deal.position.x = desk._card_rect.get_center().x * desk._k - desk._deal.size.x * 0.5
