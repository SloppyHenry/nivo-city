extends "res://tests/test_case.gd"
## B8: Straßenmöbel rasten am Gehweg ein, die Fahrbahn bleibt frei.


func _bands() -> Array[BuildingSnap.Band]:
	var b := BuildingSnap.Band.new(Vector2(-50, 0), Vector2(50, 0), 7.0)
	b.road = 4.0
	return [b]


func test_curb_and_back_row() -> void:
	var lamp := StreetFurnitureSnap.place("strasse/laterne_alt", Vector2(3, 9), _bands())
	assert_true(lamp["ok"])
	assert_true(Vector2(lamp["pos"]).distance_to(Vector2(3, 4.6)) < 0.01)
	assert_true(absf(float(lamp["rot"])) < 0.01, "Front zur Fahrbahn")
	var bench := StreetFurnitureSnap.place("strasse/parkbank", Vector2(3, -2), _bands())
	assert_true(Vector2(bench["pos"]).distance_to(Vector2(3, -6.4)) < 0.01)


func test_road_blocked_and_free_far_away() -> void:
	var bands := _bands()
	var free := StreetFurnitureSnap.place("strasse/poller", Vector2(0, 1), bands, true)
	assert_false(free["ok"])
	var far := StreetFurnitureSnap.place("strasse/poller", Vector2(0, 40), bands)
	assert_true(far["ok"])
	assert_eq(far["pos"], Vector2(0, 40))
	assert_true(is_nan(float(far["rot"])))


func test_without_sidewalk_stands_beside() -> void:
	var b := BuildingSnap.Band.new(Vector2.ZERO, Vector2(10, 0), 12.0)
	b.road = 12.0
	assert_true(StreetFurnitureSnap.offset("strasse/poller", b) > 12.0)


func test_catalog_keys_fit_map_format() -> void:
	var m := MapData.new()
	m.map_name = "Test"
	for key: String in GreeneryCatalog.all_keys():
		m.greenery_objects.append({"key": key, "x": 0.0, "z": 0.0, "rot": 0.0, "scale": 1.0})
		assert_true(ResourceLoader.exists(BuildingAssets.path(key)), key)
	assert_true(MapValidator.validate(MapCodec.to_dict(m)).is_empty())
