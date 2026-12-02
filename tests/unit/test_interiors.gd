extends "res://tests/test_case.gd"
## GI: Katalog, Etagen-Schnitt, Türsuche, Innenraum-Aufbau.

const WOHN := "hochhaeuser/mt_wohn"
const BUDE := "innen/gastro/pommesbude"


func test_catalog_reads_game_file() -> void:
	var cat := InteriorCatalog.load_file()
	assert_true(cat.has(BUDE), "Pommesbude ist betretbar.")
	assert_true(cat.has(WOHN), "mt_wohn ist betretbar.")
	assert_false(cat.has("hochhaeuser/artdeco"), "Nicht gelistet = zu.")
	var door: Dictionary = (cat.entry(BUDE)["tueren"] as Array)[0]
	assert_almost_eq((door["richtung"] as Vector3).z, -1.0, 0.001)


func test_catalog_skips_broken_entries() -> void:
	var cat := InteriorCatalog.new()
	(
		cat
		. read(
			{
				"_hinweis": "x",
				"a/ok": {"art": "laden", "tueren": [{"x": 1, "z": 2, "richtung": [0, 1]}]},
				"a/ohne_tuer": {"art": "laden", "tueren": []},
				"a/falsche_art": {"art": "burg", "tueren": [{"x": 1, "z": 2, "richtung": [0, 1]}]},
				"a/kaputt": {"art": "laden", "tueren": [{"x": "eins", "z": 2, "richtung": [0]}]},
				"a/kein_dict": 5,
			}
		)
	)
	assert_eq(cat.keys(), PackedStringArray(["a/ok"]))
	assert_false(cat.entry("a/ok")["ganz"], "ganz ist standardmäßig aus.")


func test_slice_keeps_only_band() -> void:
	var inner := InteriorMesh.part(_scene(WOHN), InteriorMesh.INNEN)
	var floor5 := InteriorMesh.slice(inner, 15.0, 18.0)
	var n := InteriorMesh.triangle_count(floor5)
	# Durchgehende Schachtwände (über alle Etagen gemeshte Flächen) gehören dazu, sonst nur das Band.
	assert_true(n > 500 and n * 10 < InteriorMesh.triangle_count(inner), "Dreiecke Etage 5: %d" % n)
	var box := floor5.get_aabb()
	assert_true(box.position.y < 15.0 + 3.0 and box.end.y > 15.0, "Etage 5 enthalten: %s" % box)


func test_slice_whole_band_keeps_everything() -> void:
	var inner := InteriorMesh.part(_scene(BUDE), InteriorMesh.INNEN)
	var all := InteriorMesh.slice(inner, -1.0, 100.0)
	assert_eq(InteriorMesh.triangle_count(all), InteriorMesh.triangle_count(inner))
	assert_eq(all.get_surface_count(), inner.get_surface_count())


func test_floor_of() -> void:
	assert_eq(InteriorMesh.floor_of(0.25, 3.0, 29), 0)
	assert_eq(InteriorMesh.floor_of(15.3, 3.0, 29), 5)
	assert_eq(InteriorMesh.floor_of(500.0, 3.0, 29), 28)


func test_door_finder_finds_pommesbude_door() -> void:
	var outer := InteriorMesh.part(_scene(BUDE), InteriorMesh.AUSSEN)
	var doors := DoorFinder.find(outer)
	assert_eq(doors.size(), 1, "Eine Tür: %s" % [doors])
	if doors.size() == 1:
		assert_almost_eq(float(doors[0]["x"]), 4.0, 0.2)
		assert_eq(doors[0]["richtung"], [0.0, -1.0])


func test_room_builds_one_floor_with_collision() -> void:
	var room := InteriorRoom.new()
	assert_true(room.setup(WOHN, InteriorCatalog.load_file().entry(WOHN)))
	assert_eq(room.floors, 29)
	assert_eq(room.lift_count(), 2)
	room.build_floor(5)
	assert_eq(room.current_floor, 5)
	assert_true(int(room.stats["formen"]) >= 1, "Kollision vorhanden.")
	var tris := int(room.stats["dreiecke"])
	assert_true(tris > 1000 and tris < 16000, "Etage statt ganzem Turm: %d" % tris)
	assert_true(int(room.stats["lichter"]) >= 1, "Licht der Etage.")
	room.free()


func test_room_arrival_is_inside() -> void:
	var room := InteriorRoom.new()
	room.setup(BUDE, InteriorCatalog.load_file().entry(BUDE))
	room.build_floor(0)
	var p := room.arrival()
	assert_almost_eq(p.z, -2.05, 0.01, "Hinter der Tür, also weiter innen.")
	assert_true(room.exit_point().z < -4.0, "Ausgang liegt draußen vor der Front.")
	room.free()


func _scene(key: String) -> Node:
	var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate()
	root.queue_free()
	return root
