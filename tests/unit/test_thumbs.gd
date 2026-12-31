extends "res://tests/test_case.gd"
## Every model of the build catalog has its preview picture. Missing ones are rendered with
## `tools/dev/bilder/building_thumbs.gd`.


func test_every_catalog_model_has_a_picture() -> void:
	var missing: Array[String] = []
	var seen := 0
	for tab: String in BuildingCatalog.tabs():
		for key: String in BuildingCatalog.tabs()[tab]:
			seen += 1
			if BuildHelp.thumb_of(key) == null and not missing.has(key):
				missing.append(key)
	assert_true(seen > 200, "the catalog was read: %d models" % seen)
	assert_eq(missing, [] as Array[String], "models without a preview picture")
