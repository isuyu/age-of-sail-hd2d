# #207 ACC-M13-INPUT-C04：手柄/键盘焦点框。只改表现，不影响焦点顺序和输入。
class_name FocusStyle
extends RefCounted

const COLOR: Color = Color("ffd84a")
const WIDTH: float = 3.0
## 带焦点框的控件类型；Label等不可聚焦控件不需要。
const TYPES: Array[StringName] = [&"Button", &"LineEdit", &"SpinBox", &"CheckBox", &"OptionButton"]


## 生成明显的描边焦点框：不填充，避免遮住按钮文字与禁用弱化。
static func stylebox() -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.draw_center = false
	var width: int = ceili(UiScale.px(WIDTH))
	box.set_border_width_all(width)
	box.border_color = COLOR
	box.set_corner_radius_all(width)
	box.set_expand_margin_all(width)
	return box


static func apply(theme: Theme) -> void:
	var box: StyleBoxFlat = stylebox()
	for type: StringName in TYPES:
		theme.set_stylebox(&"focus", type, box)


## 新建只含焦点框的主题，供没有宿主主题的覆盖层使用。
static func make_theme() -> Theme:
	var result: Theme = Theme.new()
	apply(result)
	return result


## 焦点叠在底态上，不重画选中或按下的填充。
static func ring(on_dark: bool) -> HdSurface:
	var width := maxi(1, UiScale.ui_px(1))
	var light := ParchmentSkin.CREAM
	var dark := ParchmentSkin.HEADING
	var outline := HdSurface.new(Color.TRANSPARENT, light if on_dark else dark, width)
	outline.inner_line(dark if on_dark else light, maxi(1, UiScale.ui_px(2) - width))
	return outline
