extends "res://tests/test_case.gd"
## Tests for the cities in the building catalog (CityCatalog, resources/staedte/*.json).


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
