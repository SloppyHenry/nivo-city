extends "res://tests/test_case.gd"
## The airport ([AirportModels]): paving one walks on, halls that block, the elevated road in
## front of the terminal, and how all of it stands on the map of Neontal.

const PLAN := preload("res://tools/dev/karten/flughafen_plan.gd")
const NEONTAL := "res://resources/karten/neontal"
const RAMP := AirportModels.MODULE + "hochstrasse_auffahrt"
const AT := Vector3(40.0, 1.0, -20.0)


static func _placed(key: String, x := AT.x, z := AT.z, rot := 0.0) -> GlbPlacement:
	var entry := {"key": key, "x": x, "z": z, "rot": rot}
	var out := BuildingOverrides.to_placement(entry, BuildingAssets.rect(key))
	out.transform.origin.y += AT.y
	return out


static func _raise(list: Array[GlbPlacement]) -> SolidWorld:
	var solids := SolidWorld.create()
	solids.add_placed(list)
	ParkingDecks.raise(solids, list)
	return solids


func _clean() -> void:
	ParkingDecks.raise(null, [] as Array[GlbPlacement])


func _ready_to_run() -> bool:
	return ClassDB.class_exists(ParkingDecks.NATIVE)


func test_all_models_are_there_and_have_names() -> void:
	for key: String in AirportModels.NAMES:
		assert_true(BuildingAssets.exists(key), "%s is there" % key)
		assert_eq(BuildingCatalog.label_of(key), AirportModels.NAMES[key], key)
	for key: String in AirportModels.WALLS:
		assert_eq(BuildingAssets.rect(key), AirportModels.WALLS[key], key)
		assert_false(AirportModels.is_open(key), "%s is a house" % key)


func test_paving_carries_and_blocks_nobody() -> void:
	if not _ready_to_run():
		return
	var solids := _raise([_placed(AirportModels.MODULE + "vorfeld_24m")])
	assert_almost_eq(WalkDecks.height_at(AT.x + 5.0, AT.z, AT.y), AT.y + 0.05, 0.02)
	var from := Vector2(AT.x - 20.0, AT.z)
	var to := solids.walk(from, from + Vector2(0.5, 0.0), AT.y, PackedVector3Array())
	assert_true(to.distance_to(from) > 0.45, "onto the paving")
	_clean()


func test_fence_stops_people() -> void:
	if not _ready_to_run():
		return
	var solids := _raise([_placed(AirportModels.MODULE + "zaun_12m")])
	var at := Vector2(AT.x, AT.z - 2.0)
	for i: int in 40:
		at = solids.walk(at, at + Vector2(0.0, 0.1), AT.y, PackedVector3Array())
	assert_true(at.y < AT.z, "stands before the fence at %.2f" % (at.y - AT.z))
	_clean()


func test_way_up_the_ramp_along_the_terminal() -> void:
	if not _ready_to_run():
		return
	var solids := _raise([_placed(AirportModels.TERMINAL), _placed(RAMP, AT.x - 32.5)])
	var y := AT.y
	var at := Vector2(AT.x - 80.0, AT.z - 7.5)
	for i: int in 1100:
		var next := solids.walk(at, at + Vector2(0.1, 0.0), y, PackedVector3Array())
		var h := WalkDecks.height_at(next.x, next.y, y)
		assert_false(is_nan(h), "floor at %.1f" % (next.x - AT.x))
		y = h
		at = next
	assert_almost_eq(y, AT.y + AirportModels.LIFT + 5.5, 0.15, "height of the drive")
	assert_true(at.x > AT.x + 25.0, "along the front to %.1f" % (at.x - AT.x))
	_clean()


func test_neontal_airport_stands_level_and_clear() -> void:
	var map := MapStore.load_map(NEONTAL)
	var field := TerrainCodec.decode(map.terrain)
	var here := {}
	for e: Dictionary in map.buildings_placed:
		here["%s %.2f %.2f" % [e["key"], e["x"], e["z"]]] = true
	var streets := map.segments.filter(
		func(s: Dictionary) -> bool: return s["name"] == "Flughafenstraße"
	)
	assert_eq(streets.size(), 1, "street to the airport")
	var low := INF
	var high := -INF
	for e: Dictionary in PLAN.entries():
		assert_true(here.has("%s %.2f %.2f" % [e["key"], e["x"], e["z"]]), str(e))
		var foot := BuildingOverrides.to_placement(e, BuildingAssets.rect(e["key"])).footprint
		for q: Vector2 in foot:
			var y := field.height_at(q.x, q.y)
			low = minf(low, y)
			high = maxf(high, y)
	assert_true(high - low < 0.02, "level ground: %.2f to %.2f" % [low, high])


func test_runway_lights_are_seen_from_afar() -> void:
	for key: String in AirfieldView.ROWS:
		assert_true(BuildingAssets.exists(key), "%s is there" % key)
		assert_true(AirportModels.is_open(key), "%s belongs to an airport" % key)
	var level := func(_x: float, _z: float) -> float: return AT.y
	var all := AirfieldView.dots([_placed(AirportModels.MODULE + "landebahn_48m")], level)
	assert_eq(all.size(), 10, "edges and middle")
	assert_almost_eq((all[0][0] as Vector3).y, AT.y + 0.3, 0.01, "just above the runway")


func test_equipment_blocks_only_with_its_outline() -> void:
	for key: String in AirportModels.EQUIPMENT:
		assert_true(BuildingAssets.exists(key), "%s is there" % key)
		assert_false(SolidShapes.of(key).is_empty(), "%s has an outline" % key)


## From the bus hall of the terminal below the pier to the door at its stairs: the corridor of the
## terminal ends two metres above the pier behind glass.
func test_passengers_reach_the_pier_on_foot() -> void:
	if not _ready_to_run():
		return
	var list: Array[GlbPlacement] = []
	for e: Dictionary in PLAN.entries():
		var p := BuildingOverrides.to_placement(e, BuildingAssets.rect(e["key"]))
		p.transform.origin.y += AT.y
		list.append(p)
	var solids := _raise(list)
	# In the frame of the airport: out of the bus hall, along the pier, to its western door.
	var way := [
		[-28.0, 47.1], [-30.5, 44.0], [-30.5, 28.0], [-32.3, 24.0], [-32.3, -13.6], [-37.4, -14.2]
	]
	var at := PLAN.world(Vector2(way[0][0], way[0][1]))
	for i: int in range(1, way.size()):
		var goal := PLAN.world(Vector2(way[i][0], way[i][1]))
		for step: int in 700:
			if at.distance_to(goal) < 0.3:
				break
			at = solids.walk(at, at.move_toward(goal, 0.1), AT.y, PackedVector3Array())
		assert_true(at.distance_to(goal) < 0.4, "stuck at %s before %s" % [at, way[i]])
	_clean()


## A bay reaches a street within 45 m (stations.rs, REACH). The engines of the airfield have none
## there, so nobody ever sends them into the city.
func test_the_airfield_engines_stay_out_of_the_city() -> void:
	var map := MapStore.load_map(NEONTAL)
	var at := {}
	for n: Dictionary in map.nodes:
		at[int(n["id"])] = Vector2(n["x"], n["z"])
	var stations := map.buildings_placed.filter(
		func(e: Dictionary) -> bool: return e["key"] == "wachen/xxl_airfield_fire_station"
	)
	assert_eq(stations.size(), 1, "one airfield fire station")
	var here := Vector2(stations[0]["x"], stations[0]["z"])
	var near := INF
	for s: Dictionary in map.segments:
		var p := Geometry2D.get_closest_point_to_segment(here, at[int(s["a"])], at[int(s["b"])])
		near = minf(near, here.distance_to(p))
	assert_true(near > 100.0, "street %.0f m from the bays" % near)
