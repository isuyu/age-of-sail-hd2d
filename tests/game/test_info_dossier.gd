# 验收：无（菜单盘点改动点 C，用户 2026-11-05 定信息窗版式 B）
extends GutTest


func test_split_row_separates_label_and_value() -> void:
	assert_eq(InfoDossierView.split_row("统御力 78"), PackedStringArray(["统御力", "78"]))
	assert_eq(InfoDossierView.split_row("年龄: 18岁"), PackedStringArray(["年龄", "18岁"]))
	assert_eq(InfoDossierView.split_row("耐久度   80/ 80"), PackedStringArray(["耐久度", "80 / 80"]))
	assert_eq(InfoDossierView.split_row("统御力　78"), PackedStringArray(["统御力", "78"]), "全角空格")
	assert_eq(InfoDossierView.split_row("提督"), PackedStringArray(["提督", ""]), "没有数值的行整句当标签")


func test_two_experience_rows_say_which_is_which() -> void:
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	await wait_process_frames(2)
	host.text_service = TextService.load_from("res://content/text")
	var value: TextRef = TextRef.ui("common.yes")
	var sailing: PackedStringArray = host.info_dossier._split({"key": &"nav_exp", "value": value})
	var fighting: PackedStringArray = host.info_dossier._split(
		{"key": &"battle_exp", "value": value}
	)
	assert_eq(sailing[0], "航海经验")
	assert_eq(fighting[0], "战斗经验")


func test_detail_hints_and_nearest_enabled_fallback() -> void:
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	await wait_process_frames(2)
	host.text_service = TextService.load_from("res://content/text")
	for key: String in ["", "goal.switch_person", "goal.switch_ship"]:
		var rows: Array = HdKeyHints.detail_sets(host, key)[&"keyboard"]
		assert_eq(rows.size(), 2 if key.is_empty() else 3)
		assert_false(str(rows).contains("选择"))
		assert_eq(str(rows[-2][2]), "收起")
	var menu: PickListSpec = PickListSpec.new()
	for value: int in [9, 4, 13, 20]:
		menu.options.append(MenuOption.make(value, null))
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	cursor.remember(menu, 13)
	menu.options.remove_at(2)
	cursor.restore(menu)
	assert_eq(menu.focus_value, 20)
	menu.options[2].enabled = false
	cursor.restore(menu)
	assert_eq(menu.initial_focus, 4)
	menu.options.clear()
	cursor.restore(menu)
	assert_eq(menu.focus_value, -1)


func test_full_width_person_fields_use_original_projection_arguments() -> void:
	var host := GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	var state := GameState.new()
	var person := Person.new()
	for key: StringName in InformationProjection.ABILITIES:
		person.set(key, 100)
	person.age = 100
	person.nav_level = 100
	person.battle_level = 100
	person.nav_exp = 32767
	person.battle_exp = 32768
	state.persons.append(person)
	state.party = PartyState.new()
	state.party.person_ids.append(person.id)
	state.party.wages_tens.append(255)
	var service := FleetService.new(state, null, EventBus.new())
	var sheet: Dictionary = service.get_person_info(person.id, false)
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		var trad := locale == &"zh_Hant"
		var labels := ["統御力", "航海術", "知識", "直覺"] if trad else ["统御力", "航海术", "知识", "直觉"]
		var words: Dictionary = {
			String(InformationText.message(0x385).id): "工資/ 金幣{0:3d}枚" if trad else "工资/ 金币{0:3d}枚"
		}
		for i: int in labels.size():
			words[String(InformationProjection.ABILITY_LABELS[i])] = labels[i]
		host.text_service.add_pack_texts({String(locale): words})
		host.text_service.set_locale(locale)
		var checked := 0
		for field: Dictionary in sheet.fields:
			var key: StringName = field.key
			var ref: TextRef = field.value
			if key in InformationProjection.ABILITIES:
				var index := InformationProjection.ABILITIES.find(key)
				var title := host.label(TextRef.of(InformationProjection.ABILITY_LABELS[index]))
				assert_eq(ref.id, InformationText.main(0x47adc).id)
				assert_eq(host.info_dossier._split(field), PackedStringArray([title, "100"]))
			elif key == &"age":
				assert_eq(host.info_dossier._split(field)[1], "100 歲" if trad else "100 岁")
			elif key in [&"nav_level", &"battle_level"]:
				assert_eq(host.info_dossier._split(field)[1], "100")
			elif key in [&"nav_exp", &"battle_exp"]:
				assert_eq(
					host.info_dossier._split(field)[1], "32767" if key == &"nav_exp" else "-32768"
				)
			elif key == &"wage":
				assert_eq(ref.args, [2550])
				assert_eq(
					host.info_dossier._split(field),
					PackedStringArray(
						["工資" if trad else "工资", host.label(DisplayFormat.purse(2550))]
					)
				)
			else:
				continue
			checked += 1
		assert_eq(checked, 13)
