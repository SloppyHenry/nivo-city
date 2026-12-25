extends "res://tests/test_case.gd"
## Houses that are sold whole and bring their own rooms ([HouseHome]): the table of what is in the
## way matches the models, one walks in, and the furnishing view shows one storey cut open.

const TABLE := preload("res://tools/dev/innenraum/haus_raeume.gd")
const KEY := "altstadt/haus_fachwerk"


func _extras(key: String) -> Dictionary:
	var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
	var out := GlbMeta.extras(root)
	root.free()
	return out


func test_the_table_matches_the_models() -> void:
	var text := FileAccess.get_file_as_string(TABLE.OUT)
	var table: Dictionary = JSON.parse_string(text)
	var units: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FlatDoors.UNITS))
	assert_true(table.size() >= 7)
	for key: String in units:
		var levels := FlatDoors.house_levels(key)
		if levels == 0:
			continue
		var extras := _extras(key)
		var own := extras.has(HouseList.EXTRA) and extras.has("raeume")
		assert_eq(table.has(key), own, key)
		if own:
			var fresh: Variant = JSON.parse_string(JSON.stringify(TABLE._house(extras, levels)))
			assert_true(fresh == table[key], key + ": run tools/dev/innenraum/haus_raeume.gd")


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
