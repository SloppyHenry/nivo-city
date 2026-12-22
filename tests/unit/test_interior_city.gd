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


## The street in front of the hotel is outside: revolving door and canopy parts sit at
## their nodes and don't stretch the inside of the house onto the road.
func test_inside_ends_at_the_front_wall() -> void:
	var cat := InteriorCatalog.load_file()
	var key := "hochhaeuser/hotel_neon"
	var scene := load(BuildingAssets.path(key)) as PackedScene
	var room := InteriorRoom.new()
	room.model = InteriorModel.from_scene(key, scene, cat.entry(key))
	assert_true(room.model.bounds.position.z > -8.0, "Vorderkante: %s" % room.model.bounds)
	assert_true(room.contains(Vector3(3.0, 0.3, 2.0)), "Halle")
	assert_false(room.contains(Vector3(4.0, 0.0, -5.6)), "unter dem Vordach")
	assert_false(room.contains(Vector3(0.0, 0.0, -10.0)), "auf der Straße")
	room.free()


## Switching a city shell off takes its snow caps along, also caps built later.
func test_city_shell_takes_snow_caps_along() -> void:
	var xfs: Array[Transform3D] = [Transform3D(Basis(), Vector3(40.0, 0.0, 8.0))]
	var city := Node3D.new()
	var near := BuildingBatch._add(city, "test_haus_0_0", BoxMesh.new(), xfs)
	var caps := BuildingBatch._add(near, "test_haus_0_0_schnee", BoxMesh.new(), xfs)
	var shell := InteriorCityShell.lazy(city, "test/haus", xfs[0])
	shell.set_shown(false)
	var late := BuildingBatch._add(near, "spaeter", BoxMesh.new(), xfs)
	InteriorCityShell.follow(near.multimesh, late.multimesh)
	for part: MultiMeshInstance3D in [near, caps, late]:
		assert_true(part.multimesh.get_meta(InteriorCityShell.META_OFF).has(0), part.name)
	shell.set_shown(true)
	assert_true((caps.multimesh.get_meta(InteriorCityShell.META_OFF) as Dictionary).is_empty())
	city.free()
