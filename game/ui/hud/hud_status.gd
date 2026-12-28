# 验收：无（A2 共用件拆分：原 GameUiCoordinator._update_hud 与 _update_fleet_bar 原样移出，协调器文件行数上限）
# HD 顶栏字段：港内为港名、日期与资金；海上换资源条与舰队栏天气行（方案乙，口径见 SeaGauges），
# 目标条按 OpeningGoal 取、之后接剧情下一站与当前委托（TaskGoal）；舰队栏取旗舰及其船长。只读状态，不改规则。
class_name HudStatus
extends RefCounted

## VoyageControl.anomaly：1 为暴风雨（WorldService.SEA_WEATHER）。
const STORM: int = 1

## 刷新次数（RC-444 用例核“一帧最多刷一次”）。
static var updates: int = 0


## 顶栏字段：港内为港名，海上不写地名；右侧日期（原版设施状态栏同一文本）与资金。
## flash：剧情下一站闪现的会话记录（StoryFlash）；为空时剧情行常驻（夹具、测试沿用旧行为）。
## RC-443：逐帧日志记 hud_update（每 tick 的 HUD 刷新）。
static func update(
	hud: GameHud, session: GameSession, ui: GameUi, resolver: ArtResolver, flash: StoryFlash = null
) -> void:
	var started: int = FrameLog.begin()
	updates += 1
	_update(hud, session, ui, resolver, flash)
	FrameLog.lap(&"hud_update", started)


static func _update(
	hud: GameHud, session: GameSession, ui: GameUi, resolver: ArtResolver, flash: StoryFlash
) -> void:
	if hud == null or session == null or session.ctx == null:
		return
	LoadingPulse.beat()
	var state: GameState = session.ctx.state
	var ctx: FlowContext = session.ctx
	var cal: Calendar = state.calendar
	var date: GameDate = GameDate.for_display(cal)
	var fields: Array[String] = [
		ui.label(
			TextRef.ui(
				"facility.status.date", [date.year, date.month, date.day, date.hour, date.minute]
			)
		)
	]
	var fleet: Fleet = state.player_fleet()
	hud.fleet_bar.begin_update()
	hud.fleet_bar.set_coordinates(_coordinates(ctx, fleet, ui.label))
	if state.world.current_port_id < 0 and fleet != null:
		var health := CrewRules.fleet_health(state)
		hud.fleet_bar.set_health(
			(
				ui.label(TextRef.ui("menu.sea.fleet"))
				+ ui.label(TextRef.ui("sea.gauge.health", [health]))
				+ "%"
			),
			health
		)
		_fleet_bar(hud, ui, resolver, state, fleet)
		hud.fleet_bar.set_chart_caption(ui.label(TextRef.ui("hud.chart")))
		hud.fleet_bar.chart_button.disabled = state.world.total_charted == 0
		var tags: Array = status_tags(session.ctx, fleet, ui.label)
		hud.fleet_bar.set_tags(tags)
		hud.voyage = state.voyage
		# 方案乙（用户 2026-11-02）：海上资源条与舰队栏天气行，口径见 SeaGauges。
		var speed: int = session.ctx.services.voyage.get_actual_speed()
		hud.fleet_bar.set_readings(state.voyage, fleet.heading, speed, ui.label)
		var date_text := fields[0]
		if UiScale.is_compact():
			date_text = (
				"%d/%d/%d %02d:%02d" % [date.year, date.month, date.day, date.hour, date.minute]
			)
		var gauges := SeaGauges.bar(state, date_text, ui.label)
		var weather: String = SeaGauges.weather(state.voyage, speed, ui.label, fleet.heading)
		var notice: String = ""
		if state.voyage.anomaly == STORM:
			notice = ui.label(TextRef.ui("hud.status.storm"))
		elif (
			state.voyage.auto_navigation
			and not state.voyage.anchored
			and state.voyage.landing_kind == 0
		):
			notice = ui.label(TextRef.ui("hud.status.delegated"))
		hud.set_sea_status(gauges.fields, weather, gauges.alerts, gauges.icons, notice)
	hud.fleet_bar.end_update()
	# 进港切场时场景可能先于状态就位，此时仍须提供港内栏。
	if state.world.current_port_id < 0 and hud.is_sea():
		return
	var scene: String = ""
	var emblem: String = "status.port"
	var owners: Array[String] = []
	for port: PortLocation in state.port_locations:
		if port.id == state.world.current_port_id:
			emblem = PortInfoCard.emblem(port.nation_id)
			var owner := PortInfoCard.ownership(ctx, port.id)
			owners.append(ui.label(owner))
			if owner.id in [&"ui:port_info.ally", &"ui:port_info.capital"]:
				var nation: TextRef = owner.args[0]
				var country := ui.label(nation)
				if (
					owner.id == &"ui:port_info.ally"
					and port.nation_id == NationDomain.hero_nation(state)
				):
					owners[0] = country + "（" + ui.label(TextRef.ui("port_info.home")) + "）"
				owners.append(country)
			scene = port.custom_name
			if scene.is_empty():
				scene = ui.label(TextRef.of(StringName(port.name_text_id)))
	# A2 城市对账②：开局目标之后接当前委托的下一站（TaskGoal）。
	# RC-399（用户 11-26 定 B）：剧情下一站只在变了时闪现约 4 秒；收起后回落成没有剧情行的样子
	# （有委托写委托，没有就整条隐藏）。港图目标牌与城里红印照常按剧情优先高亮（strip_targets）。
	var key: String = TaskGoal.story_key(ctx)
	var story: bool = (
		flash == null
		or flash.show_story(state, key, Time.get_ticks_msec(), StoryGoal.is_pinned(state))
	)
	var on_map: bool = not (
		TaskGoal.strip_targets(ctx).is_empty() if story else TaskGoal.targets(ctx).is_empty()
	)
	# RC-399：第一行是剧情下一站时，身上的委托写在第二行。收起剧情行不当作“目标完成”，不划线。
	# RC-441：同一个状态实例上新开一局（标题模板态改主角）也算换局，所以 owner 带上会话的开局次数。
	var owner: int = hash([state.get_instance_id(), session.games_started])
	hud.set_goal(
		ui.label,
		TaskGoal.strip_text(ctx, story),
		on_map,
		TaskGoal.is_task(ctx, story),
		TaskGoal.strip_second(ctx, story),
		not story and not key.is_empty(),
		owner
	)
	# RC-006：顶栏的持有金钱拆成金块与金币（DisplayFormat.purse）。
	fields.append(ui.label(DisplayFormat.purse(state.player.money)))
	# §4.2 图标：港名前国旗（中立、补给港沿用锚徽），日期、资金。海上顶栏换成资源条（set_sea_status）。
	var icon_keys: Array[String] = [emblem, "status.date", "status.gold"]
	hud.set_status(scene, fields, {}, icon_keys, owners)


## 与一次性测量对白共用方向和单位，实时模式也不跳过仪器精度。
static func _coordinates(ctx: FlowContext, fleet: Fleet, label: Callable) -> String:
	if ctx.survey == null or ctx.state.world.current_port_id >= 0 or fleet == null:
		return ""
	var reading := ctx.survey.reading(fleet)
	var parts: Array[String] = []
	for axis: String in ["latitude", "longitude"]:
		var key: String = ItemUseFlow.MEASURE_MESSAGES[reading[axis + "_message"]]
		parts.append(label.call(TextRef.of(StringName(key), [reading[axis]])))
	return " · ".join(parts)


## 舰队栏：船名、头像取旗舰及其船长（FLEET-10）；多船加“等 N 艘”，两条为全舰队合计（10-22）。
static func _fleet_bar(
	hud: GameHud, ui: GameUi, resolver: ArtResolver, state: GameState, fleet: Fleet
) -> void:
	var totals: Array[Vector2i] = HdFleetBar.totals(state, fleet)
	var ship: Ship = state.ship(totals[0].y)
	if totals[0].x == 0 or ship == null:
		return
	var title: String = ship.custom_name
	if title.is_empty() and not ship.name_text_id.is_empty():
		title = ui.label(TextRef.of(StringName(ship.name_text_id)))
	if totals[0].x > 1:
		title = ui.label(TextRef.ui("fleet.bar.more", [title, totals[0].x]))
	else:
		title += " · " + ui.label(TextRef.ui("ending.stats.value.ships", [totals[0].x]))
	var captions: Array[String] = [ui.label(TextRef.ui("fleet.bar.durability"))]
	captions.append(ui.label(TextRef.ui("fleet.bar.crew")))
	var face: Texture2D = hud.fleet_bar.face_for(resolver, state, totals[0].y)
	hud.show_fleet(face, title, [totals[1], totals[2]], captions)


## 舰队栏详情内的状态纸签（A2 海上分镜帧 2、7、20）：[[文字, 是否警示], ...]。只读状态。
## 登陆待机时不写“停船”（待机本来就停着）；委任只在目标是一个港口时写港名（点海面设的目的地不算）。
## 暴风雨时最左挂红字“暴风雨”签带风标（定稿帧 22、N13），天气结束就收。
static func status_tags(ctx: FlowContext, fleet: Fleet, label: Callable) -> Array:
	var voyage: VoyageControl = ctx.state.voyage
	var result: Array = []
	if voyage.anomaly == STORM:
		result.append(
			[label.call(TextRef.ui("hud.status.storm")), true, &"paper_alert", "status.wind"]
		)
	if voyage.landing_kind != 0:
		result.append([label.call(TextRef.ui("hud.status.landed")), false])
	elif voyage.anchored:
		result.append([label.call(TextRef.ui("sea.gauge.stopped")), false])
	elif voyage.auto_navigation:
		var port: String = _target_port(ctx, fleet, label)
		if not port.is_empty():
			result.append([label.call(TextRef.ui("hud.status.auto", [port])), false])
	return result


## 自动航行目标格上的已知港口名；不是港口返回空串。
static func _target_port(ctx: FlowContext, fleet: Fleet, label: Callable) -> String:
	var target := Vector2i(fleet.target_x, fleet.target_y)
	for id: int in Hd2dSeaPortLabels.ports_at(ctx.data, target):
		var location := Hd2dSeaPortLabels.location_of(ctx.state.port_locations, id)
		if location == null or not location.known:
			continue
		if not location.custom_name.is_empty():
			return location.custom_name
		var name: String = label.call(TextRef.of(StringName(location.name_text_id)))
		return name
	return ""


static func _sea_icon(hud: GameHud, index: int) -> String:
	var keys: Array[String] = GameHud.SEA_ICONS if hud._sea_icons.is_empty() else hud._sea_icons
	return keys[index] if index < keys.size() else ""


## 顶栏末位仅一签，暴风优先。缩窄时将完整溢出项放进详情，末位保留告警图标和数量。
static func layout_resources(hud: GameHud, room: float) -> void:
	var top: HdTopBar = hud.top_bar
	top.begin_update()
	var fields: Array[String] = hud._sea_fields
	var shown: Array[String] = fields.duplicate()
	var moved: Array[String] = []
	var smallest: int = top.minimum_font()
	var alerts: Array[int] = []
	for attempt: int in 3:
		var count: int = shown.size()
		var icons: Array[String] = []
		for index: int in count:
			icons.append(_sea_icon(hud, index))
		alerts.clear()
		var hidden: int = 0
		var icon: String = "status.wind"
		for index: int in hud._sea_alerts:
			if index < count:
				alerts.append(index)
			else:
				hidden += 1
				if not _sea_icon(hud, index).is_empty():
					icon = _sea_icon(hud, index)
		# 告警先合并为计数，仍有余量便让海上天数留在顶栏。
		if attempt == 1:
			for index: int in range(count, fields.size()):
				if index not in hud._sea_alerts:
					shown.append(fields[index])
					icons.append(_sea_icon(hud, index))
					moved.erase(fields[index])
		var notice: String = hud._notice
		if hidden > 0:
			notice = (notice + " !" + str(hidden)).strip_edges()
		if not notice.is_empty():
			shown.append(notice)
			icons.append(icon if hud._notice.is_empty() else "status.wind")
			if hidden > 0 or (hud.voyage != null and hud.voyage.anomaly == STORM):
				alerts.append(shown.size() - 1)
		top.flash_changes = false
		top.set_fields(shown[0] if not shown.is_empty() else "", shown.slice(1), {}, icons)
		if top.needed_width(smallest) <= room:
			break
		if attempt == 2 or fields.size() <= GameHud.SEA_BAR_FIXED:
			# 超长钱数先让出装饰图标，保持数字和告警都可读。
			if UiScale.mobile_layout and not shown.is_empty():
				var plain: Array[String] = icons.duplicate()
				plain.fill("")
				top.set_fields(shown[0], shown.slice(1), {}, plain)
			break
		moved = fields.slice(GameHud.SEA_BAR_FIXED)
		shown = fields.slice(0, GameHud.SEA_BAR_FIXED)
	top.fit_width(0.0, room)
	top.end_update()
	top.set_alerts(alerts)
	hud.fleet_bar.set_weather(hud._weather, moved)
