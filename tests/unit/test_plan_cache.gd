extends "res://tests/test_case.gd"
## Planning cache: round trip equal, broken files are discarded.

const MAP := "test_plan_cache"


func after_each() -> void:
	DirAccess.remove_absolute(PlanCache._path(MAP, "city"))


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
	var path := PlanCache._path(MAP, "city")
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


## Houses, plants and names leave the streets' key alone; a moved node changes it.
func test_street_key_follows_streets_only() -> void:
	var map := MapStore.load_map(MapSource.NEONTAL_DIR)
	var before := MapSource.active_dir
	MapSource.active_dir = "user://karten/_test_street_key"
	assert_true(MapStore.save_map(map, MapSource.active_dir))
	var city := PlanCache.key_for(CityBuildings.PLAN)
	var streets := PlanCache.street_key(CityBuildings.PLAN)
	map.building_seed += 1
	map.start_seed += 1
	assert_true(MapStore.save_map(map, MapSource.active_dir))
	assert_true(PlanCache.key_for(CityBuildings.PLAN) != city)
	assert_eq(PlanCache.street_key(CityBuildings.PLAN), streets)
	map.nodes[0]["x"] = float(map.nodes[0]["x"]) + 0.5
	assert_true(MapStore.save_map(map, MapSource.active_dir))
	assert_true(PlanCache.street_key(CityBuildings.PLAN) != streets)
	DirAccess.remove_absolute(MapSource.active_dir.path_join(MapData.FILE))
	DirAccess.remove_absolute(MapSource.active_dir)
	MapSource.active_dir = before


## The city's cache notes every model it placed, and a changed one makes it stale.
func test_models_of_a_plan_are_checked() -> void:
	ModelUse.begin()
	assert_true(BuildingAssets.exists("wolkenkratzer/" + _tower()))
	BuildingMeta.lettering("gibt/es_nicht")
	var used := ModelUse.finish()
	assert_eq(used.size(), 2)
	assert_true(ModelUse.is_current(used))
	used["gibt/es_nicht"] = 1
	assert_false(ModelUse.is_current(used), "ein neues Modell plant neu")
	assert_false(ModelUse.is_current(null))
	BuildingAssets.exists("wolkenkratzer/" + _tower())
	assert_eq(ModelUse.finish().size(), 0, "außerhalb eines Laufs wird nichts notiert")


func _tower() -> String:
	for key: String in BuildingMeta.keys():
		if key.begins_with("wolkenkratzer/"):
			return key.get_file()
	return ""


## Card 380: two branches with the same version must not share a plan.
func test_key_changes_with_the_code() -> void:
	var stamp := PlanCache.code_stamp()
	assert_false(stamp.is_empty(), "run from the project: the code counts")
	var before := PlanCache.key_for("res://resources/world/plan.json")
	PlanCache._stamp = "other code"
	assert_true(PlanCache.key_for("res://resources/world/plan.json") != before)
	PlanCache._stamp = stamp


## The menu would plan its houses itself, half a minute at the first start, without a word.
func test_finished_plan_of_the_menu_has_the_present_format() -> void:
	var plan := CityPlan.load_ready(MenuCity.PLAN)
	assert_true(plan != null, "menu_map.py und menu_plan.gd in tools/dev/karten ausführen")
	if plan == null:
		return
	assert_true(plan.placements.size() > 100, "Häuser %d" % plan.placements.size())
	assert_true(plan.kit.size() > 100, "Kleinteile %d" % plan.kit.size())


func test_models_of_the_menu_are_there() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(MenuCity.PLAN))
	var data: Dictionary = Marshalls.base64_to_variant(str((raw as Dictionary)["plan"]))
	var gone: Dictionary[String, bool] = {}
	for row: Array in data["p"] + data["k"]:
		var key := "%s/%s" % [row[0], row[1]]
		if not ResourceLoader.exists(BuildingAssets.path(key)):
			gone[key] = true
	assert_true(gone.is_empty(), "Modelle fehlen: %s" % ", ".join(gone.keys()))


## The camera keeps its distance from walls: a house on the route pushed it into a back yard.
func test_menu_flight_stays_on_the_streets() -> void:
	var plan := CityPlan.load_ready(MenuCity.PLAN)
	if plan == null:
		return
	var grid := FootprintGrid.from([] as Array[PackedVector2Array], plan.placements)
	var track := CinematicPath.from_points(MenuCity.route())
	for d: int in range(0, int(track.total), 4):
		var at := track.sample(d)
		var off := at.distance_to(grid.push_out(at, CinematicCamera.WALL_GAP))
		assert_true(off < 8.5, "%s weicht %.1f m aus" % [at, off])  # the rounded turns need some
