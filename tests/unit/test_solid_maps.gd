extends "res://tests/test_case.gd"
## Nothing solid stands on a roadway of any shipped map: a car driven along every lane touches
## neither a house nor lamps, fences or furniture (the city as on the server).

const MAPS := "res://resources/karten/"
const MAX_STEPS := 400
## Half width and half length of a car (m), without the mirrors.
const HALF := Vector2(0.85, 2.0)
## Distance between two places (m).
const STEP := 2.0


func after_each() -> void:
	MapSource.active_dir = ""
	MapSource.reset()


func test_roadways_of_all_maps_are_free() -> void:
	if not ClassDB.class_exists(SolidWorld.NATIVE):
		return
	for map: String in DirAccess.get_directories_at(MAPS):
		if not FileAccess.file_exists(MAPS + map + "/karte.json"):
			continue  # streets only, cannot be played
		var city := _city(MAPS + map)
		assert_eq(MapSource.last_error, "", "%s geladen" % map)
		var bad := _touched(city)
		print("    %s: %d zu: %s" % [map, bad.size(), ", ".join(bad.slice(0, 20))])
		assert_true(bad.is_empty(), "%s: %d Stellen auf Fahrbahnen zu" % [map, bad.size()])
		city.free()


static func _city(dir: String) -> ServerCity:
	var city := ServerCity.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(city)
	city.build(dir, func() -> float: return 12.0)
	for i: int in MAX_STEPS:
		if city.life.pending_units() == 0:
			break
		city.life.finish_step()
	return city


static func _touched(city: ServerCity) -> PackedStringArray:
	var out: PackedStringArray = []
	var net := city.life.router.net
	for i: int in net.lane_indices():
		var s := 0.0
		while s < net.pieces[i].length:
			var p := net.point_at(i, s)
			var d := net.heading_at(i, s)
			var hit := city.life.solids.bump(Vector3(p.x, p.z, atan2(d.x, d.y)), HALF, p.y)
			if not hit.is_empty():
				out.append("%d@%.0f %s %s" % [i, s, p.round(), _name_of(city, hit)])
			s += STEP
	return out


## The house next to the touched point of [param hit], if there is one.
static func _name_of(city: ServerCity, hit: PackedFloat32Array) -> String:
	var at := Vector2(hit[4], hit[5])
	for p: GlbPlacement in city.buildings:
		for part: PackedVector2Array in p.outlines():
			for grown: PackedVector2Array in Geometry2D.offset_polygon(part, 0.3):
				if Geometry2D.is_point_in_polygon(at, grown):
					return p.group + "/" + p.model
	return "?"
