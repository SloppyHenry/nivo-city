extends "res://tests/test_case.gd"
## The model data file ([BuildingMeta]) matches the GLBs, and the city planned from the file
## alone (as on the dedicated server, which ships without most models) equals the city the
## players plan from the GLBs. Fails after model changes until
## `godot --headless --path . -s res://tools/dev/building_meta.gd` was run.

const RUN := "res://tools/dev/building_meta_run.gd"
## Float tolerance for GLB measurements across architectures (arm64 vs x86_64).
const TOL := 1e-4


func test_file_matches_the_models() -> void:
	var run: GDScript = load(RUN)
	var keys: Array[String] = run.call(&"keys")
	var known := BuildingMeta.keys()
	var stale: Array[String] = []
	for key: String in keys:
		if not known.has(key):
			stale.append(key + " fehlt")
		elif not _same(run.call(&"record", key), _stored(key)):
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


## Compares two BuildingMeta JSON structures with float tolerance [constant TOL].
static func _same(a: Variant, b: Variant) -> bool:
	if a is bool or b is bool:
		return a is bool and b is bool and a == b
	if (a is float or a is int) and (b is float or b is int):
		return absf(float(a) - float(b)) <= TOL
	if a is Array and b is Array:
		return _same_array(a as Array, b as Array)
	if a is Dictionary and b is Dictionary:
		return _same_dict(a as Dictionary, b as Dictionary)
	return typeof(a) == typeof(b) and a == b


static func _same_array(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i: int in a.size():
		if not _same(a[i], b[i]):
			return false
	return true


static func _same_dict(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for k: Variant in a.keys():
		if not b.has(k) or not _same(a[k], b[k]):
			return false
	return true
