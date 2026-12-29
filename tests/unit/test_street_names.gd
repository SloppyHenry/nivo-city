extends "res://tests/test_case.gd"
## Bilingual street names (DE/EN): translation, district/class generation without duplicates,
## language switching, map editor renaming, and backwards compatibility with old maps.


func test_fill_plan_gives_every_street_de_and_en_without_duplicates() -> void:
	var plan := StreetPlanData.new()
	var area := StreetPlanData.Area.new()
	area.name = "INDUSTRIE_OST"
	area.rect = Rect2(-50.0, -50.0, 200.0, 200.0)
	plan.areas.append(area)
	var classes: Array[int] = [
		StreetGraph.Class.MAIN,
		StreetGraph.Class.GRID,
		StreetGraph.Class.LANE,
		StreetGraph.Class.FOOTPATH,
		StreetGraph.Class.HIGHWAY,
	]
	for i: int in 15:
		var r := StreetPlanData.Poly.new()
		r.cls = classes[i % classes.size()]
		r.points = [Vector3(float(i) * 5.0, 0.0, 0.0), Vector3(float(i) * 5.0, 0.0, 40.0)]
		plan.roads.append(r)
	StreetNames.fill_plan(plan)
	var seen_de := {}
	var seen_en := {}
	for r: StreetPlanData.Poly in plan.roads:
		assert_false(r.name.is_empty(), "DE name filled")
		assert_false(r.name_en.is_empty(), "EN name filled")
		assert_false(seen_de.has(r.name.to_lower()), "no duplicate DE: %s" % r.name)
		assert_false(seen_en.has(r.name_en.to_lower()), "no duplicate EN: %s" % r.name_en)
		seen_de[r.name.to_lower()] = true
		seen_en[r.name_en.to_lower()] = true
	assert_true(
		plan.roads[0].name_en.ends_with("Avenue"), "MAIN -> Avenue: %s" % plan.roads[0].name_en
	)
	assert_true(plan.roads[2].name_en.ends_with("Lane"), "LANE -> Lane: %s" % plan.roads[2].name_en)
	assert_true(
		plan.roads[4].name_en.ends_with("Highway"), "HIGHWAY -> Highway: %s" % plan.roads[4].name_en
	)


func test_bundled_neontal_copy_gets_de_and_en_and_switches_language() -> void:
	var map := MapStore.load_map(MapSource.NEONTAL_DIR)
	assert_true(map != null, "Neontal copy loads cleanly")
	var plan := MapPlan.to_plan(map, GroundHeight.new())
	StreetNames.fill_plan(plan, map)
	assert_true(plan.roads.size() > 50, "Neontal has streets")
	for r: StreetPlanData.Poly in plan.roads:
		assert_false(r.name.is_empty(), "DE present")
		assert_false(r.name_en.is_empty(), "EN present")
	var sample := plan.roads[0]
	assert_eq(StreetNames.display(sample.name, sample.name_en, false), sample.name, "DE display")
	assert_eq(StreetNames.display(sample.name, sample.name_en, true), sample.name_en, "EN display")


func test_editor_rename_updates_de_and_en_individually_and_roundtrips() -> void:
	var map := MapData.new()
	map.nodes = [
		{"id": 0, "x": 0.0, "z": 0.0, "y": 0.0},
		{"id": 1, "x": 0.0, "z": 50.0, "y": 0.0},
	]
	map.segments = [
		{
			"id": 0,
			"a": 0,
			"b": 1,
			"class": "MAIN",
			"kind": "strasse",
			"name": "Alte Straße",
			"points": []
		},
	]
	# Old map without name_en stays readable.
	var old_plan := MapPlan.to_plan(map, GroundHeight.new())
	assert_eq(old_plan.roads[0].name, "Alte Straße", "old DE name read")
	assert_eq(old_plan.roads[0].name_en, "", "missing name_en defaults to empty")
	var res := RoadEdit.set_names(map, 0, "Hafenstraße", "Harbor Street")
	assert_false(res.is_empty(), "rename succeeded")
	assert_eq(str(map.segments[0]["name"]), "Hafenstraße", "DE updated")
	assert_eq(str(map.segments[0]["name_en"]), "Harbor Street", "EN updated")
	var new_plan := MapPlan.to_plan(map, GroundHeight.new())
	assert_eq(new_plan.roads[0].name_en, "Harbor Street", "EN read into StreetPlanData")
	# Roundtrip through MapPlan.from_plan preserves both names.
	var copy := MapData.new()
	MapPlan.from_plan(new_plan, copy)
	assert_eq(str(copy.segments[0]["name"]), "Hafenstraße", "roundtrip DE")
	assert_eq(str(copy.segments[0]["name_en"]), "Harbor Street", "roundtrip EN")
