extends "res://tests/test_case.gd"
## Tests for loading/saving the greenery override file.

const TMP := "user://greenery_test.json"


func after_each() -> void:
	DirAccess.remove_absolute(TMP)


func test_path_for() -> void:
	assert_eq(
		GreeneryData.path_for("res://a/street_plan.json"), "res://a/street_plan.greenery.json"
	)


func test_load_missing() -> void:
	var d := GreeneryData.load_file("user://nope_greenery.json")
	assert_eq(d["areas"].size(), 0)
	assert_eq(d["objects"].size(), 0)


func test_roundtrip() -> void:
	var areas: Array[Dictionary] = [
		{"shape": "polygon", "points": [[0, 0], [10, 0], [10, 10]], "preset": "park"}
	]
	var objects: Array[Dictionary] = [
		{"key": "baeume/turmbaum_gruen", "x": 1.0, "z": 2.0, "rot": 90.0, "scale": 1.0}
	]
	assert_true(GreeneryData.save_file(TMP, areas, objects))
	var loaded := GreeneryData.load_file(TMP)
	assert_eq(loaded["areas"].size(), 1)
	assert_eq(loaded["objects"].size(), 1)
	assert_eq(loaded["objects"][0]["key"], "baeume/turmbaum_gruen")


func test_skip_invalid() -> void:
	var f := FileAccess.open(TMP, FileAccess.WRITE)
	f.store_string(
		JSON.stringify(
			{
				"version": 1,
				"areas": [{"points": [[0, 0]]}, {"points": [[0, 0], [1, 1]]}],
				"objects": [{"x": 1.0}, {"key": "a/b", "x": 2.0}]
			}
		)
	)
	f.close()
	var loaded := GreeneryData.load_file(TMP)
	assert_eq(loaded["areas"].size(), 1)
	assert_eq(loaded["objects"].size(), 1)


func test_points_of() -> void:
	var area := {"points": [[1.0, 2.0], [3.0, 4.0]]}
	var pts := GreeneryData.points_of(area)
	assert_eq(pts.size(), 2)
	assert_almost_eq(pts[0].x, 1.0, 0.0001)
	assert_almost_eq(pts[0].y, 2.0, 0.0001)


func test_old_tree_keys_load_as_soft_trees() -> void:
	var objs: Array[Dictionary] = [{"key": "baeume/linde", "x": 0.0, "z": 0.0, "rot": 0.0}]
	GreeneryData.save_file(TMP, [] as Array[Dictionary], objs)
	var loaded: Dictionary = GreeneryData.load_file(TMP)
	assert_eq(loaded["objects"][0]["key"], "baeume/blockkrone_gruen")
