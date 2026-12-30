extends "res://tests/test_case.gd"
## Interiors: catalog, floor cut, door search, interior build.

const WOHN := "hochhaeuser/mt_wohn"
const BUDE := "innen/gastro/pommesbude"


func test_catalog_reads_game_file() -> void:
	var cat := InteriorCatalog.load_file()
	assert_true(cat.has(BUDE), "Pommesbude ist betretbar.")
	assert_true(cat.has(WOHN), "mt_wohn ist betretbar.")
	assert_false(cat.has("industrie/tanklager"), "Kein Haus = zu.")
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
	# Continuous shaft walls (surfaces meshed across all floors) belong to it, otherwise only the band.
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


func test_model_floor_data_one_floor() -> void:
	var m := _model(WOHN)
	assert_eq(m.floors, 29)
	assert_eq(m.lifts.size(), 2)
	var data := m.floor_data(5, false)
	assert_eq(data["etage"], 5)
	var tris := int(data["dreiecke"])
	assert_true(tris > 1000 and tris < 16000, "Etage statt ganzem Turm: %d" % tris)
	assert_eq((data["formen"] as Array).size(), 1, "Eine Kollisionsform aus innen und Hülle.")
	assert_true(int(m.floor_data(5, true)["dreiecke"]) > tris, "Mit Hülle mehr Dreiecke.")
	assert_true((data["lichter"] as Array).size() >= 1, "Licht der Etage.")


func test_room_shows_floor_and_arrival() -> void:
	var m := _model(BUDE)
	var room := InteriorRoom.new()
	room.show_floor(m, m.floor_data(0, false))
	assert_eq(room.current_floor, 0)
	assert_true(int(room.stats["formen"]) >= 1, "Kollision vorhanden.")
	var p := room.arrival()
	assert_almost_eq(p.z, -2.05, 0.01, "Hinter der Tür, also weiter innen.")
	assert_true(room.exit_point().z < -4.0, "Ausgang liegt draußen vor der Front.")
	room.free()


## Without threads (deadlock-free in the test); the scene test measures the background path.
func test_loader_caches_floors_lru() -> void:
	var loader := InteriorLoader.new()
	loader.use_threads = false
	loader.catalog = InteriorCatalog.load_file()
	loader.request(WOHN, 3)
	loader.request(WOHN, 4)
	loader.request("gibt/es_nicht", 0)
	assert_false(loader.is_busy())
	assert_eq(int(loader.floor_data(WOHN, 3)["etage"]), 3)
	assert_eq(int(loader.floor_data(WOHN, 4)["etage"]), 4)
	for f: int in range(5, 9):
		loader.request(WOHN, f)
	assert_true(loader.floor_data(WOHN, 3).is_empty(), "LRU hält höchstens 4 Etagen.")
	loader.release(WOHN)
	assert_true(loader.floor_data(WOHN, 8).is_empty(), "Freigabe leert das Modell.")
	assert_true(loader.model(WOHN) != null, "Das Modell bleibt im Cache.")
	loader.free()


func test_collision_cuts_door_and_adds_ramp() -> void:
	var door := {"pos": Vector3(0, 0, -2), "richtung": Vector3(0, 0, -1)}
	var wall := PackedVector3Array([Vector3(-0.2, 0, -2), Vector3(0.2, 0, -2), Vector3(0, 2, -2)])
	var floor_tri := PackedVector3Array(
		[Vector3(-0.2, 0.25, -2.2), Vector3(0.2, 0.25, -2.2), Vector3(0, 0.25, -1.8)]
	)
	var mesh := ArrayMesh.new()
	for tri: PackedVector3Array in [wall, floor_tri]:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = tri
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var faces := InteriorCollision.faces([mesh] as Array[ArrayMesh], [door], 0.25)
	assert_false(faces.has(Vector3(0, 2, -2)), "Wand in der Tür fällt weg.")
	assert_true(faces.has(Vector3(0, 0.25, -1.8)), "Boden in der Tür bleibt.")
	assert_eq(faces.size(), 3 + 12, "Boden und zwei Rampen-Vierecke.")
	assert_true(faces.has(Vector3(-0.6, 0.0, -3.9)), "Rampe beginnt draußen auf der Straße.")


func test_lift_faces_lobby() -> void:
	var m := _model(WOHN)
	assert_eq(m.lift_facing.size(), 2)
	assert_eq(m.lift_facing[0], Vector3(0, 0, -1), "Kabinentür zeigt in die Lobby.")
	assert_true(m.lift_parts.has("kabine"), "Kabine aus dem GLB.")
	assert_true(m.lift_parts.has_all(["tuer_l", "tuer_r", "anzeige", "ruf"]))


## The cabin opens where the shaft has its doors, whatever room lies nearest.
func test_lifts_open_toward_their_shaft_doors() -> void:
	for key: String in ["hochhaeuser/podium", "hochhaeuser/mt_kasten", "stadtbauten/gruenderzeit"]:
		var m := _model(key)
		assert_true(m.lift_facing.size() > 0, key)
		for side: Vector3 in m.lift_facing:
			assert_eq(side, Vector3(0, 0, -1), key)


func test_look_dims_neon_and_clears_windows() -> void:
	var neon := StandardMaterial3D.new()
	neon.resource_name = "vx_neon_22e7ff"
	neon.emission_enabled = true
	neon.emission_energy_multiplier = 3.0
	var dim := InteriorLook.inside_material(neon)
	assert_almost_eq(dim.emission_energy_multiplier, InteriorLook.NEON_INSIDE, 0.001)
	assert_almost_eq(neon.emission_energy_multiplier, 3.0, 0.001, "Original bleibt.")
	var win := StandardMaterial3D.new()
	win.resource_name = "vx_glaslicht_8fe8ff"
	win.emission_enabled = true
	var glass := InteriorLook.inside_material(win)
	assert_false(glass.emission_enabled, "Fensterleuchte wird klares Glas.")
	assert_true(glass.albedo_color.a < 0.5)


func _model(key: String) -> InteriorModel:
	var scene := load(BuildingAssets.path(key)) as PackedScene
	return InteriorModel.from_scene(key, scene, InteriorCatalog.load_file().entry(key))


func _scene(key: String) -> Node:
	var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate()
	root.queue_free()
	return root


func test_unit_doors_lie_in_the_hallway() -> void:
	var m := _model(WOHN)
	assert_true(HomeDoors.unit_doors(m, 0).is_empty(), "Erdgeschoss: Lobby, keine Wohnungen.")
	for f: int in [1, 2, m.floors - 1]:
		var halls := m.rooms().filter(
			func(r: Dictionary) -> bool: return int(r["etage"]) == f and r["typ"] == "flur"
		)
		var doors := HomeDoors.unit_doors(m, f)
		assert_eq(doors.size(), 4, "Vier Wohnungen am Flur auf Etage %d." % f)
		for d: Dictionary in doors:
			var p: Vector3 = d["pos"]
			var inside := func(h: Dictionary) -> bool: return _holds(h, p)
			assert_true(halls.any(inside), "Tür im Flur: %s" % p)
			assert_almost_eq((d["rein"] as Vector3).length(), 1.0, 0.001)


## Blender y is Godot -z.
static func _holds(r: Dictionary, p: Vector3) -> bool:
	return (
		p.x >= float(r["x"][0]) - 0.01
		and p.x <= float(r["x"][1]) + 0.01
		and -p.z >= float(r["y"][0]) - 0.01
		and -p.z <= float(r["y"][1]) + 0.01
	)


## A bought flat is known by its number: stairs and store rooms must not shift it, and a door
## leads into every flat.
func test_rebuilt_towers_keep_the_numbers_of_their_flats() -> void:
	const FLATS := {
		WOHN: "hinten_l0 hinten_r0 vorn0 vorn1",
		"hochhaeuser/mt_kasten": "hinten_l0 hinten_r0 vorn0 vorn1",
		"hochhaeuser/wohnturm": "hinten_l0 hinten_r0 vorn0 vorn1",
		"hochhaeuser/mt_loft": "hinten_r0 vorn0 vorn1",
		"hochhaeuser/mt_schmal": "hinten_r0 vorn0 vorn1",
		"stadtbauten/altbau_eck": "hinten_l0 hinten_r0 vorn0 vorn1",
		"stadtbauten/gruenderzeit": "hinten_l0 hinten_r0 vorn0 vorn1",
	}
	for key: String in FLATS:
		var m := _model(key)
		for f: int in [1, m.floors - 1]:
			var doors := FlatDoors.of(m, f)
			var names := doors.map(func(d: Dictionary) -> String: return d["einheit"])
			assert_eq(" ".join(PackedStringArray(names)), FLATS[key], "%s, %d" % [key, f])
			for d: Dictionary in doors:
				assert_almost_eq((d["pos"] as Vector3).y, 0.0, 0.001)
