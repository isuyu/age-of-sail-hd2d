# 导出补丁生效后的街屋尺寸供 world.py 选型，绝不写入地图。
extends SceneTree


func _initialize() -> void:
	call_deferred("_collect")


func _collect() -> void:
	var art := ArtResolver.new("user://missing")
	var rows: Array = []
	for id: int in 130:
		var g := CityPortBuild.geometry(OS.get_environment("NEWKOUKAI2_DATA"), id, art)
		var scene := g.build()
		for h: Hd2dCityHouses.House in g.houses.houses:
			var entry: Dictionary = h.get_meta(Hd2dCityHouseModels.META)
			var kind := -1
			for d: Dictionary in g.map.doors:
				var dx: int = d.x
				var dy: int = d.y
				var facility: int = d.building_id
				var p := Vector2i(dx, dy)
				if (
					Hd2dCitySigns.is_valid_door(g.map, p, facility)
					and g.houses._covered.get(g.door_face(p)) == h
				):
					kind = facility
					break
			var axis := Hd2dCityFrontage.axis(h, g.cell_size)
			rows.append(
				[
					g.region,
					g.map.map_id,
					h.x0,
					h.z0,
					h.x1,
					h.z1,
					axis,
					kind,
					Hd2dCityHouseModels.pick(h, entry),
					minf(999, Hd2dCityFrontage.limit(h, g))
				]
			)
		scene.free()
		await process_frame
	var out := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	out.store_string(JSON.stringify(rows))
	out.close()
	quit()
