extends "res://tests/test_case.gd"
## Every house of the city can be entered: catalog coverage, generated interiors,
## furniture, door index.

const TOWER := "wolkenkratzer/wk_glas"


func test_every_house_has_an_interior() -> void:
	var cat := InteriorCatalog.load_file()
	var missing: PackedStringArray = []
	for key: String in InteriorSites.houses():
		if not cat.has(key):
			missing.append(key)
	assert_eq(missing, PackedStringArray(), "gebaeude_katalog.gd neu laufen lassen.")
	for key: String in CityQuarters.SHOPS:
		assert_true(cat.has(key), key)


func test_generated_floor_has_lift_light_and_open_door() -> void:
	InteriorGeneratedModel.prepare()
	var cat := InteriorCatalog.load_file()
	var m := InteriorGeneratedModel.from_entry(TOWER, cat.entry(TOWER))
	assert_true(m.floors > 40, "Etagen: %d" % m.floors)
	assert_eq(m.lifts.size(), 1)
	var data := m.floor_data(0, false)
	assert_true(int(data["dreiecke"]) > 50 and int(data["dreiecke"]) < 3000)
	assert_true((data["lichter"] as Array).size() >= 1)
	var upper := m.floor_data(12, false)
	assert_eq(upper["etage"], 12)
	assert_true((upper["lichter"] as Array).size() > 1, "Räume am Flur.")


func test_empty_shop_gets_furniture() -> void:
	var cat := InteriorCatalog.load_file()
	var key := "altstadt/haus_baecker"
	var scene := load(BuildingAssets.path(key)) as PackedScene
	var m := InteriorModel.from_scene(key, scene, cat.entry(key))
	var data := m.floor_data(0, false)
	assert_true((data["moebel"] as Array).size() >= 2, "Theke und Regale.")
	assert_eq(m.stair_levels(), 4, "Haus mit Treppe: ein Stück, vier Ebenen.")


func test_index_finds_nearest_door() -> void:
	var index := InteriorIndex.new()
	var entry := {"tueren": [{"pos": Vector3(0, 0, -4)}]}
	index.add(Transform3D(Basis(), Vector3(100, 0, 0)), entry)
	index.add(Transform3D(Basis(), Vector3(10, 0, 0)), entry)
	index.add(Transform3D(Basis(), Vector3(0, -400, 0)), entry, true)
	assert_eq(index.near(Vector3.ZERO, 25.0), PackedInt32Array([1]))
	assert_almost_eq(index.distance(1, Vector3(10, 0, -4)), 0.0, 0.01)
