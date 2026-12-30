extends "res://tests/test_case.gd"
## The car parks in the city ([ParkingModels], [ParkingDecks], [ParkingWorld]): map editor,
## levels, walls instead of a solid block, barriers, signs, machines and the open ground. Which
## bays and levels can be reached is tested in Rust (`decks/tests.rs`).

const LOT := "parken/park_lot_city"
const GARAGE := "parken/park_garage_multi"
const CELLAR := "parken/park_underground_entry"
const AT := Vector3(40.0, 1.0, -20.0)


static func _placed(key: String, rot: float = 90.0) -> GlbPlacement:
	var entry := {"key": key, "x": AT.x, "z": AT.z, "rot": rot}
	var out := BuildingOverrides.to_placement(entry, BuildingAssets.rect(key))
	out.transform.origin.y = AT.y
	return out


func _ready_to_run() -> bool:
	return ClassDB.class_exists(ParkingDecks.NATIVE) and ClassDB.class_exists(ParkingSites.NATIVE)


static func _raise(key: String) -> Array:
	var list: Array[GlbPlacement] = [_placed(key)]
	var solids := SolidWorld.create()
	solids.add_placed(list)
	ParkingDecks.raise(solids, list)
	return [solids, list]


func _clean() -> void:
	var none: Array[GlbPlacement] = []
	ParkingDecks.raise(null, none)
	GroundOpenings.use_buildings(none)


func test_all_car_parks_are_offered_in_the_editor() -> void:
	var all: Array = BuildingCatalog.known_lists().map(
		func(d: Dictionary) -> Array: return d.keys()
	)
	assert_true(str(all).contains(ParkingModels.AREA), "tab for the car parks")
	assert_true(BuildingCatalog.CATEGORIES.has(ParkingModels.CATEGORY), "category")
	for key: String in ParkingModels.NAMES:
		assert_true(BuildingAssets.exists(key), "%s is there" % key)
		assert_true(BuildingCatalog.label_of(key) == ParkingModels.NAMES[key], "name of %s" % key)
		assert_true(ParkingSites.known(_placed(key)), "%s has bays" % key)
	assert_true(ParkingModels.is_part("parken/park_underground_interior"), "the cellar comes along")


func test_levels_are_found_from_where_somebody_stands() -> void:
	if not _ready_to_run():
		return
	_raise(GARAGE)
	var p := _placed(GARAGE).transform * Vector3(0.0, 0.0, -4.0)
	for level: int in 5:
		var y := AT.y + 0.05 + 3.5 * level
		var found := ParkingDecks.height_at(p.x, p.z, y + 0.3)
		assert_true(absf(found - y) < 0.03, "level %d at %.2f" % [level, found])
	assert_true(
		absf(ParkingDecks.height_at(p.x, p.z, INF) - AT.y - 14.05) < 0.03, "roof from above"
	)
	assert_true(is_nan(ParkingDecks.height_at(p.x + 300.0, p.z, AT.y)), "nothing outside")
	var low := Vector3(p.x, AT.y + 1.5, p.z)
	assert_true(ParkingDecks.free_share(low, low + Vector3(0.1, 5.0, 0.0)) < 0.6, "ceiling")
	_clean()


func test_a_car_drives_in_and_only_the_lowered_boom_stops_it() -> void:
	if not _ready_to_run():
		return
	var made := _raise(LOT)
	var solids: SolidWorld = made[0]
	var world := ParkingWorld.new()
	world.solids = solids
	world.place(made[1])
	assert_true(world.views.size() == 1, "one site")
	var view := world.views[0]
	var xf := view.transform
	var gate := xf * Vector3(6.1, 0.0, -6.4)
	assert_true(
		view.gates.size() == 2 and view.gates[0].distance_to(gate) < 0.1, "place of the barrier"
	)
	var yaw := xf.basis.get_euler().y
	var pose := Vector3(gate.x, gate.z, yaw)
	var half := Vector2(1.0, 2.3)
	assert_true(solids.bump(pose, half, AT.y).is_empty(), "free without news")
	world.show_state([{"id": view.site, "frei": 3, "schranken": [0, 0]}])
	assert_true(not solids.bump(pose, half, AT.y).is_empty(), "the boom is down")
	world.show_state([{"id": view.site, "frei": 3, "schranken": [1, 0]}])
	assert_true(solids.bump(pose, half, AT.y).is_empty(), "the boom is up")
	var before := xf * Vector3(6.1, 0.0, -11.0)
	assert_true(world.machine(before)[1] == "ein", "machine at the entrance")
	var away := xf * Vector3(-15.9, 0.0, -6.0)
	assert_true(world.machine(away)[1] == "aus", "machine at the way out")
	assert_true(world.machine(xf * Vector3(0.0, 0.0, 40.0)).is_empty(), "none outside")
	assert_true(view.machines.size() == 2, "two machines")
	assert_true(
		ParkingUse.machine_at(world, view.machines[0]) == view.site, "on foot at the machine"
	)
	assert_true(world.site_at(Vector2(AT.x, AT.z)) == view.site, "on the plot")
	world.free()
	_clean()


func test_barriers_signs_and_signals_follow_the_state() -> void:
	if not _ready_to_run():
		return
	for key: String in ParkingModels.NAMES:
		var list: Array[GlbPlacement] = [_placed(key)]
		var world := ParkingWorld.new()
		world.place(list)
		var view := world.views[0]
		var scenes: Array[PackedScene] = [load(BuildingAssets.path(key)) as PackedScene]
		if ParkingModels.BELOW.has(key):
			scenes.append(load(BuildingAssets.path(ParkingModels.BELOW[key])) as PackedScene)
		view.build(scenes)
		assert_true(view.is_built() and view.furniture != null, "%s is furnished" % key)
		var stood := {}
		for boom: ParkingBoom in view.booms:
			stood[boom.gate] = true
		assert_true(stood.size() == view.gates.size(), "%s: every lane has a boom" % key)
		var up := []
		up.resize(view.gates.size())
		up.fill(1)
		world.show_state([{"id": view.site, "frei": 7, "schranken": up}])
		for boom: ParkingBoom in view.booms:
			for i: int in 20:
				boom._process(0.1)
			assert_true(boom.opening() == 1.0, "%s: the boom goes up" % key)
		for board: ParkingBoard in view.boards:
			assert_true(board.text() == "7", "%s: number on the sign" % key)
		world.show_state([{"id": view.site, "frei": 0, "schranken": up}])
		for board: ParkingBoard in view.boards:
			assert_true(board.text() == ParkingBoard.FULL_TEXT, "%s: full" % key)
		world.free()


func test_the_ground_is_open_over_the_ramp() -> void:
	var list: Array[GlbPlacement] = [_placed(CELLAR, 0.0)]
	GroundOpenings.use_buildings(list)
	assert_true(GroundOpenings.in_buildings(), "openings")
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	var c := AT + Vector3(-3.0, 0.0, 9.7)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array(
		[c + Vector3(-1, 0, -1), c + Vector3(1, 0, -1), c + Vector3(0, 0, 1)]
	)
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	if ClassDB.class_exists(GroundOpenings.NATIVE):
		var left: Array = GroundOpenings.cut(a)
		assert_true(
			(left[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty(), "no ground in the ramp"
		)
	_clean()
	assert_true(not GroundOpenings.in_buildings(), "gone with the building")


## A car park stands on the highest point below it, a house on the lowest one.
func test_no_ground_comes_through_the_floor_on_a_slope() -> void:
	var p := _placed(CELLAR)
	var slope := Slope.new()
	var origin := Vector2(p.transform.origin.x, p.transform.origin.z)
	var high := ParkingGround.of_building(p.group, slope, origin, p.footprint)
	var low := ParkingGround.of_building("haeuser", slope, origin, p.footprint)
	for c: Vector2 in p.footprint:
		assert_true(high >= slope.height_at(c.x, c.y) - 0.001, "above every corner")
		assert_true(low <= slope.height_at(c.x, c.y) + 0.001, "houses as before")


class Slope:
	extends GroundHeight

	func height_at(x: float, z: float) -> float:
		return 5.0 + x * 0.01 + z * 0.02
