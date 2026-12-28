## 选船和确认共用一个栈。弃船后果只读规则层给出的损失清单。
class_name HdShipCard
extends RefCounted


static func picture(parent: Control, art: ArtResolver, kind: int) -> void:
	var ship := TextureRect.new()
	ship.name = "Ship"
	ship.texture = ShipArt.thumbnail(art, kind)
	ship.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ship.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ship.custom_minimum_size = (Vector2(78, 46) * UiScale.ui_unit()).round()
	ship.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ship.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ship.flip_h = true
	ShipArt.fit(ship, ship.custom_minimum_size)
	RosterBoard._ink(ship)
	parent.add_child(ship)


static func line(parent: Control, text: String, bold := false, expand := false) -> Label:
	var caption := Label.new()
	caption.text = text
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var font := ParchmentSkin.type_px(16 if bold else 14)
	ParchmentSkin.text(caption, ParchmentSkin.INK if bold else ParchmentSkin.NOTE, font, bold)
	parent.add_child(caption)
	if expand:
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		TextFit.fit_line(caption, font)
	return caption


static func fill(ui: GameUi, button: Button, option: MenuOption) -> void:
	var summary: Dictionary = {}
	if HdSubPanel.ship_summary.is_valid():
		summary = HdSubPanel.ship_summary.call(option.value, HdSubPanel.SHIP_LIST)
	var box := HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = UiScale.ui_px(8)
	box.offset_right = -box.offset_left
	box.add_theme_constant_override(&"separation", UiScale.ui_px(12))
	button.add_child(box)
	if summary.has("type_id"):
		var kind: int = summary.type_id
		picture(box, HdMenuLayout.art, kind)
	var identity := VBoxContainer.new()
	identity.mouse_filter = Control.MOUSE_FILTER_IGNORE
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.alignment = BoxContainer.ALIGNMENT_CENTER
	identity.add_theme_constant_override(&"separation", 0)
	box.add_child(identity)
	button.accessibility_name = ui.label(option.label)
	line(identity, button.accessibility_name, true, true).name = "Name"
	if option.note != null:
		var note := line(identity, ui.label(option.note), false, true)
		note.add_theme_color_override(&"font_color", InfoCardView.WARN_INK)
	elif not option.cells.is_empty():
		line(identity, ui.label(option.cells[0]), false, true)
	if option.cells.size() >= 3:
		var status := VBoxContainer.new()
		status.mouse_filter = Control.MOUSE_FILTER_IGNORE
		status.alignment = BoxContainer.ALIGNMENT_CENTER
		status.add_theme_constant_override(&"separation", 0)
		box.add_child(status)
		var durability: String = summary.get("durability_label", "耐久")
		line(status, "%s  %s" % [durability, ui.label(option.cells[1])], true).name = "Durability"
		line(status, "水手  %s" % ui.label(option.cells[2])).name = "Crew"
	# 选项在脱树状态创建，容器的最小尺寸尚未包含最终中文字高。
	var lines := ceili(UiSkinHd.font(true).get_height(ParchmentSkin.type_px(16)))
	lines += ceili(UiSkinHd.font(false).get_height(ParchmentSkin.type_px(14)))
	button.custom_minimum_size.y = maxf(
		UiScale.ui_px(60), maxf(lines, box.get_combined_minimum_size().y) + UiScale.ui_px(6)
	)


static func confirm(ui: GameUi, spec: ConfirmCardSpec) -> bool:
	var screen := A3Screens.of(ui).info_card
	if (
		not screen.visible
		or not is_instance_valid(screen.leaf)
		or screen.leaf.menu.id != HdSubPanel.SHIP_LIST
	):
		return false
	if spec.kicker == null or spec.kicker.id != &"ui:confirm.scrap.kicker":
		screen.hide()
		return false
	screen.leaf.loss = spec
	review(ui, screen.leaf, spec)
	return true


static func review(ui: GameUi, stack: HdModalStack, spec: ConfirmCardSpec) -> void:
	var hant := UiSkinHd.locale == &"zh_Hant"
	var ship := str(spec.title_text)
	if spec.title_text is TextRef:
		var ref: TextRef = spec.title_text
		ship = ui.label(ref)
	var title := ("棄船" if hant else "弃船") + " · " + ship
	var card := HdOverlayCard.new(HdMenuLayout.art, title, "", HdOverlayCard.Role.OVERLAY, false)
	card.name = "ScrapReview"
	card.slim = true
	card.preferred_units = 440 if UiScale.user_factor > 1 else 372
	if UiScale.is_compact() and UiScale.user_factor > 1:
		card.compact_form = true
		card.long_list = true
		card.role = HdOverlayCard.Role.OVERVIEW
		card.content_root.add_theme_constant_override(&"separation", 0)
	var warning := "棄船後無法收回，也不會獲得退款。" if hant else "弃船后无法收回，也不会获得退款。"
	var text := line(card.content_root, warning, true)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if card.compact_form:
		TextFit.fit_line(text, ParchmentSkin.type_px(16))
	text.add_theme_color_override(&"font_color", InfoCardView.WARN_INK)
	if spec.caption != null:
		if card.compact_form:
			card.subtitle.text = ui.label(spec.caption)
			card.keep_subtitle = true
		else:
			line(card.content_root, ui.label(spec.caption))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", UiScale.ui_px(12))
	card.content_root.add_child(grid)
	for item: Array in spec.items:
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(row)
		var name_ref: TextRef = item[1]
		var count: TextRef = item[2]
		line(row, ui.label(name_ref), false, true)
		line(row, ui.label(count), true)
	card.footer_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	var cancel := Button.new()
	cancel.text = ui.label(TextRef.ui("common.cancel"))
	cancel.pressed.connect(ui.submit.bind(Choice.answer(ConfirmCardSpec.NO)))
	card.add_action(cancel, &"ivory")
	var accept := Button.new()
	accept.text = "確認棄船" if hant else "确认弃船"
	accept.pressed.connect(ui.submit.bind(Choice.answer(ConfirmCardSpec.YES)))
	card.add_action(accept, &"danger")
	card.initial_focus = cancel
	card.cancellable = true
	stack.push(card, ui.submit.bind(Choice.answer(ConfirmCardSpec.NO)))
	stack.layout.call_deferred()
