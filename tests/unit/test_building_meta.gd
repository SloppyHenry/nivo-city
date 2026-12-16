extends "res://tests/test_case.gd"
## The model data file ([BuildingMeta]) matches the GLBs, and the city planned from the file
## alone (as on the dedicated server, which ships without most models) equals the city the
## players plan from the GLBs. Fails after model changes until
## `godot --headless --path . -s res://tools/dev/building_meta.gd` was run.

const RUN := "res://tools/dev/building_meta_run.gd"


func test_file_matches_the_models() -> void:
	var run: GDScript = load(RUN)
	var keys: Array[String] = run.call(&"keys")
	var known := BuildingMeta.keys()
	var stale: Array[String] = []
	for key: String in keys:
		if not known.has(key):
			stale.append(key + " fehlt")
		elif _roundtrip(run.call(&"record", key)) != JSON.stringify(_stored(key)):
			stale.append(key + " veraltet")
	assert_eq(known.size(), keys.size(), "Modelle in der Datei")
	assert_true(stale.is_empty(), "building_meta.gd ausführen: %s" % ", ".join(stale.slice(0, 8)))


func test_city_from_the_file_equals_the_city_from_the_models() -> void:
	var want := _rows(TestRealCity.placements())
	BuildingAssets.use_meta_only()
	var got := _rows(CityBuildings.plan_all(CityBuildings.PLAN, false, false))
	BuildingAssets.clear_cache()
	assert_eq(got.size(), want.size(), "Gebäude")
	var differ := 0
	for i: int in mini(got.size(), want.size()):
		differ += int(got[i] != want[i])
	assert_eq(differ, 0, "abweichende Gebäude")


func test_meta_only_entry_has_no_meshes() -> void:
	BuildingAssets.use_meta_only()
	var key: String = BuildingMeta.keys()[0]
	assert_true(BuildingAssets.exists(key))
	assert_eq(BuildingAssets.near_mesh(key), null)
	assert_true(BuildingAssets.aabb(key).size.length() > 0.0, "Maße aus der Datei")
	BuildingAssets.clear_cache()


var _file: Dictionary = {}


func _stored(key: String) -> Dictionary:
	if _file.is_empty():
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(BuildingMeta.FILE))
		_file = (raw as Dictionary)["models"]
	return _file[key]


static func _rows(list: Array[GlbPlacement]) -> Array[String]:
	var out: Array[String] = []
	for p: GlbPlacement in list:
		out.append("%s/%s %s %s" % [p.group, p.model, p.transform, p.footprint])
	return out


## The record as it reads back from the file (float digits change in the JSON round trip).
static func _roundtrip(record: Dictionary) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(record, "", false, true)))
