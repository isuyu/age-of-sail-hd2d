# 展示时钟独立于规则随机；WAIT以18.2Hz计时单位消费，不按帧计。
class_name GameTextBox
extends CanvasLayer
signal finished
## RC-413：换页或追加时发一次（不随打字逐字发）；设施视图据此按整页最终内容一次定好对白框高度。
signal page_changed
## 海上羊皮纸框（定稿帧 21，1920 设计值）：右下实心小三角不占正文行。
const Cells = preload("res://game/text/text_cells.gd")
const SEA_PAD: Vector2 = Vector2(45, 43)
const SEA_LINE_EXTRA: float = 8.0
## RC-126（用户定例）：通用版式一页至少显示这么多行；框高不够就往上长，超过一页按页翻（确认翻页），不出竖滚动条。
const MIN_PAGE_ROWS: int = 3
## RC-126：通用框按此比例限制正文区域的增长，底部手势区另计。
const MAX_GROW_SHARE: float = 0.45
const SEA_LEFT_GAP: float = 57.0
const SEA_ARROW: Vector2 = Vector2(28, 23)
const SEA_ARROW_INSET: Vector2 = Vector2(25, 16)
const SEA_ARROW_TINT: Color = Color(1, 1, 1, 0.6)
var speed: int = 1
var layout: StringName = &"classic"
var palette: Array[Color] = [Color.WHITE]
## 浅色皮肤默认墨色；原版显式COLOR控制仍逐项使用palette，不重映射。
## A3 通-02：设施羊皮纸对白框用深墨、正文框深底用奶油色；换色时已印出的常态色字一并换，彩色字不动。
var normal_ink: Color = Color.WHITE:
	set(value):
		if value == normal_ink:
			return
		var previous: Color = normal_ink
		normal_ink = value
		_recolor(previous, value)
var hold: InputHold = InputHold.new()
var active: bool = false:
	set(value):
		active = hold.filter(value)
## 追加页留在菜单上方只读显示（缺口 #3）：不收确认、不出继续标记，菜单作答后由交互层收起。
var lingering: bool = false
var rendered: String = ""
var pending_wait: float = 0.0
var avoid_rect: Rect2
## 设施视图注入安全区矩形；空值沿用原故事/通用布局。
var presentation_area: Rect2
## 呈现区顶部要让开的高度（像素）：设施名称卡片压在对话框上沿，正文从卡片下沿以下开始。
var top_clear: float = 0.0
## 呈现区左侧要让开的宽度（像素）：设施对白框左上挂说话人像章时正文从像章右侧开始（RC-165）。
var left_clear: float = 0.0
## 本页预留的继续触点和连排词组。换页重置，零宽连字符仅用于绘制，不占打字格。
var advance_side: float = 0.0
var keep_word: String = ""
## RC-208：设施视图根据可见行数和行距向上扩展对白框，非设施版式为 0。
var area_rows: int = 0
var row_pitch: float = 0.0
## 当前 HUD 的占用区（全局坐标）：HD 通用版式避开左侧栏（TextBoxFit）；测试可换掉。
var reserved_rects: Callable = func() -> Array[Rect2]: return GameHud.reserved_rects()
var portrait: PortraitSlot
## func() -> bool：当前在海上（组合根注入）。A2 海上定稿帧 12、21、22：海上的 HD 通用文字框用羊皮纸单层框、
## 深墨字，按行数收高；港内与设施不变。
var at_sea: Callable
## 当前说话人（剧情演出层提供）：HD 剧情对话框的名牌与头像（HdStoryBox）；空名、空图表示旁白。
## HD 通用版式（港内、海上）也挂名牌（RC-072：城里路人、站位人物的台词；原版台词开头的“〔说话人〕”署名）。
var speaker_name: String = ""
var speaker_face: Texture2D
## 名牌上的名字是从台词署名取的，下一页没有署名就收起。
var _signed_plate: bool = false
var _panel: PanelContainer
## 契约 29：右下立绘画在文字框右上角时，正文右侧让出的空位（DialogPortraits 设置）。
var _right_reserve: Control
var _body: RichTextLabel
var _body_column: VBoxContainer
var _advance_row: MarginContainer
var _next: Button
## UI-7：HD 下“继续”三角用 continue 切图并上下浮动 4 像素（ui-hd2d.md §4）；缺图时仍是“▶”。
var _continue: TextureRect
var _bob: Tween
var _continue_art: ArtResolver
var _text: FormattedText
var _cursor: int = 0
var _controls: int = 0
var _credit: float = 0.0
var _fast: bool = false
var _unknown: int = 0
var _row: int = 0
var _column: int = 0
var _lines: Array[Array] = []
## RC-126：通用版式一页的行数（0 = 不分页，交给其他版式自己的规则）与当前页首行（按折行后的行算）。
var _page_rows: int = 0
var _page_top: int = 0
var _between_sentences := false
var _ink: Color = Color.WHITE
var _layout_locale: StringName


## 海上 HD 通用版式用羊皮纸框（缺纸面板切图时照旧深底）。
func _sea_paper() -> bool:
	return (
		layout == &"classic"
		and not presentation_area.has_area()
		and at_sea.is_valid()
		and at_sea.call()
		and HdMenuLayout.art != null
		and HdWidgets.has_cut(HdMenuLayout.art, "panel.s")
	)


func _ready() -> void:
	layer = 11
	_panel = PanelContainer.new()
	add_child(_panel)
	var column: VBoxContainer = VBoxContainer.new()
	_body_column = column
	var row: HBoxContainer = HBoxContainer.new()
	UiScale.control_constant(row, &"separation", UiSkin.SELECTION_SPACING)
	_panel.add_child(row)
	portrait = PortraitSlot.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	UiScale.control_minimum(portrait, Vector2(128, 128))
	portrait.hide()
	row.add_child(portrait)
	row.add_child(column)
	_right_reserve = Control.new()
	_right_reserve.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_reserve.hide()
	row.add_child(_right_reserve)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body = RichTextLabel.new()
	# 正文自己会处理左键（选字），点击推进要在正文上也接；滚轮仍给正文滚动。
	_body.gui_input.connect(_panel_input)
	UiScale.control_minimum(_body, Vector2(240, 150))
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_body)
	var next: Button = Button.new()
	next.text = "▶"
	_next = next
	# 键盘/手柄继续统一经 app_confirm，触点不接受原生 ui_accept 焦点。
	next.focus_mode = Control.FOCUS_NONE
	UiScale.touch_minimum(next)
	next.pressed.connect(advance)
	_advance_row = UiSkin.selection_row(next)
	column.add_child(_advance_row)
	_panel.visibility_changed.connect(_sync_continue)
	_panel.gui_input.connect(_panel_input)
	_panel.hide()
	get_viewport().size_changed.connect(_layout)
	UiScale.listen(_refit_mobile)
	# 设置里先广播倍率，再换简繁字体；主题真正换好后补排一次。
	_panel.theme_changed.connect(_locale_changed, CONNECT_DEFERRED)


func _locale_changed() -> void:
	if _layout_locale != UiSkinHd.locale and _adaptive():
		_layout()


func _refit_mobile() -> void:
	var refit := _adaptive() or (UiScale.mobile_layout and _sea_paper())
	if is_inside_tree() and (refit or _next.mouse_filter == Control.MOUSE_FILTER_IGNORE):
		_layout()


func _adaptive() -> bool:
	if not UiScale.mobile_layout or presentation_area.has_area():
		return false
	if layout == &"classic":
		return not _sea_paper()
	return String(layout).begins_with("story_") and not has_meta(&"story_band")


func present(text: FormattedText) -> void:
	_start(text)
	await finished


## CONTRACT 18（剧情 C8）：追加到当前页并立即开始打字，不等待确认；无活动页时新开一页。
## 多段直接拼接、中间不插入停顿或换行。
func append(text: FormattedText) -> void:
	if not active or _text == null:
		_start(text)
		return
	var merged: FormattedText = FormattedText.new()
	merged.text = _text.text + text.text
	merged.controls = _text.controls.duplicate()
	for control: TextControl in text.controls:
		var shifted: TextControl = TextControl.new()
		shifted.kind = control.kind
		shifted.at = control.at + _text.text.length()
		shifted.value = control.value
		shifted.metadata = control.metadata.duplicate()
		merged.controls.append(shifted)
	_text = merged
	_refit_mobile()
	_sync_continue()
	page_changed.emit()


## RC-208、413：在同一帧试排整页，再还原打字进度。按超出的高度一次撑开设施框。
func overflow_height() -> float:
	if area_rows <= 0 or _body == null:
		return 0.0
	if _text == null or (_cursor >= _text.text.length() and _controls >= _text.controls.size()):
		return _shown_overflow()
	var typed: Array[Array] = _lines
	_lines = _final_lines()
	_redraw_cells()
	var extra: float = _shown_overflow()
	_lines = typed
	_redraw_cells()
	return extra


## 预排当前一句，下一拍的台词不占用本拍的高度。
func _final_lines(cleared: Array = []) -> Array[Array]:
	var lines: Array[Array] = []
	var at: Vector2i = Vector2i.ZERO
	var next: int = 0
	var length: int = _text.text.length()
	for index: int in length + 1:
		if presentation_area.has_area() and not lingering and Cells.sentence_end(_text.text, index):
			if index >= _cursor and (index > _cursor or _between_sentences):
				break
			lines = []
			at = Vector2i.ZERO
		while next < _text.controls.size() and _text.controls[next].at <= index:
			var control: TextControl = _text.controls[next]
			next += 1
			match control.kind:
				TextControl.Kind.NEWLINE:
					at = _put(lines, at, "\n", _ink)
				TextControl.Kind.CLEAR:
					cleared.append(lines)
					lines = []
					at = Vector2i.ZERO
				TextControl.Kind.POSITION:
					var column: float = control.metadata.get("column", 0)
					at = Vector2i(clampi(int(column), 0, 255), clampi(control.value, 0, 255))
		if index < length:
			at = _put(lines, at, _text.text[index], _ink)
	return lines


## 正文框里现在画着的内容比呈现区多出的高度。
func _shown_overflow() -> float:
	var room: float = area_rows * row_pitch - _body.get_theme_constant(&"line_separation")
	var extra: float = maxf(0.0, _body.get_content_height() - room)
	return ceilf(extra / row_pitch) * row_pitch if row_pitch > 0.0 else extra


## CONTRACT 18（剧情 C7）：等待当前页被确认；没有活动页时显示空页（只有继续标记）。
func wait_confirm() -> void:
	if not active or _text == null:
		_start(FormattedText.new())
	await finished


## 缺口 #3（11-02 审计）：追加的台词（女侍提示、薪水提示等）不等键就回菜单，原版这些字留在窗里、
## 菜单叠在上面。这里让当前页留着只读显示：一口气打完、不收确认、不出继续标记。
func linger() -> void:
	if not active:
		return
	lingering = true
	if UiScale.is_compact() and left_clear > 0 and not presentation_area.has_area():
		_layout()
	_fast = true
	_sync_continue()


## 当前显示的这一页的标识（换页或收起后变）；没有页时为 0。设施名牌据此判断上一句是否还在（RC-210）。
func page_token() -> int:
	return _text.get_instance_id() if active and _text != null else 0


## 这一页还在说：菜单打开时挂着的只读页不算。
func speaking() -> bool:
	return active and not lingering


func dismiss() -> void:
	if not hold.waits(active):
		return
	active = false
	lingering = false
	_sync_continue()
	_panel.hide()
	finished.emit()


## RC-044：原版台词开头的“〔说话人〕”是没有名牌时的署名。HD 剧情框有名牌：去掉署名不写两遍，
## 名牌空着时用它，下一页没有署名就收起。设施里名牌归设施画面，这里不动。
func _signed(text: FormattedText) -> FormattedText:
	if presentation_area.has_area():
		return text
	var end: int = text.text.find("〕")
	if not text.text.begins_with("〔") or end < 0 or end + 1 == text.text.length():
		if _signed_plate:
			_signed_plate = false
			speaker_name = ""
		return text
	if speaker_name.is_empty() or _signed_plate:
		_signed_plate = true
		speaker_name = text.text.substr(1, end - 1)
	var cut: int = end + 1
	text.text = text.text.substr(cut)
	for control: TextControl in text.controls:
		control.at = maxi(0, control.at - cut)
	return text


func _start(text: FormattedText) -> void:
	advance_side = 0.0
	keep_word = ""
	lingering = false
	_text = _signed(text)
	_between_sentences = false
	_cursor = 0
	_controls = 0
	_credit = 0.0
	_unknown = 0
	_fast = false
	pending_wait = 0.0
	_page_top = 0
	_clear_cells()
	_ink = ParchmentSkin.INK if _sea_paper() else normal_ink
	active = true
	_panel.show()
	_layout()
	_sync_continue()
	page_changed.emit()


func _process(delta: float) -> void:
	tick(delta)


func tick(seconds: float) -> void:
	if not active or _text == null:
		return
	if _between_sentences and not lingering:
		return
	var remaining: float = maxf(0.0, seconds) + _credit
	_credit = 0.0
	while _cursor <= _text.text.length():
		if pending_wait > 0.0:
			var consumed: float = minf(remaining, pending_wait)
			pending_wait -= consumed
			remaining -= consumed
			if pending_wait > 0.0:
				return
		while _controls < _text.controls.size() and _text.controls[_controls].at <= _cursor:
			var control: TextControl = _text.controls[_controls]
			_controls += 1
			_apply(control)
			if pending_wait > 0.0:
				break
		if pending_wait > 0.0:
			continue
		if _cursor == _text.text.length():
			_sync_continue()
			return
		if speed != 0 and not _fast:
			var interval: float = 1.0 / (30.0 * maxi(1, speed))
			if remaining < interval:
				_credit = remaining
				return
			remaining -= interval
		_append(_text.text[_cursor])
		_cursor += 1
		if (
			presentation_area.has_area()
			and not lingering
			and Cells.sentence_end(_text.text, _cursor)
		):
			_between_sentences = true
			_sync_continue()
			return


# 现代逻辑字符格：POSITION保存行列，可回写已有字符；不复制DOS像素坐标。
func _append(value: String) -> void:
	var at: Vector2i = _put(_lines, Vector2i(_column, _row), value, _ink)
	_column = at.x
	_row = at.y
	_redraw_cells()


## 把 value 逐字写进字符格 lines 的 at（x 列、y 行）处，返回写完后的位置。
static func _put(lines: Array[Array], at: Vector2i, value: String, ink: Color) -> Vector2i:
	for character: String in value:
		if character == "\n":
			at = Vector2i(0, at.y + 1)
			while lines.size() <= at.y:
				lines.append([])
			continue
		while lines.size() <= at.y:
			lines.append([])
		while lines[at.y].size() <= at.x:
			lines[at.y].append({"text": " ", "color": Color.WHITE})
		lines[at.y][at.x] = {"text": character, "color": ink}
		at.x += 1
	return at


func _recolor(previous: Color, color: Color) -> void:
	if _ink == previous:
		_ink = color
	var changed: bool = false
	for line: Array in _lines:
		for cell: Dictionary in line:
			if cell["color"] == previous:
				cell["color"] = color
				changed = true
	if changed:
		_redraw_cells()


func _clear_cells() -> void:
	_lines.clear()
	_row = 0
	_column = 0
	rendered = ""
	_body.clear()


func _redraw_cells() -> void:
	_body.clear()
	rendered = Cells.draw(_body, _lines, keep_word, presentation_area.has_area())
	_pad_last_page()
	if _page_top > 0:
		_body.scroll_to_line(_page_top)


## RC-126：按页翻时末页补空行到整页，滚到末页不会被夹回去、重复上一页的行。
func _pad_last_page() -> void:
	if _page_rows <= 0 or presentation_area.has_area():
		return
	var total: int = _body.get_line_count()
	if total <= _page_rows or total % _page_rows == 0:
		return
	# 纯空行不计入高度，补一个不换行空格避免末页滚回上一行（RC-126）。
	for pad: int in _page_rows - total % _page_rows:
		_body.add_text("\n\u00a0")


func _apply(control: TextControl) -> void:
	match control.kind:
		TextControl.Kind.WAIT:
			pending_wait += float(maxi(0, control.value)) / 18.2 / maxi(1, speed)
		TextControl.Kind.NEWLINE:
			_append("\n")
		TextControl.Kind.CLEAR:
			_clear_cells()
		TextControl.Kind.COLOR:
			if control.value >= 0 and control.value < palette.size():
				_ink = palette[control.value]
			else:
				_unknown += 1
		TextControl.Kind.POSITION:
			_row = clampi(control.value, 0, 255)
			var column: float = control.metadata.get("column", 0)
			_column = clampi(int(column), 0, 255)
		_:
			_unknown += 1


func advance() -> void:
	if active and _between_sentences:
		_between_sentences = false
		_fast = false
		_clear_cells()
		_sync_continue()
		page_changed.emit()
		return
	if not active:
		return
	if _cursor < _text.text.length() or _controls < _text.controls.size() or pending_wait > 0.0:
		_fast = true
		return
	if _next_page():
		return
	active = false
	_panel.hide()
	if _unknown > 0:
		Diagnostics.warn(&"text.presentation_controls_ignored", {"count": _unknown})
	finished.emit()


## RC-126：整页打完、后面还有放不下的行：翻到下一页（不收确认）；没有下一页返回假。
func _next_page() -> bool:
	if _page_rows <= 0 or presentation_area.has_area():
		return false
	if _page_top + _page_rows >= _body.get_line_count():
		return false
	_page_top += _page_rows
	_body.scroll_to_line(_page_top)
	page_changed.emit()
	return true


## 贴底的手势区只画底板，按下不能经面板或全屏剧情热区翻页。
func _input(event: InputEvent) -> void:
	if not event.is_pressed() or lingering or not _covers_menu():
		return
	var y := -1.0
	if event is InputEventMouseButton:
		y = (event as InputEventMouseButton).position.y
	elif event is InputEventScreenTouch:
		y = (event as InputEventScreenTouch).position.y
	if y >= DisplayLayout.control_safe_rect(get_viewport().get_visible_rect().size).end.y:
		get_viewport().set_input_as_handled()


## 面板和正文会吃掉点击，到不了 _unhandled_input，所以在这两处接左右键。
func _panel_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if not active or lingering or click == null:
		return
	if click.pressed and click.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		get_viewport().set_input_as_handled()
		advance()


func _unhandled_input(event: InputEvent) -> void:
	var ending: bool = String(layout).begins_with("ending_")
	if (
		active
		and not lingering
		and (
			GameInputActions.pressed(event, &"app_confirm")
			or (ending and GameInputActions.pressed(event, &"app_cancel"))
		)
	):
		advance()
		get_viewport().set_input_as_handled()


func _layout() -> void:
	# 对话框会跨设备倍率复用，先按当前倍率更新翻页触点，再计算正文空间。
	if is_instance_valid(_next):
		UiScale.touch_minimum(_next)
	_layout_locale = UiSkinHd.locale
	var adaptive: bool = _adaptive()
	# 浮置三角只作提示，点它与点正文都由面板统一推进，透明时也不截走触点。
	if adaptive or _next.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		if not _next.text.is_empty():
			_next.text = "▼" if adaptive else "▶"
			_next.flat = adaptive
		_next.mouse_filter = Control.MOUSE_FILTER_IGNORE if adaptive else Control.MOUSE_FILTER_STOP
		_advance_row.mouse_filter = (
			Control.MOUSE_FILTER_IGNORE if adaptive else Control.MOUSE_FILTER_PASS
		)
	# RC-126：只有通用版式按页翻（_fit_classic 里再关滚动条）；其余版式照旧。
	_page_rows = 0
	_body.scroll_active = true
	_panel.remove_theme_stylebox_override(&"panel")
	_body.remove_theme_constant_override(&"line_separation")
	if _sea_paper():
		var spacing: int = _body.get_theme_constant(&"line_separation")
		_body.add_theme_constant_override(
			&"line_separation", spacing + roundi(SEA_LINE_EXTRA * UiScale.factor / 1.5)
		)
	if layout == &"classic" and _panel.has_meta(&"hd_story"):
		HdStoryBox.clear_story(self)
	if not presentation_area.has_area():
		var framed: StyleBox = (
			HdPaper.panel(HdMenuLayout.art, UiScale.factor / 1.5, SEA_PAD)
			if _sea_paper()
			else UiSkinHd.opaque(UiSkinHd.text_panel(_panel.get_theme_stylebox(&"panel")))
		)
		framed.set_content_margin(SIDE_LEFT, maxf(framed.get_margin(SIDE_LEFT), left_clear))
		if left_clear > 0.0 and _sea_paper():
			# 像章旁的名牌伸进框顶：羊皮纸框的上内边距不小于原深底框，不压第一行字。
			var dark: StyleBox = UiSkinHd.text_panel(_panel.get_theme_stylebox(&"panel"))
			framed.set_content_margin(
				SIDE_TOP, maxf(framed.get_margin(SIDE_TOP), dark.get_margin(SIDE_TOP))
			)
		# 遭遇三选的只读回显没有名牌和续页钮，收紧上下留白让出像章上方的选项。
		if lingering and UiScale.is_compact() and left_clear > 0 and speaker_name.is_empty():
			framed.set_content_margin(SIDE_TOP, UiScale.px(8))
			framed.set_content_margin(SIDE_BOTTOM, UiScale.px(8))
		if layout == &"classic" and not speaker_name.is_empty():
			# RC-072：通用版式挂名牌时，框顶留出名牌压进框里的半截，不压第一行字。
			framed.set_content_margin(
				SIDE_TOP, maxf(framed.get_margin(SIDE_TOP), HdStoryBox.classic_plate_clear(self))
			)
		_panel.add_theme_stylebox_override(&"panel", framed)
	var scale: float = presentation_area.size.x / 1198.0
	if presentation_area.has_area() and (top_clear > 0 or left_clear > 0 or advance_side > 0):
		var cleared: StyleBox = UiSkinHd.clear_top(_panel.get_theme_stylebox(&"panel"), top_clear)
		cleared.set_content_margin(SIDE_LEFT, maxf(cleared.get_margin(SIDE_LEFT), left_clear))
		if advance_side > 0:
			_next.custom_minimum_size = Vector2.ONE * advance_side
			var inset := advance_side + ceilf(16 * scale)
			cleared.set_content_margin(SIDE_RIGHT, maxf(cleared.get_margin(SIDE_RIGHT), inset))
		_panel.add_theme_stylebox_override(&"panel", cleared)
	if presentation_area.has_area():
		_body.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if _panel.has_meta(&"hd_story"):
			HdStoryBox.clear_story(self)
		# 44pt继续触点不占正文列高度，否则小Retina会只剩半行字形。
		if _advance_row.get_parent() != self:
			_advance_row.reparent(self)
		_advance_row.theme = _panel.theme
		var font: Font = _body.get_theme_font(&"normal_font")
		var line := font.get_height(_body.get_theme_font_size(&"normal_font_size"))
		_panel.position = presentation_area.position
		_panel.size = presentation_area.size
		# RC-127：正文区按整行高度，放不下的行靠滚动，不露半行字（行情表曾只露两行半）。
		_body.custom_minimum_size = Vector2(0, ceilf(line))
		var spacing: float = _body.get_theme_constant(&"line_separation")
		var room := presentation_area.size.y - _panel.get_combined_minimum_size().y
		room += _body.get_combined_minimum_size().y
		var rows: int = maxi(1, floori((room + spacing) / (line + spacing)))
		area_rows = rows
		row_pitch = line + spacing
		var spare: float = room - (rows * line + (rows - 1) * spacing)
		if spare > 0.5:
			var base := panel_style() as HdPanelStyle
			var frame := base.copy() if base != null else panel_style().duplicate() as StyleBox
			for side: int in [SIDE_TOP, SIDE_BOTTOM]:
				frame.set_content_margin(side, frame.get_content_margin(side) + floorf(spare * 0.5))
			_panel.add_theme_stylebox_override(&"panel", frame)
			_panel.size = presentation_area.size
		_advance_row.reset_size()
		_advance_row.position = presentation_area.end - _advance_row.size - Vector2(16, 8) * scale
		_sync_continue()
		return
	_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	area_rows = 0
	# 海上羊皮纸框：翻页标记挂在框右下角，不占正文下面一行。
	var row_home: Node = self if adaptive or _sea_paper() else _body_column
	if _advance_row.get_parent() != row_home:
		_advance_row.reparent(row_home)
		_advance_row.theme = null
	_sea_arrow(_sea_paper())
	if adaptive:
		_advance_row.theme = _panel.theme
		_next.custom_minimum_size = Vector2.ONE * UiScale.px(32)
		if is_instance_valid(_continue) and _continue.visible:
			# 先收回旧的 44 点按钮，再以新中心为浮动原点，热切换时不沿用旧动画的纵坐标。
			_next.reset_size()
			_continue.size = Vector2.ONE * UiScale.px(28)
			_continue.set_anchors_and_offsets_preset(
				Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE
			)
			_bob_continue()
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	if HdStoryBox.fit(self):
		if not adaptive and not has_meta(&"story_band"):
			# 桌面保留原有整行高度和名牌位置，把设计稿的下间距并入底板。
			_dock_bottom(viewport, _panel.size.y, panel_rect().end.y)
			HdStoryBox._sync_stands(self)
		return
	if adaptive:
		var base := UiScale.px(16)
		var safe := DisplayLayout.control_safe_rect(viewport).grow_individual(-base, 0, -base, 0)
		var left := _hud_left(viewport, safe.end.y - viewport.y * MAX_GROW_SHARE)
		safe = safe.grow_side(SIDE_LEFT, minf(0, safe.position.x - left))
		_fit_mobile(safe, panel_style())
		HdStoryBox.place_classic_plate(self)
		return
	_body.custom_minimum_size.y = UiScale.px(150)
	var available: float = maxf(0.0, viewport.x - UiScale.px(32))
	portrait.custom_minimum_size.x = minf(UiScale.px(128), available * 0.25)
	var inset := panel_style().get_minimum_size().x
	var portrait_width: float = portrait.custom_minimum_size.x + 4.0 if portrait.visible else 0.0
	_body.custom_minimum_size.x = minf(
		UiScale.px(240), maxf(0.0, available - inset - portrait_width)
	)
	_panel.position = Vector2(UiScale.px(16), viewport.y * (0.64 if layout == &"classic" else 0.55))
	if layout == &"ending_upper":
		_panel.position.y = UiScale.px(16)
	elif layout == &"ending_narration":
		_panel.position.y = viewport.y * 0.35
	elif layout == &"ending_caption":
		_panel.position.y = viewport.y * 0.72
	var height: float = viewport.y - _panel.position.y - UiScale.px(16)
	if layout == &"ending_upper":
		height = minf(height, viewport.y * 0.42)
	elif layout == &"ending_narration":
		height = minf(height, viewport.y * 0.5)
	if String(layout).begins_with("ending_"):
		_body.custom_minimum_size.y = minf(UiScale.px(150), maxf(0.0, height - UiScale.px(60)))
	var area := Rect2(_panel.position, Vector2(available, height))
	# 用户 11-12 定：HD 通用版式（海上）的文字框永远在下方，不再避船上移（框跑到上面不符合预期）。
	if layout != &"classic" and avoid_rect.has_area() and area.intersects(avoid_rect):
		# 正文改置上方；富文本仍可滚动，WAIT/确认时序完全保持。
		# RC-165：挂着说话人像章时框顶再下移，给伸出框外的像章留位（§6.1.1）。
		var medal: float = (
			DialogMedallion.OVERHANG * DialogPortraits.medal_scale(viewport)
			if left_clear > 0.0
			else 0.0
		)
		_panel.position.y = UiScale.px(16) + medal
		height = maxf(
			UiScale.target(),
			minf(height, avoid_rect.position.y - UiScale.px(16) - _panel.position.y)
		)
		_body.custom_minimum_size.y = minf(UiScale.px(150), maxf(0, height - UiScale.px(60)))
	_panel.size = Vector2(available, height)
	if layout == &"classic":
		var safe := DisplayLayout.control_safe_rect(viewport)
		var fitted := _fit_classic(viewport, height, safe)
		_dock_bottom(viewport, fitted, safe.end.y)
		HdStoryBox.place_classic_plate(self)
		if _sea_paper():
			_place_sea_arrow(safe.end.y)


## 先按正文算行数和框高，再把安全区以内的下沿延伸到屏底，头像与正文仍止于安全区内。
func _dock_bottom(viewport: Vector2, height: float, content_bottom: float) -> void:
	var inset := maxf(0.0, viewport.y - content_bottom)
	var frame := panel_style()
	frame.set_content_margin(SIDE_BOTTOM, frame.get_margin(SIDE_BOTTOM) + inset)
	_panel.size.y = height + inset
	_panel.position.y = viewport.y - _panel.size.y


## 正文先按最终可用宽度在同一个富文本控件里排一次，计入换行规则、定位、清屏和字体回退。
## 只在起页、追加和重排时调用。还原已打出的字符格后，逐字显示不再改动外框。
func _fit_mobile(rect: Rect2, frame: StyleBox) -> void:
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var gap: float = UiScale.px(8)
	_advance_row.reset_size()
	var arrow: Vector2 = _next.get_combined_minimum_size()
	frame.set_content_margin(SIDE_RIGHT, maxf(frame.get_margin(SIDE_RIGHT), arrow.x + 2 * gap))
	var row: HBoxContainer = portrait.get_parent() as HBoxContainer
	var width: float = floorf(rect.size.x) - ceilf(frame.get_minimum_size().x)
	for item: Control in [portrait, _right_reserve]:
		if item.visible:
			width -= ceilf(item.custom_minimum_size.x) + row.get_theme_constant(&"separation")
	_body.scroll_active = false
	_body.custom_minimum_size = Vector2.ZERO
	_body.size.x = maxf(1, width)
	var typed: Array[Array] = _lines
	var previous: int = _page_top
	_page_top = 0
	var pages: Array = []
	if _text != null:
		var last: Array[Array] = _final_lines(pages)
		pages.append(last)
	var font: Font = _body.get_theme_font(&"normal_font")
	var pitch: float = font.get_height(_body.get_theme_font_size(&"normal_font_size"))
	pitch += _body.get_theme_constant(&"line_separation")
	var count: int = 1
	var content: float = pitch
	for page: Array in pages:
		_lines = page
		_redraw_cells()
		count = maxi(count, _body.get_line_count())
		content = maxf(content, _body.get_content_height())
	# 平板按宽度换算的设计倍率偏小，上下各留出约一行的呼吸空间。
	if UiScale.is_tablet():
		for edge: Side in [SIDE_TOP, SIDE_BOTTOM]:
			frame.set_content_margin(edge, maxf(frame.get_margin(edge), roundf(viewport.y * 0.048)))
	# 放大字号时先收紧下留白，保留名牌压进框顶的高度和完整的一行。
	if not portrait.visible:
		var bottom: float = floorf(viewport.y * 0.18 - pitch - frame.get_margin(SIDE_TOP) - 3)
		frame.set_content_margin(SIDE_BOTTOM, clampf(bottom, gap, frame.get_margin(SIDE_BOTTOM)))
	var border: float = ceilf(frame.get_minimum_size().y)
	var room: float = viewport.y * MAX_GROW_SHARE - border
	_page_rows = mini(count, maxi(MIN_PAGE_ROWS, floori(room / pitch)))
	_page_top = floori(float(mini(previous, count - 1)) / _page_rows) * _page_rows
	var body: float = ceilf(_page_rows * pitch)
	if count == _page_rows:
		body = maxf(body, content) + 2
	_body.custom_minimum_size.y = body
	var height: float = maxf(border + body, arrow.y + 2 * gap)
	if portrait.visible:
		height = maxf(height, border + ceilf(portrait.custom_minimum_size.y))
	if left_clear > 0:
		height = maxf(
			height,
			(DialogMedallion.CANVAS.end.y + TextBoxFit.GAP) * DialogPortraits.medal_scale(viewport)
		)
	var bottom := DisplayLayout.control_safe_rect(viewport).end.y
	_panel.size.x = rect.size.x
	_panel.position.x = rect.position.x
	_dock_bottom(viewport, ceilf(height), bottom)
	_advance_row.position = Vector2(rect.end.x, bottom) - _advance_row.size - Vector2.ONE * gap
	if _right_reserve.visible:
		_advance_row.position.x -= _right_reserve.custom_minimum_size.x
	_lines = typed
	_redraw_cells()
	_sync_continue()


func _hud_left(viewport: Vector2, top: float) -> float:
	var rects: Array[Rect2] = []
	if reserved_rects.is_valid():
		var found: Array = reserved_rects.call()
		rects.assign(found)
	return TextBoxFit.left_edge(rects, viewport, top, viewport.y)


## RC-165：通用框避开左侧 HUD，每次都按完整安全区收宽，避免重复右移。
func _fit_classic(viewport: Vector2, height: float, safe: Rect2) -> float:
	var left := _hud_left(viewport, _panel.position.y)
	var base: float = UiScale.px(16)
	if _sea_paper() and left > base:
		left += UiScale.px(SEA_LEFT_GAP * 2.0 / 3.0)
	left = maxf(left, safe.position.x + base)
	_panel.size.x = maxf(0.0, safe.end.x - base - left)
	_panel.position.x = left
	var style := panel_style()
	if _sea_paper() and UiScale.mobile_layout:
		style.set_content_margin(SIDE_RIGHT, _next.get_combined_minimum_size().x + base)
	var width := _panel.size.x - style.get_margin(SIDE_LEFT) - style.get_margin(SIDE_RIGHT)
	if _right_reserve.visible:
		width -= _right_reserve.custom_minimum_size.x
	var font_size: int = _body.get_theme_font_size(&"normal_font_size")
	var font: Font = _body.get_theme_font(&"normal_font")
	var count: int = TextBoxFit.rows(_text, font, font_size, width)
	if count < 0:
		return height
	# 容器的最小尺寸是延迟更新的，这里读到的可能是上一页的；按结构直接算：框体上下边距 + 正文 + 继续行。
	var others: float = style.get_minimum_size().y
	if _advance_row.get_parent() == _body_column:
		others += (
			_advance_row.get_combined_minimum_size().y
			+ _body_column.get_theme_constant(&"separation")
		)
	var spacing: float = _body.get_theme_constant(&"line_separation")
	var line: float = font.get_height(font_size)
	# 海上加宽的行距 RichTextLabel 末行后也算一份，不补就出滚动条（帧 21 实拍）。
	var tail: float = 2.0 + (spacing if _sea_paper() else 0.0)
	# RC-126：放大字号后优先长到能容纳整行，放不下才分页，不出滚动条。
	var grow: float = maxf(height, viewport.y * MAX_GROW_SHARE)
	var fit_rows: int = maxi(1, floori((grow - others - tail + spacing) / (line + spacing)))
	_page_rows = clampi(count, 1, maxi(fit_rows, MIN_PAGE_ROWS))
	_body.scroll_active = false
	if count > _page_rows:
		# 按页翻时不留 2 像素余量：余量让最大滚动量少 2 像素，末页被夹住、顶上露出上一页末行的下沿。
		tail -= 2.0
	var body: float = ceilf(_page_rows * line + (_page_rows - 1) * spacing) + tail
	_body.custom_minimum_size.y = body
	var room: float = maxf(height, others + body)
	var needed: float = others + body
	if left_clear > 0.0:
		# 像章下沿（画布底边）不能掉出框外。
		var k: float = DialogPortraits.medal_scale(viewport)
		needed = clampf((DialogMedallion.CANVAS.end.y + TextBoxFit.GAP) * k, needed, room)
	return needed


## SUS-001/002：逐字打字或等待未结束时保持占位但透明，等当前页打完再亮出续页三角，
## 既不让框高跳动，也不致误判句子已结束。
func _sync_continue() -> void:
	if is_instance_valid(_advance_row):
		_advance_row.visible = _panel.is_visible_in_tree() and not lingering
		_advance_row.modulate.a = 1.0 if _page_complete() else 0.0


func _page_complete() -> bool:
	if _text == null or _between_sentences:
		return true
	return (
		_cursor >= _text.text.length()
		and _controls >= _text.controls.size()
		and pending_wait <= 0.0
	)


## HD 剧情对话框的说话人；只影响显示，不影响打字与确认时序。
func set_speaker(display_name: String, face: Texture2D) -> void:
	_signed_plate = false
	speaker_name = display_name
	speaker_face = face
	if is_instance_valid(_panel):
		_layout()


## #157：结局事件只改变文字框布局，不影响WAIT或单条推进时序。
func set_layout(value: StringName) -> void:
	layout = value
	if is_instance_valid(_panel):
		_layout()


## #125：组合根提供玩家舰队屏幕矩形；只处理布局，不推断世界坐标/规则。
func set_avoid_rect(value: Rect2) -> void:
	avoid_rect = value
	if AvoidRectGate.due(_panel, value):
		_layout()


## 契约 29：文字框外框矩形，供对话立绘对齐。设施里对白区由设施视图注入（文字框隐藏时设施
## 自己的对白框仍在同一位置），优先用它；否则取上次排版的位置。
func panel_rect() -> Rect2:
	if presentation_area.has_area():
		return presentation_area
	return Rect2(_panel.position, _panel.size) if is_instance_valid(_panel) else Rect2()


## 契约 29：文字框外框样式，供左上立绘底板沿用。
func panel_style() -> StyleBox:
	return _panel.get_theme_stylebox(&"panel") if is_instance_valid(_panel) else null


## 契约 29：外框位置或大小变化时通知（立绘跟着重排）。
func panel_changed() -> Signal:
	return _panel.item_rect_changed


## 契约 29：正文右侧让出 width 给右下立绘；0 收回。
func reserve_right(width: float) -> void:
	if not is_instance_valid(_right_reserve):
		return
	_right_reserve.custom_minimum_size.x = width
	_right_reserve.visible = width > 0.0


## 常驻菜单钮只给正在显示的独立对白让位。设施内嵌对白和被其他界面暂时收起的页除外。
func _covers_menu() -> bool:
	if not UiScale.mobile_layout or not active or presentation_area.has_area():
		return false
	return is_instance_valid(_panel) and _panel.is_visible_in_tree()


func is_panel_visible() -> bool:
	return is_instance_valid(_panel) and _panel.visible


## 仅退出白名单调用，释放表现等待；不把退出转成业务选择。
func release_for_quit() -> void:
	active = false
	if is_instance_valid(_panel):
		_panel.hide()
	finished.emit()


## 把“继续”换成 continue 切图（28 设计单位见方），由引擎做上下 4 像素浮动。
func set_continue_art(art: ArtResolver) -> void:
	_continue_art = art
	var texture: Texture2D = null
	if art != null:
		texture = UiSkinHd.texture(art, "continue")
	if texture == null:
		if is_instance_valid(_continue):
			_continue.hide()
		_next.text = "▶"
		return
	if not is_instance_valid(_continue):
		_continue = TextureRect.new()
		_continue.name = "Continue"
		_continue.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_continue.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_continue.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_next.add_child(_continue)
	_next.text = ""
	_next.flat = true
	_continue.texture = texture
	_continue.show()
	var side: float = UiScale.px(28)
	_continue.size = Vector2.ONE * side
	_continue.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	_bob_continue()


func _bob_continue() -> void:
	if _bob != null:
		_bob.kill()
	var rest: float = _continue.position.y
	var lift: float = UiScale.px(4)
	_bob = _continue.create_tween().set_loops()
	_bob.tween_property(_continue, ^"position:y", rest - lift, 0.45).set_trans(Tween.TRANS_SINE)
	_bob.tween_property(_continue, ^"position:y", rest, 0.45).set_trans(Tween.TRANS_SINE)


## 海上羊皮纸框换小实心深色三角（不浮动）；离开海上换回 continue 切图。
func _sea_arrow(on: bool) -> void:
	if not is_instance_valid(_continue):
		return
	var ink: Texture2D = (
		UiSkinHd.texture(HdMenuLayout.art, "next_arrow.ink")
		if on and HdMenuLayout.art != null
		else null
	)
	if ink == null:
		if _continue.texture != null and _continue.modulate != Color.WHITE:
			_continue.modulate = Color.WHITE
			set_continue_art(_continue_art)
		return
	if _continue.texture == ink:
		return
	if _bob != null:
		_bob.kill()
	_continue.texture = ink
	_continue.modulate = SEA_ARROW_TINT
	_continue.size = SEA_ARROW * UiScale.factor / 1.5
	_continue.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)


## 翻页标记的中心对准框右下角内缩处（行是 左让 + 触点按钮，三角居中在按钮里）。
func _place_sea_arrow(bottom: float) -> void:
	var k: float = UiScale.factor / 1.5
	var corner := Vector2(panel_rect().end.x, bottom)
	var touch: Vector2 = _next.get_combined_minimum_size()
	var center := corner - ((SEA_ARROW_INSET + SEA_ARROW * 0.5) * k).max(touch * 0.5)
	var gutter: float = _advance_row.get_theme_constant(&"margin_left")
	_advance_row.reset_size()
	_advance_row.position = center - Vector2(gutter + touch.x * 0.5, touch.y * 0.5)
	_sync_continue()
