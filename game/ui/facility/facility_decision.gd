# 设施唯一决策纸面。全屏遮罩独占指针，正文和账目可滚动，底部动作不随正文滚走。
extends ColorRect

const SystemPage = preload("res://game/ui/system_page.gd")

var paper := Panel.new()
var body := VBoxContainer.new()
var inputs := Control.new()
var speech := Label.new()
var buttons: Array[Button] = []
var dp: float
var font: int
var hit: float
var pad: float
var _art: ArtResolver
var _width: float
var _details: ScrollContainer
var _header: float
var _safe: Rect2
var _link: Button


func begin(host: GameUi, message: String, offer: bool = false) -> void:
	# 设置齿轮晚于各工作台挂载。把实际承载遮罩的屏幕抬到它前面，同时锁定命中与绘制。
	var screen: UiScreen = host.trade_desk if offer else host.confirm_card
	screen.move_to_front()
	name = "FacilityDecision"
	color = Color(0, 0, 0, 0.45)
	mouse_filter = Control.MOUSE_FILTER_STOP
	global_position = Vector2.ZERO
	size = get_viewport_rect().size
	_safe = DisplayLayout.control_safe_rect(size)
	var stage := host.facility_view
	_art = HdMenuLayout.art
	var k := stage.layout_scale() / 1.5
	dp = UiScale.ui_unit()
	pad = UiScale.ui_px(12 if UiScale.is_compact() else 20)
	hit = ceilf(44 * dp)
	font = ParchmentSkin.type_px(15)
	_width = minf(_safe.size.x - 24 * dp, 396 * dp)
	paper.name = "DecisionPaper"
	paper.add_theme_stylebox_override("panel", ParchmentSkin.panel(_art, k))
	add_child(paper)
	var left := pad
	if stage.dialogue.guest(stage):
		var medal := DialogMedallion.new()
		medal.name = "Guest"
		paper.add_child(medal)
		medal.set_art(_art)
		medal.show_face(stage.medallion.face.texture)
		var scale := 46 * dp / DialogMedallion.CANVAS.size.x
		medal.place(Vector2(left, pad) - DialogMedallion.CANVAS.position * scale, scale)
		left += 53 * dp
	var right := _width - pad
	if _link != null:
		paper.add_child(_link)
		HdWidgets.dress_action(_link, _art, &"ivory", ParchmentSkin.type_px(13))
		_link.size = Vector2(hit * 2.25, hit)
		_link.position = Vector2(right - _link.size.x, pad)
		right = _link.position.x - 6 * dp
	var speaker := Label.new()
	speaker.name = "Speaker"
	speaker.text = stage.nameplate.text
	if speaker.text.is_empty():
		speaker.text = host.label(TextRef.ui("facility.merchant")) if offer else stage.heading.text
	speaker.position = Vector2(left, pad)
	speaker.size = Vector2(right - left, 21 * dp)
	ParchmentSkin.text(speaker, Color("803c17"), font, true)
	paper.add_child(speaker)
	TextFit.apply(speaker, TextFit.Mode.SHRINK)
	speaker.size.x = right - left
	var scroll := ScrollContainer.new()
	scroll.name = "TradeSayScroll" if offer else "Question"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.position = Vector2(left, pad + 26 * dp)
	scroll.size = Vector2(right - left, 42 * dp)
	paper.add_child(scroll)
	speech.name = "TradeSay" if offer else "Line"
	speech.text = message
	ParchmentSkin.text(speech, ParchmentSkin.INK, font)
	speech.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	speech.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scroll.add_child(speech)
	var face := speech.get_theme_font("font")
	var lines := face.get_multiline_string_size(
		message, HORIZONTAL_ALIGNMENT_LEFT, scroll.size.x, font
	)
	scroll.size.y = clampf(lines.y + 3 * dp, 24 * dp, 45 * dp)
	_header = scroll.get_rect().end.y + 6 * dp
	var rule := Panel.new()
	rule.position = Vector2(left, pad + 21 * dp)
	rule.size = Vector2(right - left, UiScale.ui_px(3))
	rule.add_theme_stylebox_override(&"panel", ParchmentSkin.rule(_art))
	paper.add_child(rule)
	_details = ScrollContainer.new()
	_details.name = "Facts"
	_details.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_details.position = Vector2(pad, _header)
	paper.add_child(_details)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", roundi(dp))
	_details.add_child(body)
	inputs.name = "OfferInput"
	paper.add_child(inputs)


func fact(value: String, warning: bool = false) -> Label:
	var line := Label.new()
	line.text = value
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.y = 21 * dp
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ParchmentSkin.text(
		line, TradeDeskView.BAD if warning else ParchmentSkin.MUTED, ceili(13 * dp), true
	)
	body.add_child(line)
	return line


func finish(actions: Array[Button], input_height: float = 0) -> void:
	buttons.assign(actions)
	var content_width := _width - 2 * pad
	var space := minf(2, body.get_child_count()) * 23 * dp
	var fixed := _header + 10 * dp + input_height + hit + pad
	var height := UiScale.decision_height(fixed + space, _safe.size.y)
	# 报价输入和决策行固定，长台词及明细分别在自身区域内滚动。
	var shrink := maxf(0, fixed + minf(space, 21 * dp) - height)
	var scroll := speech.get_parent() as ScrollContainer
	shrink = minf(shrink, maxf(0, scroll.size.y - 21 * dp))
	scroll.size.y -= shrink
	_details.position.y -= shrink
	space = maxf(0, height - fixed + shrink)
	_details.size = Vector2(content_width, space)
	_details.visible = space > 0
	inputs.visible = input_height > 0
	inputs.position = Vector2(pad, _details.get_rect().end.y + 4 * dp)
	inputs.size = Vector2(content_width, input_height)
	paper.size = Vector2(_width, height)
	paper.position = (_safe.get_center() - paper.size / 2).round()
	var gap := UiScale.ui_px(8)
	var width := floorf(
		minf(
			(content_width + gap) / buttons.size() - gap,
			hit * (2.6 if buttons.size() == 3 else 3.1)
		)
	)
	var start := (_width - (width + gap) * buttons.size() + gap) / 2
	for i in buttons.size():
		var button := buttons[i]
		paper.add_child(button)
		var px := mini(font, floori((width - 6 * dp) / maxi(1, button.text.length())))
		HdWidgets.dress_action(button, _art, &"brass" if i == 0 else &"ivory", px)
		button.position = Vector2(start + i * (width + gap), paper.size.y - hit - pad)
		button.size = Vector2(width, hit)


func present(view: ConfirmCardView) -> void:
	var host := view.host
	var spec := view.spec()
	var line: String = spec.context["decision"]
	# 出航检查保留「粮食分配」辅助入口，主决策行最多三个按钮。
	view._link = null
	if spec.link:
		_link = view._button(host.label(spec.link), ConfirmCardSpec.LINK)
		view._link = _link
	if spec.layout == ConfirmCardSpec.LAYOUT_DEAL and spec.amount >= 0:
		var amount := host.label(DisplayFormat.purse(spec.amount))
		line = line.replace(amount, DisplayFormat.WORD_JOINER.join(amount.split("")))
	begin(host, line)
	if spec.title_text != null and view._name() != line:
		fact(view._name() + ("　" + host.label(spec.deal_sub) if spec.deal_sub else ""))
	if spec.kicker:
		fact(host.label(spec.kicker))
	for item: Array in spec.items:
		var key: TextRef = item[1]
		var value: TextRef = item[2]
		fact(host.label(key) + "　" + host.label(value))
	for check: Dictionary in spec.checks:
		var ref: TextRef = check["text"]
		var mark: int = check["mark"]
		var prefix := (
			"✓ "
			if mark == ConfirmCardSpec.MARK_OK
			else ("× " if mark == ConfirmCardSpec.MARK_FAIL else "")
		)
		fact(prefix + host.label(ref), mark == ConfirmCardSpec.MARK_FAIL)
	var cost := host.label(spec.caption) if spec.caption else ""
	if spec.amount >= 0:
		cost += " " + host.label(DisplayFormat.purse(spec.amount))
	if spec.money >= 0:
		cost += (
			"　"
			+ host.label(TextRef.ui("shipyard.deal.after"))
			+ " "
			+ host.label(DisplayFormat.purse(spec.money_after))
		)
	if not cost.is_empty():
		fact(cost, spec.money_after < 0)
	if spec.footnote and spec.money < 0:
		fact(host.label(spec.footnote))
	var hire := spec.ask != null and spec.ask.id == &"ui:confirm.wage_month"
	view._yes = view._button(
		host.label(
			spec.accept if spec.accept else TextRef.ui("modern.hire" if hire else "common.yes")
		),
		ConfirmCardSpec.YES
	)
	view._yes.disabled = view.short_of_money() or spec.yes_blocked
	view._no = view._button(
		host.label(
			spec.haggle if spec.haggle else TextRef.ui("facility.decline" if hire else "common.no")
		),
		ConfirmCardSpec.NO
	)
	var actions: Array[Button] = [view._yes, view._no]
	view._action = null
	if spec.dismiss:
		var dismiss := Button.new()
		dismiss.name = "DecisionDismiss"
		dismiss.text = host.label(spec.dismiss)
		dismiss.pressed.connect(host.cancel)
		actions.append(dismiss)
	if spec.action:
		view._action = view._button(host.label(spec.action), ConfirmCardSpec.ACTION)
		actions.append(view._action)
	finish(actions)
	for button: Button in _targets():
		button.button_down.connect(view._hold.bind(button))
		button.button_up.connect(view._release_hold)


func _targets() -> Array[Button]:
	var result := buttons.duplicate()
	if _link:
		result.append(_link)
	return result


func navigate(event: InputEvent) -> bool:
	var targets := _targets()
	var current := get_viewport().gui_get_focus_owner() as Button
	for action: StringName in [&"app_left", &"app_right", &"app_up", &"app_down"]:
		if GameInputActions.pressed(event, action, true):
			var index := targets.find(current)
			for i in targets.size():
				index = posmod(
					index + (-1 if action in [&"app_left", &"app_up"] else 1), targets.size()
				)
				if not targets[index].disabled:
					targets[index].grab_focus()
					break
			return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		if targets.has(current) and not current.disabled:
			current.pressed.emit()
		return true
	return false
