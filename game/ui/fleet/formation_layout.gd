## 队形工作台。两栏各自滚动，手机只保留一列，横向舰位带独立于船卡滚动。
extends HdOverlayCard

var band := HBoxContainer.new()
var body := Control.new()
var row: int
var gap: int
var shown: int
var waiting: Rect2
var lineup: Rect2
var _center_point: Vector2


func _init(art: ArtResolver, title: String, back: String, count: int) -> void:
	super(art, title, back, Role.OVERVIEW, false)
	# 返回由底栏和输入映射承接，不再加第二个叉号。
	cancellable = true
	name = "FormationPanel"
	slim = true
	preferred_units = 600 if UiScale.is_compact() else 760
	scroll.hide()
	resized.connect(_center)
	if UiScale.is_compact():
		heading.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		band.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_header.get_child(0).add_child(band)
	else:
		_column.add_child(band)
		_column.move_child(band, 1)
	_column.add_child(body)
	_column.move_child(body, 2)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.add_theme_constant_override(&"separation", UiScale.ui_px(8))
	gap = UiScale.ui_px(4)
	row = maxi(ceili(UiScale.target()), UiScale.ui_px(52 if UiScale.is_compact() else 64))
	shown = maxi(count, 1)


func _center() -> void:
	position = (_center_point - size / 2).round()


func fit(area: Rect2) -> void:
	# 舰位列在首次测量后按整行建好。确认层复测时不能只缩底纸，缩放由宿主重建整板。
	if waiting.has_area():
		return
	_center_point = area.get_center()
	super.fit(area)
	var phone := UiScale.is_compact()
	var pad := UiScale.popup_pad()
	var space := UiScale.popup_gap()
	if phone:
		var font := heading.get_theme_font(&"font")
		var px := ParchmentSkin.type_px(20)
		heading.custom_minimum_size.x = minf(
			floorf(_cap.x * 0.67), ceilf(font.get_string_size(heading.text, 0, -1, px).x)
		)
		_header.custom_minimum_size.y = UiScale.ui_px(34)
	var overhead := (
		2 * pad
		+ 2 * space
		+ _header.get_combined_minimum_size().y
		+ footer_bar.get_combined_minimum_size().y
	)
	if not phone:
		overhead += band.get_combined_minimum_size().y + space
	var budget := _cap.y
	size.x = _cap.x
	shown = clampi(floori((budget - overhead + gap) / (row + gap)), 1, mini(shown, 6))
	var span := shown * (row + gap) - gap
	body.custom_minimum_size.y = span
	size.y = overhead + span
	_center()
	var width := size.x - pad * 2
	if phone:
		waiting = Rect2(0, 0, width, span)
		return
	var middle := UiScale.ui_px(40)
	var half := floorf((width - middle) * 0.5)
	waiting = Rect2(0, 0, half, span)
	lineup = Rect2(half + middle, 0, half, span)
