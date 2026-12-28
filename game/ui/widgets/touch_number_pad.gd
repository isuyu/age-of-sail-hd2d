# 触屏数字键盘。草稿只在本窗内修改，确认只回填数量，交易仍须在原面板确认。
extends PopupPanel

## 仅供报价预览。即使超出上限也传递原文，确认前不写回 SpinBox。
signal draft_changed(raw: String)

const GROUP: StringName = &"touch_number_pad"
var _compact: bool
var _card: Control
var _shade: ColorRect
var _tint: Color
var _box: SpinBox
var _readout: Label
var _accept: Button
var _draft: String
var _replace: bool = true


static func attach(box: SpinBox) -> void:
	var edit: LineEdit = box.get_line_edit()
	edit.virtual_keyboard_enabled = false
	edit.context_menu_enabled = false
	# Godot 已将第一指映射为左键，沿用按钮的同一条输入路径，避免重复开窗。
	# 拖出后再折返也不算点击。失焦、滚动容器接管与取消事件都撤销本次候选。
	var tap := Tap.new()
	edit.focus_exited.connect(func() -> void: tap.armed = false)
	edit.visibility_changed.connect(func() -> void: tap.armed = false)
	edit.gui_input.connect(
		func(event: InputEvent) -> void:
			var mouse := event as InputEventMouse
			if mouse == null:
				return
			var inside := Rect2(Vector2.ZERO, edit.size).has_point(mouse.position)
			if tap.armed and mouse.position.distance_to(tap.start) > 6 * UiScale.device_factor:
				tap.armed = false
			var click := mouse as InputEventMouseButton
			if click == null or click.button_index != MOUSE_BUTTON_LEFT:
				return
			if click.canceled:
				tap.armed = false
			elif click.pressed:
				tap.armed = inside
				tap.start = click.position
			elif tap.armed:
				tap.armed = false
				if inside:
					_open.call_deferred(box.get_instance_id())
	)


static func close_active(tree: SceneTree) -> bool:
	var pad: Window = tree.get_first_node_in_group(GROUP) as Window
	if pad == null:
		return false
	pad.hide()
	return true


static func _open(id: int) -> void:
	var box: SpinBox = instance_from_id(id) as SpinBox
	if not is_instance_valid(box) or not box.editable or not box.is_visible_in_tree():
		return
	var ui: GameUi = BackClick.owner_ui(box)
	if ui == null or box.get_tree().get_first_node_in_group(GROUP) != null:
		return
	box.get_line_edit().release_focus()
	var pad := new()
	box.add_child(pad)
	pad._build(box, ui)


func _build(box: SpinBox, ui: GameUi) -> void:
	_box = box
	_draft = str(roundi(box.value))
	add_to_group(GROUP)
	popup_hide.connect(_dismiss)
	box.visibility_changed.connect(_close_if_hidden)
	var safe: Rect2 = DisplayLayout.control_safe_rect(box.get_viewport().get_visible_rect().size)
	_compact = UiScale.is_compact() and safe.size.x > safe.size.y
	_build_keys(ui, safe)
	_refresh()
	reset_size()
	var center: Vector2 = safe.get_center()
	var field: Rect2 = box.get_global_rect()
	# 左侧补给表是回填时的参照。右栏够宽时键盘在输入卡原位展开，留出整张表。
	if _compact:
		var limit := safe.end - Vector2(size) * 0.5 - safe.size * 0.056
		if not box.has_meta(&"wake_preview"):
			center.x = maxf(center.x, limit.x)
		var bar := ui.facility_view.hd_bar
		if is_instance_valid(bar) and bar.is_visible_in_tree():
			var top := bar.get_global_rect().end.y + ceilf(3 * UiScale.device_factor)
			center.y = maxf(center.y, minf(limit.y, top + size.y * 0.5))
	elif UiScale.is_tablet() and ui._number == box and SupplyTableView.beside(ui).size.x > 0:
		field = ui._panel.get_global_rect()
		center.x = minf(field.get_center().x, safe.end.x - size.x * 0.5 - safe.size.x * 0.056)
	elif UiScale.is_tablet() and field.get_center().x > safe.position.x + safe.size.x * 0.75:
		center.x = minf(field.get_center().x, safe.end.x - size.x * 0.5 - safe.size.x * 0.056)
	# 同一张数量卡内切换编辑器，避免键盘背后再露出一层滑条和按钮。
	if ui._number == box and is_instance_valid(ui._panel):
		_card = ui._panel
		center.x = clampf(
			_card.get_global_rect().get_center().x,
			safe.position.x + size.x * 0.5,
			safe.end.x - size.x * 0.5
		)
		if BankLedger.below(ui.facility_view).size.x > 0:
			center.x = minf(center.x, _card.get_global_rect().end.x - size.x * 0.5)
		_tint = _card.modulate
		_card.modulate = Color(_tint, 0)
	_shade = ColorRect.new()
	# 窄屏仍需读左表的红色合计和现金。
	_shade.color = Color(0.035, 0.02, 0.01, 0.26 if _compact else 0.56)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui._root.add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tree_exiting.connect(_restore)
	# 沿用缩窗时取消草稿的行为，等统一倍率通知再收盘，重开时按新安全区排版。
	UiScale.listen(hide)
	popup(Rect2i(Vector2i(center) - size / 2, size))


func _build_keys(ui: GameUi, safe: Rect2) -> void:
	# 手机横屏将末行拆到第四列，腾出一行给返回和确认。保留 48dp 热区和两枚完整宽钮。
	var unit := ceilf(48 * UiScale.ui_unit())
	var wide := not _compact and safe.size.y < unit * 8.4
	var gap := ceili(unit * (0.025 if _compact else 0.08))
	var art: ArtResolver = HdNumberInput.art_for(ui.facility_view)
	if art != null:
		var paper := ParchmentSkin.panel(art, unit / 78.0)
		paper.set_content_margin_all(ceilf(unit * (0.125 if _compact else 0.25)))
		if _compact:
			paper.content_margin_top = ceilf(unit * 0.08)
			paper.content_margin_bottom = paper.content_margin_top
		add_theme_stylebox_override(&"panel", paper)
	var root: BoxContainer = HBoxContainer.new() if wide else VBoxContainer.new()
	root.add_theme_constant_override(&"separation", gap * 2)
	add_child(root)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", gap)
	root.add_child(column)
	var grid := GridContainer.new()
	grid.columns = 4 if _compact else 3
	for axis: StringName in [&"h_separation", &"v_separation"]:
		grid.add_theme_constant_override(axis, gap)
	if wide:
		root.add_child(grid)
		root.move_child(grid, 0)
		column.custom_minimum_size.x = ceilf(unit * 2.85)
		column.alignment = BoxContainer.ALIGNMENT_CENTER
	var header: BoxContainer = column
	if _compact:
		header = HBoxContainer.new()
		header.add_theme_constant_override(&"separation", gap)
		column.add_child(header)
	_readout = Label.new()
	_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var digits := roundi(unit * (0.38 if _compact else 0.48))
	ParchmentSkin.text(_readout, ParchmentSkin.INK, digits, true)
	if art != null:
		_readout.add_theme_stylebox_override(&"normal", ParchmentSkin.well(art))
	header.add_child(_readout)
	var bounds := Label.new()
	bounds.text = "%d – %d" % [roundi(_box.min_value), roundi(_box.max_value)]
	bounds.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ParchmentSkin.text(bounds, ParchmentSkin.HINT, roundi(unit * 0.29))
	header.add_child(bounds)
	if _box.has_meta(&"wake_preview"):
		# 小憩数字盘替换原卡，草稿期间也要看得见目标和时长；越界时保留范围提示。
		var preview: Callable = _box.get_meta(&"wake_preview")
		var limits: String = bounds.text
		draft_changed.connect(
			func(raw: String) -> void:
				var valid: bool = (
					raw.is_valid_int() and int(raw) >= _box.min_value and int(raw) <= _box.max_value
				)
				bounds.text = preview.call(int(raw)) if valid else limits
		)
		bounds.custom_minimum_size.x = ceilf(5.1 * unit)
		_readout.custom_minimum_size.x = unit
		_readout.size_flags_stretch_ratio = 0.2
	if _compact:
		# 两栏定宽，输入长金额时不让数字盘向右长出安全区。
		for line: Label in [_readout, bounds]:
			line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			TextFit.apply(line, TextFit.Mode.SHRINK, 0.6)
	if not wide:
		column.add_child(grid)
	var extra: String = "±" if _box.min_value < 0 else "clear"
	var codes: Array[String] = ["1", "2", "3", "4", "5", "6", "7", "8", "9", extra, "0", "←"]
	if _compact:
		codes = ["1", "2", "3", "←", "4", "5", "6", extra, "7", "8", "9", "0"]
	for code: String in codes:
		var caption: String = (
			ui.label(TextRef.ui("bindings.key.clear")) if code == "clear" else code
		)
		var key: Button = _key(grid, art, caption, unit)
		if art != null and code in ["←", "clear", "±"]:
			HdWidgets.dress_action(key, art, &"wood", ParchmentSkin.type_px(16))
		key.pressed.connect(_type.bind(code))
	var row: BoxContainer = VBoxContainer.new() if wide else HBoxContainer.new()
	row.add_theme_constant_override(&"separation", gap)
	column.add_child(row)
	var back: Button = _key(row, art, ui.label(TextRef.ui("common.back")), unit)
	back.pressed.connect(hide)
	back.custom_minimum_size = Vector2(roundf(2.65 * unit), unit)
	_accept = _key(row, art, ui.label(TextRef.ui("common.confirm")), unit, true)
	_accept.custom_minimum_size = back.custom_minimum_size
	_accept.pressed.connect(_apply)


func _dismiss() -> void:
	_restore()
	queue_free()


func _restore() -> void:
	UiScale.unlisten(hide)
	if is_instance_valid(_shade):
		_shade.hide()
		_shade.queue_free()
		_shade = null
	if is_instance_valid(_card):
		_card.modulate = _tint
		_card = null


func _key(
	parent: Control, art: ArtResolver, caption: String, unit: float, primary: bool = false
) -> Button:
	var key: Button = Button.new()
	key.text = caption
	key.custom_minimum_size = Vector2(unit if _compact else ceilf(unit * 1.62), unit)
	key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if art != null:
		HdWidgets.dress_action(
			key, art, &"brass" if primary else &"ivory", ParchmentSkin.type_px(16)
		)
	parent.add_child(key)
	return key


func _type(code: String) -> void:
	match code:
		"clear":
			_draft = ""
		"±":
			_draft = _draft.trim_prefix("-") if _draft.begins_with("-") else "-" + _draft
		"←":
			_draft = _draft.left(-1)
		_:
			if _replace or _draft == "0":
				_draft = ""
			var digits: int = (
				str(maxi(absi(roundi(_box.min_value)), absi(roundi(_box.max_value)))).length()
			)
			if _draft.trim_prefix("-").length() < digits:
				_draft += code
	_replace = code == "clear"
	_refresh()


func _refresh() -> void:
	draft_changed.emit(_draft)
	_readout.text = _draft if not _draft.is_empty() else "—"
	if _compact:
		TextFit.refresh(_readout)
	_accept.disabled = (
		not _draft.is_valid_int() or int(_draft) < _box.min_value or int(_draft) > _box.max_value
	)
	_readout.add_theme_color_override(
		&"font_color", Color("892f13") if _accept.disabled else ParchmentSkin.INK
	)


func _apply() -> void:
	_refresh()
	if not _accept.disabled and _box.editable:
		hide()
		HdNumberInput.adjust(_box, int(_draft))


func _close_if_hidden() -> void:
	if not _box.is_visible_in_tree():
		hide()


class Tap:
	var start: Vector2
	var armed: bool = false
