## 仅在玩家旗舰根指令等待期间接管镜头和点船。没有作答通道，不改变规则视窗。
class_name BattleInspection
extends Node

var view: Hd2dBattleView
var hud: HdBattleHud
var _goal: Vector2
var _travelling := false
var _button := 0
var _touch := -1
var _origin: Vector2
var _previous: Vector2
var _dragged := false


func attach(owner_view: Hd2dBattleView) -> void:
	view = owner_view
	hud = view.hud
	view.add_child(self)
	hud.minimap.mount(view.wind_vane, view._terrain_classes)
	hud.minimap.navigated.connect(navigate)
	hud.minimap.folded.connect(_refit)
	hud.inspect_requested = toggle


func ships(visible: Array[BattleUnit]) -> Array[BattleUnit]:
	var combat: CombatService = view.session.ctx.services.combat
	if not view._draining:
		hud.minimap.contacts = combat.list_all_active_units()
	if not available():
		return visible
	var drawn: Array[BattleUnit] = []
	for contact: CombatService.ActiveUnit in hud.minimap.contacts:
		drawn.append(combat.get_battle_unit(contact.uid))
	return drawn


func available() -> bool:
	return (
		view._active
		and view._spec != null
		and view._spec.id == &"combat.command"
		and view._pick == null
		and not view._draining
		and not view._battle.spoils
		and view._battle.sides.any(_player_turn)
	)


func _player_turn(side: BattleSide) -> bool:
	return (
		side.is_player
		and not side.units.is_empty()
		and side.units[0].id() == view._selected_uid
		and side.units[0].ordinal == 0
	)


func _ready_for_input() -> bool:
	return (
		available()
		and hud.is_waiting()
		and not hud.paused
		and not hud.ship_card.open
		and view.board == Hd2dOverlayViewport.top_shown()
	)


func _refit() -> void:
	if not hud.inspecting:
		BattleFraming.apply(view)
	update_frame()


func _focus() -> Vector2:
	var point := view.board.stage.rig.focus
	return Vector2(point.x, point.z) / view.cell_size


func _move(point: Vector2) -> void:
	view.board.stage.focus_on(Vector3(point.x, 0, point.y) * view.cell_size)
	update_frame()


func _span() -> Rect2:
	var points := view.board.stage.rig.ground_hits(Hd2dCameraRig.CORNERS)
	var rect := Rect2()
	for p: Vector2 in points:
		rect = rect.expand(p / view.cell_size)
	return rect


## 取景中心留在合法战场内，边格给船帆、顶栏和角部控件留空，四角不得越过实际外延海面。
func _clamp(point: Vector2, span: Rect2) -> Vector2:
	var margin := Vector2(BattleTerrain.MARGIN) - Vector2.ONE * 0.5
	var field := HdBattleMinimap.FIELD
	var low := (-span.position - margin).max(Vector2.ZERO)
	var high := (field + margin - span.end).min(field)
	return point.clamp(low.min(field * 0.5), high.max(field * 0.5))


func update_frame() -> void:
	var span := _span()
	span.position += _focus()
	hud.minimap.footprint = span
	hud.minimap.queue_redraw()
	var bounds := Rect2(span.position * view.cell_size, span.size * view.cell_size)
	view.unit_layer.clip_area = bounds.grow(3 * view.cell_size) if available() else Rect2()
	if not available():
		return
	var targets: Array[Vector2] = []
	var area := view.board.get_global_rect()
	for contact: CombatService.ActiveUnit in hud.minimap.contacts:
		if contact.camp in [&"enemy", &"enemy_ally"]:
			var at := view.cell_screen_position(contact.position)
			if not area.has_point(at):
				targets.append(at)
	view.bearings.show_targets(
		area.get_center(), targets, area, hud.arrow_keepouts(), UiScale.factor / 1.5
	)


func toggle() -> void:
	if not _ready_for_input():
		return
	release()
	var start := _focus()
	hud.home.transition(not hud.inspecting)
	if hud.inspecting:
		_goal = _clamp(start, _span())
	else:
		BattleFraming.apply(view)
		_goal = _focus()
	_move(start)
	_travelling = true


func release() -> void:
	_button = 0
	_touch = -1
	_travelling = false


func finish() -> void:
	release()
	hud.home.transition(false)
	view.unit_layer.actor = -1
	view.unit_layer.clip_area = Rect2()


func navigate(cell: Vector2, tap: bool) -> void:
	if not _ready_for_input():
		return
	if tap:
		for contact: CombatService.ActiveUnit in hud.minimap.contacts:
			if (
				contact.uid == view._selected_uid
				and (Vector2(contact.position) + Vector2(0.5, 0.5)).distance_to(cell) <= 2
			):
				if hud.inspecting:
					toggle()
				return
	if not hud.inspecting:
		toggle()
	_goal = _clamp(cell, _span())
	_travelling = true


func _process(delta: float) -> void:
	if not is_instance_valid(hud) or not (hud.inspecting or _travelling):
		return
	if not _ready_for_input():
		return
	var current := _focus()
	if hud.inspecting:
		var axis := Input.get_vector(&"app_left", &"app_right", &"app_up", &"app_down")
		axis.x += (
			float(Input.is_physical_key_pressed(KEY_D))
			- float(Input.is_physical_key_pressed(KEY_A))
		)
		axis.y += (
			float(Input.is_physical_key_pressed(KEY_S))
			- float(Input.is_physical_key_pressed(KEY_W))
		)
		if not axis.is_zero_approx():
			_travelling = false
			_move(_clamp(current + axis.limit_length() * delta * 14.0, _span()))
			return
	if _travelling:
		var next := current.lerp(_goal, 1.0 - exp(-16.0 * delta))
		if next.distance_to(_goal) < 0.015:
			next = _goal
			_travelling = false
		_move(next)


## 首次按下由 GUI 放行，后续即使划到浮层也接住松手。原生触点与模拟鼠标只取一份。
func pointer(event: InputEvent) -> void:
	if not _ready_for_input() or _button != 0:
		return
	var click := event as InputEventMouseButton
	var touch := event as InputEventScreenTouch
	if (
		click != null
		and click.pressed
		and click.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]
	):
		_button = click.button_index
		_origin = click.position
	elif touch != null and touch.pressed:
		_touch = touch.index
		_button = MOUSE_BUTTON_LEFT
		_origin = touch.position
	else:
		return
	_previous = _origin
	_dragged = false


func _input(event: InputEvent) -> void:
	if _button == 0:
		return
	if not _ready_for_input():
		release()
		return
	var click := event as InputEventMouseButton
	var touch := event as InputEventScreenTouch
	var drag := event as InputEventScreenDrag
	var motion := event as InputEventMouseMotion
	if _touch >= 0:
		if drag != null and drag.index == _touch:
			_drag(drag.position)
		elif touch != null and touch.index == _touch and not touch.pressed:
			_up(touch.position, touch.canceled)
		else:
			return
	elif motion != null:
		_drag(motion.position)
	elif click != null and click.button_index == _button and not click.pressed:
		_up(click.position, click.canceled)
	else:
		return
	get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		release()


func _drag(point: Vector2) -> void:
	if not _dragged and point.distance_to(_origin) <= 6 * UiScale.device_factor:
		return
	_dragged = true
	if hud.inspecting:
		_travelling = false
		var span := _span()
		_move(_clamp(_focus() + (_previous - point) / view.board.size * span.size, span))
	_previous = point


func _up(point: Vector2, canceled: bool) -> void:
	var tap := (
		not canceled
		and not _dragged
		and _button == MOUSE_BUTTON_LEFT
		and point.distance_to(_origin) <= 6 * UiScale.device_factor
	)
	_button = 0
	_touch = -1
	if not tap:
		return
	var unit := _ship_at(point)
	if unit == null:
		if not hud.inspecting:
			toggle()
	elif unit.id() == view._selected_uid:
		if hud.inspecting:
			toggle()
	else:
		_detail(unit)


func _ship_at(point: Vector2) -> BattleUnit:
	var cell := view.pick_cell(point)
	var combat: CombatService = view.session.ctx.services.combat
	var best: BattleUnit
	var distance := INF
	for contact: CombatService.ActiveUnit in hud.minimap.contacts:
		if contact.position == cell:
			return combat.get_battle_unit(contact.uid)
		var box := Hd2dBattleRetreat.ship_box(view, contact.uid)
		var d := box.get_center().distance_squared_to(point)
		if box.has_point(point) and d < distance:
			best = combat.get_battle_unit(contact.uid)
			distance = d
	return best


func _detail(unit: BattleUnit) -> void:
	var ctx := view.session.ctx
	var side := view._battle.sides[unit.side]
	var info := InformationPanelRules.enemy_ship(ctx.state, ctx.data, unit, side.admiral_id)
	var spec: InfoPanelSpec = ctx.services.fleet.build_information_panel(
		&"combat.information.enemy_ship_panel", info
	)
	if spec == null:
		return
	var data := Hd2dBattleShipDetail.card_data(view, spec, unit)
	if view._is_ally(unit):
		data.tag_kind = &"paper"
		data.title = hud.label(TextRef.ui("battle.hud.action.information"))
		data.side = hud.label(
			TextRef.ui("combat.loot.fleet" if side.is_player else "battle.side.ally")
		)
	if not UiScale.mobile_layout:
		hud.hint_strip.show_prompt("battle.ship_card.strip")
	hud.ship_card.show_card(view.cell_screen_position(unit.position), data)
	await hud.ship_card.closed
	hud.hint_strip.show_prompt("")
	if not hud.inspecting:
		hud._focus_first()
