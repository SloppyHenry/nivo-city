extends "res://tests/test_case.gd"
## One small map per kind of finding of the map check: once with exactly this fault,
## once without it.

## Longer than wide, so a wrong rotation shows.
const LONG_HOUSE := "bahnhofsviertel/motel"


## A ring of four streets around (0..100, 0..100), start set on it.
func _ring() -> MapData:
	var m := MapData.new()
	m.map_name = "Ring"
	m.size = Vector2(400.0, 400.0)
	m.bounds = Rect2(-100.0, -100.0, 300.0, 300.0)
	var corners := [Vector2(0, 0), Vector2(100, 0), Vector2(100, 100), Vector2(0, 100)]
	for i: int in 4:
		m.nodes.append({"id": i, "x": corners[i].x, "z": corners[i].y, "y": 0.0})
	for i: int in 4:
		var mid: Vector2 = (corners[i] + corners[(i + 1) % 4]) * 0.5
		_seg(m, i, (i + 1) % 4, [[mid.x, mid.y, 0.0]])
	m.player_start = {"x": 50.0, "z": 0.0, "rot": 0.0, "gesetzt": true}
	return m


func _seg(m: MapData, a: int, b: int, points: Array, extra: Dictionary = {}) -> Dictionary:
	var s := {
		"id": m.segments.size() + 1,
		"a": a,
		"b": b,
		"class": "GRID",
		"kind": "strasse",
		"name": "S",
		"points": points
	}
	s.merge(extra)
	m.segments.append(s)
	return s


func _node(m: MapData, x: float, z: float, y: float = 0.0) -> int:
	var id := m.nodes.size() + 100
	m.nodes.append({"id": id, "x": x, "z": z, "y": y})
	return id


func _field() -> HeightField:
	return HeightField.create(Rect2(-100.0, -100.0, 300.0, 300.0), 10.0)


## Lake on the single cell around (55, 55) at level 2 m.
func _lake_field() -> HeightField:
	var f := _field()
	var c := f.cell_of(55.0, 55.0)
	f.waters.add_lake(f, Vector2(55.0, 55.0), 2.0, PackedInt32Array([f.idx(c.x, c.y)]))
	return f


func _ids(m: MapData, f: HeightField = null, extra: int = 0) -> Array[String]:
	var out: Array[String] = []
	for e: Dictionary in MapCheck.run(m, -1, f, extra):
		out.append(str(e["id"]))
	return out


func _native() -> bool:
	if not MapCheck.native():
		print("SKIP: MapCheckNative fehlt")
	return MapCheck.native()


func test_clean_ring_has_no_errors() -> void:
	var list := MapCheck.run(_ring(), -1, _lake_field())
	assert_false(MapCheck.has_errors(list), str(list))
	for id: String in _ids(_ring()):
		assert_true(id in ["zu_wenig_haeuser", "budget"], id)


func test_loose_end() -> void:
	var m := _ring()
	_seg(m, 0, _node(m, -40.0, 0.0), [])
	assert_true(_ids(m).has("lose_enden"))
	assert_false(_ids(_ring()).has("lose_enden"))


func test_separate_part() -> void:
	var m := _ring()
	_seg(m, _node(m, 600.0, 600.0), _node(m, 660.0, 600.0), [])
	assert_true(_ids(m).has("getrennte_teile"))


func test_too_steep() -> void:
	var m := _ring()
	m.segments[0]["points"] = [[50.0, 0.0, 12.0]]
	assert_true(_ids(m).has("zu_steil"))


func test_tight_curve() -> void:
	if not _native():
		return
	var m := _ring()
	m.segments[0]["points"] = [[45.0, 0.0, 0.0], [50.0, 3.0, 0.0], [55.0, 0.0, 0.0]]
	assert_true(_ids(m).has("kurve_eng"))
	assert_false(_ids(_ring()).has("kurve_eng"))


func test_house_without_street() -> void:
	if not _native():
		return
	var m := _ring()
	m.buildings_placed = [{"key": "test/unbekannt", "x": 50.0, "z": 15.0, "rot": 0.0}]
	assert_false(_ids(m).has("haus_ohne_strasse"))
	m.buildings_placed.append({"key": "test/unbekannt", "x": 160.0, "z": 160.0, "rot": 0.0})
	assert_true(_ids(m).has("haus_ohne_strasse"))


## Halls in the yard of an industrial business share its gate; other houses there and the same
## hall elsewhere still need a street.
func test_halls_in_an_industrial_yard_need_no_street() -> void:
	if not _native():
		return
	var hall := {"key": "industrie/lkw_umschlag", "x": 190.0, "z": 190.0, "rot": 0.0}
	var m := _ring()
	m.buildings_placed = [hall]
	assert_true(_ids(m).has("haus_ohne_strasse"), "outside an industrial area")
	m.areas = [{"name": "INDUSTRIE", "rect": [120.0, 120.0, 200.0, 200.0], "polygon": []}]
	assert_false(_ids(m).has("haus_ohne_strasse"), "in the yard of a business")
	m.buildings_placed = [hall, {"key": "test/unbekannt", "x": 190.0, "z": 130.0, "rot": 0.0}]
	assert_true(_ids(m).has("haus_ohne_strasse"), "a house that is no business")


func test_house_in_water() -> void:
	if not _native():
		return
	var m := _ring()
	m.buildings_placed = [{"key": "test/unbekannt", "x": 30.0, "z": 30.0, "rot": 0.0}]
	assert_false(_ids(m, _lake_field()).has("haus_im_wasser"))
	m.buildings_placed.append({"key": "test/unbekannt", "x": 55.0, "z": 55.0, "rot": 0.0})
	assert_true(_ids(m, _lake_field()).has("haus_im_wasser"))


## A street across a river at z = 50 with stored heights: high = bridge, low = in the water.
func test_street_in_water_without_bridge() -> void:
	if not _native():
		return
	var f := _field()
	f.waters.add_river(
		PackedFloat32Array([-90.0, 50.0, 10.0, 2.0, 1.0, 190.0, 50.0, 10.0, 2.0, 1.0])
	)
	for y: float in [8.0, 0.0]:
		var m := _ring()
		var pts := [[50.0, 25.0, y], [50.0, 50.0, y], [50.0, 75.0, y]]
		var prof := [[0.0, y], [100.0, y]]
		_seg(m, _node(m, 50.0, 0.0, y), _node(m, 50.0, 100.0, y), pts, {"profil": prof})
		assert_eq(_ids(m, f).has("strasse_im_wasser"), y < 1.0, "Höhe %.0f" % y)


func test_start_missing() -> void:
	var m := _ring()
	m.player_start = {"x": 300.0, "z": 300.0, "rot": 1.0}
	assert_true(_ids(m).has("kein_start"))
	assert_false(_ids(_ring()).has("kein_start"))


func test_start_in_water_and_in_house() -> void:
	if not _native():
		return
	var m := _ring()
	m.player_start = {"x": 55.0, "z": 55.0, "rot": 0.0, "gesetzt": true}
	assert_true(_ids(m, _lake_field()).has("start_im_wasser"))
	assert_false(_ids(_ring(), _lake_field()).has("start_im_wasser"))
	var h := _ring()
	h.buildings_placed = [{"key": "test/unbekannt", "x": 50.0, "z": 3.0, "rot": 0.0}]
	assert_true(_ids(h).has("start_im_haus"))
	assert_false(_ids(_ring()).has("start_im_haus"))


## Houses are stored in degrees: a long house (about 31 x 10 m) covers the start beside it when
## it lies along the way there (0, 180), not when it stands across (90).
func test_start_in_a_turned_house() -> void:
	if not _native():
		return
	var box: AABB = BuildingMeta.entry(LONG_HOUSE)["aabb"]
	var away := (box.size.x + box.size.z) * 0.25
	assert_true(box.size.x > box.size.z + 10.0, "Testhaus ist nicht länglich")
	for rot: float in [0.0, 90.0, 180.0]:
		var m := _ring()
		m.player_start = {"x": 50.0, "z": 3.0, "rot": 0.0, "gesetzt": true}
		m.buildings_placed = [{"key": LONG_HOUSE, "x": 50.0 - away, "z": 3.0, "rot": rot}]
		assert_eq(_ids(m).has("start_im_haus"), rot != 90.0, "rot %.0f" % rot)


func test_stop_without_street() -> void:
	if not _native():
		return
	var m := _ring()
	m.stops = [{"art": "bus", "x": 50.0, "z": 2.0, "rot": 0.0}]
	assert_false(_ids(m).has("halt_ohne_strasse"))
	m.stops.append({"art": "bus", "x": 50.0, "z": 50.0, "rot": 0.0})
	assert_true(_ids(m).has("halt_ohne_strasse"))


func test_map_too_big_for_the_bundle() -> void:
	assert_true(_ids(_ring(), null, MapBundle.MAX_BYTES).has("zu_gross"))
	assert_false(_ids(_ring()).has("zu_gross"))


func test_fallback_without_native_still_finds_the_start() -> void:
	MapCheck.native_enabled = false
	var m := _ring()
	m.player_start = {"x": 300.0, "z": 300.0, "rot": 1.0}
	var ids := _ids(m)
	MapCheck.native_enabled = true
	assert_true(ids.has("kein_start"))


func test_texts_are_german_and_have_a_place() -> void:
	var m := _ring()
	_seg(m, 0, _node(m, -40.0, 0.0), [])
	for e: Dictionary in MapCheck.run(m):
		assert_true(str(e["text"]).length() > 5)
		assert_true(e["severity"] in [&"fehler", &"hinweis"])
	assert_eq(MapCheckText.place(Vector2(12.4, -3.6)), "x 12 · z -4")


func test_neontal_check_time() -> void:
	var m := MapStore.load_map(MapSource.NEONTAL_DIR)
	MapCheck.run(m, 2900)
	var t0 := Time.get_ticks_usec()
	var list := MapCheck.run(m, 2900)
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print(
		(
			"KARTENPRUEFUNG Neontal ms=%.1f funde=%d fehler=%d"
			% [ms, list.size(), MapCheck.error_count(list)]
		)
	)
	assert_true(ms < 200.0, "Neontal-Prüfung zu langsam: %.1f ms" % ms)
