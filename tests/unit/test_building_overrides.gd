extends "res://tests/test_case.gd"
## Tests for hand-placed buildings (BuildingOverrides).

const TMP := "user://building_overrides_test.json"


func after_each() -> void:
	DirAccess.remove_absolute(TMP)


func test_path_for() -> void:
	assert_eq(
		BuildingOverrides.path_for("res://a/street_plan.json"), "res://a/street_plan.buildings.json"
	)


func test_load_missing() -> void:
	assert_eq(BuildingOverrides.load_entries(TMP).size(), 0)


func test_save_load_roundtrip() -> void:
	var entries: Array[Dictionary] = [
		{"key": "hochhaeuser/artdeco", "x": 12.5, "z": -40.0, "rot": 90.0},
		{"key": "broadway/corner", "x": 0.0, "z": 5.0, "rot": 0.0},
	]
	assert_true(BuildingOverrides.save_entries(TMP, entries))
	var loaded := BuildingOverrides.load_entries(TMP)
	assert_eq(loaded.size(), 2)
	assert_eq(loaded[0]["key"], "hochhaeuser/artdeco")
	assert_almost_eq(float(loaded[0]["x"]), 12.5, 0.0001)
	assert_almost_eq(float(loaded[0]["z"]), -40.0, 0.0001)
	assert_almost_eq(float(loaded[0]["rot"]), 90.0, 0.0001)
	assert_eq(loaded[1]["key"], "broadway/corner")
	assert_almost_eq(float(loaded[1]["x"]), 0.0, 0.0001)
	assert_almost_eq(float(loaded[1]["z"]), 5.0, 0.0001)
	assert_almost_eq(float(loaded[1]["rot"]), 0.0, 0.0001)


func test_skip_no_key() -> void:
	var f := FileAccess.open(TMP, FileAccess.WRITE)
	f.store_string(
		JSON.stringify(
			{
				"version": 1,
				"placements": [{"x": 1.0}, {"key": "", "x": 2.0}, {"key": "g/m", "x": 3.0}]
			}
		)
	)
	f.close()
	var loaded := BuildingOverrides.load_entries(TMP)
	assert_eq(loaded.size(), 1)
	assert_eq(loaded[0]["key"], "g/m")


func test_not_object() -> void:
	var f := FileAccess.open(TMP, FileAccess.WRITE)
	f.store_string("[1,2,3]")
	f.close()
	assert_eq(BuildingOverrides.load_entries(TMP).size(), 0)


func test_transform_rot90() -> void:
	var entry := {"key": "a/b", "x": 0.0, "z": 0.0, "rot": 90.0}
	var xf := BuildingOverrides.transform_of(entry)
	var v := xf * Vector3(1.0, 0.0, 0.0)
	assert_almost_eq(v.x, 0.0, 0.001)
	assert_almost_eq(v.y, 0.0, 0.001)
	assert_almost_eq(v.z, -1.0, 0.001)


func test_footprint() -> void:
	var entry := {"key": "a/b", "x": 10.0, "z": 0.0, "rot": 0.0}
	var xf := BuildingOverrides.transform_of(entry)
	var rect := Rect2(-1.0, -2.0, 2.0, 4.0)
	var fp := BuildingOverrides.footprint_of(xf, rect)
	assert_eq(fp.size(), 4)
	assert_almost_eq(fp[0].x, 9.0, 0.001)
	assert_almost_eq(fp[0].y, -2.0, 0.001)
	assert_almost_eq(fp[1].x, 11.0, 0.001)
	assert_almost_eq(fp[1].y, -2.0, 0.001)
	assert_almost_eq(fp[2].x, 11.0, 0.001)
	assert_almost_eq(fp[2].y, 2.0, 0.001)
	assert_almost_eq(fp[3].x, 9.0, 0.001)
	assert_almost_eq(fp[3].y, 2.0, 0.001)


func test_to_placement() -> void:
	var entry := {"key": "hochhaeuser/artdeco", "x": 1.0, "z": 2.0, "rot": 0.0}
	var rect := Rect2(0.0, 0.0, 1.0, 1.0)
	var p := BuildingOverrides.to_placement(entry, rect)
	assert_eq(p.group, "hochhaeuser")
	assert_eq(p.model, "artdeco")
	assert_eq(p.area_name, "HANDARBEIT")


## A hand-placed Broadway house keeps its slanted ground plan and gets a top attachment.
func test_to_placement_island() -> void:
	for model: String in ["insel_trapez_l", "insel_trapez_l_l"]:
		var key := "broadway/" + model
		var entry := {"key": key, "x": 100.0, "z": -50.0, "rot": 0.0}
		var p := BuildingOverrides.to_placement(entry, BuildingAssets.rect(key))
		var foot := BuildingAssets.footprint(key)
		assert_eq(p.footprint.size(), foot.size())
		for i: int in foot.size():
			assert_almost_eq(p.footprint[i].x, 100.0 + foot[i].x, 0.01)
			assert_almost_eq(p.footprint[i].y, -50.0 - foot[i].y, 0.01)
		assert_true(p.addon.begins_with("insel_spitze_"))
		assert_eq(p.addon.ends_with("_l"), model.ends_with("_l_l"))


func test_apply() -> void:
	var auto1 := GlbPlacement.new()
	auto1.footprint = PackedVector2Array(
		[Vector2(0, 0), Vector2(2, 0), Vector2(2, 2), Vector2(0, 2)]
	)
	var auto2 := GlbPlacement.new()
	auto2.footprint = PackedVector2Array(
		[Vector2(10, 10), Vector2(12, 10), Vector2(12, 12), Vector2(10, 12)]
	)
	var manual := GlbPlacement.new()
	manual.footprint = PackedVector2Array(
		[Vector2(0, 0), Vector2(2, 0), Vector2(2, 2), Vector2(0, 2)]
	)
	var res := BuildingOverrides.apply([auto1, auto2], [manual])
	assert_eq(res.size(), 2)
	assert_eq(res[1], manual)


func test_apply_empty_footprint_stays() -> void:
	var auto := GlbPlacement.new()
	auto.footprint = PackedVector2Array()
	var manual := GlbPlacement.new()
	manual.footprint = PackedVector2Array(
		[Vector2(0, 0), Vector2(2, 0), Vector2(2, 2), Vector2(0, 2)]
	)
	var res := BuildingOverrides.apply([auto], [manual])
	assert_eq(res.size(), 2)


func test_apply_removed() -> void:
	var auto1 := GlbPlacement.new()
	auto1.footprint = PackedVector2Array(
		[Vector2(0, 0), Vector2(2, 0), Vector2(2, 2), Vector2(0, 2)]
	)
	var auto2 := GlbPlacement.new()
	auto2.footprint = PackedVector2Array(
		[Vector2(10, 10), Vector2(12, 10), Vector2(12, 12), Vector2(10, 12)]
	)
	var removed: Array[Vector2] = [Vector2(11.4, 11.0)]
	var res := BuildingOverrides.apply([auto1, auto2], [], removed)
	assert_eq(res.size(), 1)
	assert_eq(res[0], auto1)


func test_removed_roundtrip() -> void:
	var entries: Array[Dictionary] = []
	var removed: Array[Dictionary] = [{"x": 5.5, "z": -3.0}]
	assert_true(BuildingOverrides.save_entries(TMP, entries, removed))
	var loaded := BuildingOverrides.load_removed(TMP)
	assert_eq(loaded.size(), 1)
	assert_almost_eq(loaded[0].x, 5.5, 0.0001)
	assert_almost_eq(loaded[0].y, -3.0, 0.0001)
