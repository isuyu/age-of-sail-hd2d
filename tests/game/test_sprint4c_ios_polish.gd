# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 无鼠标后端不轮询视口，手机铜锚只收掉常态、禁用态的透明边。
extends HdReleaseTest

var _mouse: bool
var _mobile: bool
var _form: int


func before_each() -> void:
	_mouse = HoverPointer.has_mouse
	_mobile = UiScale.mobile_layout
	_form = UiScale.form_override
	await super.before_each()


func after_each() -> void:
	HoverPointer.has_mouse = _mouse
	UiScale.mobile_layout = _mobile
	UiScale.form_override = _form
	await super.after_each()


func test_no_mouse_skips_viewport_and_preserves_event_anchor() -> void:
	assert_eq(HoverPointer.has_mouse, DisplayServer.has_feature(DisplayServer.FEATURE_MOUSE))
	HoverPointer.has_mouse = false
	# 空视口可以暴露提前求值的 get_mouse_position 调用。
	assert_false(HoverPointer.position(null).is_finite())
	var controller := FrameScrollController.new()
	add_child_autofree(controller)
	controller.hold_hover()
	assert_eq(controller._hover_anchor, Vector2.ZERO)
	controller._last_mouse = Vector2(125, 84)
	controller.hold_hover()
	assert_eq(controller._hover_anchor, controller._last_mouse)


func test_no_mouse_preserves_focused_destination_over_top_left_row() -> void:
	HoverPointer.has_mouse = false
	var ui := GameUi.new()
	add_child_autofree(ui)
	ui.active = true
	ui.menu_id = &"voyage.auto_port"
	for index: int in 2:
		var row := Button.new()
		row.position = Vector2(0, index * 60)
		row.size = Vector2(160, 60)
		row.set_meta(&"option", MenuOption.make(index, TextRef.ui("common.back")))
		ui._root.add_child(row)
		ui._buttons.append(row)
	ui._buttons[1].grab_focus()
	assert_eq(SeaQuickLink.listed_port(ui), 1)


func test_no_mouse_keeps_street_guidance_and_skips_picking() -> void:
	HoverPointer.has_mouse = false
	var view := Hd2dCityView.new()
	add_child_autofree(view)
	view.walk = CityWalkState.new()
	view.walk.map = CityMapDef.new()
	var guide: Hd2dCityWayfinding = view.wayfinding
	var previous := Vector2(23, 31)
	guide._last_mouse = previous
	guide.update(HoverPointer.position(get_viewport()), true, true)
	assert_eq(guide._last_mouse, previous)
	assert_true(guide._layer.visible)
	guide.leave_street()
	guide.update(HoverPointer.position(get_viewport()), true, false)
	assert_false(guide._layer.visible)


func test_no_mouse_clears_sea_hover_once_and_keeps_destination() -> void:
	HoverPointer.has_mouse = false
	var view := Hd2dSeaView.new()
	add_child_autofree(view)
	var labels: Hd2dSeaPortLabels = view.port_labels
	labels.hovered_port_id = 3
	assert_true(labels.sync_hover(view))
	assert_eq(labels.hovered_port_id, -1)
	assert_false(labels.sync_hover(view))
	var guide := Hd2dSeaWayfinding.of(view)
	guide.listed_port = 5
	guide._hovered_port = 3
	guide.sync_now()
	assert_eq(guide._hovered_port, -1)
	assert_eq(guide.listed_port, 5)


func test_anchor_trims_only_phone_transparent_border_without_moving_hit_rect() -> void:
	var art := ArtResolver.new()
	var target := Button.new()
	add_child_autofree(target)
	var safe := Rect2(141, 0, 2250, 1110)
	var k := 1110.0 / 1080.0
	UiScale.configure(3.0, 100, safe.size)
	for form: int in [UiScale.Form.COMPACT, UiScale.Form.TABLET, UiScale.Form.DESKTOP]:
		UiScale.mobile_layout = form != UiScale.Form.DESKTOP
		UiScale.form_override = form
		var boxes := CityMenu.anchor_art(target, art)
		for state: String in ["normal", "disabled", "hover", "pressed", "open"]:
			var box := boxes[state] as StyleBoxTexture
			var region := Rect2()
			if form == UiScale.Form.COMPACT and state in ["normal", "disabled"]:
				# 贴图已按界面倍率缩放，按原图比例校验两轴的留边与可见尺寸。
				var tex_size: Vector2 = box.texture.get_size()
				region = Rect2(tex_size * (8.0 / 256.0), tex_size * (240.0 / 256.0))
			assert_eq(box.region_rect, region, state)
		if UiScale.mobile_layout:
			CityMenu.place_anchor(target, safe, k)
			assert_eq(target.get_rect(), Rect2(2230, 949, 144, 144))
			CityMenu.anchor_state(target, boxes, true)
			CityMenu.anchor_state(target, boxes, false)
			assert_eq(target.get_theme_stylebox(&"normal"), boxes["normal"])
