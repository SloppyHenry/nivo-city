extends "res://tests/test_case.gd"
## The city plan keeps the stairs of the subway free: parks, squares, houses, painted green.

const PLAN := CityBuildings.PLAN


func after_each() -> void:
	MapSource.reset()
	MetroLayout.forget()
	GroundOpenings.use(null)


## Puts a station into Neontal (only in memory): middle, direction of the axis, modules.
func _station(at: Vector2, h: float, modules: int) -> void:
	var exits := ["a", "b", "c", "d"].map(
		func(p: String) -> Dictionary: return {"platz": p, "art": "treppe"}
	)
	var hall := {"id": 1, "name": "Probe", "x": at.x, "z": at.y, "y": -5.95, "h": h}
	hall.merge({"art": "flach", "module": modules, "wand": "fliesen", "aufgaenge": exits})
	var map := MapSource.map_for(PLAN)
	map.metro = {"linien": [], "bahnhoefe": [hall], "strecken": []}
	MetroLayout.forget()
	GroundOpenings.forget()
	MapSource.map_for(PLAN)
	assert_eq(GroundOpenings.count(), 4)


func _on_stairs(list: Array[GlbPlacement]) -> int:
	return list.size() - GroundOpenings.keep_off(list).size()


## [param plan] builds something on the stairs unless it knows them.
func _check(at: Vector2, h: float, modules: int, plan: Callable) -> void:
	var before: Array[GlbPlacement] = plan.call()
	_station(at, h, modules)
	assert_true(_on_stairs(before) > 0, "Probe trifft nichts")
	var after: Array[GlbPlacement] = plan.call()
	assert_eq(_on_stairs(after), 0)
	assert_true(after.size() > before.size() / 2, "der Rest bleibt stehen")


func test_outline_covers_opening_railing_and_way() -> void:
	_station(Vector2(-316, 253), 0.4, 4)
	var shaft := MetroLayout.active().shafts[0]
	var one := GroundOpenings.outlines()[0]
	for p: Vector3 in GroundOpenings.railing(shaft.xf):
		assert_true(Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), one))
	var way := shaft.xf * Vector3(0, 0, -MetroLayout.OPENING.y * 0.5 - 2.5)
	assert_true(Geometry2D.is_point_in_polygon(Vector2(way.x, way.z), one))
	var beside := shaft.xf * Vector3(3, 0, 0)
	assert_false(Geometry2D.is_point_in_polygon(Vector2(beside.x, beside.z), one))


func test_park_keeps_off() -> void:
	var none: Array[GlbPlacement] = []
	var plan := func() -> Array[GlbPlacement]: return CityBuildings.plan_parks(PLAN, none)
	_check(Vector2(-316, 253), 0.4, 4, plan)


func test_square_keeps_off() -> void:
	var none: Array[GlbPlacement] = []
	var plan := func() -> Array[GlbPlacement]: return CityBuildings.plan_plaza_props(PLAN, none)
	_check(Vector2(-300, -60), 0.0, 2, plan)


func test_houses_keep_off() -> void:
	var plan := func() -> Array[GlbPlacement]: return CityBuildings.plan_all(PLAN)
	_check(Vector2(-380, -198), 0.0, 4, plan)


## Painted green areas get no plants on the stairs, and their ground opens there.
func test_painted_green_keeps_off() -> void:
	var area := {"shape": "polygon", "ground": "wiese", "density": 8.0, "min_dist": 2.0, "seed": 3}
	area["points"] = [[500, -140], [620, -140], [620, -60], [500, -60]]
	area["mix"] = {"pflanzen/busch_rund": 1.0}
	MapSource.map_for(PLAN).greenery_areas.append(area)
	var none: Array[GlbPlacement] = []
	var before := GreeneryPlacements.placements(PLAN, none)
	_station(Vector2(560, -100), 0.0, 4)
	assert_true(_middles_on_stairs(before) > 0, "Probe trifft nichts")
	var after := GreeneryPlacements.placements(PLAN, none)
	assert_true(after.size() > 100)
	assert_eq(_middles_on_stairs(after), 0)
	var mesh := GreeneryPlacements.ground_mesh([area] as Array[Dictionary])
	assert_almost_eq(_area(mesh), 120.0 * 80.0 - 4.0 * 2.5 * 7.5, 0.5)


func _middles_on_stairs(list: Array[GlbPlacement]) -> int:
	var out := 0
	for p: GlbPlacement in list:
		var at := Vector2(p.transform.origin.x, p.transform.origin.z)
		for one: PackedVector2Array in GroundOpenings.outlines():
			out += int(Geometry2D.is_point_in_polygon(at, one))
	return out


func _area(mesh: ArrayMesh) -> float:
	var faces := mesh.get_faces()
	var out := 0.0
	for i: int in range(0, faces.size(), 3):
		out += (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).length() * 0.5
	return out
