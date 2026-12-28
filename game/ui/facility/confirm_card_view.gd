# 接管 ConfirmCardSpec；作答 YES / NO，取消经 GameUi。←→↑↓ 切换，鼠标移上去即选中。
class_name ConfirmCardView
extends UiScreen

const SystemPage = preload("res://game/ui/system_page.gd")
const WIDTH: float = 720.0
const PAD: Vector2 = Vector2(60, 44)
const ON_SIZE: Vector2 = Vector2(190, 62)
const OFF_SIZE: Vector2 = Vector2(130, 52)
const ICON_SIZE: float = 40.0
const ROW_HEIGHT: float = 68.0
const COLUMN_GAP: float = 40.0
const KICKER_COLOR: Color = Color("8a1c10")
const AMOUNT_COLOR: Color = Color("7a4a12")
const GREY_TEXT: Color = Color("c8bfb2")
const SEAL: String = "commission.seal.story"
const SEAL_SIZE: float = 96.0
const COIN_SIZE: float = 64.0
const SHORT_INK: Color = Color("a02416")
const BADGE_SIZE: float = 120.0
const ICON_BADGE_SIZE: float = 96.0
const CHECK_SIZE: float = 34.0
const CHECK_INK: Color = Color("3f7a2c")
const COMPACT: float = 620.0 / 720.0
const COMPACT_PAD_Y: float = 30.0
const COMPACT_BADGE: float = 100.0

## 海上小卡可由 compact_for 和 place_for 指定尺寸与位置。
## 居中确认卡在场（主导 11-20：卡在场时港内街景压暗、城里门牌进入提示与指引签收起，关卡再出来）。
static var centered_open: bool = false
var compact_for: Callable
var place_for: Callable
## 赌桌问句走小卡，触屏放在左栏，桌面放在牌下。
var table: GambleTable
var _covers_table: bool = false
var _compact: bool = false
var _spec: ConfirmCardSpec
var _art: ArtResolver
var _panel: PanelContainer
var _column: VBoxContainer
var _yes: Button
var _no: Button
## 清单卡的文字钮（A3 码-03“调配给 ›”），没有时为空。
var _link: Button
var _action: Button
var _seal: TextureRect
var _hints: HdKeyHints
## 建卡时的界面倍率；正被按着的按钮（按下到松开之间）；按着时倍率变了，等松开再重建。
var _built_factor: float = -1.0
var _held: Button
var _rescale_pending: bool = false


func covers_dialogue() -> bool:
	return (
		not decision_open()
		and (
			(_spec != null and _spec.context.get("hide_dialogue", false) == true)
			or (UiScale.touch_probe.call() and _covers_table)
		)
	)


func hides_dialogue() -> bool:
	return true


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visibility_changed.connect(
		func() -> void:
			centered_open = is_visible_in_tree() and not decision_open()
			if not visible and decision_open() and is_instance_valid(host.facility_view):
				host.facility_view.dialogue.release()
	)
	tree_exiting.connect(func() -> void: centered_open = false)
	_panel = PanelContainer.new()
	add_child(_panel)
	_column = VBoxContainer.new()
	_panel.add_child(_column)
	UiScale.listen(_rescale)
	_panel.minimum_size_changed.connect(_fit, CONNECT_DEFERRED)
	_panel.sort_children.connect(_scroll_body, CONNECT_DEFERRED)
	_seal = TextureRect.new()
	_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_seal.hide()
	add_child(_seal)
	hide()


func present(menu: MenuSpec) -> bool:
	if not menu is ConfirmCardSpec or HdMenuLayout.art == null:
		return false
	_spec = menu as ConfirmCardSpec
	_art = HdMenuLayout.art
	_above_lingering_screens()
	if A3Screens.of(host).fleet_formation.ask(_spec.ask) or HdShipCard.confirm(host, _spec):
		return true
	_covers_table = _on_table()
	_compact = false
	if _spec.layout == ConfirmCardSpec.LAYOUT_QUESTION:
		var requested: bool = compact_for.is_valid() and compact_for.call(_spec)
		_compact = requested or _covers_table
	show()
	_rebuild()
	return true


## 确认卡叠在留屏工作台之上（名单、队形、积载等 A3 屏挂得比确认卡晚，不抬层会被完全挡在后面）。
func _above_lingering_screens() -> void:
	if host == null or get_parent() == null:
		return
	var parent: Node = get_parent()
	var top: int = get_index()
	for screen: UiScreen in host._screens():
		if screen != self and screen.visible and screen.get_parent() == parent:
			top = maxi(top, screen.get_index())
	if top > get_index():
		parent.move_child(self, top)


func _on_table() -> bool:
	var gamble: GambleTable = _table()
	return (
		_spec != null
		and _spec.layout == ConfirmCardSpec.LAYOUT_QUESTION
		and is_instance_valid(gamble)
		and gamble.on_table()
	)


func _table() -> GambleTable:
	if is_instance_valid(table):
		return table
	if is_instance_valid(host) and is_instance_valid(host.facility_view):
		return host.facility_view.gamble
	return null


func spec() -> ConfirmCardSpec:
	return _spec


func decision_open() -> bool:
	return _spec != null and _spec.context.has("decision")


func handle_input(event: InputEvent) -> bool:
	if decision_open():
		return host.facility_view.dialogue.decision.navigate(event)
	var focused := get_viewport().gui_get_focus_owner() as Button
	for action: StringName in [&"app_left", &"app_right", &"app_up", &"app_down"]:
		if not GameInputActions.pressed(event, action, true):
			continue
		if is_instance_valid(_link) and action == &"app_up":
			(_action if is_instance_valid(_action) else _link).grab_focus()
		elif is_instance_valid(_link) and action == &"app_down":
			_focus_first(false)
		elif focused != null and focused in [_link, _action]:
			if is_instance_valid(_action):
				(_link if focused == _action else _action).grab_focus()
			else:
				_focus_first(false)
		elif is_instance_valid(_no) and not _yes.disabled:
			(_yes if focused == _no else _no).grab_focus()
		return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		if focused != null and focused in [_yes, _no, _link, _action] and not focused.disabled:
			focused.pressed.emit()
		return true
	return false


func _dock() -> bool:
	return _spec != null and _spec.ask != null and _spec.ask.id == &"ui:sea.dock.ask"


func _k() -> float:
	if _dock():
		# 靠港卡贴锚标，宽度留在半屏以内。窄档内宽容纳两枚 97 单位按钮与沟槽。
		var width := DisplayLayout.control_safe_rect(get_viewport_rect().size).size.x
		return clampf(width * 0.4, UiScale.ui_px(248), UiScale.ui_px(360)) / WIDTH
	var k: float = UiScale.factor / 1.5 * (COMPACT if _compact else 1.0)
	if UiScale.mobile_layout:
		var safe := DisplayLayout.control_safe_rect(get_viewport_rect().size)
		if not _compact and not _business():
			k = maxf(k, minf(UiScale.device_factor * 0.4, safe.size.y / 825))
		if deal_card() and _in_facility() and UiScale.is_compact():
			return DealCard.fit_scale(host.facility_view, safe, k)
		if _covers_table:
			k = clampf(k, safe.size.x * 0.28 / WIDTH, safe.size.x * 0.35 / WIDTH)
	return k


## 触点按下期间延后重建，防止在松开前更换按钮。委托和赌桌还依赖安全区尺寸。
func _rescale() -> void:
	if not visible or _spec == null:
		return
	if (
		not decision_open()
		and not UiScale.mobile_layout
		and is_equal_approx(UiScale.factor, _built_factor)
	):
		_fit()
		return
	if is_instance_valid(_held):
		_rescale_pending = true
		return
	_rebuild()


func _hold(button: Button) -> void:
	_held = button


func _release_hold() -> void:
	_held = null
	if _rescale_pending:
		_rescale_pending = false
		_rescale.call_deferred()


func _rebuild() -> void:
	_held = null
	_rescale_pending = false
	_panel.visible = not decision_open()
	if decision_open():
		_built_factor = UiScale.factor
		host.facility_view.dialogue.present_actions(self)
		return
	_build()
	_built_factor = UiScale.factor
	for button: Node in _column.find_children("*", "Button", true, false):
		var pressable: Button = button as Button
		pressable.button_down.connect(_hold.bind(pressable))
		pressable.button_up.connect(_release_hold)


func owns_hints() -> bool:
	return visible and _spec != null and (_spec.notice or _business() or not _in_facility())


func _in_facility() -> bool:
	return is_instance_valid(host.facility_view) and host.facility_view.visible


func _business() -> bool:
	return _spec != null and _spec.context.has("business")


func _card_hints(k: float) -> void:
	if is_instance_valid(_hints):
		_hints.hide()
	if not owns_hints():
		return
	if _hints == null:
		_hints = HdKeyHints.new()
		_hints.follows_input = true
		_hints.steady = true
		_hints.min_width = 0
		add_child(_hints)
	_hints.set_art(_art)
	if _spec.notice:
		_hints.show_hints(HdKeyHints.detail_sets(host))
		_hints.visible = not _hints.items().is_empty()
		_hints.fit(DisplayLayout.safe_rect(get_viewport_rect().size), k)
		return
	var pick: String = host.label(TextRef.ui("archive.choose"))
	var ok: String = host.label(TextRef.ui("hud.hint.confirm"))
	var back: String = host.label(TextRef.ui("common.back"))
	_hints.show_hints(
		{
			&"mouse":
			[
				["mouse_left", host.label(TextRef.ui("hud.hint.left_click")), ok],
				["mouse_right", host.label(TextRef.ui("preferences.hint.right_click")), back]
			],
			&"keyboard": [["", "← →", pick], ["enter", "Enter", ok], ["esc", "Esc", back]],
			&"controller": [["", "← →", pick], ["a", "A", ok], ["b", "B", back]]
		}
	)
	_hints.visible = not _hints.items().is_empty()
	_hints.fit(DisplayLayout.safe_rect(get_viewport_rect().size), k)


func _build() -> void:
	if not visible or _spec == null:
		return
	var k: float = _k()
	_card_hints(k)
	var keep_no: bool = is_instance_valid(_no) and _no.has_focus()
	for child: Node in _column.get_children():
		_column.remove_child(child)
		child.queue_free()
	_yes = null
	_no = null
	_link = null
	_action = null
	var style: StyleBoxTexture = ParchmentSkin.panel(_art, k)
	style.content_margin_left = PAD.x * k
	style.content_margin_right = PAD.x * k
	var padding: float = COMPACT_PAD_Y if _compact else PAD.y
	if deal_card() and _in_facility() and UiScale.is_compact():
		padding = 26.0
	if _covers_table and UiScale.touch_probe.call():
		padding = 36.0 if UiScale.mobile_layout else 22.0
	style.content_margin_top = padding * k
	style.content_margin_bottom = padding * k
	_panel.add_theme_stylebox_override(&"panel", style)
	_column.add_theme_constant_override(&"separation", roundi(12 * k))
	_seal.visible = (
		(amount_card() or _spec.layout != ConfirmCardSpec.LAYOUT_AUTO)
		and not _business()
		and not commission_card()
		and not deal_card()
		and _art != null
	)
	if commission_card():
		# 委托卡自带撕边羊皮纸，外框不再垫一层纸。
		_panel.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
		_commission(k)
	elif deal_card():
		DealCard.build(self, k)
	elif checklist_card():
		_checklist(k)
	elif _spec.layout == ConfirmCardSpec.LAYOUT_QUESTION:
		_question(k)
	elif amount_card():
		_amount_card(k)
	else:
		if _spec.kicker != null:
			_line(host.label(_spec.kicker), KICKER_COLOR, 26, true)
		if _spec.title_text != null:
			_line(_name(), ParchmentSkin.INK, 44, true)
			_rule(k)
		if _spec.caption != null:
			var size: int = 28 if _spec.amount >= 0 else 26
			_line(host.label(_spec.caption), ParchmentSkin.MUTED, size)
		if not _spec.items.is_empty():
			_grid(k)
		if _spec.amount >= 0:
			_amount(k)
			_rule(k)
		if _spec.footnote != null:
			_line(host.label(_spec.footnote), ParchmentSkin.MUTED, 26)
	if not deal_card():
		_footer(k)
	_fit()
	_focus_first(keep_no)


func _focus_first(keep_no: bool) -> void:
	var first: Button = _no if (_spec.default_no or keep_no) and is_instance_valid(_no) else _yes
	if first == _yes and _yes.disabled and is_instance_valid(_no):
		first = _no
	first.grab_focus()
	_mark()


## 带现有、成交后现金的金额卡（ConfirmCardSpec.make_price），不是结果卡、没有清单。
func amount_card() -> bool:
	return (
		_spec != null
		and _spec.layout == ConfirmCardSpec.LAYOUT_AUTO
		and _spec.money >= 0
		and not _spec.notice
		and _spec.items.is_empty()
	)


func commission_card() -> bool:
	return _spec != null and _spec.layout == ConfirmCardSpec.LAYOUT_COMMISSION


## 触屏委托书在关闭键上方完整展示，避免印章落进滚动区。
func _commission(k: float) -> void:
	var painter: CommissionCardPainter = CommissionCardPainter.new()
	painter.width = CommissionCardPainter.CARD_SOURCE.x
	var showing: Dictionary = CommissionCardPainter.from_spec(_spec, host.label)
	var card: Control = Control.new()
	card.name = "CommissionCard"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if UiScale.mobile_layout:
		var safe := DisplayLayout.control_safe_rect(get_viewport_rect().size)
		var room := safe.size.y * 0.73 - maxf(UiScale.target(), ON_SIZE.y * k) - 12 * k
		k = minf(k, room / painter.card_size(1).y)
	card.custom_minimum_size = painter.card_size(k)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.draw.connect(func() -> void: painter.paint(card, showing, _art, 1.0))
	_column.add_child(card)


func deal_card() -> bool:
	return _spec != null and _spec.layout == ConfirmCardSpec.LAYOUT_DEAL


func checklist_card() -> bool:
	return _spec != null and _spec.layout == ConfirmCardSpec.LAYOUT_CHECKLIST


## 按钮居中的版式：金额卡、纯问句卡、清单卡（定稿帧 04、14）。
func _centered() -> bool:
	return amount_card() or _spec.layout != ConfirmCardSpec.LAYOUT_AUTO


func _question(k: float) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "QuestionRow"
	row.add_theme_constant_override(&"separation", roundi(28 * k))
	_gap(SEAL_SIZE * (0.12 if _compact else 0.3) * k)
	var side: float = (COMPACT_BADGE if _compact else BADGE_SIZE) * k
	var picture: Texture2D = _badge_texture()
	var ask_px := ParchmentSkin.type_px(15) if _dock() else TextFit.font_size(34, k)
	var prompt := host.label(_spec.ask) if _spec.ask != null else ""
	if _dock() and picture != null:
		var room := (WIDTH - PAD.x * 2 - 28) * k - side
		var font := UiSkinHd.font(true)
		if font.get_string_size(prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, ask_px).x > room:
			picture = null
	if picture != null and _face_badge():
		# 人物：头像加圆框（A2 海上 14 靠港的参谋）。
		var holder: Control = Control.new()
		holder.name = "Badge"
		holder.custom_minimum_size = Vector2.ONE * side
		holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var medal: DialogMedallion = DialogMedallion.new()
		medal.set_art(_art)
		medal.show_face(picture)
		holder.add_child(medal)
		# 头像圆铺满圆章位，金圈外沿伸出一点。
		var ratio: float = side / DialogMedallion.FACE.size.x
		medal.place(-DialogMedallion.FACE.position * ratio, ratio)
		row.add_child(holder)
	elif picture != null:
		# 物品：无框图标（A2 海上 17 赠礼的面包）。
		var icon: TextureRect = TextureRect.new()
		icon.name = "Badge"
		icon.texture = picture
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2.ONE * ICON_BADGE_SIZE * k
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon)
	var text: VBoxContainer = VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.add_theme_constant_override(&"separation", roundi(8 * k))
	if _spec.caption != null:
		var remark: Label = Label.new()
		remark.name = "Remark"
		remark.text = host.label(_spec.caption)
		remark.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var px := ParchmentSkin.type_px(13) if _dock() else TextFit.font_size(26, k)
		ParchmentSkin.text(remark, ParchmentSkin.MUTED, px)
		if _dock() and picture == null:
			remark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		TextFit.apply(remark, TextFit.Mode.WRAP)
		text.add_child(remark)
	if _spec.title_text != null:
		# A3 码-01（主导 11-20）：标题写说话人名字，卡上看得出是谁在说。
		var speaker: Label = Label.new()
		speaker.name = "Speaker"
		speaker.text = _name()
		speaker.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		ParchmentSkin.text(speaker, ParchmentSkin.INK, TextFit.font_size(28, k), true)
		text.add_child(speaker)
	var ask: Label = Label.new()
	ask.name = "Question"
	ask.text = prompt
	ask.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_LEFT if picture != null else HORIZONTAL_ALIGNMENT_CENTER
	)
	ParchmentSkin.text(ask, ParchmentSkin.INK, ask_px, true)
	TextFit.apply(ask, TextFit.Mode.WRAP)
	text.add_child(ask)
	if _spec.footnote != null:
		# A3 码-01：原台词下面一行淡墨小字（“现薪 ×× → 新薪 ××”）。
		var note: Label = Label.new()
		note.name = "Footnote"
		note.text = host.label(_spec.footnote)
		note.horizontal_alignment = ask.horizontal_alignment
		ParchmentSkin.text(note, ParchmentSkin.INK, TextFit.font_size(ParchmentSkin.BODY, k))
		text.add_child(note)
	row.add_child(text)
	_column.add_child(row)
	_gap((6 if _compact else 24) * k)


## 主导 11-21：问句整句一行放下（1280 档“吗？”曾单独掉行）。按问句单行宽加头像位与边距算卡宽，
## 不缩字号、不缩字距；卡宽仍不小于 WIDTH，也不超出安全区（_fit 里再取 min）。
func _question_width() -> float:
	var row: HBoxContainer = _column.get_node_or_null(^"QuestionRow") as HBoxContainer
	if row == null:
		return 0.0
	var ask: Label = row.find_child("Question", true, false) as Label
	if ask == null or ask.text.is_empty():
		return 0.0
	var font: Font = ask.get_theme_font(&"font")
	var size: int = ask.get_theme_font_size(&"font_size")
	var width: float = font.get_string_size(ask.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var k: float = _k()
	var badge: Control = row.get_node_or_null(^"Badge") as Control
	if badge != null:
		width += badge.custom_minimum_size.x + row.get_theme_constant(&"separation")
	# 两侧内边距，再留 1 个字宽免得测量取整后又折行。
	return ceilf(width + PAD.x * k * 2.0 + size)


## 卡里正放着人物头像（A2 海上 13、14、20 的参谋）：右下对白头像不必再画一遍（DialogPortraits.muted）。
func shows_face() -> bool:
	return visible and _spec != null and _face_badge()


## 圆章放的是人物头像（带圆框），否则是美术图标（无框）。
func _face_badge() -> bool:
	return _spec.badge_person != null and _person_face() != null


func _person_face() -> Texture2D:
	if _art == null or _spec.badge_person == null:
		return null
	var person: Person = _spec.badge_person
	var face: StringName = PortraitIds.person(person, PortraitIds.nation(person, Callable()))
	return DialogMedallion.face_for(_art, face)


## 圆章图：人物头像优先，其次美术 id；都没有就不放圆章。
func _badge_texture() -> Texture2D:
	if _art == null:
		return null
	var face: Texture2D = _person_face()
	if face != null:
		return face
	if _spec.badge_fallback.is_empty():
		return UiSkinHd.texture(_art, String(_spec.badge)) if not _spec.badge.is_empty() else null
	# 有退选图（道具实物图）时先查索引，缺图不去解析，免得报缺资源。
	for key: StringName in [_spec.badge, _spec.badge_fallback]:
		if not key.is_empty() and FacilityView.indexed(_art, StringName("ui:hd2d." + key)):
			return UiSkinHd.texture(_art, String(key))
	return null


## 清单卡（定稿帧 14）：火漆、标题、勾叉行（叉行红字）、居中问句。
func _checklist(k: float) -> void:
	_column.add_theme_constant_override(&"separation", roundi(10 * k))
	_gap(SEAL_SIZE * 0.35 * k)
	var head: Label = _line(_name(), ParchmentSkin.INK, 40, true)
	head.name = "ChecklistTitle"
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for index: int in _spec.checks.size():
		var item: Dictionary = _spec.checks[index]
		var mark: int = item.get("mark", ConfirmCardSpec.MARK_NONE)
		var row: HBoxContainer = HBoxContainer.new()
		row.name = "Check%d" % index
		row.add_theme_constant_override(&"separation", roundi(16 * k))
		var icon: TextureRect = TextureRect.new()
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2.ONE * CHECK_SIZE * k
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if mark != ConfirmCardSpec.MARK_NONE and _art != null:
			_check_icon(icon, mark == ConfirmCardSpec.MARK_OK)
		row.add_child(icon)
		var ref: TextRef = item.get("text")
		var label: Label = Label.new()
		label.text = host.label(ref) if ref != null else ""
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var fail: bool = mark == ConfirmCardSpec.MARK_FAIL
		ParchmentSkin.text(
			label, SHORT_INK if fail else ParchmentSkin.INK, TextFit.font_size(28, k), fail
		)
		TextFit.apply(label, TextFit.Mode.WRAP)
		row.add_child(label)
		_column.add_child(row)
	if _spec.link != null:
		_link_row(k)
	if _spec.action != null and _spec.footnote != null:
		_line(host.label(_spec.footnote), Color("20553b"), 25)
	if _spec.amount >= 0:
		_checklist_total(k)
		if _spec.money >= 0:
			_checklist_after(k)
	if _spec.ask != null:
		var ask: Label = _line(host.label(_spec.ask), ParchmentSkin.INK, 28)
		ask.name = "ChecklistAsk"
		ask.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gap(16 * k)


## D5 检查标记（主导 11-21：ui:hd2d.check.ok 绿墨对勾、check.fail 红墨叉，自带颜色）。
## 切图未入库时退回旧的单色线条 icon.check.*，按行染色（定稿帧 14：对勾绿、红叉红）。
func _check_icon(icon: TextureRect, ok: bool) -> void:
	var key: String = "check.ok" if ok else "check.fail"
	if HdWidgets.has_cut(_art, key):
		icon.texture = UiSkinHd.texture(_art, key)
		return
	icon.texture = UiSkinHd.texture(_art, "icon." + key)
	icon.modulate = CHECK_INK if ok else SHORT_INK


## A3 船-11（定稿帧 22）：清单行下一道细线，左写金额标签（淡墨），右写大字金额（深墨粗体）。
func _checklist_total(k: float) -> void:
	_gap(6 * k)
	_rule(k)
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "ChecklistTotal"
	var caption: Label = Label.new()
	caption.text = host.label(_spec.caption) if _spec.caption != null else ""
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ParchmentSkin.text(caption, ParchmentSkin.MUTED, TextFit.font_size(28, k))
	row.add_child(caption)
	var value: Label = Label.new()
	value.name = "ChecklistAmount"
	value.text = host.label(DisplayFormat.purse(_spec.amount))
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ParchmentSkin.text(value, ParchmentSkin.INK, TextFit.font_size(40, k), true)
	row.add_child(value)
	_column.add_child(row)


## A3 船-13（定稿帧 26）：金额行下一行“付后现金　×金块 ×金币”，左淡墨、右深墨（钱不够时红字）。
func _checklist_after(k: float) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "ChecklistAfter"
	var caption: Label = Label.new()
	caption.text = host.label(TextRef.ui("confirm.cash_after"))
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ParchmentSkin.text(caption, ParchmentSkin.MUTED, TextFit.font_size(28, k))
	row.add_child(caption)
	var value: Label = Label.new()
	value.name = "ChecklistAfterValue"
	value.text = host.label(DisplayFormat.purse(_spec.money_after))
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var ink: Color = SHORT_INK if _spec.money_after < 0 else ParchmentSkin.INK
	ParchmentSkin.text(value, ink, TextFit.font_size(28, k))
	row.add_child(value)
	_column.add_child(row)


## 定稿帧 14：勾叉行下一行文字链“粮食分配 ›”，与行文字左对齐；点它作答 LINK。
func _link_row(k: float) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "ChecklistLinkRow"
	row.add_theme_constant_override(&"separation", 0)
	var indent: Control = Control.new()
	indent.custom_minimum_size.x = (CHECK_SIZE + 16) * k
	row.add_child(indent)
	if _spec.action != null:
		row.add_theme_constant_override(&"separation", roundi(24 * k))
		_action = HdWidgets.button(
			row, _art, host.label(_spec.action), &"primary", k, Vector2(236, 66)
		)
		_action.name = "ChecklistSupply"
		_action.pressed.connect(func() -> void: host.submit(Choice.answer(ConfirmCardSpec.ACTION)))
		_action.mouse_entered.connect(_action.grab_focus)
		_action.focus_entered.connect(_mark)
	_link = Button.new()
	_link.name = "ChecklistLink"
	_link.text = host.label(_spec.link) + " ›"
	_link.flat = true
	_link.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus", &"hover_pressed"]:
		_link.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_link.add_theme_font_override(&"font", UiSkinHd.font(false))
	# 主导 11-20：正文字号、深墨色、带下划线，一看就是能点的文字链；悬停或焦点时转金褐色。
	_link.add_theme_font_size_override(&"font_size", TextFit.font_size(ParchmentSkin.BODY, k))
	_link.add_theme_color_override(&"font_color", ParchmentSkin.INK)
	for state: StringName in [
		&"font_hover_color", &"font_focus_color", &"font_pressed_color", &"font_hover_pressed_color"
	]:
		_link.add_theme_color_override(state, AMOUNT_COLOR)
	_link.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_link.pressed.connect(func() -> void: host.submit(Choice.answer(ConfirmCardSpec.LINK)))
	_link.mouse_entered.connect(_link.grab_focus)
	_link.focus_entered.connect(_mark)
	_link.draw.connect(_underline)
	if UiScale.is_compact():
		_link.custom_minimum_size = Vector2.ONE * UiScale.target()
		if _action != null:
			_action.custom_minimum_size.y = UiScale.target()
	row.add_child(_link)
	_column.add_child(row)


## 文字链下划线：跟字色走（平时深墨，悬停金褐），只划文字宽，不划整行。
func _underline() -> void:
	var font: Font = _link.get_theme_font(&"font")
	var size: int = _link.get_theme_font_size(&"font_size")
	var width: float = font.get_string_size(_link.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var hot: bool = _link.has_focus() or _link.is_hovered()
	var color: Color = AMOUNT_COLOR if hot else ParchmentSkin.INK
	var left: float = _link.get_theme_stylebox(&"normal").get_margin(SIDE_LEFT)
	var base: float = (_link.size.y + font.get_height(size)) * 0.5 - font.get_descent(size) + 3.0
	var thick: float = maxf(1.0, roundf(size / 14.0))
	_link.draw_line(Vector2(left, base), Vector2(left + width, base), color, thick)


func _gap(height: float) -> void:
	var gap: Control = Control.new()
	gap.custom_minimum_size.y = height
	_column.add_child(gap)


## 钱不够（成交后现金为负）：“是”禁用，金额标红，下挂纸签“金币不够”。
func short_of_money() -> bool:
	return amount_card() and _spec.money_after < 0


func _amount_card(k: float) -> void:
	_column.add_theme_constant_override(&"separation", roundi(8 * k))
	var spacer: Control = Control.new()
	spacer.custom_minimum_size.y = SEAL_SIZE * 0.35 * k
	_column.add_child(spacer)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", roundi(24 * k))
	var coin: TextureRect = TextureRect.new()
	coin.texture = UiSkinHd.icon(_art, "status.gold")
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin.custom_minimum_size = Vector2.ONE * COIN_SIZE * k
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(coin)
	var text: VBoxContainer = VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override(&"separation", roundi(6 * k))
	var short: bool = short_of_money()
	var title: Label = Label.new()
	title.name = "AmountTitle"
	var caption: String = host.label(_spec.caption) if _spec.caption != null else ""
	title.text = (caption + " " + host.label(DisplayFormat.purse(_spec.amount))).strip_edges()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ParchmentSkin.text(title, SHORT_INK if short else ParchmentSkin.INK, ceili(34 * k), true)
	text.add_child(title)
	var income: bool = _spec.money_after > _spec.money
	var after: Label = Label.new()
	after.name = "AmountAfter"
	# 钱不够时写现有（付后是负数，写出来没意义），够时写付后／收后现金。
	var line: TextRef = TextRef.ui(
		"confirm.after_income" if income else "confirm.after_pay",
		[DisplayFormat.purse(_spec.money_after)]
	)
	if short:
		line = TextRef.ui("confirm.funds", [DisplayFormat.purse(_spec.money)])
	after.text = host.label(line)
	after.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ParchmentSkin.text(after, ParchmentSkin.MUTED, ceili(24 * k))
	text.add_child(after)
	if short:
		var holder: CenterContainer = CenterContainer.new()
		HdWidgets.tag(holder, _art, host.label(TextRef.ui("confirm.short")), &"paper_warn", k)
		text.add_child(holder)
	row.add_child(text)
	# 右侧与金币等宽的空位，标题落在卡片正中。
	var balance: Control = Control.new()
	balance.custom_minimum_size.x = COIN_SIZE * k
	row.add_child(balance)
	_column.add_child(row)
	var gap: Control = Control.new()
	gap.custom_minimum_size.y = 24 * k
	_column.add_child(gap)


## 折行后最小高度才定下来，所以跟着 minimum_size_changed 再摆一次。
func _fit() -> void:
	if decision_open():
		return
	PanelFit.reset(_panel)
	var safe: Rect2 = DisplayLayout.control_safe_rect(get_viewport().get_visible_rect().size)
	var limit: float = safe.size.x * 0.86 if UiScale.is_compact() else safe.size.x
	if _dock():
		limit = minf(limit, WIDTH * _k())
	elif UiScale.mobile_layout and _covers_table:
		limit = safe.size.x * 0.35
	_panel.size = Vector2(minf(maxf(WIDTH * _k(), _question_width()), limit), 0)
	_panel.position = safe.get_center() - _panel.size * 0.5
	if place_for.is_valid() and _spec != null:
		var size: Vector2 = _panel.size.max(_panel.get_combined_minimum_size())
		var at: Variant = place_for.call(_spec, size, SEAL_SIZE * _k() * 0.4)
		if at is Vector2:
			_panel.position = at
	if deal_card():
		DealCard.place(self, safe, _k())
	if _on_table():
		_panel.position = _table().place_card(_panel.size, SEAL_SIZE * _k() * 0.4, safe)
	if UiScale.is_compact() and not deal_card() and not _covers_table:
		var edge: Vector2 = (safe.size * Vector2(0.055, 0.08)).ceil()
		if _seal.visible:
			edge.y += ceilf(SEAL_SIZE * _k() * 0.4)
		_panel.position = _panel.position.clamp(safe.position + edge, safe.end - edge - _panel.size)
	if is_instance_valid(host) and _in_facility() and not deal_card() and not _covers_table:
		var overhang := SEAL_SIZE * _k() * 0.4 if _seal.visible else 0.0
		host.clearance.place(_panel, safe, overhang)
	if is_instance_valid(_seal) and _seal.visible and _art != null:
		var side: float = SEAL_SIZE * _k() * _panel.scale.x
		_seal.texture = UiSkinHd.texture(_art, SEAL)
		_seal.size = Vector2.ONE * side
		_seal.position = Vector2(
			_panel.position.x + (_panel.size.x * _panel.scale.x - side) * 0.5,
			_panel.position.y - side * 0.4
		)


## 长清单只滚正文，底部动作行始终留在纸面内，焦点跟随正文里的操作链接。
func _scroll_body() -> void:
	if decision_open():
		return
	if not UiScale.is_compact() or not is_visible_in_tree():
		return
	var limit: float = DisplayLayout.control_safe_rect(get_viewport_rect().size).size.y * 0.75
	if _panel.get_combined_minimum_size().y <= limit:
		return
	if _column.get_child_count() < 2 or _column.get_child(0) is ScrollContainer:
		return
	var footer: Control = _column.get_child(-1) as Control
	var gap: int = _column.get_theme_constant(&"separation")
	var room: float = limit - _panel.get_theme_stylebox(&"panel").get_minimum_size().y
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# 使用随内容移动的竖向滑块，不在固定底栏上叠加翻页热区。
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus = true
	scroll.custom_minimum_size.y = floorf(room - gap - footer.get_combined_minimum_size().y)
	var body: VBoxContainer = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override(&"separation", gap)
	scroll.add_child(body)
	for child: Node in _column.get_children():
		if child != footer:
			child.reparent(body, false)
	_column.add_child(scroll)
	_column.move_child(scroll, 0)
	_panel.size.y = 0


func _name() -> String:
	var value: Variant = _spec.title_text
	if value is TextRef:
		var ref: TextRef = value
		return host.label(ref)
	return str(value)


func _line(text: String, color: Color, size: int, bold: bool = false) -> Label:
	var line: Label = Label.new()
	line.text = text
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ParchmentSkin.text(line, color, ceili(size * _k()), bold)
	_column.add_child(line)
	return line


func _rule(k: float) -> void:
	var rule: Panel = Panel.new()
	rule.custom_minimum_size.y = 3 * k
	rule.add_theme_stylebox_override(&"panel", ParchmentSkin.box(_art, "rule"))
	_column.add_child(rule)


## 损失分项两列，每项下一道细线。
func _grid(k: float) -> void:
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", roundi(COLUMN_GAP * k))
	grid.add_theme_constant_override(&"v_separation", 0)
	for item: Array in _spec.items:
		grid.add_child(_cell(item, k))
	_column.add_child(grid)


func _cell(item: Array, k: float) -> Control:
	var cell: VBoxContainer = VBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.custom_minimum_size.y = ROW_HEIGHT * k
	cell.add_theme_constant_override(&"separation", 0)
	var row: HBoxContainer = HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override(&"separation", roundi(12 * k))
	var icon: TextureRect = TextureRect.new()
	var key: String = item[0]
	icon.texture = UiSkinHd.texture(_art, "parchment.loss." + key)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE) * k
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var name_ref: TextRef = item[1]
	var name: Label = Label.new()
	name.text = host.label(name_ref)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ParchmentSkin.text(name, ParchmentSkin.INK, ceili(26 * k))
	row.add_child(name)
	var value_ref: TextRef = item[2]
	var value: Label = Label.new()
	value.text = host.label(value_ref)
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ParchmentSkin.text(value, ParchmentSkin.INK, ceili(32 * k), true)
	row.add_child(value)
	cell.add_child(row)
	var line: Panel = Panel.new()
	line.custom_minimum_size.y = 2 * k
	line.add_theme_stylebox_override(&"panel", ParchmentSkin.box(_art, "rule"))
	cell.add_child(line)
	return cell


func _amount(k: float) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override(&"separation", roundi(24 * k))
	var value: Label = Label.new()
	value.text = host.label(DisplayFormat.purse(_spec.amount))
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ParchmentSkin.text(value, AMOUNT_COLOR, ceili(80 * k), true)
	TextFit.apply(value, TextFit.Mode.SHRINK, 0.5)
	row.add_child(value)
	_column.add_child(row)


func _footer(k: float) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	var centered: bool = _centered()
	row.alignment = BoxContainer.ALIGNMENT_CENTER if centered else BoxContainer.ALIGNMENT_END
	var gap := UiScale.ui_px(8) if _dock() else roundi((40 if centered else 20) * k)
	row.add_theme_constant_override(&"separation", gap)
	if _spec.ask != null and (not centered or amount_card()):
		var ask: Label = Label.new()
		ask.text = host.label(_spec.ask)
		ask.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ask.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ParchmentSkin.text(ask, ParchmentSkin.MUTED, ceili(28 * k))
		row.add_child(ask)
	var yes_key: String = "common.confirm" if _spec.notice else "common.yes"
	if commission_card():
		yes_key = "task.card.close"
	_yes = _button(host.label(TextRef.ui(yes_key)), ConfirmCardSpec.YES)
	row.add_child(_yes)
	_yes.disabled = short_of_money() or _spec.yes_blocked
	if not _spec.notice:
		_no = _button(host.label(TextRef.ui("common.no")), ConfirmCardSpec.NO)
		row.add_child(_no)
	_column.add_child(row)


func _button(text: String, value: int) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(func() -> void: host.submit(Choice.answer(value)))
	if _dock():
		var role := &"brass" if value == ConfirmCardSpec.YES else &"ivory"
		HdWidgets.dress_action(button, _art, role, ParchmentSkin.type_px(16))
		var height := ceilf(44 * UiScale.ui_unit())
		var ratio := 2.2 if WIDTH * _k() < UiScale.ui_px(348) else 3.2
		button.custom_minimum_size = Vector2(ceilf(height * ratio), height)
	button.focus_entered.connect(_mark)
	button.mouse_entered.connect(
		func() -> void:
			if not button.disabled:
				button.grab_focus()
	)
	return button


## 靠港与议价卡保持按钮材质，其余卡用焦点标主钮。
func _mark() -> void:
	if decision_open() or deal_card() or _dock():
		return
	var k: float = _k()
	for button: Button in [_yes, _no]:
		if not is_instance_valid(button):
			continue
		var selected: bool = button.has_focus() and not button.disabled
		# 被禁用的“是”用灰钮，避免细框与纸面混在一起。
		var grey: bool = button.disabled and _spec.yes_blocked
		var kind: String = "primary" if selected or grey else "quiet"
		if _business():
			HdWidgets.style_button(button, _art, &"primary" if selected else &"secondary", k)
			button.custom_minimum_size = Vector2(246, 68) * k
			if UiScale.touch_probe.call():
				button.custom_minimum_size.y = maxf(UiScale.target(), button.custom_minimum_size.y)
			button.custom_minimum_size = UiScale.text_minimum(button.custom_minimum_size)
			continue
		var minimum := ceili(12 * UiScale.device_factor) if UiScale.mobile_layout else 0
		ParchmentSkin.button(button, _art, kind, maxi(minimum, ceili(30 * k)))
		if grey:
			button.add_theme_color_override(&"font_disabled_color", GREY_TEXT)
		button.custom_minimum_size = (ON_SIZE if selected else OFF_SIZE) * k
		if UiScale.mobile_layout:
			if amount_card():
				SystemPage.touch_action(button, ON_SIZE * k, 3.0)
			else:
				button.custom_minimum_size = UiScale.text_minimum(ON_SIZE * k)
