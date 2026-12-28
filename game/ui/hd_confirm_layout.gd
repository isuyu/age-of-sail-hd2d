# HD-2D 是/否确认（用户 10-26 定 Q2）：画面居中小窗，底部并排“是 / 否”两个按钮；不再列“返回”，
# 取消用右键或返回键。只改位置与外观，作答与取消语义仍由 GameUi 负责。
# 与退出问句共用羊皮纸、红蜡封与焦点金钮。桌面保留原框宽与按钮行尺寸。
class_name HdConfirmLayout
extends RefCounted

const WIDTH: float = 720.0
const MOBILE_WIDTH: float = 920.0
const PADDING: float = 24.0

## RC-020：画面上有不能压的东西时（标题卷轴标志），给出确认框可放的区域（全局坐标）；空区表示照常居中。
## 由 HdTitleScreen 挂上（dialog_zone）。
static var keep_clear: Callable = Callable()
## 最近一次排成系统确认框的宿主（A2 城市 17：港内命令列据此判断确认框在不在场）。
static var _host: WeakRef


## 暗幕铺满根节点，纸边和火漆画在面板底色上，不参与容器测量。面板由所有菜单共用。
class MobilePaper:
	extends ColorRect
	var panel: PanelContainer
	var art: ArtResolver
	var paper: StyleBoxTexture
	var seal: Texture2D
	var base := StyleBoxFlat.new()
	var previous: StyleBox
	var scale_factor: float = -1.0

	func attach(ui: GameUi) -> void:
		name = "ConfirmDim"
		panel = ui._panel
		art = HdMenuLayout.art if HdMenuLayout.art != null else ArtResolver.new()
		color = Color(0, 0, 0, 0.5)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		hide()
		ui._root.add_child(self)
		ui._root.move_child(self, panel.get_index())
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		panel.draw.connect(_draw_paper)
		panel.visibility_changed.connect(_sync.bind(ui))

	func _sync(ui: GameUi) -> void:
		if panel.visible and HdConfirmLayout.applies(ui):
			dress(UiScale.factor / 1.5)
		else:
			clear()

	func dress(k: float) -> void:
		if not visible:
			if panel.has_theme_stylebox_override(&"panel"):
				previous = panel.get_theme_stylebox(&"panel")
			panel.add_theme_stylebox_override(&"panel", base)
			show()
		if scale_factor == k:
			return
		scale_factor = k
		base.bg_color = Color("e8d8b6")
		base.border_color = ParchmentSkin.MUTED
		base.set_border_width_all(ceili(UiScale.px(2)))
		base.set_content_margin_all(UiScale.px(24))
		if HdWidgets.has_cut(art, "panel.s"):
			paper = HdPaper.panel(art, k, Vector2.ZERO)
		if HdWidgets.has_cut(art, "commission.seal.story"):
			seal = UiSkinHd.texture(art, "commission.seal.story")
		panel.queue_redraw()

	func _draw_paper() -> void:
		if not visible:
			return
		if paper != null:
			panel.draw_style_box(paper, Rect2(Vector2.ZERO, panel.size))
		if seal != null:
			panel.draw_texture_rect(seal, Rect2(UiScale.size(20, 20), UiScale.size(40, 40)), false)

	func clear() -> void:
		if not visible:
			return
		hide()
		if panel.get_theme_stylebox(&"panel") == base:
			if previous != null:
				panel.add_theme_stylebox_override(&"panel", previous)
			else:
				panel.remove_theme_stylebox_override(&"panel")
		previous = null


## 标准两键确认才换成小窗；选主角等自带确认的画面不经过这里。
static func applies(ui: GameUi) -> bool:
	return ui._kind == &"confirm" and ui._buttons.size() == 2


static func fit(ui: GameUi) -> bool:
	var dim := ui._root.get_node_or_null(^"ConfirmDim") as MobilePaper
	if not ui._panel.visible or not applies(ui):
		if dim != null:
			dim.clear()
		# 关闭后仍可能收到本帧排队的重排通知。
		return applies(ui)
	_host = weakref(ui)
	var k: float = UiScale.factor / 1.5
	var safe: Rect2 = DisplayLayout.safe_rect(ui.get_viewport().get_visible_rect().size)
	ui._panel.theme = null
	if dim == null:
		dim = MobilePaper.new()
		dim.attach(ui)
	dim.dress(k)
	ui._list.add_theme_constant_override(&"separation", 0)
	ui._menu_column.add_theme_constant_override(&"separation", roundi(PADDING * k))
	if is_instance_valid(ui._hint):
		ui._hint.hide()
	if not ui._title.text.is_empty():
		UiSkinHd.lift_title(ui._title, ui._menu_column)
		var plain: StyleBoxEmpty = StyleBoxEmpty.new()
		plain.content_margin_left = UiScale.px(44)
		plain.content_margin_right = plain.content_margin_left
		ui._title.add_theme_stylebox_override(&"normal", plain)
		ParchmentSkin.text(ui._title, ParchmentSkin.INK, TextFit.font_size(34, k), true)
		var line: Control = ui._menu_column.get_node_or_null(^"HdConfirmRule") as Control
		if line == null:
			line = rule(k)
			ui._menu_column.add_child(line)
		ui._menu_column.move_child(line, ui._title.get_index() + 1)
	ui._title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ui._title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_buttons(ui, k, dim.art)
	ui._scroll.custom_minimum_size.y = 0
	ui._scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var width: float = minf(
		(MOBILE_WIDTH if UiScale.mobile_layout else WIDTH) * k, safe.size.x - UiScale.px(32)
	)
	var height: float = ui._panel.get_combined_minimum_size().y
	ui._panel.size = Vector2(width, height)
	ui._panel.position = safe.get_center() - Vector2(width, height) * 0.5
	ui._panel.position.y = _clear_top(ui._panel.position.y, height)
	# RC-224：开机第一个确认框没有旧菜单留下的宽度，问句按近零宽折行，算出的高度
	# 超过窗口，问句被切到窗外。有了宽度重新折行后，最小高度变了再收紧一次。
	var again: Callable = _refit.bind(ui)
	if not ui._panel.minimum_size_changed.is_connected(again):
		ui._panel.minimum_size_changed.connect(again, CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	return true


## 正在显示的系统确认框的宿主；没有时返回 null。
static func showing() -> GameUi:
	var held: Object = _host.get_ref() if _host != null else null
	var ui: GameUi = held as GameUi
	if ui != null and ui.active and applies(ui) and ui._panel.visible:
		return ui
	return null


## RC-020：有让位区域时，框放进区域里上下居中；区域比框矮就贴区域上沿（宁可压提示条也不压标志）。
static func _clear_top(top: float, height: float) -> float:
	if not keep_clear.is_valid():
		return top
	var zone: Rect2 = keep_clear.call()
	if zone.size.y <= 0.0 and zone.position == Vector2.ZERO:
		return top
	return zone.position.y + maxf(0.0, (zone.size.y - height) * 0.5)


static func _refit(ui: GameUi) -> void:
	if is_instance_valid(ui) and ui.active and applies(ui):
		fit(ui)


## 底部按钮行：两个作答按钮从列表移进来，居中并排；焦点与点击沿用原按钮。
static func _buttons(ui: GameUi, k: float, art: ArtResolver) -> void:
	var row: HBoxContainer = ui._menu_column.get_node_or_null(^"HdConfirmButtons") as HBoxContainer
	if row == null:
		row = HBoxContainer.new()
		row.name = "HdConfirmButtons"
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		ui._menu_column.add_child(row)
	ui._menu_column.move_child(row, ui._menu_column.get_child_count() - 1)
	for button: Button in ui._buttons:
		button.autowrap_mode = TextServer.AUTOWRAP_OFF
	# 与读档、数量框同一套底部按钮行：居中、等宽、“是”在左。
	UiSkinHd.footer_row(row, ui._buttons, k * 1.5)
	# 焦点在哪个钮哪个金底（用户 11-19 定），初始焦点见 focus_default。
	for button: Button in ui._buttons:
		style_choice(button, art)
		if UiScale.mobile_layout:
			button.custom_minimum_size = UiScale.pill_minimum(
				maxf(UiScale.target(), button.get_combined_minimum_size().y)
			)
	# 左右键在两个按钮间移动，上下键沿用 GameUi 的循环。
	var first: Button = ui._buttons[0]
	var second: Button = ui._buttons[1]
	first.focus_neighbor_right = second.get_path()
	second.focus_neighbor_left = first.get_path()


## 两种问句共用焦点和悬停规则。重排时刷新外观，不重复挂接输入。
static func style_choice(button: Button, art: ArtResolver) -> void:
	var restyle := _style_choice.bind(button, art)
	if not button.focus_entered.is_connected(restyle):
		MenuFocus.follow_pointer(button)
		button.focus_entered.connect(restyle)
		button.focus_exited.connect(restyle)
	restyle.call()


static func _style_choice(button: Button, art: ArtResolver) -> void:
	var kind := &"primary" if button.has_focus() else &"secondary"
	HdWidgets.style_button(button, art, kind, UiScale.factor / 1.5)
	button.theme_type_variation = &"HdFramedButton"


## 读取普通档或恢复档默认选“是”，避免误删恢复档。其他系统确认仍默认选“否”，防止误操作。
static func focus_default(ui: GameUi, question_id: StringName = &"") -> void:
	TitleMenu.prepare_focus(ui)
	var buttons: Array[Button] = ui._buttons.duplicate()
	if (
		applies(ui)
		and question_id not in [&"ui:save.load_title_confirm", &"ui:save.suspend_continue"]
	):
		buttons.reverse()
	for button: Button in buttons:
		if not button.disabled:
			button.grab_focus()
			return


## RC-306：是／否两钮横排，左右键也在两钮间移动。左右键在 GameUi._mapped_menu_key 里已被吞下，
## 引擎焦点导航收不到，由 GameUi._unhandled_input 按上下同样处理（左＝上一个，右＝下一个）。
static func side_step(ui: GameUi, event: InputEvent) -> bool:
	return (
		ui._kind == &"confirm"
		and (
			GameInputActions.pressed(event, &"app_left", true)
			or GameInputActions.pressed(event, &"app_right", true)
		)
	)


## 问句下的分隔线：左右各缩进 PADDING，1 像素高（效果图 c_a_1）。
static func rule(k: float) -> Control:
	var holder: MarginContainer = MarginContainer.new()
	holder.name = "HdConfirmRule"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_theme_constant_override(&"margin_left", roundi(PADDING * 2 * k))
	holder.add_theme_constant_override(&"margin_right", roundi(PADDING * 2 * k))
	var line: ColorRect = ColorRect.new()
	line.color = ParchmentSkin.LINE
	line.custom_minimum_size = Vector2(0, maxf(1.0, roundf(k)))
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(line)
	return holder


## 游戏内未配专卡的问句沿用原是非题的“否”焦点。系统确认与选主角有独立布局。
static func business_card(ui: GameUi, question: TextRef) -> ConfirmCardSpec:
	if HdMenuLayout.art == null:
		return null
	var key: String = String(question.id)
	for prefix: String in ["ui:title.", "ui:save.", "ui:new_game.", "ui:preferences."]:
		if key.begins_with(prefix):
			return null
	var shown: TextRef = (
		ui.reference_resolver.call(question)
		if ui.reference_resolver.is_valid()
		else SeaPresentationRefs.resolve(question)
	)
	if not answer_allowed(shown):
		return null
	var card: ConfirmCardSpec = ConfirmCardSpec.question(question, &"notice.seal.ally")
	card.context["business"] = true
	card.default_no = true
	if question.id == &"ui:fleet.dismiss_pool":
		card.title_text = TextRef.ui("archive.dismiss")
	return card


## 无法说明动作或成本的确认只能返回。
static func answer_allowed(displayed: TextRef) -> bool:
	return (
		displayed.id != &"ui:world.confirm_unbound_blocked"
		and displayed.id not in ModernUiRefs.UNBOUND
	)
