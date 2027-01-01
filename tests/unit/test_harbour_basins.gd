extends "res://tests/test_case.gd"
## Harbour basins in the city water (`gelaende.hafenbecken`): saving and loading, the lookup,
## the drawn parts, and the harbour of Neontal itself.

const Trees := preload("res://tests/unit/test_water_dry.gd")
## Middle of the quay edges of Neontal and the way to the water: [edge, direction, depth].
const QUAYS := [
	[Vector2(-932.4, -189.0), Vector2(-0.93, -0.365), 4.5],
	[Vector2(-1007.5, 300.0), Vector2(-1.0, 0.0), 4.5],
	[Vector2(-810.0, 30.0), Vector2(-1.0, 0.0), 3.5],
	[Vector2(-900.0, -50.0), Vector2(0.0, 1.0), 3.5],
	[Vector2(-900.0, 115.0), Vector2(0.0, -1.0), 3.5],
	[Vector2(-972.0, 75.0), Vector2(1.0, 0.0), 3.5],
]


func after_each() -> void:
	WaterQuery.reset()
	WorldGround.harbours = null
	MapSource.reset()


func _box(x: float, z: float, w: float, d: float) -> PackedVector2Array:
	return PackedVector2Array(
		[Vector2(x, z), Vector2(x + w, z), Vector2(x + w, z + d), Vector2(x, z + d)]
	)


static func _river() -> Array:
	return [{"width": 40, "points": [[-120, 0, 9], [120, 0, 9]]}]


## 256 x 256 m at 0 m, a city river of 40 m along z = 0, a basin beside it to z = 80.
func _port() -> HeightField:
	WaterQuery.use_city({"rivers": _river()}, 8.0)
	var f := HeightField.create(Rect2(-128, -128, 256, 256))
	f.waters.harbours.add(_box(-30, 5, 60, 75), 4.0)
	WaterQuery.use_field(f)
	return f


func _neontal() -> HeightField:
	var data := WorldGround.load_map(WorldGround.MAP)
	WaterQuery.use_city(data, WorldGround.MIN_RIVER)
	var f := TerrainCodec.decode(MapStore.load_map(MapSource.NEONTAL_DIR).terrain)
	WaterQuery.use_field(f)
	return f


func test_basins_survive_saving() -> void:
	var f := HeightField.create(Rect2(-128, -128, 256, 256))
	assert_eq(TerrainCodec.encode(f), {}, "without basins as before")
	f.waters.harbours.add(_box(-30, 5, 60, 75), 4.0)
	var d: Dictionary = JSON.parse_string(JSON.stringify(TerrainCodec.encode(f)))
	assert_true(d.has(HarbourBasins.KEY))
	var g := TerrainCodec.decode(d)
	assert_eq(g.waters.harbours.encode(), f.waters.harbours.encode())
	assert_eq(MapFeatures.used({"gelaende": d}), [MapFeatures.HARBOUR] as Array[String])
	assert_true(MapFeatures.KNOWN.has(MapFeatures.HARBOUR))
	d[HarbourBasins.KEY][0]["tiefe"] = "tief"
	assert_true(TerrainCodec.decode(d) == null, "broken basins are refused")


## Paving of the quays: concrete, or the slabs of the sidewalks (`belag`); saved with the basin.
func test_quays_with_slabs() -> void:
	var f := _port()
	f.waters.add_harbour(_box(60, 40, 40, 20), 2.0, HarbourBasins.SLABS)
	var m := HarbourMesh.build(f.waters.harbours, WaterQuery.city_bands(Rect2(-30, 5, 130, 75)))
	assert_almost_eq(_area(m.slabs), 6.0 * (2.0 * 60.0 + 24.0), 1.0, "all round the canal")
	assert_almost_eq(_area(m.apron), 6.0 * (60.0 + 2.0 * 60.0 + 12.0), 3.0, "the port as before")
	var d: Array = JSON.parse_string(JSON.stringify(f.waters.harbours.encode()))
	assert_false((d[0] as Dictionary).has("belag"), "older maps stay as they are")
	assert_eq(HarbourBasins.decode(d).encode(), f.waters.harbours.encode())
	d[1]["belag"] = "marmor"
	assert_eq(HarbourBasins.decode(d).list[1]["belag"], "", "unknown paving: concrete")


## The map editor digs a basin on level ground in the city and takes it away again.
func test_editor_digs_and_removes_a_city_basin() -> void:
	var f := HeightField.create(Rect2(-128, -128, 256, 256))
	var before := f.waters
	var one := CityBasin._single(_box(-30, 5, 60, 20), 2.0)
	var h: Dictionary = one.list[0]
	assert_true(CityBasin.is_level(f, h["kai"], h["box"]), "level ground")
	assert_true(CityBasin._single(PackedVector2Array([Vector2.ZERO]), 2.0) == null, "no outline")
	var version := f.waters.version
	var old := f.waters.duplicate_set()
	f.waters.add_harbour(h["punkte"], 2.0, HarbourBasins.SLABS)
	assert_true(f.waters.version > version, "the view follows")
	assert_true(old.harbours.is_empty(), "the copy of the mesher stays")
	assert_true(f.waters.find_near(f, Vector2(0, 40), 3.0).is_empty(), "nothing beside it")
	assert_eq(f.waters.find_near(f, Vector2(0, 15), 3.0).get("name"), "Hafenbecken")
	assert_true(before.remove_near(f, Vector2(0, 15), 3.0))
	assert_true(f.waters.harbours.is_empty())
	f.heights.fill(3.0)
	assert_false(CityBasin.is_level(f, h["kai"], h["box"]), "not on a hill")


func test_lookup_follows_the_map() -> void:
	var f := _port()
	var s := WaterQuery.at(Vector2(0, 79.9))
	assert_almost_eq(s.level, WorldGround.Y_WATER, 0.001)
	assert_almost_eq(s.depth, 4.0, 0.01, "full depth right at the quay")
	assert_false(WaterQuery.at(Vector2(0, 80.1)).wet(), "land behind it")
	var other := HeightField.create(f.area())
	WaterQuery.use_field(other)
	assert_false(WaterQuery.at(Vector2(0, 60)).wet(), "another map has no basin")


func test_water_and_ground_are_drawn_once() -> void:
	var f := _port()
	var basins := f.waters.harbours
	var bands := WaterQuery.city_bands(basins.list[0]["box"])
	assert_eq(bands.size(), 1)
	assert_almost_eq(_area(HarbourMesh.water(basins, bands)), 60.0 * 60.0, 1.0, "beside the river")
	var m := HarbourMesh.build(basins, bands)
	assert_almost_eq(_area(m.ground), 60.0 * 75.0, 1.0)
	assert_almost_eq(_area(m.apron), 6.0 * (60.0 + 2.0 * 60.0 + 12.0), 3.0, "round the corners")
	for v: Vector3 in m.walls:
		assert_true(v.y <= 0.0 and v.y >= -4.21, "wall from the ground to the land: %s" % v)
	var still := CityWater.build({"rivers": _river()}, WorldGround.Y_WATER, 8.0, basins.outlines())
	assert_almost_eq(_area(still[Mesh.ARRAY_VERTEX]), 40.0 * 240.0 - 60.0 * 15.0, 1.0, "river ends")
	assert_almost_eq(_area(HarbourMesh.water(basins, [])), 60.0 * 75.0, 1.0)
	assert_true(basins.paved(Vector2(0, 85)) and not basins.paved(Vector2(0, 87)), "quay strip")
	var plate := PackedVector3Array([Vector3(-60, 1, 0), Vector3(60, 1, 0), Vector3(60, 2, 120)])
	var cut := HarbourMesh.cut_triangles(plate, basins.outlines())
	assert_true(_area(cut) < _area(plate) - 1000.0, "the river bed ends at the basin")
	for t: int in range(0, cut.size(), 3):
		var mid := (cut[t] + cut[t + 1] + cut[t + 2]) / 3.0
		assert_false(basins.holds(Vector2(mid.x, mid.z)), "%s" % mid)
		assert_almost_eq(mid.y, 1.0 + mid.z / 120.0, 0.01, "same height")


## The ground beside a basin is lowered: the strip covers it round every corner, also where only
## a bit of the edge has land behind it.
func test_strip_covers_the_lowered_ground() -> void:
	WaterQuery.use_city({"rivers": _river()}, 8.0)
	var f := HeightField.create(Rect2(-128, -128, 256, 256))
	f.waters.harbours.add(_box(-30, 2, 60, 24), 4.0)
	WaterQuery.use_field(f)
	var basins := f.waters.harbours
	var m := HarbourMesh.build(basins, WaterQuery.city_bands(basins.list[0]["box"]))
	assert_almost_eq(_area(m.apron), 6.0 * (60.0 + 2.0 * 6.0 + 12.0), 3.0, "round the corners")


func _area(tris: PackedVector3Array) -> float:
	var sum := 0.0
	for t: int in range(0, tris.size(), 3):
		sum += (tris[t + 1] - tris[t]).cross(tris[t + 2] - tris[t]).length() * 0.5
	return sum


func test_nothing_is_planned_in_a_basin() -> void:
	var f := _port()
	var list: Array[GlbPlacement] = [
		Trees._at(0, 60, 0), Trees._at(33, 60, 4), Trees._at(40, 60, 4)
	]
	var kept := WaterDry.drop_wet(list, f)
	assert_eq(kept.size(), 1)
	assert_eq(kept[0].transform.origin.x, 40.0, "only what stands on the quay")


func test_neontal_quays_have_their_depth() -> void:
	var f := _neontal()
	for q: Array in QUAYS:
		for off: float in [0.2, 8.0, 16.0]:
			var s := WaterQuery.at(q[0] + q[1] * off)
			assert_true(s.depth > float(q[2]) - 0.02, "%s, %.1f m off: %.2f" % [q[0], off, s.depth])
		var land: Vector2 = q[0] - q[1] * 1.0
		assert_false(WaterQuery.at(land).wet(), "land at %s" % land)
		assert_almost_eq(f.height_at(land.x, land.y), 0.0, 0.01, "quay height")


func test_neontal_mouth_has_no_sill() -> void:
	_neontal()
	for z: int in range(-45, 35, 5):
		for x: int in range(-1030, -899, 1):
			var s := WaterQuery.at(Vector2(x, z))
			assert_true(s.depth > 3.4, "(%d, %d): %.2f m" % [x, z, s.depth])
			if s.depth <= 3.4:
				return


## The dedicated server drives on flat streets; its water still follows the ground of the map.
func test_server_knows_the_ground_of_the_map() -> void:
	var map := MapStore.load_map(MapSource.NEONTAL_DIR)
	var f := BoatDesk.ground_of(map, GroundHeight.new())
	assert_eq(f.heights, TerrainCodec.decode(map.terrain).heights)
	assert_false(f.waters.harbours.is_empty())
	assert_true(BoatDesk.ground_of(map, f) == f, "a game has the ground of its map already")
	assert_true(BoatDesk.ground_of(MapData.new(), null) == null, "flat map")


## From the river into the basin and back out again, like a player at the wheel.
func test_a_boat_comes_in_and_out() -> void:
	_neontal()
	var boat := BoatPhysics.new()
	boat.use_world(null)
	boat.place(Vector2(-1028.0, 0.0), PI)
	for goal: Vector2 in [
		Vector2(-1005, 10),
		Vector2(-850, 30),
		Vector2(-900, 80),
		Vector2(-930, 0),
		Vector2(-1035, 0)
	]:
		var left := 3000
		while boat.position.distance_to(goal) > 12.0 and left > 0:
			var way := (goal - boat.position).normalized()
			var ahead := Vector2(sin(boat.yaw), cos(boat.yaw)).dot(way)
			var side := Vector2(cos(boat.yaw), -sin(boat.yaw)).dot(way)
			var turn := -side if ahead > 0.0 else -signf(side)
			boat.step(1.0 / 60.0, 0.4, clampf(turn * 2.0, -1.0, 1.0), false)
			left -= 1
		assert_true(left > 0, "reaches %s, got to %s" % [goal, boat.position])
		assert_almost_eq(WaterQuery.at(boat.position).level, WorldGround.Y_WATER, 0.001)


func test_out_of_the_boat_onto_the_quay() -> void:
	_neontal()
	var boat := BoatPhysics.new()
	boat.use_world(null)
	for at: Vector3 in [Vector3(-900, 112.5, PI * 0.5), Vector3(-1010, 300, 0.0)]:
		boat.place(Vector2(at.x, at.y), at.z)
		assert_true(boat.fits(boat.position, at.z), "fits beside the quay at %s" % at)
		var out := boat.exit_spot(Vector2(0.35, 0.3))
		assert_eq(out.z, 1.0, "onto the quay at %s: %s" % [at, out])
		assert_false(WaterQuery.at(Vector2(out.x, out.y)).wet())


func test_neontal_river_is_open_to_the_end() -> void:
	_neontal()
	var rivers: Array = WorldGround.load_map(WorldGround.MAP)["rivers"]
	for p: Array in rivers[0]["points"]:
		if absf(float(p[0])) > 1100.0 or float(p[0]) > 0.0 or float(p[1]) > 1450.0:
			continue
		assert_true(WaterQuery.at(Vector2(p[0], p[1])).depth > 3.4, "river at %s" % [p])


## The cooling canals of the power plant hang on the river: water all the way to the intake.
func test_neontal_cooling_canals_reach_the_river() -> void:
	_neontal()
	for p: Vector2 in [Vector2(-620, 1300), Vector2(-760, 1304), Vector2(-960, 1322)]:
		assert_true(WaterQuery.at(p).depth > 3.0, "intake at %s" % p)
	for p: Vector2 in [Vector2(-625, 1341), Vector2(-800, 1350), Vector2(-968, 1366)]:
		assert_true(WaterQuery.at(p).depth > 2.0, "outlet at %s" % p)
	for m: int in 40:
		var p := Vector2(-968, 1366).lerp(Vector2(-1000, 1369), m / 39.0)
		assert_true(WaterQuery.at(p).depth > 0.5, "from the outlet into the river at %s" % p)
