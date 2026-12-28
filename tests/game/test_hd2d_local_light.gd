# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：补给港中日（主导 2026-11-13）：效果图暖色斜阳、阴影深，实拍平光偏白。光照预设按时辰照选、LUT 照套，
# 再按 light_presets.json 的 local.maps.{地图号}.{文化区} 按比例修正
# （Hd2dLightPreset.tweaked、Hd2dStage.apply_local）；
# 地面按 paving 的 ground_tint 乘色（Hd2dCityGround）。
extends GutTest

const SUPPLY_MAP: int = 100


func test_local_tweak_scales_presets() -> void:
	var presets: Dictionary = Hd2dSceneDesc.new().lights()
	for region: StringName in [&"china", &"japan"]:
		var tweak: Dictionary = Hd2dLightPreset.local_tweak(presets, SUPPLY_MAP, region)
		assert_false(tweak.is_empty(), "%s 补给港有本地修正" % region)
		var day: Hd2dLightPreset = Hd2dLightPreset.from_desc(presets, &"day")
		var tuned: Hd2dLightPreset = day.tweaked(tweak)
		assert_lt(tuned.ambient_energy, day.ambient_energy, "%s 环境光降" % region)
		assert_gt(tuned.sun_energy, day.sun_energy, "%s 主光增强" % region)
		assert_eq(tuned.key, day.key, "%s 时辰键不变" % region)
		assert_eq(tuned.lut_main(), day.lut_main(), "%s LUT 照用本时辰的" % region)
	assert_true(Hd2dLightPreset.local_tweak(presets, 1, &"north_europe").is_empty(), "普通港无修正")
	var day: Hd2dLightPreset = Hd2dLightPreset.from_desc(presets, &"day")
	assert_eq(day.tweaked({}), day, "空修正原样返回")


func test_stage_apply_local_and_reset() -> void:
	var stage: Hd2dStage = Hd2dStage.new()
	add_child_autofree(stage)
	stage.configure({"post": {"contrast": 1.1}, "fog": {"density": 0.01}})
	stage.apply_local({"contrast": 1.2, "saturation": 1.1, "fog_scale": 0.5})
	assert_almost_eq(stage.environment.adjustment_contrast, 1.32, 0.001, "对比按比例")
	assert_almost_eq(stage.environment.adjustment_saturation, 1.1, 0.001, "饱和")
	assert_almost_eq(stage.environment.fog_density, 0.005, 0.0001, "雾浓按比例")
	assert_true(stage.environment.adjustment_enabled, "色彩校正打开")
	stage.apply_local({})
	assert_almost_eq(stage.environment.adjustment_contrast, 1.1, 0.001, "还原对比")
	assert_almost_eq(stage.environment.adjustment_saturation, 1.0, 0.001, "还原饱和")
	assert_almost_eq(stage.environment.fog_density, 0.01, 0.0001, "还原雾浓")


func test_ground_tint_reaches_material() -> void:
	var image: Image = Image.create(2, 2, false, Image.FORMAT_RGB8)
	var surfaces: Array[Texture2D] = []
	var node: MeshInstance3D = Hd2dCityGround.build(
		image, image, surfaces, Vector2(2, 2), 2.0, Color("#e2dccf")
	)
	var material: ShaderMaterial = node.material_override as ShaderMaterial
	var tint: Color = material.get_shader_parameter(&"ground_tint")
	assert_true(tint.is_equal_approx(Color("#e2dccf")), "地面乘色进材质")
	node.free()
	var rules: Dictionary = Hd2dSceneDesc.section(Hd2dSceneDesc.new().city_props(), "paving")
	var regions: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(rules, "map_regions"), "100"
	)
	for region: String in ["china", "japan"]:
		var keys: Dictionary = Hd2dSceneDesc.section(regions, region)
		assert_false(Hd2dSceneDesc.text(keys, "ground_tint", "").is_empty(), "%s 配了地面乘色" % region)


## 城内提灯照到浅色头发时，高光趋白不能反而跌回暗蓝。横条内每 32 列为一个蓝色切片。
func test_city_night_highlights_preserve_luminance_order() -> void:
	var original := Image.new()
	var png := FileAccess.get_file_as_bytes("res://content/art/hd2d/light/night.png")
	assert_eq(original.load_png_from_buffer(png), OK)
	assert_eq(original.get_size(), Vector2i(1024, 32))
	var strip := original.duplicate() as Image
	Hd2dStage._warm_highlights(strip)
	var drop := Vector3.ZERO
	var changed_dark := 0
	for blue: int in 32:
		for red: int in 32:
			var x := blue * 32 + red
			for green: int in 32:
				var color := strip.get_pixel(x, green)
				if red <= 0.43 * 31 and color != original.get_pixel(x, green):
					changed_dark += 1
				var luma := color.get_luminance()
				if red > 0:
					drop.x = maxf(drop.x, strip.get_pixel(x - 1, green).get_luminance() - luma)
				if green > 0:
					drop.y = maxf(drop.y, strip.get_pixel(x, green - 1).get_luminance() - luma)
				if blue > 0:
					drop.z = maxf(drop.z, strip.get_pixel(x - 32, green).get_luminance() - luma)
	assert_lte(drop[drop.max_axis_index()], 0.01, "红、绿、蓝三轴最大亮度跌落 %s" % drop)
	assert_eq(changed_dark, 0, "低红通道月光保持原夜色表")
	var window := strip.get_pixel(7 * 32 + 31, 19)
	var rgb := Vector3(window.r, window.g, window.b)
	assert_almost_eq(rgb, Vector3(31, 19, 7) / 31.0, Vector3.ONE * 0.01, "暖橙窗光")
	assert_gt(strip.get_pixel(27 * 32 + 31, 29).get_luminance(), 0.9, "暖白高光")
