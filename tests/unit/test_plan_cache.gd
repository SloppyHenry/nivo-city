extends "res://tests/test_case.gd"
## Planungs-Cache: Rundreise gleich, kaputte Dateien werden verworfen.

const MAP := "test_plan_cache"


func after_each() -> void:
	DirAccess.remove_absolute(PlanCache.DIR.path_join("city_%s.cache" % MAP))


func _sample() -> CityPlan:
	var plan := CityPlan.new()
	for i: int in 3:
		var p := GlbPlacement.new()
		p.group = "g"
		p.model = "m%d" % i
		p.transform = Transform3D(Basis.IDENTITY.rotated(Vector3.UP, 0.3 * i), Vector3(i, 2, -i))
		p.footprint = PackedVector2Array([Vector2(0, 0), Vector2(i + 1, 0), Vector2(0, 2)])
		p.area_name = "A"
		p.addon = "x" if i == 1 else ""
		p.addon_offset = Vector3(0, i, 0)
		p.setback = 1.5 * i
		plan.placements.append(p)
	plan.kit.append(plan.placements[0])
	plan.fences.append(PackedVector2Array([Vector2(1, 1), Vector2(2, 5)]))
	return plan


func test_roundtrip_is_identical() -> void:
	var a := _sample()
	assert_true(PlanCache.write(MAP, "k", a._encode()))
	var b := CityPlan._decode(PlanCache.read(MAP, "k"))
	assert_true(b != null and b.from_cache)
	assert_eq(b.placements.size(), 3)
	assert_eq(b.kit.size(), 1)
	assert_eq(b.fences, a.fences)
	for i: int in 3:
		assert_eq(b.placements[i].transform, a.placements[i].transform)
		assert_eq(b.placements[i].footprint, a.placements[i].footprint)
		assert_eq(b.placements[i].model, a.placements[i].model)
		assert_eq(b.placements[i].addon, a.placements[i].addon)
		assert_almost_eq(b.placements[i].setback, a.placements[i].setback)


func test_other_key_is_miss_and_removed() -> void:
	PlanCache.write(MAP, "k", _sample()._encode())
	assert_true(PlanCache.read(MAP, "anderer").is_empty())
	assert_true(PlanCache.read(MAP, "k").is_empty())


func test_corrupt_file_is_discarded() -> void:
	DirAccess.make_dir_recursive_absolute(PlanCache.DIR)
	var path := PlanCache.DIR.path_join("city_%s.cache" % MAP)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("das ist kein Cache, nur Müll 0123456789")
	f.close()
	assert_true(PlanCache.read(MAP, "k").is_empty())
	assert_false(FileAccess.file_exists(path))


func test_wrong_structure_gives_null() -> void:
	assert_true(CityPlan._decode({}) == null)
	assert_true(CityPlan._decode({"p": [[1, 2]], "k": [], "f": []}) == null)


func test_key_is_stable_and_nonempty() -> void:
	var k1 := PlanCache.key_for(CityBuildings.PLAN)
	assert_eq(k1.length(), 64)
	assert_eq(k1, PlanCache.key_for(CityBuildings.PLAN))
