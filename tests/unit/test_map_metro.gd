extends "res://tests/test_case.gd"
## Subway in the map (`ubahn`): old maps stay the same, broken values are refused, undo keeps it,
## trains follow the clock and the list of rooms below the ground finds what is in the way.

const GARAGE := 3


## Three stations on a straight street, linked by themselves, and a line over them.
static func metro() -> Dictionary:
	var edit: RefCounted = ClassDB.instantiate(&"MetroNative")
	edit.call(&"set_map", around())
	for x: float in [-300.0, 0.0, 300.0]:
		edit.call(&"hall_to", Vector2(x, 0.0), 8.0, 64.0, 0.0, true, false)
		edit.call(&"hall_click")
	var d: Dictionary = JSON.parse_string(edit.call(&"map_json", "{}") as String)
	var stops: Array = (d["bahnhoefe"] as Array).map(
		func(s: Dictionary) -> int: return int(s["id"])
	)
	var line := {"id": 1, "name": "U1", "farbe": "22e7ff", "halte": stops, "takt": 120.0}
	line.merge({"wagen": 4, "zug": "alt"})
	d["linien"] = [line]
	return d


## Flat ground at [param height] around the subway, with the main street.
static func around(height := 0.0) -> Dictionary:
	var heights := PackedFloat32Array()
	heights.resize(4)
	heights.fill(height)
	var line := PackedVector3Array([Vector3(-600.0, height, 0.0), Vector3(600.0, height, 0.0)])
	var roads: Array[PackedVector3Array] = [line]
	var info := PackedFloat32Array([8.0, 16.0, 0.0, 1.0, 1.0])
	var grid := PackedFloat32Array([-1000.0, -1000.0, 1000.0, 2.0, 2.0])
	return {"roads": roads, "road_info": info, "w_info": grid, "w_heights": heights}


func _found(m: RefCounted, height: float, rooms: RefCounted) -> Array:
	return m.call(&"check", around(height), rooms)


func _read(d: Dictionary) -> RefCounted:
	var out: RefCounted = ClassDB.instantiate(MapMetro.NATIVE)
	var err: PackedStringArray = out.call(&"read", JSON.stringify(d))
	assert_true(err.is_empty(), "; ".join(err))
	return out


func test_maps_without_subway_stay_the_same() -> void:
	var m := MapStore.load_map(MapSource.NEONTAL_DIR)
	m.metro = {}
	var before := JSON.stringify(MapCodec.to_dict(m))
	assert_false(before.contains('"ubahn"'))
	m.metro = {"linien": [], "bahnhoefe": [], "strecken": []}
	assert_eq(JSON.stringify(MapCodec.to_dict(m)), before, "leer schreibt nichts")


func test_codec_and_undo_keep_the_subway() -> void:
	if not ClassDB.class_exists(MapMetro.NATIVE):
		return
	var m := MapStore.load_map(MapSource.NEONTAL_DIR)
	m.metro = {}
	var empty := MapState.capture(m)
	m.metro = metro()
	assert_eq((m.metro["strecken"] as Array).size(), 2, "Bahnhöfe verbinden sich selbst")
	var d := MapCodec.to_dict(m)
	assert_true(MapFeatures.METRO in (d["braucht"] as Array))
	assert_true(MapMetro.check(d[MapMetro.KEY]).is_empty(), str(MapMetro.check(d[MapMetro.KEY])))
	var back := MapCodec.from_dict(JSON.parse_string(JSON.stringify(d)) as Dictionary)
	assert_eq(back.metro, JSON.parse_string(JSON.stringify(m.metro)), "unverändert gespeichert")
	var full := MapState.capture(m)
	MapState.restore(m, empty)
	assert_true(m.metro.is_empty(), "Rückgängig")
	MapState.restore(m, full)
	assert_eq((m.metro["bahnhoefe"] as Array).size(), 3, "Wiederholen")


func test_broken_values_are_refused() -> void:
	assert_true(MapMetro.check(null).is_empty())
	assert_eq(MapMetro.check(3).size(), 1)
	if not ClassDB.class_exists(MapMetro.NATIVE):
		return
	var d := metro()
	(d["bahnhoefe"] as Array)[0]["x"] = "links"
	var err := MapMetro.check(d)
	assert_true(err.size() >= 1 and err[0].begins_with("ubahn.bahnhoefe[0]"), str(err))


func test_trains_follow_the_clock() -> void:
	if not ClassDB.class_exists(MapMetro.NATIVE):
		return
	var a := _read(metro())
	var b := _read(metro())
	assert_true(a.call(&"start", 1) and b.call(&"start", 1))
	assert_false(b.call(&"start", 7), "Linie 7 gibt es nicht")
	assert_true(b.call(&"start", 1))
	var n: int = a.call(&"train_count")
	assert_true(n >= 1)
	assert_eq((a.call(&"trains", 1234.5) as PackedFloat64Array).size(), 9 * n)
	assert_eq(a.call(&"cars", 0, 1234.5), b.call(&"cars", 0, 1234.5), "überall derselbe Zug")
	var cars: PackedFloat64Array = a.call(&"cars", 0, 0.0)
	assert_eq(cars.size(), 4 * 5)
	assert_almost_eq(cars[1], -5.95, 0.001, "Schienenoberkante")
	assert_almost_eq(cars[5] - cars[0], 15.0, 0.001, "Wagen hinter Wagen")


func test_check_and_rooms_below_the_ground() -> void:
	if not ClassDB.class_exists(MapMetro.NATIVE):
		return
	var d := metro()
	var m := _read(d)
	assert_true(_found(m, 0.0, null).is_empty(), "alles gut")
	assert_false(_found(m, -3.0, null).is_empty(), "zu flach")
	var rooms: RefCounted = ClassDB.instantiate(&"UndergroundNative")
	assert_true(rooms.call(&"add_metro", JSON.stringify(d)))
	var garage := PackedVector2Array(
		[Vector2(-160, -4), Vector2(-140, -4), Vector2(-140, 40), Vector2(-160, 40)]
	)
	var y := Vector2(-8.0, -0.5)
	assert_eq((rooms.call(&"in_the_way", garage, y, GARAGE, 1) as PackedFloat64Array).size(), 4)
	assert_true(rooms.call(&"free_top", garage, y, -30.0) < -7.0, "Platz unter dem Tunnel")
	rooms.call(&"clear")
	assert_true(rooms.call(&"add", garage, y, GARAGE, 1))
	var found := _found(m, 0.0, rooms)
	assert_eq(found.size(), 1, "Garage stört")
	if found.size() == 1:
		assert_eq(found[0]["id"], "ubahn_belegt")
		assert_true(str(found[0]["text"]).contains("Tiefgarage"), str(found[0]["text"]))
