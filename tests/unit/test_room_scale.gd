extends "res://tests/test_case.gd"
## Sizes of the homes (Rust list and models), inner door leaves and stored furnishings from
## before the rooms grew.

const HOMES: Array[String] = ["einzimmer", "wg_zimmer", "loft", "penthouse"]
const HOTEL := "bahnhofsviertel/hotel_komet"
const TOWER := "hochhaeuser/mt_wohn"


func _model(key: String) -> InteriorModel:
	var scene := load(BuildingAssets.path(key)) as PackedScene
	return InteriorModel.from_scene(key, scene, InteriorCatalog.load_file().entry(key))


func _native(method: StringName, args: Array) -> Dictionary:
	var out: Variant = JSON.parse_string(
		str(ClassDB.class_call_static.callv([&"HomeNative", method] + args))
	)
	return out if out is Dictionary else {}


func test_home_models_match_the_list_in_rust() -> void:
	for kind: String in HOMES:
		var key := "innen/wohnen/" + kind
		var m := _model(key)
		var stand := JSON.stringify({"typ": key, "moebel": []})
		var room: Dictionary = _native(&"for_phone", [stand])["raum"]
		var size := m.bounds.size - Vector3(0.2, 0.0, 0.2)  # without the outer walls
		assert_almost_eq(size.x, float(room["breite"]), 0.06, kind + " width")
		assert_almost_eq(size.z, float(room["tiefe"]), 0.16, kind + " depth")
		assert_almost_eq(float(m.room_meta["hoehe_raum_m"]), float(room["hoehe"]), 0.01, kind)
		assert_true(float(room["hoehe"]) >= 3.5, kind + " is tall enough for the camera")
		var door: Vector3 = (m.entry["tueren"] as Array)[0]["pos"]
		assert_almost_eq(door.x, float(room["tuer_x"]), 0.01, kind + " door")
		assert_almost_eq(door.z, float(room["tuer_z"]), 0.11, kind + " door")
		assert_true(m._lights.size() <= InteriorLights.MAX_LIGHTS, kind + " shows all its lamps")


func test_stair_doors_on_every_floor() -> void:
	var m := _model(HOTEL)
	for f: int in m.floors:
		var stairs := m.leaves.filter(
			func(d: Dictionary) -> bool: return d["treppe"] and int(d["etage"]) == f
		)
		assert_eq(stairs.size(), 1, "stair door on floor %d" % f)
		assert_almost_eq((stairs[0]["pos"] as Vector3).y, f * m.floor_height + 0.25, 0.01)


func test_every_flat_has_its_own_leaf() -> void:
	for key: String in [HOTEL, TOWER]:
		var m := _model(key)
		var seen := {}
		var doors := FlatDoors.of(m, 2)
		assert_true(doors.size() >= 3, key)
		for d: Dictionary in doors:
			assert_true(d.has("blatt"), "%s door %d has a leaf" % [key, int(d["nr"])])
			assert_false(seen.has(d.get("blatt")), "no leaf twice")
			seen[d.get("blatt")] = true


func test_leaves_open_for_the_figure_and_never_block() -> void:
	var m := _model(HOTEL)
	var root := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	InteriorLeaves.hang(m, 2, root)
	var before := RevolvingDoors.focus
	for node: Node in root.get_node(InteriorLeaves.NODE_NAME).get_children():
		var leaf := node as InteriorLeaf
		var solid := leaf.find_children("*", "StaticBody3D", true, false).size()
		RevolvingDoors.focus = leaf.to_global(leaf._middle)
		leaf._process(0.0)
		if String(leaf.name).begins_with("Tuer_"):
			assert_false(leaf.is_open, "flats open with the interaction only")
			assert_eq(solid, 1)
		else:
			assert_true(leaf.is_open, "opens for the figure")
			assert_eq(solid, 0, "never blocks")
			RevolvingDoors.focus += Vector3(0, 0, 4)
			leaf._process(0.0)
			assert_false(leaf.is_open, "shuts behind it")
	RevolvingDoors.focus = before
	root.queue_free()


func test_stair_doors_open_for_other_players() -> void:
	var m := _model(HOTEL)
	var root := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	InteriorLeaves.hang(m, 2, root)
	var before := RevolvingDoors.focus
	RevolvingDoors.focus = Vector3(INF, INF, INF)
	var leaf := (
		root.get_node(InteriorLeaves.NODE_NAME + "/hotel_komet_tuer_treppe_e2") as InteriorLeaf
	)
	RevolvingDoors.others = PackedVector3Array([leaf.to_global(leaf._middle)])
	leaf._process(0.0)
	assert_true(leaf.is_open, "opens for another player")
	RevolvingDoors.others = PackedVector3Array([leaf.to_global(leaf._middle) + Vector3(0, 3, 0)])
	leaf._process(0.0)
	assert_false(leaf.is_open, "not for one on the next floor")
	RevolvingDoors.others = PackedVector3Array()
	RevolvingDoors.focus = before
	root.queue_free()


func test_doors_in_own_walls_are_as_wide_as_the_others() -> void:
	assert_almost_eq(HomeFurnishing.door_width("tuer_holz_glatt", 1.5), 1.4, 0.001)
	assert_almost_eq(HomeFurnishing.door_width("tuer_holz_glatt", 1.0), 1.0, 0.001, "short wall")
	assert_almost_eq(HomeFurnishing.door_width("tuer_doppel", 2.0), 1.8, 0.001)


func test_near_stage_leaves_inner_doors_out() -> void:
	var root := (load(BuildingAssets.path(HOTEL)) as PackedScene).instantiate() as Node3D
	var names := InteriorLeaves.names(root)
	assert_true(names.has("hotel_komet_tuer_treppe_e3"))
	assert_true(names.has("hotel_komet_tuer_e3_vorn1"))
	for n: String in names:
		assert_false(n.contains("eingang") or n.contains("balkon"), n)
	root.free()


func test_old_save_grows_once() -> void:
	var piece := {
		"uid": "m1", "teil": "bett_schrott", "x": 1.9, "y": 0.05, "z": -2.45, "rot": 2, "wand": ""
	}
	var stand := {"typ": "innen/wohnen/einzimmer", "rev": 3, "moebel": [piece]}
	var once := _native(&"sanitize", [JSON.stringify({"eintraege": {"anna": stand}})])
	var bed: Dictionary = once["eintraege"]["anna"]["moebel"][0]
	assert_almost_eq(float(bed["x"]), 2.9, 0.011, "same distance to the side wall")
	assert_almost_eq(float(bed["z"]), -3.45, 0.011, "same distance to the front wall")
	assert_eq(_native(&"sanitize", [JSON.stringify(once)]), once, "only once")
