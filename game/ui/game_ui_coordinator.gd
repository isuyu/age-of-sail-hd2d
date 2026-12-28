# #130复审5：UI与视图协调层；组合根不计算避让/选择港名/摆放控件。
class_name GameUiCoordinator
extends Node
signal preferences_changed(values: Dictionary)
## #207：返回键在最外层询问退出并确认；组合根据此先写挂起保护再退出。
signal quit_confirmed
const PreferenceUpdates = preload("res://game/ui/preference_updates.gd")
## 地图面板是否打开（宿主注入 MapPanel.is_open）：打开时底边提示条让位，地图有自己的说明行。
var map_open: Callable
var ui: GameUi
var text_box: GameTextBox
var session: GameSession
var view: Node
var platform: PlatformServices
var settings: AppSettings
var preferences: Dictionary
var content_directory: String
var resolver: ArtResolver
var overlay: SeaOverlay
## HD-2D 顶栏与主命令列；侧栏仍由 SeaOverlay 提供。
var hud: GameHud
var title_screen: HdTitleScreen
var loading: LoadingCard
var preferences_panel: PreferencesPanel
var help_panel: ModernHelp
var preference_button: Button
var preference_gear: PreferenceGear
var combat_host: CombatViewHost
var quit_prompt: QuitPrompt
var leave_game: LeaveGame
## #220：回想画廊（标题菜单“回想”入口）；组合根经 attach_gallery 注入。
var gallery: StoryGallery
var pad_repeat: GamepadRepeat
## func() -> bool：城市/海上逐步输入是否在等待（组合根注入 GameInteraction 查询）。
var step_input_waiting: Callable
var story_flash: StoryFlash = StoryFlash.new()  # RC-399 B：剧情下一站变了才闪现，见 StoryFlash
## 当前舞台的阶段（attach_view 记下）；还没有舞台时为 -1。
var _view_phase: int = -1
## 最近一次 choose 的菜单，切换语言时重设它的文字。
var _open_menu: MenuSpec
var _focus_before: Control
var _device_scale: float = 1.0
var _gallery_panel_was_visible: bool = false
var _gallery_focus_before: Control
var _combat_rects: Array[Rect2] = []
var _facility_story_active: bool = false
var _facility_snapshot: Array = []
var _facility_dialogue_theme: Theme
var _facility_dialogue_key: String = ""
var _facility_line: FacilityLineMemory = FacilityLineMemory.new()
var _thumbnail: SaveThumbnail = SaveThumbnail.new()
var _window_refresh_queued: bool = false
var _hud_stale: bool = false
var _modal_root: Control
var _gear_covered: bool = false
var _paused_3d: bool = false
var _backdrop: FacilityStoryBackdrop


func configure(
	host: GameUi,
	box: GameTextBox,
	store: AppSettings,
	values: Dictionary,
	directory: String,
	art: ArtResolver
) -> void:
	var previous: float = UiScale.factor
	_device_scale = UiScale.detected_device()
	var percent: int = values.get("ui_scale_percent", 100)
	UiScale.configure(_device_scale, percent, get_viewport().get_visible_rect().size)
	for root: Node in [host._root, box._panel]:
		UiScale.rescale_controls(root, UiScale.factor / previous)
	ui = host
	_backdrop = FacilityStoryBackdrop.of(self)
	if UiScale.mobile_layout or Hd2dStage.is_mobile_renderer():
		ui.facility_view.background.visibility_changed.connect(_sync_3d)
		ui.facility_view.background.resized.connect(_sync_3d)
		_backdrop.picture.visibility_changed.connect(_sync_3d)
		RenderingServer.frame_pre_draw.connect(_sync_3d)
	A3Screens.of(ui).bind_people(self)
	text_box = box
	settings = store
	preferences = values.duplicate(true)
	preferences["keymaps"] = GameInputBindings.apply(values.get("keymaps"))
	TravelInput.configure_controls(preferences)
	content_directory = directory
	resolver = art
	var text_directory: String = content_directory.path_join("text")
	# 启动失败也必须有可读文案；随程序交付的UI包独立于生成的data。
	if not TextService.has_ui_package(text_directory):
		text_directory = "res://content/text"
	var setting: String = preferences["locale"]
	ui.text_service = TextService.load_from(text_directory, UiScale.mobile_layout, setting)
	ui.text_service.join_units = true
	ui.text_service.set_locale(ui.text_service.package_for(setting))
	DeckDuelCatalog.use_text(ui.text_service)  # 单挑牌名、说明在文案包 ui:duel.deck.*
	text_box.speed = preferences["text_speed"]
	text_box.palette = ClassicPalette.load_from(content_directory)
	InfoWindow.palette = text_box.palette
	var locale: StringName = ui.text_service.locale()
	var font: Font = FontResolver.new().resolve(locale)
	var theme: Theme = Theme.new()
	theme.default_font = font
	theme.default_font_size = UiScale.font_size(24)
	UiSkin.configure_from_args(OS.get_cmdline_user_args())
	UiSkinHd.set_locale(locale)
	UiSkin.apply(theme, resolver)
	ui._root.theme = theme
	UiSkin.prepare_root(ui._root)
	text_box._panel.theme = theme
	UiSkin.prepare_root(text_box._panel)
	var modal_layer: CanvasLayer = CanvasLayer.new()
	modal_layer.layer = 20
	ui._root.add_child(modal_layer)
	_modal_root = Control.new()
	_modal_root.theme = theme
	_modal_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal_layer.add_child(_modal_root)
	text_box.normal_ink = FacilityChrome.dialogue_ink(false)
	overlay = SeaOverlay.new()
	overlay.resolver = resolver
	add_child(overlay)
	overlay.set_skin(theme)
	overlay.info_requested.connect(_request_information)
	overlay.sidebar_requested.connect(_request_sidebar)
	hud = GameHud.new()
	hud._label = ui.label
	ui.navigation.coordinator = self
	add_child(hud)
	hud.dialogue_covers = text_box._covers_menu
	text_box._panel.visibility_changed.connect(hud._sync_menu_buttons)
	hud.set_skin(theme, resolver)
	hud.sidebar_requested.connect(_hud_requested)
	hud.menu_toggled.connect(
		func(opened: bool) -> void:
			if is_instance_valid(view) and view is Hd2dCityView:
				(view as Hd2dCityView).stop_path(true)
			elif is_instance_valid(view) and view is Hd2dSeaView:
				(view as Hd2dSeaView).on_menu_toggled(opened)
	)
	ui.navigation.bind_hud(hud)
	hud.gear = func() -> Control: return preference_button
	ui.device_changed.connect(hud.set_device)
	ui.device_changed.connect(_facility_device)
	title_screen = HdTitleScreen.new()
	add_child(title_screen)
	title_screen.set_art(resolver)
	# 标题画面上打开读档等界面时收起牌匾，只留压暗的插画（§6.10）。
	ui.menu_requested.connect(
		func(menu: MenuSpec) -> void:
			title_screen.show_plaque(menu.id == &"app.title")
			_apply_preference_gear(menu.id == &"app.title" or hud.is_sea())
			if hud.is_sea():
				hud.sea_menu.menu_requested(hud, menu)
			else:
				hud.set_active_command(GameHud.command_for(menu.id), menu.id)
	)
	ui.answered.connect(func(_choice: Choice) -> void: hud.set_active_command(-1))
	_setup_hero_select()
	ui.menu_requested.connect(
		func(menu: MenuSpec) -> void:
			if not _hud_menu_busy() and not _paused_3d:
				_thumbnail.capture(get_viewport(), ui)  # RC-411：连着开菜单不抓
			_open_menu = menu
			FacilityChrome.present_early(self)  # RC-421：开菜单前先投影设施
	)
	ui._list.sort_children.connect(HdMenuLayout.settle.bind(ui))
	text_box.page_changed.connect(FacilityChrome.present_early.bind(self))  # RC-423：文字框换页前同理
	_label_sidebar(GameFlow.Phase.SEA)
	text_box.portrait.resolver = resolver
	_widget_art()
	_setup_preferences()
	ui.preferences_requested.connect(_open_preferences)
	quit_prompt = QuitPrompt.new()
	_modal_root.add_child(quit_prompt)
	quit_prompt.answered.connect(_quit_answered)
	var pages := [preferences_panel, help_panel, quit_prompt, ui._panel, ui.info_dossier]
	for page: Control in pages + [ui.hero_select, A3Screens.of(ui).choice]:
		page.visibility_changed.connect(_sync_gear)
	leave_game = LeaveGame.new(self)
	add_child(leave_game)
	preferences_panel.return_title_requested.connect(leave_game.ask_title)
	preferences_panel.quit_requested.connect(leave_game.ask_quit)
	pad_repeat = GamepadRepeat.new()
	pad_repeat.gate = repeat_allowed
	add_child(pad_repeat)
	loading = LoadingCard.new()
	loading.text = ui.label(TextRef.ui("startup.loading"))
	loading.set_art(resolver)
	ui._root.add_child(loading)
	get_viewport().size_changed.connect(_window_changed)
	_layout_preferences()


## #220 回想画廊与 APP-5 HD 选主角画面都挂在界面根上（与 GameUi 同层同主题）；每次 app.heroes 菜单前重读主角资料。
func _setup_hero_select() -> void:
	var view: HeroSelectView = HeroSelectView.new()
	view.labeler = ui.label
	view.host = ui
	ui._root.add_child(view)
	ui.hero_select = view
	_hero_select_art()
	view.profiles_from = func() -> Array[HeroProfile]:
		return HeroProfile.read_all(session, ui.label)
	ui.menu_requested.connect(view.refresh_profiles)
	# A2 城市 07：目标在本港海港地图上时，点目标条直达海港地图（规则层情报第 9 项）；
	# 非本港目标与情报入口共用合并卡。
	hud.goal_strip.pressed.connect(
		func() -> void:
			if hud.goal_on_map:
				_request_sidebar(&"harbor_map")
			else:
				_request_sidebar(&"current_task")
	)


## 倍率或界面语言变了，切图与标题插画跟着换。
func _hero_select_art() -> void:
	if is_instance_valid(ui.hero_select):
		ui.hero_select.set_art(resolver, title_screen.background.texture)


func attach_gallery(panel: StoryGallery) -> void:
	gallery = panel
	if gallery.get_parent() == null:
		_modal_root.add_child(gallery)
	ui.gallery_requested.connect(_open_gallery)
	gallery.closed.connect(_close_gallery)
	gallery.visibility_changed.connect(_sync_gear)
	_layout_preferences()


func gallery_busy() -> bool:
	return is_instance_valid(gallery) and gallery.is_busy()


func _open_gallery() -> void:
	if gallery_busy() or preferences_panel.visible or help_panel.visible or quit_prompt.visible:
		return
	_gallery_focus_before = get_viewport().gui_get_focus_owner()
	_gallery_panel_was_visible = ui._panel.visible
	# 画廊与重看期间标题菜单不接收输入、不显示；菜单仍在等待回答，关闭后原样恢复。
	ui.hold.take(ui, &"gallery")
	ui._panel.hide()
	if is_instance_valid(title_screen):
		title_screen.show_plaque(false)
	gallery.open(ui.text_service)
	_layout_preferences()


func _close_gallery() -> void:
	ui.hold.release(ui, &"gallery")
	ui._panel.visible = _gallery_panel_was_visible
	if is_instance_valid(title_screen):
		title_screen.show_plaque(ui.menu_id == &"app.title")
	var old: Control = _gallery_focus_before
	if is_instance_valid(old) and old.is_visible_in_tree() and old.focus_mode != Control.FOCUS_NONE:
		old.grab_focus()
	_gallery_focus_before = null


func attach_session(owner: GameSession) -> void:
	_facility_story_active = false
	_facility_snapshot.clear()
	session = owner
	if owner != null:
		owner.thumbnail_provider = _thumbnail.png
	HdSubPanel.ship_summary = _ship_summary
	UiSkinHd.goods_category = _goods_category
	UiSkinHd.goods_key = _goods_key


func _ship_summary(uid: int, menu_id: StringName) -> Dictionary:
	return ShipSummary.of(ui, session.ctx if session != null else null, uid, menu_id)


## §4.2 商品行图标按类别取；只读当前数据，不涉及规则。
func _goods_key(goods_id: int) -> String:
	if session == null or session.ctx == null:
		return ""
	var goods: GoodsDef = session.ctx.data.goods(goods_id)
	return goods.key if goods != null else ""


func _goods_category(goods_id: int) -> int:
	if session == null or session.ctx == null:
		return -1
	var goods: GoodsDef = session.ctx.data.goods(goods_id)
	return goods.category if goods != null else -1


func attach_view(current: Node, phase: int) -> void:
	# RC-376、RC-409：换舞台（离港、读档）放掉上一港看过的设施背景与城市贴图（挂着解码 Image），不一直攒。
	if resolver != null:
		resolver.evict_stage_leftovers()
	_sync_3d(true)
	view = current
	_view_phase = phase
	_sync_3d()
	_thumbnail.enter_stage(phase, session)
	if quit_prompt != null and (quit_prompt.visible or preferences_panel.visible):
		_pause_travel(true)  # RC-384：面板开着时换上的新舞台也不接输入
	overlay.set_info_available(hud == null and phase in [GameFlow.Phase.SEA, GameFlow.Phase.PORT])
	if hud != null:
		hud.sea_menu.picking = Callable()
		if current is Hd2dCityView and (current as Hd2dCityView).controls != null:
			(current as Hd2dCityView).controls.move_blocked = hud.city_menu.blocks_city_move
		elif current is Hd2dSeaView and (current as Hd2dSeaView).controls != null:
			hud._bind_sea(current as Hd2dSeaView)
		hud.set_phase(phase)
		_apply_preference_gear(phase == GameFlow.Phase.SEA or ui.menu_id == &"app.title")
		var anchors: Dictionary = {
			GameFlow.Phase.SEA: Rect2(222, 176, 336, 652),
			GameFlow.Phase.PORT: Rect2(1200, 128, 360, 800),
			GameFlow.Phase.TITLE: Rect2(752, 642, 416, 362),
		}
		HdMenuLayout.anchor = anchors.get(phase, Rect2())
		HdMenuLayout.hide_back = phase == GameFlow.Phase.SEA
		HdMenuLayout.bottom_align = phase == GameFlow.Phase.PORT
		HdMenuLayout.grow_up = phase == GameFlow.Phase.TITLE
		HdSaveLayout.load_only = phase == GameFlow.Phase.TITLE
		# 标题子菜单行高 52；海上羊皮纸子菜单 56（A2 海上 05）；港内羊皮纸子菜单 60（A2 城市 06）。
		var rows: Dictionary = {GameFlow.Phase.TITLE: 52.0, GameFlow.Phase.SEA: 56.0}
		rows[GameFlow.Phase.PORT] = 60.0
		HdMenuLayout.row_height = rows.get(phase, 76.0)
		title_screen.visible = phase == GameFlow.Phase.TITLE
		title_screen.set_texts(ui.label)
	_label_sidebar(phase)
	if phase != GameFlow.Phase.SEA:
		overlay.clear_picture()
	_update_port_title()
	_update_hud()


## #326：侧栏四行标题与对应列表菜单标题同一文案；第四行海上为“航海”（MENU29），港内为“行动”。
func _label_sidebar(phase: int) -> void:
	var last: String = "menu.sea.29" if phase == GameFlow.Phase.SEA else "menu.city.sidebar.options"
	var labels: Array[TextRef] = [
		TextRef.ui("sea.information"),
		TextRef.ui("menu.sea.menu27"),
		TextRef.ui("menu.sea.menu28"),
		TextRef.ui(last)
	]
	for index: int in overlay.sidebar_buttons.size():
		overlay.sidebar_buttons[index].text = ui.label(labels[index])
	# 10-21 产品决定港内开放情报（取代 #291 的港内关闭），按钮港内海上都可点。
	overlay.info_button.disabled = false
	if hud != null:
		var texts: Array[String] = []
		for ref: TextRef in GameHud.root_labels(labels, phase == GameFlow.Phase.SEA):
			texts.append(ui.label(ref))
		var caption: String = ui.label(TextRef.ui("hud.menu_button"))
		hud.set_labels(texts, true, caption)


## RC-217：这些文字只在换阶段时设置，切换语言要当场重设；顶栏、舰队栏由 _update_hud 重取。
func _relabel() -> void:
	MenuRelabel.apply(ui, _open_menu)
	if _view_phase < 0:
		return
	_label_sidebar(_view_phase)
	if hud != null:
		hud.relabel()
		title_screen.set_texts(ui.label)
	_update_hud()


## 港内入口按钮的输入让位：菜单、文字框或模态面板在场时，右键与 Esc 交给它们逐级返回。
func _hud_menu_busy(ignore_menu: bool = false) -> bool:
	# 宿主可能先于本节点释放（退出、测试里先释放菜单宿主），偏好面板等挂在它下面，一并失效。
	if not is_instance_valid(ui):
		return true
	return (ui.active and not ignore_menu) or text_box.active or _overlay_open()


func _overlay_open() -> bool:
	if preferences_panel.visible or help_panel.visible or quit_prompt.visible or gallery_busy():
		return true
	var map := map_open.get_object() as MapPanel
	return map.visible if map != null else map_open.is_valid() and map_open.call()


func _hud_requested(action: StringName) -> void:
	if action == &"info":
		_request_information()
	else:
		_request_sidebar(action)


## 顶栏、资源条、目标条与舰队栏按当前状态重取（HudStatus）。
func _update_hud() -> void:
	HudStatus.update(hud, session, ui, resolver, story_flash)


func _request_information() -> void:
	if is_instance_valid(view) and view is SeaViewBase and not ui.active and not text_box.active:
		(view as SeaViewBase).request_info()
	else:
		_request_sidebar(&"info")


func _request_sidebar(action: StringName) -> void:
	if not is_instance_valid(view) or ui.active or text_box.active:
		return
	if view is SeaViewBase:
		(view as SeaViewBase).request_sidebar(action)
	elif view is CityViewBase:
		(view as CityViewBase).request_sidebar(action)


func on_event(event: GameEvent) -> void:
	if hud != null and hud.is_sea() and SeaMenu.interrupts(event):
		hud.sea_menu.interrupt(hud)
	FacilityStoryBackdrop.of(self).on_event(event, session, resolver)
	# 防御设施会话期间的A/B演出：设施层让出画布，正文恢复基础主题与墨色，回到导演选择的布局。
	if event.type == &"story.event_started":
		_facility_snapshot.clear()
		_facility_story_active = true
		FacilityChrome.begin_story(ui, text_box)
	elif event.type == &"story.event_finished":
		_facility_snapshot.clear()
		_facility_story_active = false
	overlay.on_event(event)
	if event.type == &"world.port_renamed":
		_update_port_title()
	if event.type in [&"city.moved", &"city.idle"]:
		return
	_hud_stale = event.type in GameHud.TICK_EVENTS or String(event.type).begins_with("combat.")
	if not _hud_stale:
		_update_hud()


func _apply_preference_gear(gear: bool) -> void:
	preference_gear.set_title(gear, ui.label(TextRef.ui("preferences.open")))
	_sync_gear()
	_layout_preferences()


func _sync_gear() -> void:
	if not is_instance_valid(preference_button) or not is_instance_valid(quit_prompt):
		return
	var facility := ui.facility_view
	var covered: bool = (
		_overlay_open()
		or ui.hero_select.visible
		or ui.info_dossier.visible
		or (ui._panel.visible and ui._kind == &"confirm")
		or (ui._panel.visible and ui._kind == &"menu" and ui.navigation.menu is SaveMenuSpec)
		or (ui.menu_id == InfoDossierView.PEOPLE and A3Screens.of(ui).choice.visible)
		or (facility.visible and not facility.hd_bar.visible)
	)
	if (covered and preference_button.visible) or (not covered and _gear_covered):  # 只恢复本层收起的入口
		_gear_covered = covered
		preference_button.visible = not covered
		preference_gear.update()
	var navigable := preference_button.visible and not preference_gear.battle
	ui.title_extra = preference_button if navigable else null


func _layout_preferences() -> void:
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	if preference_gear != null and is_instance_valid(preference_button):
		preference_gear.layout(safe, combat_host, hud, ui.facility_view)
		preference_gear.place()
	if is_instance_valid(preferences_panel):
		preferences_panel.fit_area(
			Rect2(safe.position + UiScale.size(16, 60), safe.size - UiScale.size(32, 76))
		)
	if is_instance_valid(help_panel):
		help_panel.fit_area(safe)
	if is_instance_valid(quit_prompt):
		quit_prompt.fit_area(safe)
	if is_instance_valid(gallery):
		gallery.fit_area(safe)
	if is_instance_valid(loading):
		loading.place(safe)
	if is_instance_valid(preference_button):
		var rect := preference_button.get_global_rect()
		overlay.set_preferences_rect(rect)
		ui.facility_view.set_reserved_rect(Rect2() if ui.facility_view.visible else rect)


func layout_stage(stage: Node) -> void:
	if not is_instance_valid(stage) or not stage is Node2D:
		return
	var stage_2d: Node2D = stage as Node2D
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var scale_factor: float = DisplayLayout.pixel_scale(viewport)
	stage_2d.scale = Vector2.ONE * scale_factor
	# 空视图只提供投影尺度；后续视图保持同一世界坐标并按viewport/scale扩大视野。
	if not is_equal_approx(scale_factor, roundf(scale_factor)):
		var smoothing: ShaderMaterial = ShaderMaterial.new()
		smoothing.shader = preload("res://game/render/pixel_smooth.gdshader")
		stage_2d.material = smoothing
	else:
		stage_2d.material = null


func _setup_preferences() -> void:
	preference_button = Button.new()
	preference_button.add_to_group(GameTextBox.PASSTHROUGH_GROUP)
	preference_button.theme_type_variation = &"HdFramedButton"
	ui._root.add_child(preference_button)
	preferences_panel = PreferencesPanel.new()
	preferences_panel.platform = platform
	UiScale.control_minimum(preferences_panel, Vector2(280, 180))
	_modal_root.add_child(preferences_panel)
	preferences_panel.hide()
	preference_button.pressed.connect(_open_preferences)
	preference_gear = PreferenceGear.new(preference_button, resolver, ui._root)
	preference_button.minimum_size_changed.connect(_layout_preferences)
	preferences_panel.changed.connect(_save_preferences)
	preferences_panel.closed.connect(_close_preferences)
	preferences_panel.fullscreen_requested.connect(_toggle_fullscreen)
	help_panel = HdHelpPage.new()
	_modal_root.add_child(help_panel)
	help_panel.hide()
	preferences_panel.help_requested.connect(_open_help)
	help_panel.closed.connect(_close_help)
	_apply_preference_gear(ui.menu_id == &"app.title")


func _open_preferences() -> void:
	if preferences_panel.visible or help_panel.visible or quit_prompt.visible or gallery_busy():
		return
	_focus_before = get_viewport().gui_get_focus_owner()
	# RC-408：鼠标、触屏点开齿轮时齿轮会拿到焦点；关设置后不还给它，否则 Tab、方向键被焦点导航吃掉。
	if _focus_before == preference_button and preference_gear.pointer_input():
		_focus_before = null
	_pause_travel(true)
	ui.hold.take(ui, &"preferences")
	text_box.hold.take(text_box, &"preferences")
	text_box._panel.hide()
	preferences_panel.leave = leave_game.state()
	ui._panel.visible = ui._panel.visible and ui.menu_id != &"app.title"  # U3：标题菜单不与设置并排
	preferences_panel.open(preferences, ui.text_service)


func _close_preferences() -> void:
	_pause_travel(false)
	ui.hold.release(ui, &"preferences")
	text_box.hold.release(text_box, &"preferences")
	text_box._panel.visible = text_box.hold.waits(text_box.active)
	ui._panel.visible = (
		ui._panel.visible or (ui.hold.waits(ui.active) and ui.menu_id == &"app.title")
	)
	# 从菜单“设置”入口或F12/L3打开时，焦点回到原控件，手柄可直接继续。
	if (
		is_instance_valid(_focus_before)
		and _focus_before.is_visible_in_tree()
		and _focus_before.focus_mode != Control.FOCUS_NONE
	):
		_focus_before.grab_focus()
	else:
		# 城市/海上没有菜单时不把焦点留在按钮上，否则十字键被焦点导航吃掉、走不到 TravelInput。
		var focus: Control = get_viewport().gui_get_focus_owner()
		if focus != null and preferences_panel.is_ancestor_of(focus):
			focus.release_focus()
	_focus_before = null


## 快捷倍率来自本机已校验的偏好，仅改一个枚举值。原子落盘成功后才通知组合根。
func save_animation_speed(speed: int) -> void:
	if speed not in [0, 1, 2, 4] or speed == preferences["anim_speed"]:
		return
	var next: Dictionary = preferences.merged({"anim_speed": speed}, true)
	if settings.save_settings(next) != OK:
		Diagnostics.warn(&"app.preferences_save_failed")
		return
	preferences = next
	preferences_changed.emit(preferences.duplicate(true))


func _save_preferences(values: Dictionary) -> void:
	var previous: Dictionary = preferences
	preferences = PreferenceUpdates.save(self, values)
	if preferences == previous:
		return
	if PreferenceUpdates.changed(previous, preferences, ["city_default_run", "touch_mode"]):
		TravelInput.configure_controls(preferences)
	if PreferenceUpdates.changed(previous, preferences, ["ui_scale_percent", "window"]):
		_refresh_scale()
	if preferences["text_speed"] != previous["text_speed"]:
		text_box.speed = preferences["text_speed"]
	if preferences["locale"] != previous["locale"]:
		PreferenceUpdates.refresh_language(self)
	preferences_changed.emit(preferences.duplicate(true))


func _toggle_fullscreen() -> void:
	if platform == null or not platform.supports_window_settings():
		return
	var next: Dictionary = preferences.duplicate(true)
	next["window"]["mode"] = "windowed" if next["window"]["mode"] == "fullscreen" else "fullscreen"
	_save_preferences(next)
	if preferences_panel.visible:
		preferences_panel.open(preferences, ui.text_service)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key: InputEventKey = event
		GameInputActions.ensure()
		if GameInputActions.pressed(key, &"app_fullscreen"):
			_toggle_fullscreen()
			get_viewport().set_input_as_handled()


## #207：F12 / 手柄L3（app_preferences）开关偏好面板；帮助页与退出询问打开时不响应。
func _unhandled_input(event: InputEvent) -> void:
	GameInputActions.ensure()
	if not GameInputActions.pressed(event, &"app_preferences"):
		return
	if help_panel.visible or quit_prompt.visible or gallery_busy():
		return
	if preferences_panel.visible:
		preferences_panel.hide()
		_close_preferences()
	else:
		_open_preferences()
	get_viewport().set_input_as_handled()


## 手柄方向连发只用于界面焦点导航：菜单、偏好、帮助、退出询问与战斗覆盖层。
func repeat_allowed() -> bool:
	return (
		(ui != null and ui.active)
		or (is_instance_valid(preferences_panel) and preferences_panel.visible)
		or (is_instance_valid(help_panel) and help_panel.visible)
		or (is_instance_valid(quit_prompt) and quit_prompt.visible)
		or (is_instance_valid(gallery) and gallery.visible)
		or (is_instance_valid(combat_host) and combat_host.is_menu_waiting())
	)


## #207 返回键：菜单、面板、对话中等于“取消”；只有最外层（城市/海上等待输入、标题菜单）才询问退出。
func handle_back() -> void:
	if HdEditableNumber.TouchNumberPad.close_active(get_tree()):
		return
	if quit_prompt.visible:
		quit_prompt.no_button().pressed.emit()
		return
	if help_panel.visible:
		help_panel.hide()
		help_panel.closed.emit()
		return
	if preferences_panel.visible:
		preferences_panel.hide()
		preferences_panel.closed.emit()
		return
	if gallery_busy():
		gallery.handle_back()
		return
	if is_outermost():
		_open_quit_prompt()
		return
	for pressed: bool in [true, false]:
		var cancel: InputEventAction = InputEventAction.new()
		cancel.action = &"app_cancel"
		cancel.pressed = pressed
		get_viewport().push_input(cancel)


func is_outermost() -> bool:
	if ui.active:
		return ui.menu_id == &"app.title"
	if text_box.active:
		return false
	if is_instance_valid(combat_host) and combat_host.is_menu_waiting():
		return false
	return step_input_waiting.is_valid() and step_input_waiting.call()


func _open_quit_prompt(question: TextRef = null, purpose: StringName = &"quit") -> void:
	_focus_before = get_viewport().gui_get_focus_owner()
	_pause_travel(true)
	ui.hold.take(ui, &"prompt")
	quit_prompt.cover_text(text_box, ui.facility_view)  # RC-338
	quit_prompt.purpose = purpose
	quit_prompt.open(ui.text_service, question)
	_layout_preferences()


func _quit_answered(quit: bool) -> void:
	ui.hold.release(ui, &"prompt")
	quit_prompt.uncover_text(text_box)
	if quit and quit_prompt.purpose == &"title":
		_pause_travel(false)
		leave_game.start_return()
		return
	if quit:
		quit_confirmed.emit()
		return
	_pause_travel(false)
	# RC-384：问句期间流程新开的菜单抢过焦点的，焦点还给它（打开前的控件可能已不在）。
	if is_instance_valid(quit_prompt.stolen_focus):
		_focus_before = quit_prompt.stolen_focus
	if is_instance_valid(_focus_before) and _focus_before.is_visible_in_tree():
		_focus_before.grab_focus()
	_focus_before = null


func _process(_delta: float) -> void:
	if _hud_stale:
		_hud_stale = false
		_update_hud()
	var regions: Array[Rect2] = []
	if is_instance_valid(combat_host):
		regions = combat_host.protected_ui_rects()
	if preference_gear != null and preference_gear.follow_battle(combat_host):
		_apply_preference_gear(preference_gear.title)
	if regions != _combat_rects:
		_combat_rects = regions
		_layout_preferences()
	var protected: Rect2 = Rect2()
	if is_instance_valid(view) and view.has_method("player_screen_rect"):
		protected = view.call("player_screen_rect")
	if overlay != null and overlay.protected_rect != protected:
		overlay.set_protected_rect(protected)
	if hud != null:
		# 无专属事件的问句和对白只收主列。子栏内的提示结束后仍由原命令接管。
		if hud.is_sea() and hud.active_command < 0 and hud.sea_menu.open:
			if text_box.active or (ui.active and ui._kind == &"confirm"):
				hud.set_sea_open(false)
		# 设施画面自带顶栏与命令面板；它、剧情演出、HD 海战与单挑面板显示时 HUD 让出画布。
		var sup: bool = is_instance_valid(ui.facility_view) and ui.facility_view.visible
		sup = sup or (text_box != null and String(text_box.layout).begins_with("story_"))
		hud.set_suppressed(sup or (is_instance_valid(combat_host) and combat_host.has_hud()))
		story_flash.free = StoryFlash.can_show(hud.visible, hud.is_sea(), _hud_menu_busy())
		if not hud.is_sea():  # 海上不投影目标条，靠港时再处理出港前到期的闪现。
			_hud_stale = _hud_stale or story_flash.stale(Time.get_ticks_msec())
	if ui != null and ui.avoid_rect != protected:
		ui.set_avoid_rect(protected)
	if text_box != null and text_box.avoid_rect != protected:
		text_box.set_avoid_rect(protected)
	present_facility(FacilityChrome.active(session))
	_sync_gear()
	if preference_gear and ui and preference_gear.header_changed(hud, ui.facility_view):
		_layout_preferences()


func _update_port_title() -> void:
	if view == null or not view.has_method("set_port_title"):
		return
	if session == null or session.ctx == null:
		return
	for port: PortLocation in session.ctx.state.port_locations:
		if port.id == session.ctx.state.world.current_port_id:
			var title: String = port.custom_name
			if title.is_empty():
				title = ui.label(TextRef.of(StringName(port.name_text_id)))
			# HD 顶栏已写港名（#416 第二轮）：视图左上角自带的小港名不再重复显示。
			view.call("set_port_title", "" if hud != null else title)
			return


func _pause_travel(paused: bool) -> void:
	if is_instance_valid(combat_host):
		combat_host.set_input_paused(paused)
	if is_instance_valid(view) and view.has_method("set_input_paused"):
		view.call("set_input_paused", paused)


## 信息窗插图与对话框“继续”标记按当前倍率取图（启动与改缩放时都要重取；跨屏DPI与偏好更新共用）。
func _widget_art() -> void:
	InfoWindow.art = resolver
	text_box.set_continue_art(resolver)


func _refresh_scale() -> void:
	var previous: float = UiScale.factor
	_device_scale = UiScale.detected_device()
	var percent: int = preferences.get("ui_scale_percent", 100)
	UiScale.configure(_device_scale, percent, get_viewport().get_visible_rect().size)
	UiSkin.apply(ui._root.theme, resolver)
	if hud != null:
		hud.set_skin(ui._root.theme, resolver)
		title_screen.set_art(resolver)
		_hero_select_art()
	_widget_art()
	for root: Node in [ui._root, text_box._panel, view, overlay]:
		if is_instance_valid(root):
			UiScale.rescale_controls(root, UiScale.factor / previous)
	ui._root.theme.default_font_size = UiScale.font_size(UiSkin.body_size())
	if not text_box.presentation_area.has_area():
		text_box._panel.theme.default_font_size = UiScale.font_size(UiSkin.body_size())
	if is_instance_valid(combat_host):
		combat_host.refresh_layout()
	ui._layout()
	text_box._layout()
	_layout_preferences()
	UiScale.announce()


# 窗口变化和系统DPI通知触发检测，不在每帧查询；同一帧连发合并，皮肤只为最终矩形重采样一次。
func _window_changed() -> void:
	if _window_refresh_queued:
		return
	_window_refresh_queued = true
	_finish_window_change.call_deferred()


func _finish_window_change() -> void:
	if UiScale.wait_release(_finish_window_change):  # RC-420：按着时整套刷新推迟到松开后
		return
	_window_refresh_queued = false
	if ui != null:
		_refresh_scale()
	_layout_preferences()


## 只认可铺满的设施、室内剧情和不透明盖幕。浮窗、地图、对白与渐隐中的章题卡仍绘制舞台。
func _fullscreen_2d_covers_3d() -> bool:
	# 海上已有战斗叠层接管主视口；加载时误关会让海面卸载正在等待的区块。
	if _view_phase != GameFlow.Phase.PORT or not is_instance_valid(ui):
		return false
	if _thumbnail.opaque_cover():
		return not loading.visible  # 加载幕内仍需绘制预热帧。
	if is_instance_valid(_backdrop) and _backdrop.covers_stage():
		return true
	var facility := ui.facility_view
	return is_instance_valid(facility) and FacilityChrome.opaque(facility.background)


func _sync_3d(restore: bool = false) -> void:
	if not is_inside_tree() or (LoadingPulse.is_drawing() and not restore):
		return
	var pause := (
		not restore
		and (UiScale.mobile_layout or Hd2dStage.is_mobile_renderer())
		and _fullscreen_2d_covers_3d()
	)
	var want: bool = pause or Hd2dOverlayViewport.top_shown() != null
	if restore or pause != _paused_3d or get_viewport().disable_3d != want:
		_paused_3d = pause
		get_viewport().disable_3d = want
		if is_instance_valid(view) and view is Hd2dCityView:
			(view as Hd2dCityView).stage.tilt_layer.visible = not pause


func _exit_tree() -> void:
	_sync_3d(true)
	if RenderingServer.frame_pre_draw.is_connected(_sync_3d):
		RenderingServer.frame_pre_draw.disconnect(_sync_3d)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_sync_3d(true)
	if what == NOTIFICATION_WM_DPI_CHANGE:
		_window_changed()


func _open_help() -> void:
	preferences_panel.hide()
	help_panel.open(ui.text_service, ui.layout)
	_layout_preferences()


func _close_help() -> void:
	preferences_panel.open(preferences, ui.text_service)
	_layout_preferences()


func _facility_device(device: StringName) -> void:
	if ui != null and is_instance_valid(ui.facility_view) and ui.facility_view.key_hints != null:
		ui.facility_view.key_hints.set_device(device)


## #265：只读表现投影；会话存在性由组合根提供，不查询会创建访问会话的方法。
func present_facility(current: FacilitySession) -> void:
	if ui == null or not is_instance_valid(ui.facility_view):
		return
	var facility: FacilityView = ui.facility_view
	# A3 通-02：设施对白框是不透明羊皮纸，台词用深墨；离开设施、剧情接管时回到正文框的奶油色。
	var paper: bool = (
		current != null and session != null and session.ctx != null and not _facility_story_active
	)
	text_box.normal_ink = FacilityChrome.box_ink(text_box, paper)
	if current == null or session == null or session.ctx == null:
		_facility_story_active = false
		_facility_snapshot.clear()
		var was_visible: bool = facility.visible
		facility.close_facility()
		FacilityChrome.release_text_box(ui, text_box, was_visible)
		if was_visible:
			_sync_gear()
			ui._layout()
			text_box._layout()
		return
	if _facility_story_active:
		var was_visible: bool = facility.visible or text_box.presentation_area.has_area()
		facility.hide()
		FacilityChrome.release_text_box(ui, text_box, was_visible)
		_facility_snapshot.clear()
		if was_visible:
			text_box._layout()
		return
	var ctx: FlowContext = session.ctx
	var definition: PortDef = ctx.data.port(current.port_id)
	if definition == null:
		present_facility(null)
		return
	# 正常组合根在启动成功后已隐藏；合法设施投影也防御独立宿主残留启动文字。
	if is_instance_valid(loading):
		loading.hide()
	var port_name: String = ""
	var port_text: String = ""
	for port: PortLocation in ctx.state.port_locations:
		if port.id == current.port_id:
			port_name = port.custom_name
			port_text = port.name_text_id
			break
	var cal: Calendar = ctx.state.calendar
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var safe: Rect2 = DisplayLayout.safe_rect(viewport).grow(-UiScale.px(24))
	var reserved: Rect2 = (
		preference_button.get_global_rect() if is_instance_valid(preference_button) else Rect2()
	)
	var locale: StringName = ui.text_service.locale() if ui.text_service != null else &""
	var place: String = (
		"%d:%d:%s:%d"
		% [ctx.state.get_instance_id(), current.port_id, current.facility, ctx.state.player.money]
	)
	var view: String = "%s|%s" % [ui.menu_id, ui._kind] if ui.active else ""
	# RC-070：挂着的页不算还在说，否则点开确认框时它算说完后的第一个界面，留到确认框下面。
	# UX-013：银行子命令（如还清贷款后的月息 10% 提醒）退回根菜单时，常驻账本已在场，不把旧子命令尾巴挂在高亮的存款行下。
	var plate: String = ui.facility_view.nameplate.text
	if current.facility == &"bank" and view == "facility.bank|menu" and not text_box.speaking():
		_facility_line.reset()
	var keep_line: bool = _facility_line.update(place, text_box.speaking(), view, plate)
	var snapshot: Array = [
		ctx.state.get_instance_id(),
		current.facility,
		current.port_id,
		cal.year_offset,
		cal.month,
		cal.day,
		cal.tick,
		ctx.state.player.money,
		port_name,
		port_text,
		locale,
		UiScale.factor,
		viewport,
		safe,
		reserved,
		ui.menu_id,
		ui._kind,
		ui.active,
		text_box.active
	]
	if snapshot == _facility_snapshot or (quit_prompt != null and quit_prompt.visible):  # RC-257
		return
	_facility_snapshot = snapshot
	FacilityChrome.open_place(self, current, definition, port_name, port_text)
	facility.settings_button.tooltip_text = ui.label(TextRef.ui("preferences.menu_entry"))
	facility.ship_summary = _ship_summary
	var line: String = text_box.rendered if keep_line and not text_box.active else ""
	var line_theme: Theme = (
		_dialogue_theme(facility.layout_scale()) if ui._root.theme != null else null
	)
	line = facility.fitting_line(line, line_theme, text_box.normal_ink)
	var speaking := text_box.active or not line.is_empty()
	facility.dialogue.visible = not facility.dialogue.choosing() and speaking
	facility.show_line(line, line_theme, text_box.normal_ink)
	if is_instance_valid(preference_button):
		_sync_gear()
		_layout_preferences()
	FacilityChrome.show_hints(facility, FacilityChrome.hints(ui))
	ui._layout()
	if facility.visible and text_box.active:
		text_box._panel.theme = _dialogue_theme(facility.layout_scale())
	facility.fit_text(text_box)


## 时钟刻只更新文字；字体/皮肤跟随共同设计倍率缓存，不反复解码纹理。
func _dialogue_theme(scale: float) -> Theme:
	var base: Theme = ui._root.theme
	var font_id: int = base.default_font.get_instance_id() if base.default_font != null else 0
	var key: String = (
		"%d:%s:%s:%d" % [base.get_instance_id(), scale, UiScale.device_factor, font_id]
	)
	if _facility_dialogue_theme != null and key == _facility_dialogue_key:
		return _facility_dialogue_theme
	_facility_dialogue_key = key
	_facility_dialogue_theme = UiSkin.facility_theme(base, scale).duplicate() as Theme
	_facility_dialogue_theme.default_font_size = ceili(
		maxf(20.0 * scale, 12.0 * UiScale.device_factor)
	)
	# §6.1：对话框底由设施视图画（dialog.frame）；文字区内边距 左 40、上 32（1920 像素）。
	var area: StyleBoxEmpty = StyleBoxEmpty.new()
	var k: float = scale / 1.5
	area.set_content_margin(SIDE_LEFT, roundi(40.0 * k))
	area.set_content_margin(SIDE_RIGHT, roundi(40.0 * k))
	area.set_content_margin(SIDE_TOP, roundi(32.0 * k))
	area.set_content_margin(SIDE_BOTTOM, roundi(16.0 * k))
	_facility_dialogue_theme.set_stylebox(&"panel", &"PanelContainer", area)
	return _facility_dialogue_theme
