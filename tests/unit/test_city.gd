extends "res://tests/test_case.gd"
## Tests rund um city (zusammengelegt aus 2 Dateien).

# --- city_catalog --------------------------------------------------
# Tests for the cities in the building catalog (CityCatalog, resources/staedte/*.json).


func test_cities_home_first_then_bonn() -> void:
	var cities := CityCatalog.cities()
	assert_eq(cities[0], CityCatalog.HOME)
	assert_true(cities.has("Bonn"))


func test_bonn_tabs() -> void:
	var tabs := CityCatalog.tabs_of("Bonn")
	assert_true(tabs.has("Wahrzeichen"))
	assert_true((tabs["Wahrzeichen"] as Array).has("bonn_wahrzeichen/langer_eugen"))
	assert_eq(HouseCatalog.keys_in("Bonn", "Villen").size(), 3)


func test_city_groups_not_in_home() -> void:
	var tabs := BuildingCatalog.tabs()
	for tab: String in tabs:
		for key: String in tabs[tab]:
			assert_false(key.begins_with("bonn_"), key)
			assert_false(key.begins_with("koeln_"), key)


func test_koeln_tabs() -> void:
	assert_true(CityCatalog.cities().has("Köln"))
	var tabs := CityCatalog.tabs_of("Köln")
	assert_true((tabs["Kirchen"] as Array).has("koeln_kirchen/koelner_dom"))
	assert_true((tabs["Wahrzeichen"] as Array).has("koeln_wahrzeichen/kranhaus_mitte"))
	assert_true((CityCatalog.tabs_of("Bonn")["Wahrzeichen"] as Array).size() > 23)


func test_tabs_from_skips_empty() -> void:
	var keys: Array[String] = ["a/x", "b/y", "a/w"]
	var out := CityCatalog.tabs_from({"A": ["a"], "C": ["c"]}, keys)
	assert_eq(out.keys(), ["A"])
	assert_eq(out["A"], ["a/w", "a/x"] as Array[String])


func test_labels() -> void:
	assert_eq(BuildingCatalog.label_of("bonn_wahrzeichen/muenster"), "Münster")
	assert_eq(BuildingCatalog.category_of("bonn_wahrzeichen/post_tower"), "Wahrzeichen")


# --- city_quarters -------------------------------------------------
# Quarters, roof/facade kit and square furniture.


func test_weighted_order_drops_zero_and_keeps_all_others() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var order := CityQuarters.weighted_order(["a", "b", "c"], [1.0, 0.0, 5.0], rng)
	assert_eq(order.size(), 2)
	assert_false(order.has("b"), "Gewicht 0 fällt weg")


func test_quarter_lookup() -> void:
	assert_eq(CityQuarters.quarter_at("BAHNHOFSVIERTEL", Vector2(0, 282))["name"], "Hotelmeile")
	assert_true(CityQuarters.quarter_at("STADTPARK", Vector2.ZERO).is_empty())


func test_anchor_goes_first_into_block() -> void:
	var b := BlockFinder.Block.new()
	b.polygon = PackedVector2Array(
		[Vector2(300, -150), Vector2(370, -150), Vector2(370, -80), Vector2(300, -80)]
	)
	b.area = 4900.0
	b.area_name = "INDUSTRIE"
	var rects := {
		"werkviertel/gasometer": Rect2(-16, -16, 32, 32),
		"stadtbauten/lagerhalle": Rect2(-6, -5, 12, 10)
	}
	var hits := 0
	for seed: int in 6:
		for p: GlbPlacement in BlockBuildingPlanner.plan(
			[b] as Array[BlockFinder.Block], rects, [] as Array[PackedVector2Array], seed
		):
			hits += int(p.model == "gasometer")
	assert_true(hits >= 1, "Gasometer als Anker gesetzt")


func test_roof_parts_stay_on_roof() -> void:
	var b := GlbPlacement.new()
	b.group = "stadtbauten"
	b.model = "kaufhaus"
	var rects := {
		"stadtbauten/kaufhaus": Rect2(-10, -8, 20, 16),
		"dachbausatz/wassertank": Rect2(-1.5, -1.5, 3, 3)
	}
	var tops := {"stadtbauten/kaufhaus": 20.0, "dachbausatz/wassertank": 7.0}
	for seed: int in 20:
		for p: GlbPlacement in RoofKitPlanner.plan([b] as Array[GlbPlacement], rects, tops, seed):
			var o := p.transform.origin
			assert_eq(o.y, 20.0, "auf Dachhöhe")
			assert_true(absf(o.x) <= 7.5 and absf(o.z) <= 5.5, "innerhalb des Dachs: %s" % o)


## Homes carry no signs and shops have their own.
func test_banners_only_on_special_buildings() -> void:
	for key: String in RoofKitPlanner.FACADE_HOSTS:
		assert_eq(HouseKind.of(key), HouseKind.SPECIAL, key)


func test_real_city_uses_new_packages() -> void:
	var b := TestRealCity.placements()
	var groups := {}
	for p: GlbPlacement in b + CityBuildings.plan_kit(b):
		groups[p.group] = int(groups.get(p.group, 0)) + 1
	for g: String in [
		"altstadt", "hinterhoefe", "werkviertel", "kulturmeile", "oeffentlich", "dachbausatz"
	]:
		assert_true(int(groups.get(g, 0)) >= 1, "Gruppe %s fehlt: %s" % [g, groups])
	assert_eq(int(groups.get("oeffentlich", 0)), 6, "alle öffentlichen Gebäude")
	var sky := int(groups.get("wolkenkratzer", 0))
	assert_true(sky >= 15 and sky <= 25, "Wolkenkratzer im Kern (B29): %d" % sky)


func test_far_meshes_delivered() -> void:
	# Without `_fern` BuildingAssets takes a box (12 triangles = 36 corners).
	for key: String in ["wolkenkratzer/wk_nadel", "hochhaeuser/mt_stufe", "stadtbauten/kaufhaus"]:
		var faces := BuildingAssets.far_mesh(key).get_faces().size()
		assert_true(faces > 36, "%s hat _fern (B26): %d" % [key, faces])


func test_plaza_props_on_paving() -> void:
	var plan := StreetPlanData.load_file(CityBuildings.PLAN, GroundHeight.new())
	var pieces := StreetPlazas.build(StreetGraph.build(plan), plan).pieces
	var props := CityBuildings.plan_plaza_props(CityBuildings.PLAN, [] as Array[GlbPlacement])
	assert_true(props.size() >= 3, "Platzmöbel: %d" % props.size())
	for p: GlbPlacement in props:
		var ok := false
		for poly: PackedVector2Array in pieces:
			ok = ok or GlbPlacement.outside_area(p.footprint, poly) < 0.05
		assert_true(ok, "%s auf Pflaster" % p.model)


## Shuffling depends only on the seed: same city on every start (editor = game).
func test_shuffle_is_seeded() -> void:
	var runs: Array = []
	for n: int in 2:
		var rng := RandomNumberGenerator.new()
		rng.seed = 42
		var arr: Array = range(20)
		CityQuarters.shuffle(arr, rng)
		runs.append(arr)
	assert_eq(runs[0], runs[1], "gleicher Startwert, gleiche Reihenfolge")
	assert_true(runs[0] != range(20), "tatsächlich gemischt")
