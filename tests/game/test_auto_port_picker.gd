# 需求：REQ-M05-NAV   验收：ACC-M05-NAV、ACC-X-DEVICE
# UX-01：从实际会话进入委任，核对两级名单与规则层作答。
extends UiWalkTest


func _open(count: int) -> Array[int]:
	var ctx := session.ctx
	ctx.state.world.current_port_id = -1
	session.phase = GameFlow.Phase.SEA
	var mate := ctx.state.person(ctx.state.player.hero_id)
	ctx.state.party.person_ids[0] = mate.id
	mate.post = Person.Post.FIRST_MATE
	mate.skills = ["survey"]
	var expected: Array[int] = []
	for location: PortLocation in ctx.state.port_locations:
		# 隔一个收一个再补足，覆盖末尾的补给港。
		location.known = location.id % 2 == 0 and expected.size() < count
		if location.known:
			expected.append(location.id)
	for location: PortLocation in ctx.state.port_locations:
		if not location.known and expected.size() < count:
			expected.append(location.id)
			location.known = true
	expected.sort()
	var missing := PortLocation.new()
	missing.id = 999999
	missing.known = true
	ctx.state.port_locations.append(missing)
	main.switch_stage(session.phase)
	await wait_process_frames(8)
	AutoPilotFlow.auto_port(ctx, ctx.services.voyage)
	await wait_process_frames(6)
	assert_eq(main.ui.menu_id, &"voyage.auto_port")
	return expected


func _ids() -> Array[int]:
	var ids: Array[int] = []
	for row: Button in main.ui._buttons:
		var option: MenuOption = row.get_meta(&"option")
		ids.append(option.value)
	return ids


func _click(target: Control) -> void:
	assert_true(await RealInput.click_control(get_tree(), target))
	await wait_process_frames(3)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await wait_process_frames(2)


func test_empty_has_no_destinations() -> void:
	if not ready_to_walk():
		return
	await _open(0)
	assert_true(main.ui._buttons.is_empty())
	await _click(A3Screens.of(main.ui).info_card.leaf.top().close_button)
	assert_false(main.ui.active)


func test_seven_ports_open_directly() -> void:
	if not ready_to_walk():
		return
	var expected := await _open(7)
	assert_eq(_ids(), expected)
	await _key(KEY_ESCAPE)
	assert_false(main.ui.active)


func test_every_known_port_once_and_return_restores_region() -> void:
	if not ready_to_walk():
		return
	# 扩展交易区没有现成区名，仍须能选中。
	session.ctx.state.port(0).trade_region_id = 200
	var expected := await _open(100)
	var leaf := A3Screens.of(main.ui).info_card.leaf
	var regions := main.ui._buttons.duplicate()
	var collected: Array[int] = []
	var labels: Array[String] = []
	assert_eq(SeaQuickLink.listed_port(main.ui), -1)
	for i: int in regions.size():
		var row: Button = regions[i]
		var name := row.accessibility_name.get_slice(" ", 0)
		assert_false(labels.has(name))
		labels.append(name)
		row.grab_focus()
		leaf.top().scroll.ensure_control_visible(row)
		await wait_process_frames(2)
		var scroll := leaf.top().scroll.scroll_vertical
		await _click(row)
		assert_eq(leaf.depth(), 2)
		var ids := _ids()
		assert_eq(ids.size(), row.accessibility_name.get_slice(" ", 1).to_int())
		assert_false(ids.is_empty())
		if i == 0:
			assert_eq(ids, expected)
		else:
			for id: int in ids:
				assert_true(expected.has(id))
				var note := AutoPilotFlow.region_name(session.ctx.state, id)
				if note != null:
					assert_eq(name, main.ui.label(note))
				elif NationDomain.port(session.ctx.state, id) == null:
					assert_eq(name, main.ui.label(TextRef.ui("port_info.supply")))
				else:
					assert_eq(name, main.ui.label(TextRef.of(&"dos-zh:MAIN.EXE:byte:0003D4CF")))
			collected.append_array(ids)
		await _key(KEY_ESCAPE)
		assert_eq(leaf.depth(), 1)
		assert_true(row.has_focus())
		assert_eq(leaf.top().scroll.scroll_vertical, scroll)
	collected.sort()
	assert_eq(collected, expected)
	await _key(KEY_ESCAPE)
	assert_false(main.ui.active)


func test_choose_from_region_commits_original_port() -> void:
	if not ready_to_walk():
		return
	var ctx := session.ctx
	var fleet := ctx.state.player_fleet()
	var port := data.port(0)
	fleet.world_x = port.world_x
	fleet.world_y = port.world_y
	fleet.target_x = -1
	fleet.target_y = -1
	var tick := ctx.state.calendar.tick
	await _open(100)
	await _key(KEY_RIGHT)
	await _key(KEY_ENTER)
	assert_eq(_ids()[0], port.id)
	assert_eq(fleet.target_x, -1)
	await _click(main.ui._buttons[0])
	assert_false(main.ui.active)
	assert_true(ctx.state.voyage.auto_navigation)
	assert_eq(Vector2i(fleet.target_x, fleet.target_y), Vector2i(port.world_x, port.world_y))
	assert_eq(ctx.state.calendar.tick, tick)
