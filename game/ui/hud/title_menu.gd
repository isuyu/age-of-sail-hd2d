# 验收：无（A4 新-01 定稿帧：标题菜单；只换表现，菜单仍是 GameUi 的 app.title）
# 以存档摘要决定主按钮，右上角齿轮取代重复的设置项。桌面金框单独标出当前焦点。
class_name TitleMenu
extends RefCounted

const MENU: StringName = &"app.title"
## 行高（1920 设计值）：五行加面板上下留白约 362。
const ROW: float = 62.0
const ROW_SIZE: int = 30
const CONTINUE: int = 0
const NEW_GAME: int = 1
const OPTIONS: int = 2
## 原版四项里“结束”的选项值。
const QUIT: int = 3


static func wants(ui: GameUi) -> bool:
	return ui.menu_id == MENU


## 桌面和平板竖排的“回想”在“结束”前。只排导航副本，保留原选项编号和换语言时的索引。
static func order_focus(ui: GameUi, available: Array[Button]) -> void:
	if wants(ui) and not UiScale.is_compact():
		available.sort_custom(
			func(a: Button, b: Button) -> bool: return a.get_index() < b.get_index()
		)


## 换纸面；切图不全时不动（沿用原样式）。
static func dress(ui: GameUi, art: ArtResolver, k: float) -> bool:
	if not HdSubPanel.dress(ui, art, k, ""):
		return false
	for button: Button in ui._buttons:
		button.custom_minimum_size.y = (
			UiScale.target() if UiScale.is_compact() else UiScale.menu_height(ROW * k)
		)
		button.add_theme_font_size_override(&"font_size", TextFit.font_size(ROW_SIZE, k))
		button.add_theme_font_override(&"font", UiSkinHd.font(true))
	if is_instance_valid(ui._settings_button):
		ui._settings_button.hide()
		ui._settings_button.disabled = true
	if ui.navigation.menu != null and ui.navigation.menu.options.size() > OPTIONS:
		_style_rows(ui, art, k)
	var gallery: Button = ui._gallery_button
	if (
		is_instance_valid(gallery)
		and gallery.get_parent() == ui._list
		and ui._buttons.size() > QUIT
	):
		var quit: Button = ui._buttons[QUIT]
		# RC-344：换装随每次排版重跑；“回想”已在“结束”之前时不再挪，否则第二次排版又把它挪回“结束”之后，
		# 两行随排版来回对调，点到的行与看到的字对不上。
		if (
			quit != gallery
			and quit != ui._settings_button
			and quit.get_parent() == ui._list
			and gallery.get_index() > quit.get_index()
		):
			ui._list.move_child(gallery, quit.get_index())
	if UiScale.is_compact():
		# 给兜底入口保留与回想同排的位置。临时收起或恢复齿轮不新建第三排。
		var options: Button = ui._buttons[OPTIONS] if ui._buttons.size() > OPTIONS else null
		var hidden := options != null and not options.visible and options.get_parent() == ui._list
		if hidden:
			options.show()
		HdChoiceRows.pair_commands(ui, k, 3 if _wide(ui) else 2)
		if hidden:
			options.hide()
		_place.call_deferred(ui)
	return true


## 在首次分配焦点前读一次摘要。片头退出问句打开期间也只登记可用行，避免答“否”后还给灰项。
static func prepare_focus(ui: GameUi) -> void:
	if not wants(ui) or ui.navigation.menu == null or ui.navigation.menu.options.size() <= OPTIONS:
		return
	var resume := ui._buttons[CONTINUE]
	resume.disabled = resume.disabled or not _can_continue(ui)
	if resume.disabled:
		resume.focus_mode = Control.FOCUS_NONE


## TitleFlow 的继续项默认可用。每次回到标题读一次轻量摘要，随后的重排复用本轮结果。
static func _can_continue(ui: GameUi) -> bool:
	var owner := ui.navigation.coordinator
	if not is_instance_valid(owner) or owner.session == null or owner.session.save_store == null:
		return false
	for slot: SaveSlotStatus in SaveEntryFlow.build_menu(owner.session, true).slots:
		if slot.valid:
			return true
	return false


static func _style_rows(ui: GameUi, art: ArtResolver, k: float) -> void:
	var resume := ui._buttons[CONTINUE]
	var start := ui._buttons[NEW_GAME]
	var options := ui._buttons[OPTIONS]
	var gear := ui.title_extra
	if gear == null and is_instance_valid(ui.navigation.coordinator):
		gear = ui.navigation.coordinator.preference_button
	if is_instance_valid(gear) and not gear.visibility_changed.is_connected(_gear_changed.bind(ui)):
		gear.visibility_changed.connect(_gear_changed.bind(ui), CONNECT_DEFERRED)
	# 模态临时收起齿轮时，底下的标题菜单不改变排版。
	if ui.active and ui._panel.visible:
		var shown := is_instance_valid(gear) and gear.is_visible_in_tree() and not gear.disabled
		options.visible = not shown
		options.disabled = shown or not ui.navigation.menu.options[OPTIONS].enabled
	var primary := start if resume.disabled else resume
	# 无齿轮时多一行，桌面在原锚点高度内保留全部五项。
	var gap := 2 if not UiScale.mobile_layout and _wide(ui) else 10
	ui._list.add_theme_constant_override(&"separation", roundi(gap * k))
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = Color("ffdf82")
	ring.set_border_width_all(maxi(2, roundi(3 * k)))
	ring.set_corner_radius_all(roundi(8 * k))
	ring.set_content_margin_all(0)
	for button: Button in ui._buttons:
		var kind: StringName = &"primary" if button == primary else &"secondary"
		HdWidgets.style_button(button, art, kind, k)
		button.theme_type_variation = &"HdFramedButton"
		if UiScale.mobile_layout:
			button.custom_minimum_size = UiScale.pill_minimum(ceilf(button.custom_minimum_size.y))
		else:
			button.add_theme_stylebox_override(&"focus", ring)
		if button.disabled:
			button.add_theme_color_override(&"font_disabled_color", ParchmentSkin.MUTED)
			var muted := StyleBoxFlat.new()
			muted.bg_color = Color(ParchmentSkin.MUTED, 0.12)
			muted.border_color = Color(ParchmentSkin.MUTED, 0.35)
			muted.set_border_width_all(maxi(1, roundi(k)))
			muted.set_corner_radius_all(roundi(8 * k))
			button.add_theme_stylebox_override(&"disabled", muted)


static func _gear_changed(ui: GameUi) -> void:
	if is_instance_valid(ui) and wants(ui) and ui.active and ui._panel.visible:
		ui._layout()


static func _wide(ui: GameUi) -> bool:
	var count: int = 0
	for button: Button in ui._buttons:
		if button.visible:
			count += 1
	return count > 4


## 卷轴下最多两行，保留原按钮实例、焦点和点击回调。
static func _place(ui: GameUi) -> void:
	if not is_instance_valid(ui) or not wants(ui) or not UiScale.is_compact():
		return
	var safe: Rect2 = DisplayLayout.control_safe_rect(ui.get_viewport().get_visible_rect().size)
	var k: float = UiScale.factor / 1.5
	ui._scroll.custom_minimum_size.y = ui._list.get_combined_minimum_size().y
	ui._panel.size = Vector2((1120 if _wide(ui) else 800) * k, HdMenuLayout.fit_height(ui))
	var bottom: float = safe.end.y - safe.size.y * 0.08
	var top: float = safe.position.y + safe.size.y * 0.52
	ui._panel.position = (
		Vector2(
			safe.get_center().x - ui._panel.size.x * 0.5, (top + bottom - ui._panel.size.y) * 0.5
		)
		. round()
	)
	ui._refresh_whole_rows.call_deferred()
