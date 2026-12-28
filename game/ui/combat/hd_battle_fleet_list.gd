# A2 海战子层帧 17（定稿 local/ui-spec/a2-battle/final/17_敌舰队名单.png，用户 11-11 选 B）：敌舰队名单。
# 底部羊皮纸通栏“敌舰队”：舰队卡横排（圆像章头像、提督名、艘数、敌方／友军签），选中卡朱线，友军卡淡绿底；
# 操作提示照定稿帧写在通栏右上角（羊皮纸上的深墨小字，按设备给键位；主导 11-16：不压深底提示条）。用户 11-16 定：
# 不画总耐久条（原版没有的情报不加）。船全沉／全撤出的舰队照原版仍列出，卡片内容压暗（同道具灰行），仍可选中、作答。
# 光标移上或点一下＝选中（视图在地图上标出该舰队），再点或按确认＝作答；右键或取消键＝关闭。
# 只是画面：作答交回视图（卡片下标、BACK）。
class_name HdBattleFleetList
extends Control

signal picked(value: int)
signal selected(index: int)

const BACK: int = -1
## 版式（1920 像素，定稿帧 17：左缘贴屏、宽 1640、底边贴屏、高 300；卡 382×150）。
const STRIP: Rect2 = Rect2(0, 780, 1640, 300)
const CARD: Vector2 = Vector2(382, 150)
const CARD_GAP: float = 16.0
const MEDAL: float = 124.0
const NAME_SIZE: int = 26
const COUNT_SIZE: int = 22
## 通栏右上角操作提示：字号、距通栏右缘与上缘（定稿帧 17）。
const PROMPT_SIZE: int = 20
const PROMPT_INSET: Vector2 = Vector2(28, 18)
## 提示里各项之间的分隔（两个全角空格）；最后一项是“关闭”（右键关闭／Esc 关闭／Ⓑ 关闭）。
const PROMPT_GAP: String = "　　"
## 关闭提示悬停转为焦茶色，名单以朱线标出当前项。
const CLOSE_HOVER: Color = Color("87491f")
## 友军卡淡绿底。
const ALLY_TINT: Color = Color(0.78, 0.92, 0.72)

## 宿主面板：偏好打开时（paused）不接键。
var host: HdCombatHud
var strip: PanelContainer
var title: PanelContainer
var prompt: Label
## 盖在提示最后一项上的可点字（平时透明，悬停时焦茶色），点了关闭名单（RC-354）。
var close_hint: Label
var back_button: Button
var cards: Array[Button] = []
var open: bool = false
var current: int = 0
var _scroll: ScrollContainer
var _entries: Array[Dictionary]
var _heading: String
var _desktop_scale: float
var _mobile_size: Vector2
var _mobile_scale: float
var _step: int
var _capacity: int
var _art: ArtResolver
var _k: float = 1.0
var _allies: Array[bool] = []
var _prompt_text: String = ""


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


func set_art(art: ArtResolver, k: float) -> void:
	_art = art
	_k = k


## entries 每张卡 {name, count, side, ally, face}；heading 标题。操作提示由底部提示条按设备写。
func show_list(heading: String, entries: Array[Dictionary]) -> void:
	_clear()
	open = true
	_entries = entries.duplicate()
	_heading = heading
	current = clampi(current, 0, maxi(entries.size() - 1, 0))
	if UiScale.mobile_layout:
		_build_mobile()
	else:
		_build_desktop()
		_layout()
	show()
	_select(current)


func _build_desktop() -> void:
	_desktop_scale = _k
	strip = HdBattleSkin.panel(_art, _k)
	strip.mouse_filter = Control.MOUSE_FILTER_STOP
	strip.gui_input.connect(_on_click)
	add_child(strip)
	_scroll = ScrollContainer.new()
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	strip.add_child(_scroll)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", roundi(CARD_GAP * _k))
	_scroll.add_child(row)
	for index: int in _entries.size():
		row.add_child(_card(index, _entries[index]))
	title = HdBattleSkin.title(self, _art, _heading, _k)
	prompt = Label.new()
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt.add_theme_font_override(&"font", UiSkinHd.font(false))
	prompt.add_theme_font_size_override(&"font_size", ceili(PROMPT_SIZE * _k))
	prompt.add_theme_color_override(&"font_color", ParchmentSkin.MUTED)
	prompt.text = _prompt_text
	add_child(prompt)
	var hint: Label = Label.new()
	close_hint = hint
	close_hint.name = "CloseHint"
	close_hint.mouse_filter = Control.MOUSE_FILTER_STOP
	close_hint.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	close_hint.add_theme_font_override(&"font", UiSkinHd.font(false))
	close_hint.add_theme_font_size_override(&"font_size", ceili(PROMPT_SIZE * _k))
	close_hint.add_theme_color_override(&"font_color", CLOSE_HOVER)
	close_hint.modulate.a = 0.0
	# 闭包抓局部变量：名单关闭时成员已清空，离开回调仍会来。
	close_hint.mouse_entered.connect(func() -> void: hint.modulate.a = 1.0)
	close_hint.mouse_exited.connect(func() -> void: hint.modulate.a = 0.0)
	close_hint.gui_input.connect(_on_close_hint)
	add_child(close_hint)
	if not cards.is_empty():
		cards[current].grab_focus.call_deferred()


## 通栏右上角的操作提示（视图按最近的输入设备给字）。
func set_prompt(text: String) -> void:
	_prompt_text = text
	if back_button != null:
		_mobile_prompt()
		return
	if prompt != null and is_instance_valid(prompt):
		prompt.text = text
		_layout()


func close() -> void:
	open = false
	_entries.clear()
	_clear()
	hide()


func _clear() -> void:
	for node: Control in [strip, title, prompt, close_hint, back_button]:
		if node != null and is_instance_valid(node):
			node.hide()
			node.queue_free()
	strip = null
	title = null
	prompt = null
	close_hint = null
	back_button = null
	_scroll = null
	cards.clear()
	_allies.clear()


func _card(index: int, entry: Dictionary) -> Button:
	var card: Button = Button.new()
	card.name = "Fleet%d" % index
	card.focus_mode = Control.FOCUS_ALL
	card.custom_minimum_size = CARD * _k
	card.pressed.connect(_press.bind(index))
	# 触摸生成的悬停和焦点先于松手。只能由 pressed 改变选中项，否则第一次点击就会打开详情。
	if not UiScale.mobile_layout:
		card.mouse_entered.connect(_select.bind(index))
		card.focus_entered.connect(_select.bind(index))
	var ally: Variant = entry.get("ally", false)
	var is_ally: bool = false
	if ally is bool:
		is_ally = ally
	_allies.append(is_ally)
	var line: HBoxContainer = HBoxContainer.new()
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 14 * _k
	line.offset_right = -14 * _k
	line.add_theme_constant_override(&"separation", roundi(14 * _k))
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(line)
	line.add_child(_medal(entry.get("face")))
	var facts: VBoxContainer = VBoxContainer.new()
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	facts.alignment = BoxContainer.ALIGNMENT_CENTER
	facts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(facts)
	var caption: Label = HdWidgets.line(
		facts, str(entry.get("name", "")), NAME_SIZE, ParchmentSkin.INK, _k, true
	)
	# C3：全名放不下用省略号，完整名挂在整张卡上；标签仍不接鼠标，悬停与点击都归卡。
	TextFit.apply(caption, TextFit.Mode.ELLIPSIS)
	caption.clip_text = true
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not UiScale.mobile_layout:
		caption.resized.connect(
			func() -> void: card.tooltip_text = caption.text if TextFit.overflows(caption) else ""
		)
	var meta: HBoxContainer = HBoxContainer.new()
	meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	facts.add_child(meta)
	var count: Label = HdWidgets.line(
		meta, str(entry.get("count", "")), COUNT_SIZE, ParchmentSkin.INK, _k
	)
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tag := HdWidgets.tag(meta, _art, str(entry.get("side", "")), &"paper_warn", _k)
	if UiScale.mobile_layout:
		var floor_px := ceili(12 * UiScale.device_factor)
		for field: Label in [caption, count, tag.get_child(0) as Label]:
			var px := maxi(field.get_theme_font_size(&"font_size"), floor_px)
			field.add_theme_font_size_override(&"font_size", px)
		var font := caption.get_theme_font(&"font")
		var full := font.get_string_size(caption.text, HORIZONTAL_ALIGNMENT_LEFT, -1, floor_px)
		card.custom_minimum_size.x = maxf(card.custom_minimum_size.x, full.x + (MEDAL + 48) * _k)
		var base := caption.get_theme_font_size(&"font_size")
		TextFit.apply(caption, TextFit.Mode.SHRINK, floor_px / float(base), base)
	var empty: Variant = entry.get("empty", false)
	if empty is bool and empty:
		line.modulate = HdBattleItems.TEXT_DISABLED
	cards.append(card)
	return card


func _medal(face: Variant) -> Control:
	var slot: Control = Control.new()
	slot.custom_minimum_size = Vector2.ONE * MEDAL * _k
	slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var picture: TextureRect = TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if face is Texture2D:
		picture.texture = face
	var inset: float = MEDAL * _k * 0.12
	picture.position = Vector2.ONE * inset
	picture.size = Vector2.ONE * (MEDAL * _k - inset * 2.0)
	slot.add_child(picture)
	var ring: TextureRect = TextureRect.new()
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.texture = UiSkinHd.texture(_art, "portrait.medal_round") if _art != null else null
	ring.size = Vector2.ONE * MEDAL * _k
	slot.add_child(ring)
	return slot


## 选中一张卡：朱线；其余卡普通底（友军卡淡绿）。发 selected 让视图在地图上标出。
func _select(index: int) -> void:
	if not open or index < 0 or index >= cards.size():
		return
	current = index
	for at: int in cards.size():
		_style_card(cards[at], at == index, _allies[at])
	selected.emit(index)


func _style_card(card: Button, chosen: bool, ally: bool) -> void:
	var box: StyleBox = StyleBoxEmpty.new()
	if _art != null:
		if chosen:
			# 仅取旧选中行留白（左边距比普通行大），不画金底。
			var spacing := UiSkin.box(_art, &"hd2d.list.row.selected")
			box = HdBattleSkin.mark(_k)
			for side: int in 4:
				box.set_content_margin(side, spacing.get_margin(side))
		else:
			var paper := UiSkin.box(_art, &"hd2d.list.row.hover")
			paper.modulate_color.a = 0.62
			box = paper
	for part: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
		card.add_theme_stylebox_override(part, box)
	card.self_modulate = ALLY_TINT if ally and not chosen else Color.WHITE


func _press(index: int) -> void:
	if not open:
		return
	if index != current:
		_select(index)
		_reveal()
		return
	picked.emit(index)


func _layout() -> void:
	if strip == null:
		return
	if UiScale.mobile_layout:
		var area := DisplayLayout.control_safe_rect(get_viewport_rect().size)
		if _mobile_size != area.size or _mobile_scale != _mobile_k():
			_clear()
			_build_mobile()
			for index: int in cards.size():
				_style_card(cards[index], index == current, _allies[index])
		else:
			_position_mobile(area)
		return
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport_rect().size)
	if _desktop_scale != _k:
		_clear()
		_build_desktop()
		for index: int in cards.size():
			_style_card(cards[index], index == current, _allies[index])
	# 只收窄纸面，卡片与文字保持用户倍率。横向溢出由滚动区跟随焦点。
	var fit_k := minf(_k, safe.size.x / STRIP.size.x)
	strip.position = Vector2(safe.position.x, safe.end.y - STRIP.size.y * _k)
	strip.size = Vector2(minf(STRIP.size.x * fit_k, safe.size.x), STRIP.size.y * _k)
	title.reset_size()
	title.position = Vector2(
		strip.position.x + (strip.size.x - title.size.x) * 0.5,
		strip.position.y - title.size.y * 0.45
	)
	if prompt != null:
		prompt.reset_size()
		prompt.position = Vector2(
			strip.position.x + strip.size.x - prompt.size.x - PROMPT_INSET.x * _k,
			strip.position.y + PROMPT_INSET.y * _k
		)
		# 短名单沿用原位。末卡会伸入提示区时，把卡行放在纸面中间。
		var span := (CARD.x + CARD_GAP) * cards.size() - CARD_GAP
		var end := strip.position.x + (HdWidgets.PANEL_PAD[&"s"].x + span) * _k
		_scroll.size_flags_vertical = (
			Control.SIZE_SHRINK_CENTER if end > prompt.position.x else Control.SIZE_FILL
		)
		_place_close_hint()


func _mobile_k() -> float:
	return clampf(UiScale.factor / 1.5, 0.51 * UiScale.device_factor, 0.72 * UiScale.device_factor)


## 横向滑动名单，标题和出口不随卡片移动。短名单按实际卡片数居中收宽。
func _build_mobile() -> void:
	var safe := DisplayLayout.control_safe_rect(get_viewport_rect().size)
	_mobile_size = safe.size
	_mobile_scale = _mobile_k()
	_k = _mobile_scale
	strip = HdBattleSkin.panel(_art, _k)
	add_child(strip)
	var frame := strip.get_theme_stylebox(&"panel")
	frame.set_content_margin_all(20 * _k)
	frame.set_content_margin(SIDE_TOP, 44 * _k)
	strip.add_theme_stylebox_override(&"panel", frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", ceili(10 * _k))
	strip.add_child(column)
	_scroll = ScrollContainer.new()
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.scroll_deadzone = ceili(6 * UiScale.device_factor)
	_scroll.scroll_ended.connect(_align_cards)
	column.add_child(_scroll)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", roundi(CARD_GAP * _k))
	_scroll.add_child(row)
	for index: int in _entries.size():
		row.add_child(_card(index, _entries[index]))
	var footer := HBoxContainer.new()
	column.add_child(footer)
	prompt = HdWidgets.line(footer, "", 23, ParchmentSkin.MUTED, _k)
	prompt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt.add_theme_font_size_override(
		&"font_size", ceili(maxf(23 * _k, 12 * UiScale.device_factor))
	)
	back_button = HdWidgets.button(footer, _art, "", &"secondary", _k, Vector2(164, 60))
	back_button.focus_mode = Control.FOCUS_NONE
	back_button.custom_minimum_size = HdCombatHud.touch_action_size()
	back_button.pressed.connect(back)
	_mobile_prompt()
	var limit := floori(HdBattleHud._inner(safe).size.x - 40 * _k) - 2
	var width := 0
	for card: Button in cards:
		width = maxi(width, ceili(card.get_combined_minimum_size().x))
	var gap := row.get_theme_constant(&"separation")
	_step = width + gap
	for card: Button in cards:
		card.custom_minimum_size.x = width
	_capacity = maxi(1, floori(float(limit + gap) / maxi(1, _step)))
	var span := _capacity * _step - gap
	var total := row.get_combined_minimum_size()
	var extra := 0.0
	var heading := _heading
	if cards.size() > _capacity:
		extra = _scroll.get_h_scroll_bar().get_combined_minimum_size().y
		heading = _range_text(0)
		_scroll.get_h_scroll_bar().value_changed.connect(_range_changed)
	title = HdBattleSkin.title(self, _art, heading, _k)
	_scroll.custom_minimum_size = Vector2(minf(span, total.x), total.y + extra)
	_position_mobile(safe)
	_reveal.call_deferred()


func _range_text(offset: float) -> String:
	var first := clampi(roundi(offset / _step), 0, cards.size() - _capacity)
	return "%s  %d–%d/%d" % [_heading, first + 1, first + _capacity, cards.size()]


func _range_changed(offset: float) -> void:
	if title != null and _step > 0 and cards.size() > _capacity:
		(title.get_child(0) as Label).text = _range_text(offset)


func _align_cards() -> void:
	if _step > 0 and _scroll != null:
		_scroll.scroll_horizontal = snappedi(_scroll.scroll_horizontal, _step)


func _position_mobile(safe: Rect2) -> void:
	strip.reset_size()
	var inner := HdBattleHud._inner(safe)
	strip.position = Vector2(inner.get_center().x - strip.size.x / 2, inner.end.y - strip.size.y)
	title.reset_size()
	title.position = Vector2(
		inner.get_center().x - title.size.x / 2, strip.position.y - title.size.y * 0.45
	)


func _mobile_prompt() -> void:
	var at := _prompt_text.rfind(PROMPT_GAP)
	prompt.text = _prompt_text.left(at) if at >= 0 else _prompt_text
	back_button.text = (
		_prompt_text.substr(at + PROMPT_GAP.length())
		if at >= 0
		else (host.label(TextRef.ui("common.back")) if host != null else "")
	)


func _reveal() -> void:
	if _scroll != null and open and current < cards.size():
		cards[current].grab_focus()
		_scroll.ensure_control_visible(cards[current])


func _on_click(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var click: InputEventMouseButton = event
		if click.pressed and click.button_index == MOUSE_BUTTON_RIGHT:
			accept_event()
			back()


## 提示最后一项（“关闭”）的可点区：与提示同字体字号，正好盖在那几个字上。
func _place_close_hint() -> void:
	if close_hint == null:
		return
	var text: String = prompt.text
	var at: int = text.rfind(PROMPT_GAP)
	var head: String = text.substr(0, at + PROMPT_GAP.length()) if at >= 0 else ""
	close_hint.text = text.substr(head.length())
	close_hint.visible = not close_hint.text.is_empty()
	close_hint.reset_size()
	# 从同一右缘回推，避免前半句和末词各自量宽取整后错开一个像素。
	close_hint.position = prompt.position + Vector2(prompt.size.x - close_hint.size.x, 0)
	close_hint.size = Vector2(close_hint.size.x, prompt.size.y)


func _on_close_hint(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	# 左键点“关闭”；右键落在这几个字上也照常关闭（盖住了通栏的右键处理）。
	var buttons: Array[MouseButton] = [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]
	if click != null and click.pressed and click.button_index in buttons:
		accept_event()
		back()


## 关闭名单（右键、取消键、点提示里的“关闭”、再点停住的“情报”行）。
func back() -> void:
	if open:
		picked.emit(BACK)


func _input(event: InputEvent) -> void:
	if not open or (host != null and host.paused):
		return
	if GameInputActions.pressed(event, &"app_cancel", false):
		get_viewport().set_input_as_handled()
		back()
		return
	if event is InputEventMouseButton:
		var click: InputEventMouseButton = event
		if click.pressed and click.button_index == MOUSE_BUTTON_RIGHT:
			get_viewport().set_input_as_handled()
			back()
		return
	if event is InputEventMouse or cards.is_empty():
		return
	if GameInputActions.pressed(event, &"app_confirm", false):
		get_viewport().set_input_as_handled()
		picked.emit(current)
		return
	var delta: int = 0
	if GameInputActions.pressed(event, &"app_left", true):
		delta = -1
	elif GameInputActions.pressed(event, &"app_right", true):
		delta = 1
	if delta != 0:
		get_viewport().set_input_as_handled()
		var next := posmod(current + delta, cards.size())
		if UiScale.mobile_layout:
			_select(next)
			_reveal()
		else:
			cards[next].grab_focus()
