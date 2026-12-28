# 需求：REQ-M13-PRESENT   验收：无（A2 海上对账第二批：定稿帧 01 舰队栏、帧 03 “点击驶往”纸签）
extends GutTest


func test_values_keep_clear_of_readings_even_with_four_digits() -> void:
	for pair: Vector2i in [Vector2i(20, 20), Vector2i(150, 150), Vector2i(1200, 1200)]:
		var bar: HdFleetBar = _bar(Vector2i(80, 80), pair)
		await wait_process_frames(3)
		var gap: float = 1.0e6
		for each: HdProgressBar in bar.bars:
			gap = minf(gap, _left(bar.wind_label) - each.value_label.get_global_rect().end.x)
		assert_gte(gap, 1.0, "%s 离微读数" % pair)
		assert_lte(bar.size.x, HdFleetBar.WIDTH * bar._unit + 0.5, "%s 没把栏撑宽" % pair)
		assert_almost_eq(
			bar.bars[0]._bar.get_global_rect().end.x,
			bar.bars[1]._bar.get_global_rect().end.x,
			0.5,
			"两条右端对齐"
		)


func test_chart_icon_stays_centered_in_both_layouts() -> void:
	var bar: HdFleetBar = _bar(Vector2i(80, 80), Vector2i(60, 80))
	bar.set_art(ArtResolver.new())
	bar.set_chart_caption("海图")
	for k: float in [1.0, 2.0 / 3.0]:
		bar.fit(k)
		for collapsed: bool in [true, false]:
			bar.set_collapsed(collapsed)
			assert_eq(bar.chart_button.text, "")
			assert_eq(bar.chart_button.tooltip_text, "海图")
			assert_not_null(bar.chart_button.icon)
			assert_eq(bar.chart_button.icon_alignment, HORIZONTAL_ALIGNMENT_CENTER)
			assert_eq(bar.chart_button.size.x, bar.chart_button.size.y)
			assert_lt(bar.toggle_button.get_rect().end.x, bar.chart_button.position.x)


func test_tip_spot_flips_at_screen_edge() -> void:
	var safe: Rect2 = Rect2(0, 0, 1920, 1080)
	var tip: Vector2 = Vector2(250, 50)
	var right: Vector2 = SeaQuickLink.tip_spot(Rect2(900, 300, 130, 80), tip, safe, 18)
	assert_eq(right, Vector2(1048, 315), "名牌右侧、上下居中")
	var left: Vector2 = SeaQuickLink.tip_spot(Rect2(1700, 300, 130, 80), tip, safe, 18)
	assert_eq(left, Vector2(1432, 315), "右侧放不下换左侧")


func test_tip_hidden_without_wayfinding_or_hover() -> void:
	var link: SeaQuickLink = autofree(SeaQuickLink.new())
	for part: Node in [link.ring, link.dock, link._board]:
		autofree(part)
	assert_eq(link.tip_port(), -1, "指引层没挂")
	link._place_tip()
	assert_null(link._tip)


func _left(control: Control) -> float:
	return control.get_global_rect().position.x


func _bar(durability: Vector2i, crew: Vector2i) -> HdFleetBar:
	HdFleetBar.reset_collapsed()
	var bar: HdFleetBar = HdFleetBar.new()
	add_child_autofree(bar)
	bar.fit(1.0)
	bar.size = bar.design_size()
	bar.show_ship(null, "圣克鲁斯号", [durability, crew], ["耐久", "水手"])
	return bar
