extends "res://tests/test_case.gd"
## Houses come into the city before the terrain that lifts them: interior and street door follow
## ([method InteriorGame.add_building]), for every kind of house on the way up and down.

const LIFTS: Array[float] = [5.7, 0.8, -2.4]


func test_every_house_is_entered_where_it_stands_on_the_slope() -> void:
	var game := InteriorGame.new()
	var catalog := InteriorCatalog.load_file()
	game.streamer.loader.catalog = catalog
	game.flats._streamer = game.streamer
	var doors := game.flats.house_doors
	var whole: Array[String] = []
	var sold: Array[String] = []
	var n := 0
	for key: String in catalog.keys():
		if bool(catalog.entry(key).get("instanz", false)):
			continue
		n += 1
		var xf := Transform3D(Basis(Vector3.UP, n * 0.7), Vector3(n * 200.0, 0.0, 0.0))
		var site := game.add_building(key, xf)
		var low := _door(doors, site)
		if low != Vector3.INF:
			whole.append(key)
		if FlatDoors.is_house(catalog.entry(key), key) and FlatDoors.house_levels(key) > 0:
			sold.append(key)
		for lift: float in LIFTS:
			xf.origin.y = lift
			assert_eq(game.add_building(key, xf), site, "still the same building: " + key)
			assert_almost_eq(game.streamer.site_transform(site).origin.y, lift, 0.001, key)
			if low != Vector3.INF:
				var up := low + Vector3.UP * lift
				assert_eq(
					int(doors.at(up).get("site", -1)), site, "door of %s at %.1f" % [key, lift]
				)
	assert_true(whole.has("slums/huette_klein") and whole.has("haeuser/stadthaus_wohnen"))
	assert_eq(whole, sold, "every house sold whole has its street door")
	game.free()


## The street door of [param site] in [param doors]; INF if it is not sold whole.
func _door(doors: HouseDoors, site: int) -> Vector3:
	for d: Dictionary in doors._list:
		if d["site"] == site:
			return d["welt"]
	return Vector3.INF
