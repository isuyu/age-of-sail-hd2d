# A3 ⑧ 造船厂选船的船况卡（定稿帧 13）：船图（ShipArt：墨线稿优先）、耐久、水手、货物。数据全取名单行里的只读字段
# （ShipyardUi._ship_list 写入，键见 PickListSpec.rows 说明），不读规则状态。
class_name ShipPickCard
extends RefCounted

const DETAIL: StringName = &"ship"
## 船况卡的船图显示框（16:9，用户 11-16“船图放大些”，比通用卡图 360×180 大）。
const SHIP: Vector2 = Vector2(448, 252)


static func crew_color(row: Dictionary) -> String:
	if row.crew == 0:
		return "red"
	return "gold" if row.crew < row.crew_min else "green"


static func fill(card: HdPickCard, option: MenuOption, ui: GameUi) -> void:
	var list: HdPickList = A3Screens.of(ui).pick_list
	var spec: PickListSpec = list.spec()
	if spec == null:
		return
	var row: Dictionary = spec.row(spec.options.find(option))
	var type_id: int = row.get("ship_type", -1)
	var picture: Texture2D = ShipArt.picture(card.art, type_id)
	card.heading("", picture, &"picture")
	# 用户 11-16 选墨线稿：线稿放大、压墨（未入库时退回彩图，原尺寸）。
	var shown: TextureRect = card.find_child("Picture", true, false) as TextureRect
	if shown != null:
		ShipArt.fit(shown, SHIP * card.k)
	var durability: Vector2i = row.get("durability", row.get("bar", Vector2i.ZERO))
	var crew := str(row.get("crew", 0))
	var ink := ParchmentSkin.INK
	if row.has("crew_max"):
		crew = "%d/%d" % [row.crew, row.crew_max]
		if not UiScale.is_compact():
			# 无底栏的并排船况卡，末行文字避开两侧纸角。
			var paper := card.get_theme_stylebox(&"panel")
			paper.content_margin_left = UiScale.ui_px(26)
			paper.content_margin_right = UiScale.ui_px(26)
		match crew_color(row):
			"red":
				ink = HdPickCard.WARN_INK
			"gold":
				ink = Color("905800")
	(
		card
		. pairs(
			[
				[TextRef.ui("fleet.bar.durability"), "%d/%d" % [durability.x, durability.y]],
				[TextRef.ui("fleet.bar.crew"), crew, ink],
				[
					TextRef.ui("confirm.cargo"),
					"%d/%d" % [row.get("used_space", 0), row.get("cargo_capacity", 0)]
				],
			]
		)
	)
	var total: Array = row.get("total", [])
	if total.size() == 2:
		# A3 船-11（定稿帧 21）：分隔线下一行“收购价　×× 金币”，两边都是深墨粗体。
		HdWidgets.rule(card.body, card.art, card.k)
		var line: HBoxContainer = HBoxContainer.new()
		line.name = "Total"
		var caption_ref: TextRef = total[0]
		var value_ref: TextRef = total[1]
		var caption: Label = HdWidgets.line(
			line, ui.label(caption_ref), 28, ParchmentSkin.INK, card.k, true
		)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var value: Label = HdWidgets.line(
			line, ui.label(value_ref), 28, ParchmentSkin.INK, card.k, true
		)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		card.body.add_child(line)
