extends "res://tests/test_case.gd"
## Seats of the street furniture: the table matches the models and benches become venues.


func test_the_table_matches_the_models() -> void:
	var table: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string(BuildingPlaces.STREET_FILE)
	)
	assert_true(table.has("props/parkbank_modern_neon"))
	for key: String in table:
		var path := "res://assets/models/%s.glb" % key
		var scene := (load(path) as PackedScene).instantiate()
		var raw: String = GlbMeta.extras(scene).get("sitzplaetze_json", "")
		scene.free()
		assert_eq(BuildingPlaces.seats(key).size(), (JSON.parse_string(raw) as Array).size(), key)


func test_a_bench_offers_two_seats_in_front_of_it() -> void:
	var venues := NightVenues.new()
	var at := Transform3D(Basis.IDENTITY, Vector3(10.0, 0.0, 20.0))
	venues.add("props/parkbank_modern_neon", at)
	venues.add("props/parkbank_modern_neon", at)
	assert_eq(venues.list.size(), 1, "listed once")
	var bench: NightVenues.Venue = venues.list[0]
	assert_eq(bench.stands.size(), 2)
	assert_true(bench.spot(0).distance_to(bench.spot(1)) > 0.5, "two places apart")
	assert_true(bench.spot(0).distance_to(at.origin) < 1.2, "reached from the bench")
	assert_true(venues.near(Vector2(10.0, 19.0), 1.0).has(bench))
