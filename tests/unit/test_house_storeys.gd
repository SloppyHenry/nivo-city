extends "res://tests/test_case.gd"
## Houses that are sold whole and bring their own rooms ([HouseHome]): the table of what is in the
## way matches the models, one walks in, and the furnishing view shows one storey cut open.

const TABLE := preload("res://tools/dev/innenraum/haus_raeume.gd")
const KEY := "altstadt/haus_fachwerk"
## Opening a house sends the furniture of its owners into the storage: every one is a decision
## (`FREIGEGEBEN` in `hausraeume.rs`), a new model or furniture list opens none.
const OPEN: Array[String] = [
	"altstadt/eckhaus_90",
	"altstadt/eckhaus_90_wohnen",
	"altstadt/haus_baecker_wohnen",
	"altstadt/haus_bar_wohnen",
	"altstadt/haus_buch_wohnen",
	"altstadt/haus_durchfahrt",
	"altstadt/haus_erker",
	"altstadt/haus_erker_wohnen",
	"altstadt/haus_fachwerk",
	"altstadt/haus_fachwerk_wohnen",
	"altstadt/haus_hoch",
	"altstadt/haus_hoch_wohnen",
	"altstadt/haus_mansard",
	"altstadt/haus_mansard_wohnen",
	"altstadt/haus_schmal",
	"bahnhofsviertel/pfandhaus_wohnen",
	"chinatown/teehaus_wohnen",
	"hinterhoefe/hinterhaus",
	"kulturmeile/plattenladen_wohnen",
	"slums/huette_anbau",
	"slums/huette_klein",
	"villen/villa_artdeco",
	"villen/villa_backstein",
	"villen/villa_modern",
]


func _extras(key: String) -> Dictionary:
	var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
	var out := GlbMeta.extras(root)
	root.free()
	return out


func test_the_table_matches_the_models() -> void:
	var text := FileAccess.get_file_as_string(TABLE.OUT)
	var table: Dictionary = JSON.parse_string(text)
	assert_eq(table.keys(), OPEN)
	for key: String in OPEN:
		var extras := _extras(key)
		assert_true(extras.has(HouseList.EXTRA) and extras.has("raeume"), key)
		var fresh: Variant = JSON.parse_string(
			JSON.stringify(TABLE._house(extras, FlatDoors.house_levels(key)))
		)
		assert_true(fresh == table.get(key), key + ": run tools/dev/innenraum/haus_raeume.gd")


func test_only_the_houses_on_the_list_are_open() -> void:
	if not HomeRules.available():
		return
	var units: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FlatDoors.UNITS))
	var open: Array[String] = []
	for key: String in units:
		var levels := FlatDoors.house_levels(key)
		if levels > 0 and not HomeRules.house_storeys("%s@0,0#0.%d" % [key, levels]).is_empty():
			open.append(key)
	open.sort()
	assert_eq(open, OPEN)
	assert_eq(HouseDoors.open_models(), OPEN)


## The villas were shut until it was decided to open them: one walks in and buys them whole.
func test_the_villas_are_open_and_for_sale() -> void:
	var units: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FlatDoors.UNITS))
	var catalog := InteriorCatalog.load_file()
	for villa: Array in [["artdeco", 3], ["backstein", 2], ["modern", 2]]:
		var key := "villen/villa_" + str(villa[0])
		assert_true(InteriorSites.houses().has(key) and catalog.has(key), key + " ist betretbar")
		assert_true(FlatDoors.is_house(catalog.entry(key), key), key + " ist ein ganzes Haus")
		assert_eq(FlatDoors.house_levels(key), villa[1], key)
		assert_true(units.has(key), key + " ist verkäuflich")


func test_the_pets_at_home_sit_in_the_house() -> void:
	if not HomeRules.available():
		return
	var storey: Dictionary = HomeRules.house_storeys(KEY + "@0,0#0.3")[0]
	var frame := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(frame)
	var pets := [
		{"id": "t1", "art": "katze", "ort": "daheim"}, {"id": "t2", "art": "hund", "ort": "dabei"}
	]
	for k: int in 2:  # a second state puts up no second cat
		HomePets.show(frame, {"typ": storey["typ"], "moebel": []}, pets)
		assert_eq(frame.get_child_count(), 1)
	frame.free()


func test_one_walks_into_these_houses_and_not_into_the_others() -> void:
	if not HomeRules.available():
		return
	var catalog := InteriorCatalog.load_file()
	var doors := HouseDoors.new()
	assert_false(doors.add(3, KEY + "@0,0", KEY, Transform3D.IDENTITY, catalog.entry(KEY)))
	assert_eq(doors.open_address(3), KEY + "@0,0#0.3")
	var shut := "haeuser/stadthaus_wohnen"
	var far := Transform3D(Basis(), Vector3(90, 0, 0))
	assert_true(doors.add(4, shut + "@90,0", shut, far, catalog.entry(shut)))
	assert_eq(doors.open_address(4), "")


## The terrain comes after the houses and lifts those on a slope: their street door is up there.
func test_the_street_door_follows_a_house_the_terrain_lifts() -> void:
	var catalog := InteriorCatalog.load_file()
	var doors := HouseDoors.new()
	var shut := "haeuser/stadthaus_wohnen"
	doors.add(4, shut + "@90,0", shut, Transform3D(Basis(), Vector3(90, 0, 0)), catalog.entry(shut))
	var low: Vector3 = doors._list[0]["welt"]
	assert_false(doors.at(low).is_empty())
	doors.follow(4, Transform3D(Basis(), Vector3(90, 5.7, 0)))
	assert_true(doors.at(low).is_empty(), "nothing down there any more")
	assert_eq(str(doors.at(low + Vector3.UP * 5.7)["haus"]), shut + "@90,0")


func test_the_view_of_a_storey_ends_above_the_furniture() -> void:
	if not InteriorSliceRust.active():
		return
	var scene := load(BuildingAssets.path(KEY)) as PackedScene
	var m := InteriorModel.from_scene(KEY, scene, InteriorCatalog.load_file().entry(KEY))
	var data := HouseStage._data(m, 1, 3.25)
	assert_true((data["meshes"] as Array).size() > 0)
	for mesh: ArrayMesh in data["meshes"]:
		var box := mesh.get_aabb()
		assert_true(box.end.y <= 3.25 + HouseStage.CUT + 0.01, "cut at %.2f" % box.end.y)
	for g: Dictionary in data["einrichtung"]:
		assert_eq(int(g["e"]), 1, str(g["teil"]))
