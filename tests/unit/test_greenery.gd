extends "res://tests/test_case.gd"
## Tests rund um greenery (zusammengelegt aus 2 Dateien).

# --- greenery_generator --------------------------------------------
# Tests for the greenery generator.


func test_density_upper() -> void:
	var area := GreeneryGenerator.default_area("park")
	area["points"] = [[0, 0], [50, 0], [50, 50], [0, 50]]
	area["seed"] = 1
	var objs := GreeneryGenerator.generate(area, null, 0.0)
	var poly := PackedVector2Array([Vector2(0, 0), Vector2(50, 0), Vector2(50, 50), Vector2(0, 50)])
	var m2 := GreeneryGenerator.area_m2(poly)
	var maxc := int(m2 / 100.0 * float(area["density"]))
	assert_true(objs.size() <= maxc, "density upper")


func test_min_dist() -> void:
	var area := GreeneryGenerator.default_area("park")
	area["points"] = [[0, 0], [50, 0], [50, 50], [0, 50]]
	area["seed"] = 2
	var objs := GreeneryGenerator.generate(area, null, 0.0)
	for i in objs.size():
		for j in range(i + 1, objs.size()):
			var a := Vector2(float(objs[i]["x"]), float(objs[i]["z"]))
			var b := Vector2(float(objs[j]["x"]), float(objs[j]["z"]))
			assert_true(a.distance_to(b) >= float(area["min_dist"]) - 0.001, "min_dist")


func test_mask() -> void:
	var mask := GreeneryMask.new()
	mask.add_line(PackedVector2Array([Vector2(0, 30), Vector2(60, 30)]), 5.0)
	var area := GreeneryGenerator.default_area("park")
	area["points"] = [[0, 0], [60, 0], [60, 60], [0, 60]]
	area["seed"] = 3
	var margin := 1.0
	var objs := GreeneryGenerator.generate(area, mask, margin)
	for o in objs:
		var p := Vector2(float(o["x"]), float(o["z"]))
		assert_true(mask.is_free(p, margin), "mask free")


func test_keys_from_mix() -> void:
	var area := GreeneryGenerator.default_area("wiese")
	area["points"] = [[0, 0], [40, 0], [40, 40], [0, 40]]
	area["seed"] = 4
	var objs := GreeneryGenerator.generate(area, null, 0.0)
	var mix: Dictionary = area["mix"]
	for o in objs:
		assert_true(mix.has(str(o["key"])), "key from mix")


func test_deterministic() -> void:
	var area := GreeneryGenerator.default_area("park")
	area["points"] = [[0, 0], [40, 0], [40, 40], [0, 40]]
	area["seed"] = 5
	var a := GreeneryGenerator.generate(area, null, 0.0)
	area["seed"] = 5
	var b := GreeneryGenerator.generate(area, null, 0.0)
	assert_eq(a.size(), b.size())
	for i in a.size():
		assert_eq(a[i]["key"], b[i]["key"])
		assert_almost_eq(float(a[i]["x"]), float(b[i]["x"]), 0.0001)


func test_line_preset() -> void:
	var area := GreeneryGenerator.default_area("allee")
	area["points"] = [[0, 0], [100, 0]]
	area["seed"] = 6
	var objs := GreeneryGenerator.generate(area, null, 0.0)
	assert_true(objs.size() >= 10, "line points")
	for o in objs:
		assert_almost_eq(float(o["z"]), 0.0, 0.001)


# --- greenery_mask -------------------------------------------------
# Tests for the exclusion mask.


func test_point_on_line_blocked() -> void:
	var mask := GreeneryMask.new()
	mask.add_line(PackedVector2Array([Vector2(0, 0), Vector2(10, 0)]), 1.0)
	assert_false(mask.is_free(Vector2(5, 0), 0.0))


func test_far_free() -> void:
	var mask := GreeneryMask.new()
	mask.add_line(PackedVector2Array([Vector2(0, 0), Vector2(10, 0)]), 1.0)
	assert_true(mask.is_free(Vector2(5, 10), 0.0))


func test_margin() -> void:
	var mask := GreeneryMask.new()
	mask.add_line(PackedVector2Array([Vector2(0, 0), Vector2(10, 0)]), 1.0)
	assert_false(mask.is_free(Vector2(5, 1.5), 0.6))
	assert_true(mask.is_free(Vector2(5, 1.5), 0.4))


func test_polygon_blocked() -> void:
	var mask := GreeneryMask.new()
	mask.add_polygon(
		PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10), Vector2(0, 10)])
	)
	assert_false(mask.is_free(Vector2(5, 5), 0.0))


func test_polygon_margin() -> void:
	var mask := GreeneryMask.new()
	mask.add_polygon(
		PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10), Vector2(0, 10)])
	)
	assert_false(mask.is_free(Vector2(11, 5), 2.0))
	assert_true(mask.is_free(Vector2(11, 5), 1.0))
