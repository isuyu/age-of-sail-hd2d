# 需求：REQ-M13-PRESENT   验收：ACC-X-DEVICE、ACC-M13-PRESENT
# 用实际船模、海图材质和天气验证预热组合，不要求首块包含港口、浮冰或山石。
extends GutTest

const ROOT: String = "res://content/art/hd2d/sea/chunks"


func _rig(sea: Hd2dSeaView) -> Hd2dSeaPipelinePrewarm:
	add_child_autofree(sea)
	sea.configure(null, ArtResolver.new())
	sea._configure_weather()
	var shared := Hd2dSeaShared.new(Hd2dSeaChunkSource.new(ROOT))
	shared.quality = Hd2dSeaQuality.new(true)
	assert_true(shared.load_all())
	var chunk := Hd2dSeaChunk.new()
	autofree(chunk)
	chunk._shared = shared
	chunk.ground_mat = ShaderMaterial.new()
	chunk.ground_mat.shader = Hd2dSeaShared.GROUND_SHADER
	chunk.water_mat = ShaderMaterial.new()
	chunk.water_mat.shader = Hd2dSeaShared.WATER_SHADER
	sea.ground.terrain = Hd2dSeaTerrain.new()
	sea.ground.terrain.shared = shared
	sea.ground.terrain.source = shared.source
	sea.ground.add_child(sea.ground.terrain)
	sea.ground.terrain.set_process(false)
	var rig := Hd2dSeaPipelinePrewarm.new()
	rig.mount(sea, chunk)
	return rig


func test_rig_formats_and_real_materials() -> void:
	var sea := Hd2dSeaView.new()
	var rig: Hd2dSeaPipelinePrewarm = _rig(sea)
	assert_same(rig.get_parent(), sea.stage.camera())
	assert_eq(rig.scale, Vector3.ONE * 0.01)
	var shaders: Array[Shader] = []
	for item: GeometryInstance3D in rig.find_children("*", "GeometryInstance3D", true, false):
		assert_eq(item.extra_cull_margin, 16384.0)
		for mat: Material in [item.material_override, item.material_overlay]:
			if mat is ShaderMaterial:
				shaders.append((mat as ShaderMaterial).shader)
	for item: Control in rig.find_children("*", "Control", true, false):
		if item.material is ShaderMaterial:
			shaders.append((item.material as ShaderMaterial).shader)
	for shader: Shader in [
		Hd2dSeaShared.GROUND_SHADER,
		Hd2dSeaShared.WATER_SHADER,
		Hd2dPortMarkerLayer.PLAQUE_GLOW_SHADER,
		Hd2dSeaWeatherFx.FOG_SHADER,
		Hd2dSeaWeatherFx.SHEET_SHADER,
		WindPennant.CLOTH,
	]:
		assert_has(shaders, shader, shader.resource_path)
	for name: String in ["Trees", "Peaks", "Floes"]:
		var group := rig.get_node(name) as MultiMeshInstance3D
		assert_eq(group.multimesh.use_colors, name == "Trees")
		assert_eq(group.multimesh.instance_count, 1)
	for part: String in ["Ground", "House"]:
		var village := rig.get_node("Village/" + part) as MeshInstance3D
		var mat := village.material_override as ShaderMaterial
		assert_same(mat.shader, Hd2dSeaVillageLayer.SHADER)
		assert_eq(mat.render_priority, 0 if part == "Ground" else 1)
	var pool := rig.get_node("LampPool") as MeshInstance3D
	var glow := pool.get_active_material(0) as ShaderMaterial
	assert_same(glow.shader, Hd2dPortMarkerLayer.POOL_SHADER)
	assert_true(pool.visible)
	assert_true(rig.has_node("Lantern"))
	assert_true((rig.get_node("Rain") as GPUParticles3D).emitting)
	assert_true(rig.has_node("Ship/Model"))
	assert_true(rig.has_node("FadingShip/Model"))
	assert_eq((rig.get_node("FadingShip") as Hd2dSeaShip).opacity, 0.5)
	assert_true(sea.ground.shoal.is_warmed(true) or sea.ground.shoal.has_node("OceanWarmBatch"))
	assert_true(Hd2dSeaPipelinePrewarm.pending(sea))
	rig._drawn()
	assert_true(Hd2dSeaPipelinePrewarm.pending(sea))
	rig._drawn()
	assert_false(Hd2dSeaPipelinePrewarm.pending(sea))
	assert_false(rig.visible)
	assert_false((rig.get_node("Rain") as GPUParticles3D).emitting)
	assert_false((rig.get_node("Lightning") as Sprite3D).is_visible_in_tree())
	for sample: Control in rig.find_children("*", "Control", true, false):
		assert_false(sample.visible)
		assert_eq(sample.size, Vector2(2, 1))
	assert_false(sea.weather_fx._rain.emitting)
	assert_false(sea.weather_fx._sheet.visible)
	assert_false(sea.weather_fx._fog.visible)
	assert_false(sea.weather_fx._bolt.visible)
	Hd2dSeaPipelinePrewarm.revealed(sea)
	assert_false(is_instance_valid(rig))
	assert_false(sea.has_meta(Hd2dSeaPipelinePrewarm.META))
	assert_false(sea.stage.camera().has_node("SeaWarmRig"))


func test_timeout_releases_rig_without_waiting_for_render_server() -> void:
	var sea := Hd2dSeaView.new()
	var rig: Hd2dSeaPipelinePrewarm = _rig(sea)
	rig._start -= Hd2dSeaPipelinePrewarm.FRAME_CAP
	assert_false(Hd2dSeaPipelinePrewarm.pending(sea))
	assert_false(is_instance_valid(rig))
	Hd2dSeaPipelinePrewarm.finish(sea)
	assert_false(sea.stage.camera().has_node("SeaWarmRig"))
