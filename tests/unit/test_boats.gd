extends "res://tests/test_case.gd"
## Boats without a window: the motion and hull rules as the game calls them ([BoatPhysics]), and
## berths as objects of the map format (saved, loaded, refused when broken, old maps unchanged).

const STEP := 1.0 / 60.0


func before_each() -> void:
	WaterQuery.use_city(
		{"rivers": [{"width": 40, "points": [[-500, 0, 0], [500, 0, 0]]}], "lakes": []}, 8.0
	)


func after_each() -> void:
	WaterQuery.reset()


static func _boat(at: Vector2, yaw: float) -> BoatPhysics:
	var b := BoatPhysics.new()
	b.use_world(null)
	b.place(at, yaw)
	return b


static func _run(b: BoatPhysics, seconds: float, gas: float, steer: float) -> void:
	for i: int in roundi(seconds / STEP):
		b.step(STEP, gas, steer, false)


func test_numbers_match_the_rust_side() -> void:
	var n: PackedFloat32Array = ClassDB.class_call_static(BoatPhysics.NATIVE, &"numbers")
	assert_eq(n[0], BoatPhysics.REACH)
	assert_eq(n[1], BoatPhysics.MAX_SPEED)
	assert_almost_eq(n[2], BoatPhysics.HULL.z, 0.001)
	assert_almost_eq(n[3], BoatPhysics.HULL.x, 0.001)
	assert_almost_eq(n[4], BoatPhysics.HULL.y, 0.001)


func test_starts_slowly_planes_and_glides_out() -> void:
	var b := _boat(Vector2(-300, 0), PI / 2)
	_run(b, 1.0, 1.0, 0.0)
	assert_true(b.ahead > 0.5 and b.ahead < 6.0, "träge: %.1f m/s nach 1 s" % b.ahead)
	assert_true(b.attitude(0.0, 0.0).y > 0.02, "Bug hebt sich")
	_run(b, 14.0, 1.0, 0.0)
	assert_true(b.ahead > 14.0 and b.ahead <= BoatPhysics.MAX_SPEED + 0.1, "%.1f" % b.ahead)
	assert_almost_eq(b.position.y, 0.0, 2.0, "fährt geradeaus")
	_run(b, 1.0, 0.0, 0.0)
	assert_true(b.ahead > 4.0, "läuft ohne Gas weiter")


func test_curve_drifts_and_reverse_works() -> void:
	var b := _boat(Vector2(-300, 0), PI / 2)
	_run(b, 5.0, 1.0, 0.0)
	_run(b, 0.6, 1.0, 1.0)
	assert_true(angle_difference(PI / 2, b.yaw) < -0.05, "rechts lenken dreht nach rechts")
	var side := b.velocity.dot(Vector2(cos(b.yaw), -sin(b.yaw)))
	assert_true(absf(side) > 0.5, "driftet seitlich: %.2f" % side)
	b.place(Vector2.ZERO, PI / 2)
	_run(b, 3.0, -1.0, 0.0)
	assert_true(b.ahead < -0.5, "rückwärts: %.2f" % b.ahead)


func test_never_ashore() -> void:
	var b := _boat(Vector2(0, 0), 0.0)
	for i: int in 900:
		b.step(STEP, 1.0, 0.0, false)
		assert_true(WaterQuery.at(b.position).wet(), "auf dem Wasser")
	assert_true(b.position.y < 20.0, "hält vor dem Ufer: %.1f" % b.position.y)
	assert_true(b.position.y > 8.0, "kommt bis ans Ufer: %.1f" % b.position.y)
	_run(b, 4.0, -1.0, 0.0)
	assert_true(b.position.y < 14.0, "kommt vom Ufer wieder weg")


func test_other_boat_stops_the_hull() -> void:
	var b := _boat(Vector2(0, 0), PI / 2)
	var other := PackedVector3Array([Vector3(30, 0, PI / 2)])
	for i: int in 600:
		b.step(STEP, 1.0, 0.0, false, other)
	assert_true(b.position.x < 22.5, "fährt nicht durch: %.1f" % b.position.x)


func test_exit_reaches_land_or_water() -> void:
	var radii := Vector2(0.35, 0.3)
	var mid := _boat(Vector2(0, 0), PI / 2).exit_spot(radii)
	assert_eq(mid.z, 0.0, "mitten im Fluss ins Wasser")
	assert_true(Vector2(mid.x, mid.y).length() < 5.0, "neben dem Boot")
	var berth := _boat(Vector2.ZERO, 0.0).berth(Vector2(0, 20))
	assert_true(berth != Vector3.INF, "Liegeplatz am Ufer")
	var bank := _boat(Vector2(berth.x, berth.y), berth.z).exit_spot(radii)
	assert_eq(bank.z, 1.0, "am Ufer an Land")
	assert_eq(_boat(Vector2.ZERO, 0.0).berth(Vector2(0, 80)), Vector3.INF, "an Land keiner")


func test_berths_travel_with_the_map() -> void:
	var m := MapData.new()
	m.map_name = "Hafen"
	assert_false(MapCodec.to_dict(m).has("braucht"), "ohne Liegeplatz altes Format")
	m.places.append(BoatBerths.mark(Vector3(3.0, 2.0, PI / 2), "Steg"))
	m.places.append(BoatBerths.mark(Vector3(3.0, 90.0, 0.0)))
	var d := MapCodec.to_dict(m)
	assert_eq(d["braucht"], ["liegeplatz", "orte"])
	assert_true(MapValidator.validate(d).is_empty(), str(MapValidator.validate(d)))
	var text := JSON.stringify(d, "\t", false)
	var back := MapCodec.from_dict(JSON.parse_string(text))
	assert_eq(JSON.stringify(MapCodec.to_dict(back), "\t", false), text, "gleiche Bytes")
	var poses := BoatBerths.of(back, null)
	assert_eq(poses.size(), 1, "der Liegeplatz an Land bleibt leer")
	assert_almost_eq(poses[0].z, PI / 2, 0.01)


func test_broken_berth_is_refused() -> void:
	var m := MapData.new()
	m.places.append(MapPlaces.point(MapPlaces.BERTH, Vector2(3, 2)))
	assert_false(MapValidator.validate(MapCodec.to_dict(m)).is_empty(), "ohne Richtung")


func test_editor_sets_a_berth_only_on_water() -> void:
	var t := PlaceTool.new()
	t.map = MapData.new()
	t.kind = MapPlaces.BERTH
	var probe := _boat(Vector2.ZERO, 0.0)
	t.berth_at = probe.berth
	t.press(Vector2(0, 80))
	assert_eq(t.map.places.size(), 0, "an Land abgelehnt")
	t.press(Vector2(0, 19))
	assert_eq(t.map.places.size(), 1)
	assert_eq(BoatBerths.of(t.map, null).size(), 1, "gesetzter Liegeplatz ist nutzbar")


## Every berth of the shipped map lies on open water: the city river runs on below the hills of
## the map, there is no boat to be seen.
func test_berths_of_neontal_lie_on_open_water() -> void:
	var m := MapStore.load_map(MapSource.NEONTAL_DIR)
	var f := TerrainCodec.decode(m.terrain)
	WaterQuery.use_city(WorldGround.load_map(WorldGround.MAP), WorldGround.MIN_RIVER)
	WaterQuery.use_field(f)
	var b := _boat(Vector2.ZERO, 0.0)
	var count := 0
	for p: Dictionary in m.places:
		if str(p["art"]) != "liegeplatz":
			continue
		count += 1
		var at := Vector2(p["x"], p["z"])
		assert_true(b.fits(at, deg_to_rad(p["richtung"])), "%s: freies Wasser" % p["name"])
		assert_true(f.height_at(at.x, at.y) < 0.05, "%s: nicht unter dem Gelände" % p["name"])
		b.place(at, deg_to_rad(p["richtung"]))
		assert_eq(b.exit_spot(Vector2(0.35, 0.3)).z, 1.0, "%s: Ufer in Reichweite" % p["name"])
	assert_true(count >= 3, "%d Liegeplätze" % count)


func test_only_usable_berths_are_marked_on_the_map() -> void:
	var map := MapData.new()
	var data := CityMapData.new()
	for at: Vector2 in [Vector2(0, 0), Vector2(0, 200)]:  # in the river and on dry land
		map.places.append(BoatBerths.mark(Vector3(at.x, at.y, PI / 2)))
		data.places.append({"kind": &"boot", "name": "", "at": at})
	data.places.append({"kind": &"taxi", "name": "", "at": Vector2(0, 300)})
	data.drop_empty_berths(map, null)
	var left := data.places.map(func(p: Dictionary) -> Vector2: return p["at"])
	assert_eq(left, [Vector2(0, 0), Vector2(0, 300)])
