# 验收：无（RC-351 王宫大臣立绘与像章，界面新增）
# 王宫进门与设施台词是大臣说的——原版 8F03 不画头像；用户 11-21 定给大臣新画立绘与像章，
# 进门显示大臣、谒见时换国王；大臣图没入库时不显示立绘与像章，只留“大臣”名牌。
extends GutTest

const KING: StringName = &"original:portrait:20"


func _palace(art: ArtResolver) -> FacilityView:
	var view: FacilityView = FacilityView.new()
	add_child_autofree(view)
	view.monarch_id = KING
	view.open_facility(art, &"palace", 0, "里斯本", "王宫", "", 0, &"original:port:0", "大臣")
	return view


func test_entry_without_minister_art_shows_no_king() -> void:
	var view: FacilityView = _palace(ArtResolver.new("user://rc351_none", "user://none"))
	assert_eq(view.clerk_id, &"", "大臣图没入库：进门不画人物")
	assert_false(view.clerk.visible, "不配国王胸像")
	assert_eq(view.medallion_portrait(), &"", "像章也不配国王的脸")


func test_audience_switches_to_king_and_back() -> void:
	var view: FacilityView = _palace(ArtResolver.new("user://rc351_none", "user://none"))
	view.palace_audience = true
	assert_eq(view.clerk_id, KING, "谒见：换成国王")
	view.palace_audience = false
	assert_eq(view.clerk_id, &"", "拉回王宫根菜单：换回大臣（未入库则空）")


func test_minister_key_is_reserved_per_tileset() -> void:
	var art: ArtResolver = ArtResolver.new()
	var view: FacilityView = _palace(art)
	var key: StringName = FacilityView.clerk_key(art, "palace_minister", 0, &"original:port:0")
	assert_eq(key, &"modern:clerk:palace_minister:0", "大臣专用图键：modern:clerk:palace_minister:<图块组>")
	if FacilityView.indexed(art, key):
		assert_eq(view.clerk_id, key, "大臣图入库：进门显示大臣")
	else:
		assert_eq(view.clerk_id, &"", "大臣图未入库：进门不画人物")


func test_audience_flag_resets_outside_palace() -> void:
	var view: FacilityView = _palace(ArtResolver.new("user://rc351_none", "user://none"))
	view.palace_audience = true
	view.open_facility(ArtResolver.new(), &"church", 0, "里斯本", "教会", "", 0, &"original:port:0")
	assert_false(view.palace_audience, "离开王宫：谒见状态清掉")


func test_privateer_review_and_grant_follow_speaker_during_audience() -> void:
	var view := _palace(ArtResolver.new())
	var minister := view.clerk_id
	assert_false(minister.is_empty())
	view.set_dialog_speaker(true, "国王", KING)
	assert_eq(view.clerk_id, KING)
	# 当前页未翻走时，关窗也要保留君主名牌和立绘。
	view.page_token = func() -> int: return 453
	view.set_dialog_speaker(false, "")
	await wait_process_frames(2)
	assert_eq(view.clerk_id, KING)
	assert_eq(view.nameplate.text, "国王")
	# 私掠 866、867、868 和 869 都走无人物窗的大臣对白。
	view.page_token = func() -> int: return 867
	await wait_process_frames(2)
	assert_eq(view.nameplate.text, "大臣")
	assert_eq(view.clerk_id, minister)
	assert_eq(view.medallion_portrait(), minister)
	view.set_dialog_speaker(true, "国王", KING)
	assert_eq(view.nameplate.text, "国王")
	assert_eq(view.clerk_id, KING, "正式授证时恢复君主")
	var advisor := &"original:portrait:7"
	view.set_dialog_speaker(true, "参谋", advisor)
	assert_eq(view.nameplate.text, "参谋")
	assert_eq(view.medallion_portrait(), advisor, "已有证或钱不够时保留参谋像章")
	assert_ne(view.clerk_id, KING)
