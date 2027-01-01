extends "res://tests/test_case.gd"
## Nothing at the kerb stands in the stairs of the subway ([GroundOpenings]): waiting taxis and
## their signs ([TaxiView]), parked cars ([ParkedSpotFilter]), charging posts.

const MAPS := "res://resources/karten"
const ONE := [Vector2(-2.0, -7.0), Vector2(2.0, -7.0), Vector2(2.0, 4.5), Vector2(-2.0, 4.5)]


func test_taxis_move_along_or_stay_away() -> void:
	var slots: Array = []
	for i: int in 3:
		slots.append({"x": 0.0, "z": 6.5 - 6.5 * i, "yaw": 0.0})
	var stand := {"id": "t1", "x": 2.0, "z": 10.0, "yaw": -PI * 0.5, "plaetze": slots}
	var stairs := PackedVector2Array()
	for z: int in range(-7, 5):
		for x: int in range(-2, 3):
			stairs.append(Vector2(x, z))
	var spots := TaxiView.free_spots(stand, stairs)
	assert_true(spots.size() > 0 and spots.size() < 3, "some stay: %d" % spots.size())
	for i: int in spots:
		assert_true(_clear(spots[i], 0.0, ONE), "taxi %d at %s" % [i, spots[i]])
	assert_eq(TaxiView.free_spots(stand, PackedVector2Array()).size(), 3, "no stairs")


func test_the_tool_warns_beside_an_entrance_only() -> void:
	var map := MapData.new()
	assert_false(StopTool.stairs_near(map, {"art": "taxi", "x": 0.0, "z": 0.0, "rot": 0.0}))


func test_kerb_of_every_map_keeps_off_the_stairs() -> void:
	if not MobilNet.available():
		return
	var before := MapSource.active_dir
	for dir: String in DirAccess.get_directories_at(MAPS):
		if FileAccess.file_exists("%s/%s/karte.json" % [MAPS, dir]):
			MapSource.active_dir = "%s/%s" % [MAPS, dir]
			_check_map(dir)
	MapSource.active_dir = before
	GroundOpenings.use(MapSource.map_for(MapSource.LEGACY_PLAN))


func _check_map(dir: String) -> void:
	var map := MapSource.map_for(MapSource.LEGACY_PLAN)
	GroundOpenings.use(map)
	var stairs := GroundOpenings.outlines()
	if stairs.is_empty():
		return
	var plan := StreetPlanData.load_file(MapSource.LEGACY_PLAN, GroundHeight.new())
	var net := MobilNet.of(StreetGraph.build(plan), [], plan)
	var posts := PackedVector2Array([Vector2.ZERO])
	var points := TaxiView.with_stairs(posts)
	assert_true(points.size() > 1, "%s has stairs" % dir)
	assert_eq(posts.size(), 1, "the posts of the citizens stay as they are")
	net.set_kerb_blocked(points)
	var cars := net.parked_cars(0.0, OwnCarRules.PARK_SEED, 100.0)
	assert_true(cars.size() > 0, "%s has parked cars" % dir)
	var bad := PackedStringArray()
	for hole: PackedVector2Array in stairs:
		for c: Dictionary in cars:
			if not _clear(Vector2(c["x"], c["z"]), float(c["yaw"]), hole):
				bad.append("car %s %s" % [c["x"], c["z"]])
		for s: Dictionary in net.taxi_stands():
			var spots := TaxiView.free_spots(s, points)
			for i: int in spots:
				if not _clear(spots[i], float(s["plaetze"][i]["yaw"]), hole):
					bad.append("taxi %s" % spots[i])
			if Geometry2D.is_point_in_polygon(TaxiView.sign_spot(s, points), hole):
				bad.append("sign %s" % s["id"])
		for s: Dictionary in net.stations():
			if Geometry2D.is_point_in_polygon(Vector2(s["x"], s["z"]), hole):
				bad.append("charging post %s" % s["id"])
	assert_eq(bad, PackedStringArray(), dir)


## Does a car at [param at] facing [param yaw] stay off [param hole]?
static func _clear(at: Vector2, yaw: float, hole: PackedVector2Array) -> bool:
	var f := Vector2(sin(yaw), cos(yaw)) * 2.3
	var r := Vector2(-f.y, f.x).normalized() * 0.9
	var car := PackedVector2Array([at + f + r, at + f - r, at - f - r, at - f + r])
	return Geometry2D.intersect_polygons(car, hole).is_empty()
