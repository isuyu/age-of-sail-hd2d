# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 港内铜锚与齿轮右缘对齐，出海后入口不跳位。手机港内和移动海上均展开两列三行。
extends HdReleaseTest

var _mobile: bool
var _form: int
var _touch: Callable
var _source: Callable
var _art: ArtResolver
var _hud: GameHud
var _ui: GameUi
var _gear: PreferenceGear
var _tag: String


func before_each() -> void:
	_mobile = UiScale.mobile_layout
	_form = UiScale.form_override
	_touch = UiScale.touch_probe
	_source = DisplayLayout._safe_area_source
	_art = HdMenuLayout.art
	await super.before_each()
	UiScale.form_override = -1
	UiScale.touch_probe = func() -> bool: return UiScale.mobile_layout


func after_each() -> void:
	UiScale.mobile_layout = _mobile
	UiScale.form_override = _form
	UiScale.touch_probe = _touch
	DisplayLayout.set_safe_area_source(_source)
	HdMenuLayout.art = _art
	await super.after_each()


func _setup(mobile: bool) -> void:
	UiScale.mobile_layout = mobile
	var art := ArtResolver.new()
	_ui = GameUi.new()
	add_child_autofree(_ui)
	_hud = GameHud.new()
	add_child_autofree(_hud)
	_hud.set_skin(Theme.new(), art)
	_hud.set_labels(["情报", "人事", "舰队", "指令", "随身物", "系统"], true, "菜单")
	var button := Button.new()
	button.theme = Theme.new()
	UiSkin.apply(button.theme, art)
	button.theme_type_variation = &"HdFramedButton"
	_ui._root.add_child(button)
	_gear = PreferenceGear.new(button, art, _ui._root)
	_gear.apply(true, "显示偏好")


func test_mobile_anchor_and_commands() -> void:
	_setup(true)
	await _device(Vector2i(2532, 1170), Rect2i(141, 0, 2250, 1110), 3.0, 1110)
	# 系统只报告了左缺口，手势条由 control_safe_rect 补 32dp。
	await _device(Vector2i(3088, 1440), Rect2i(100, 0, 2988, 1440), 3.75, 1320)
	await _device(Vector2i(3040, 1904), Rect2i(0, 0, 3040, 1904), 2.75, 1904)
	await _device(Vector2i(2048, 1536), Rect2i(0, 0, 2048, 1536), 2.0, 1536)
	await _device(Vector2i(2048, 1536), Rect2i(0, 0, 2048, 1496), 2.0, 1496)
	await _device(Vector2i(1280, 720), Rect2i(0, 0, 1280, 648), 2.25, 648)
	await _device(Vector2i(1280, 720), Rect2i(0, 0, 1280, 720), 2.25, 648)


func _device(pixels: Vector2i, area: Rect2i, density: float, bottom: int) -> void:
	DisplayLayout.set_safe_area_source(func() -> Array: return [area, pixels, true])
	await use_size(pixels)
	for percent: int in [80, 100, 125, 150]:
		_tag = str(pixels, " @", percent, "%")
		UiScale.configure(density, percent, Vector2(pixels))
		var safe := DisplayLayout.control_safe_rect(Vector2(pixels))
		assert_eq(safe.end.y, float(bottom), _tag)
		var k := UiScale.factor / 1.5
		_hud.set_phase(GameFlow.Phase.PORT)
		_gear.layout(safe, null, _hud, null)
		var anchor := _hud.city_menu.button.get_global_rect()
		var plate := _gear.button.get_global_rect()
		var box := _gear.button.get_theme_stylebox(&"normal") as StyleBoxTexture
		assert_not_null(box, _tag)
		var right := plate.end.x + (box.get_expand_margin(SIDE_RIGHT) if box != null else 0.0)
		assert_almost_eq(anchor.end.x, right, 2.0, _tag)
		assert_almost_eq(
			safe.end.y - anchor.end.y, ceilf(GameHud.TOP_BAR.position.y * k), 1.0, _tag
		)
		assert_true(safe.encloses(anchor), _tag)
		assert_gte(minf(anchor.size.x, anchor.size.y), ceilf(48 * density), _tag)
		_hud.set_menu_open(true)
		if _hud.city_menu._unfold != null and _hud.city_menu._unfold.is_valid():
			_hud.city_menu._unfold.custom_step(0.5)
		var panel := _hud.command_panel.get_global_rect()
		assert_true(safe.encloses(panel), _tag)
		assert_gte(panel.position.y, plate.end.y + 1, _tag)
		assert_lte(panel.end.y, anchor.position.y, _tag)
		if UiScale.is_compact():
			_grid(safe, k, anchor, panel)
		_hud.set_phase(GameFlow.Phase.SEA)
		_hud.set_sea_open(true)
		assert_eq(_hud.sea_menu.button.get_global_rect(), anchor, _tag)
		_grid(safe, k, anchor, Rect2())
	_hud.set_phase(-1)


func _grid(safe: Rect2, k: float, anchor: Rect2, panel: Rect2) -> void:
	var cells: Array[Button] = _hud.command_buttons.slice(0, _hud.action_count())
	if _hud.is_sea():
		cells.append(_hud.anchor_button)
	assert_eq(cells.size(), 6, _tag)
	var used: Array[Rect2] = []
	for index: int in cells.size():
		var rect := cells[index].get_global_rect()
		assert_true(cells[index].is_visible_in_tree(), _tag)
		assert_true(safe.encloses(rect), _tag)
		assert_gte(rect.position.y, CityMenu._below_gear(safe, k), _tag)
		assert_lte(rect.end.y, anchor.position.y, _tag)
		assert_gte(minf(rect.size.x, rect.size.y), ceilf(48 * UiScale.device_factor), _tag)
		if _hud.is_sea():
			assert_eq(rect, _hud.sea_menu.row_rect(index, safe, k), _tag)
			assert_false(rect.intersects(_hud.fleet_bar.get_global_rect()), _tag)
		else:
			assert_true(panel.encloses(rect), _tag)
		if index % 2 == 1:
			assert_eq(rect.position.y, used[index - 1].position.y, _tag)
			assert_gte(rect.position.x, used[index - 1].end.x, _tag)
		if index >= 2:
			assert_eq(rect.position.x, used[index - 2].position.x, _tag)
			assert_gte(rect.position.y, used[index - 2].end.y, _tag)
		for other: Rect2 in used:
			assert_false(rect.intersects(other), _tag)
		used.append(rect)
	if _hud.is_sea():
		# 取三行的根层子页，直接走实际摆放逻辑，覆盖手势区、舰队栏及右侧六格。
		_ui.menu_id = &"sea.fleet"
		_ui._panel.size = Vector2(maxf(336 * k, UiScale.target() * 3.4), CityMenu.grid_height(k))
		SeaSubPanel.place(_ui, safe, k)
		var sub := _ui._panel.get_global_rect()
		assert_true(safe.encloses(sub), _tag)
		assert_false(sub.intersects(_hud.fleet_bar.get_global_rect()), _tag)
		assert_false(sub.intersects(anchor), _tag)
		assert_lte(sub.end.x, used[0].position.x, _tag)


func test_short_safe_area_uses_bottom_margin_before_touch_height() -> void:
	# 150% 加上底部 100px 避让后，完整的菜单和齿轮只给底边剩下 6px。
	var pixels := Vector2i(1280, 720)
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [Rect2i(0, 0, 1280, 620), pixels, true]
	)
	await use_size(pixels)
	UiScale.configure(2.25, 150, Vector2(pixels))
	_setup(true)
	_hud.set_phase(GameFlow.Phase.PORT)
	_hud.set_menu_open(true)
	var safe := DisplayLayout.control_safe_rect(Vector2(pixels))
	var k := UiScale.factor / 1.5
	var anchor := _hud.city_menu.button.get_rect()
	assert_eq(safe.end.y - anchor.end.y, 6.0)
	assert_gte(anchor.size.y, ceilf(48 * UiScale.device_factor))
	assert_gte(_hud.command_panel.position.y, CityMenu._below_gear(safe, k))
	assert_gte(
		_hud.city_menu.column_bottom(k),
		_hud.command_panel.position.y + _hud.command_panel.size.y - 0.01
	)


func test_desktop_keeps_port_anchor_and_sea_text_button() -> void:
	DisplayLayout.reset_safe_area_source()
	await use_size(Vector2i(1920, 1080))
	_setup(false)
	_hud.set_phase(GameFlow.Phase.PORT)
	assert_eq(_hud.city_menu.button.get_rect(), Rect2(1784, 944, 112, 112))
	_hud.set_phase(GameFlow.Phase.SEA)
	assert_eq(_hud.sea_menu.button.get_rect(), Rect2(16, 100, 200, 56))
	assert_true(_hud.sea_menu.arrow.visible)
