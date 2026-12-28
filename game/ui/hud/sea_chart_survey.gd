# 总图测绘工具。只读会话交图计数，绝不用选格光标的 0..43 行限制裁掉南极。
extends Control

const Touch = preload("sea_chart_touch.gd")
const TARGET := 3300  # CartographerFlow 交图达标线
const CELLS := Vector2(SeaChartRules.COLUMNS, SeaChartRules.ROWS)

var grid := Button.new()
var sea := Button.new()
var progress := Label.new()
var grid_on := false
var sea_on := AppSettings.DEFAULT_SEA_SURVEY_FOG
var total := 0
var _view: SeaChartView


func setup(view: SeaChartView) -> void:
	_view = view
	name = "Survey"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress.name = "Progress"
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(progress)
	progress.draw.connect(_draw_meter)
	grid.name = "Grid"
	sea.name = "Sea"
	for button: Button in [grid, sea]:
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(toggle.bind(button))
		button.draw.connect(_glyph.bind(button))
		add_child(button)


func _owner_ui() -> GameUiCoordinator:
	if _view.host != null and _view.host.navigation != null:
		return _view.host.navigation.coordinator
	return null


func refresh() -> void:
	var owner_ui := _owner_ui()
	if is_instance_valid(owner_ui):
		if not owner_ui.preferences_changed.is_connected(_preferences_changed):
			owner_ui.preferences_changed.connect(_preferences_changed)
		grid_on = owner_ui.preferences.get("sea_chart_grid", grid_on)
		sea_on = owner_ui.preferences.get("sea_survey_fog", sea_on)
		_view._material.set_shader_parameter(&"survey_grid", grid_on)
	if is_instance_valid(owner_ui) and owner_ui.session != null:
		var ctx := owner_ui.session.ctx
		if ctx != null and ctx.state != null and ctx.state.world != null:
			total = ctx.state.world.total_charted
			return
	# 单独预览视图时只有 SeaChartSpec 的投影。显示列已去掉每行的六个填充位。
	total = _view._shown_cells.count(1)


# 从总图直接打开设置再恢复画面默认时，底下的海图不会重新 present。
func _preferences_changed(values: Dictionary) -> void:
	if not _view.visible:
		return
	var grid_value: bool = values.get("sea_chart_grid", grid_on)
	var sea_value: bool = values.get("sea_survey_fog", sea_on)
	if grid_value == grid_on and sea_value == sea_on:
		return
	grid_on = grid_value
	sea_on = sea_value
	_view._material.set_shader_parameter(&"survey_grid", grid_on)
	_view._overlay.queue_redraw()
	if not _view.is_detail():
		layout(_view._overlay.get_rect())


func toggle(button: Button) -> void:
	if _view.is_detail() or _view._drawer.mask.visible or _view._touch.blocked:
		return
	var owner_ui := _owner_ui()
	var value := not grid_on if button == grid else not sea_on
	var option := "sea_chart_grid" if button == grid else "sea_survey_fog"
	if is_instance_valid(owner_ui) and owner_ui.settings != null:
		var next := owner_ui.preferences.duplicate(true)
		next[option] = value
		if owner_ui.settings.save_settings(next) != OK:
			Diagnostics.warn(&"app.preferences_save_failed")
			return
		owner_ui.preferences = next
		owner_ui.preferences_changed.emit(next.duplicate(true))
		return
	# 未挂本机偏好后端的独立预览。
	_preferences_changed({option: value})
	if button == sea and is_instance_valid(owner_ui) and owner_ui.view is Hd2dSeaView:
		var view := owner_ui.view as Hd2dSeaView
		view.ground.survey.set_enabled(view, value)


func append_hint(items: Array, kind: String) -> void:
	if kind != "keyboard":
		return
	var key := InputEventKey.new()
	key.keycode = KEY_G
	key.physical_keycode = KEY_G
	if _available(key):
		items.append(["", "G", _view._text(TextRef.ui("sea_chart.survey.grid"))])


func _available(key: InputEventKey) -> bool:
	for action: StringName in InputMap.get_actions():
		if action.begins_with("app_") and key.is_action(action):
			return false
	return true


func shortcut(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.get_keycode_with_modifiers() != KEY_G:
		return false
	if not _available(key):
		return false
	toggle(grid)
	return true


func ring_scale(scale: float) -> float:
	if grid_on and not _view.is_detail():
		return scale * minf(1.0, 0.62 * _view.camera.zoom)
	return scale


func layout(area: Rect2) -> void:
	var k := _view._scale
	var mobile := UiScale.mobile_layout
	var h := maxf(Touch.minimum() if mobile else 44.0, roundf(56.0 * k))
	var em := maxi(ceili(12 * UiScale.device_factor), roundi(24 * k))
	var gap := maxf(roundf(14 * k), ceilf(6 * UiScale.device_factor))
	var y := roundf(area.position.y - 22 * k - h)
	var half := _view._tools_half() * k
	var right := area.get_center().x + half
	var width := roundf(8.1 * em)
	for button: Button in [sea, grid]:
		var on := grid_on if button == grid else sea_on
		var key := "sea_chart.survey.grid" if button == grid else "sea_chart.survey.sea_fog"
		var words := _view._text(TextRef.ui(key))
		var state := _view._text(TextRef.ui("preferences.on" if on else "preferences.off"))
		button.text = "　　 %s · %s" % [words, state]
		var hint := (
			"90 × 45" if button == grid else _view._text(TextRef.ui("chart.legend.uncharted"))
		)
		button.accessibility_name = words + " · " + hint + " · " + state
		if _view._art != null:
			HdWidgets.dress_action(button, _view._art, &"brass" if on else &"wood", em)
			if mobile:
				var inset := maxf(0, (h - 36.0 * UiScale.device_factor) * 0.5)
				for pair: Array in ParchmentSkin.STATES:
					var skin_state: StringName = pair[0]
					var skin := button.get_theme_stylebox(skin_state) as HdSurface
					if skin != null:
						skin.inset_skin(Vector2(0, inset))
		button.custom_minimum_size = Vector2.ZERO
		button.position = Vector2(roundf(right - width), y)
		button.size = Vector2(width, h)
		right -= width + gap
	var ratio := mini(100, floori(100.0 * total / TARGET))
	progress.text = (
		"%s   %s / %s   %d%%"
		% [
			_view._text(TextRef.ui("choice.cartographer")),
			DisplayFormat.group_digits(str(total)),
			DisplayFormat.group_digits(str(TARGET)),
			ratio
		]
	)
	ParchmentSkin.text(
		progress, ParchmentSkin.CINNABAR if total >= TARGET else ParchmentSkin.INK, em, true
	)
	progress.position = Vector2(roundf(area.get_center().x - half), y)
	progress.size = Vector2(progress.get_minimum_size().x, h)
	progress.queue_redraw()


func _draw_meter() -> void:
	var a := Vector2(0, progress.size.y * (0.81 if UiScale.mobile_layout else 0.91))
	var span := Vector2(progress.size.x, 0)
	var width := maxf(2 * UiScale.device_factor, 3 * _view._scale)
	progress.draw_line(a, a + span, Color(ParchmentSkin.MUTED, 0.45), width)
	var end := a + span * minf(1.0, float(total) / TARGET)
	progress.draw_line(a, end, ParchmentSkin.CINNABAR, width)
	progress.draw_circle(end, width * 1.25, ParchmentSkin.WALNUT)
	progress.draw_circle(end, width * 0.8, ParchmentSkin.GOLD)


func _glyph(button: Button) -> void:
	var on := grid_on if button == grid else sea_on
	var ink := ParchmentSkin.INK if on else ParchmentSkin.GOLD
	var side := button.size.x * 0.145
	var at := Vector2(button.size.x * 0.12, (button.size.y - side) * 0.5)
	var w := maxf(1, side * 0.065)
	if button == grid:
		for i: int in 4:
			var start := at + Vector2.RIGHT * (side * i / 3)
			button.draw_line(start, start + Vector2.DOWN * side, ink, w, true)
			start = at + Vector2.DOWN * (side * i / 3)
			button.draw_line(start, start + Vector2.RIGHT * side, ink, w, true)
	else:
		button.draw_dashed_line(at, at + Vector2.RIGHT * side, ink, w, side / 5)
		for row: int in 2:
			var path := PackedVector2Array()
			for i: int in 21:
				var t := i / 20.0
				path.append(at + Vector2(t, 0.43 + 0.36 * row + sin(t * TAU * 2) * 0.1) * side)
			button.draw_polyline(path, ink, w, true)


## 拆分画面左右的副本时由地图裁切，接缝不加假竖边。
static func coverage(pos: Vector2i, camera: SeaChartCamera, size: Vector2) -> Array[Rect2]:
	var cell := pos / SeaChartRules.CELL
	var top := maxi(0, cell.y - 1)
	var rows := mini(SeaChartRules.ROWS, cell.y + 2) - top
	var first := Vector2(SeaChartView.display_column(cell.x - 1), top)
	var start := camera.to_screen(first / CELLS, size)
	var extent := Vector2(3, rows) * size * camera.zoom / CELLS
	var result: Array[Rect2] = []
	for copy: int in [-1, 0, 1]:
		var rect := Rect2(start + Vector2(copy * size.x * camera.zoom, 0), extent)
		if rect.intersects(Rect2(Vector2.ZERO, size)):
			result.append(rect)
	return result


func draw_coverage(unit: float) -> void:
	if not grid_on:
		return
	var layer := _view._overlay
	_view._draw_cursor(layer.size, unit)
	for rect: Rect2 in coverage(_view._spec.fleet_position, _view.camera, layer.size):
		layer.draw_rect(rect, Color(1.0, 0.74, 0.19, 0.13))
		layer.draw_rect(rect, ParchmentSkin.WALNUT, false, 3.5 * unit, true)
		layer.draw_rect(rect, Color("ffcf65"), false, 1.7 * unit, true)
		var arm := minf(16 * unit, rect.size.y * 0.24)
		for sign_xy: Vector2 in [Vector2.ONE, Vector2(-1, 1), Vector2(1, -1), -Vector2.ONE]:
			var at := rect.get_center() + sign_xy * (rect.size * 0.5 - Vector2.ONE * 3 * unit)
			var corner := PackedVector2Array(
				[at - Vector2.RIGHT * sign_xy.x * arm, at, at - Vector2.DOWN * sign_xy.y * arm]
			)
			layer.draw_polyline(corner, ParchmentSkin.COPPER, 3 * unit, true)


func headroom(k: float) -> float:
	if _view.is_detail():
		return 0.0
	var h := maxf(Touch.minimum() if UiScale.mobile_layout else 44.0, roundf(56.0 * k))
	return maxf(0, h / k - 40.0)


func reserve(safe: Rect2) -> Rect2:
	if _view.is_detail():
		return safe
	# 触屏工具保留 48 点热区，顶端与地图双线框之间另留纸边。
	var extra := maxf(0, Touch.minimum() - safe.size.y * 0.048)
	return safe.grow_individual(0, -extra, 0, 0)


func draw_cursor(rect: Rect2, unit: float) -> void:
	var a := rect.position
	var b := rect.end
	var c := Vector2(a.x, b.y)
	var d := Vector2(b.x, a.y)
	var points := PackedVector2Array([a, c, b, d, a])
	for i: int in 4:
		_view._overlay.draw_dashed_line(
			points[i], points[i + 1], ParchmentSkin.CINNABAR, unit, 4 * unit
		)
