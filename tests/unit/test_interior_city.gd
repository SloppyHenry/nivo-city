extends "res://tests/test_case.gd"
## Every house of the city can be entered: catalog coverage, generated interiors,
## furniture, door index.

const DOORS := preload("res://tools/dev/innenraum/haustueren.gd")
const TOWER := "wolkenkratzer/wk_glas"
## Catalog door to entrance of the model (m).
const MAX_GAP := 1.2
## Landmarks whose doors are older than their model; each leaves the list with its rebuild.
const OLD_DOORS: PackedStringArray = [
	"wahrzeichen/hauptbahnhof",
	"wahrzeichen/konzerthaus",
	"wahrzeichen/museum",
	"wahrzeichen/rathaus",
]


func test_every_house_has_an_interior() -> void:
	var cat := InteriorCatalog.load_file()
	var missing: PackedStringArray = []
	for key: String in InteriorSites.houses():
		if not cat.has(key):
			missing.append(key)
	assert_eq(missing, PackedStringArray(), "gebaeude_katalog.gd neu laufen lassen.")
	for key: String in CityQuarters.SHOPS:
		assert_true(cat.has(key), key)


## The way in is cut free at the catalog door: it has to be where the model has an entrance.
func test_doors_are_at_the_entrances() -> void:
	var cat := InteriorCatalog.load_file()
	var bad: PackedStringArray = []
	for key: String in cat.keys():
		var entry := cat.entry(key)
		if bool(entry.get("erzeugt", false)) or not BuildingAssets.exists(key):
			continue
		var entrances := BuildingAssets.entrances(key)
		if entrances.is_empty() or OLD_DOORS.has(key):
			continue
		var door: Vector3 = entry["tueren"][0]["pos"]
		var gap := INF
		for e: Dictionary in entrances:
			var pos: Vector3 = e["pos"]
			gap = minf(gap, Vector2(pos.x - door.x, pos.z - door.z).length())
		if gap > MAX_GAP:
			bad.append("%s %.1f m" % [key, gap])
	assert_eq(bad, PackedStringArray(), "gebaeude_katalog.gd -- <key>")


## Rooms are loaded near the doors of the catalog only: through a side door it does not know one
## would walk into nothing.
func test_every_way_into_a_house_is_in_the_catalog() -> void:
	var cat := InteriorCatalog.load_file()
	var bad: PackedStringArray = []
	for key: String in cat.keys():
		var entry := cat.entry(key)
		if bool(entry["erzeugt"]) or OLD_DOORS.has(key) or not BuildingAssets.exists(key):
			continue
		var house := (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
		for e: Dictionary in DOORS.ways_in(house):
			var at: Vector3 = e["pos"]
			var known := (entry["tueren"] as Array).any(
				func(d: Dictionary) -> bool: return DOORS.gap(d["pos"], at) < MAX_GAP
			)
			if not known:
				bad.append("%s %s" % [key, at])
		house.free()
	assert_eq(bad, PackedStringArray(), "gebaeude_katalog.gd -- <key>")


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


func test_shop_has_furniture() -> void:
	var cat := InteriorCatalog.load_file()
	var key := "kulturmeile/cafe"
	var scene := load(BuildingAssets.path(key)) as PackedScene
	var m := InteriorModel.from_scene(key, scene, cat.entry(key))
	var data := m.floor_data(0, false)
	var pieces := (data["moebel"] as Array).size() + (data["einrichtung"] as Array).size()
	assert_true(pieces >= 2, "Theke und Regale.")
	# A house with a sales room is furnished by its shop.
	key = "altstadt/haus_baecker"
	scene = load(BuildingAssets.path(key)) as PackedScene
	m = InteriorModel.from_scene(key, scene, cat.entry(key))
	data = m.floor_data(0, false)
	assert_eq((data["moebel"] as Array).size(), 0, "Den Laden stellt StoreView.")
	assert_eq(m.stair_levels(), 4, "Haus mit Treppe: ein Stück, vier Ebenen.")


func test_index_finds_nearest_door() -> void:
	var index := InteriorIndex.new()
	var entry := {"tueren": [{"pos": Vector3(0, 0, -4)}]}
	index.add(Transform3D(Basis(), Vector3(100, 0, 0)), entry)
	index.add(Transform3D(Basis(), Vector3(10, 0, 0)), entry)
	index.add(Transform3D(Basis(), Vector3(0, -400, 0)), entry, true)
	assert_eq(index.near(Vector3.ZERO, 25.0), PackedInt32Array([1]))
	assert_almost_eq(index.distance(1, Vector3(10, 0, -4)), 0.0, 0.01)


## Who walks up to the side door of a long house has its rooms, though the main door is behind.
func test_rooms_load_ahead_of_a_side_door() -> void:
	var index := InteriorIndex.new()
	var doors := [{"pos": Vector3(0, 0, 50)}, {"pos": Vector3(0, 0, -12)}]
	index.add(Transform3D(), {"tueren": doors})
	assert_eq(index.pick(Vector3.ZERO, Vector3.FORWARD, 25.0, 1), PackedInt32Array([0]))
	assert_eq(index.pick(Vector3.ZERO, Vector3.BACK, 25.0, 1), PackedInt32Array())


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


## An apartment larger than its unit hides the neighbour it reaches into, not the one it
## only passes, and leaves alone what is hidden already.
func test_apartment_hides_only_the_neighbours_it_reaches_into() -> void:
	var city := Node3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var mesh := BoxMesh.new()
	mesh.size = Vector3(10, 40, 10)
	mm.mesh = mesh
	mm.instance_count = 3
	var xfs: Array[Transform3D] = []
	for x: float in [0.0, 11.0, 30.0]:
		xfs.append(Transform3D(Basis(), Vector3(x, 0, 0)))
		mm.set_instance_transform(xfs.size() - 1, xfs[-1])
	mm.set_meta(InteriorCityShell.META_XFS, xfs)
	InteriorCityShell._note(mm, 0, false)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	city.add_child(mmi)
	var flat := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 10, 4))
	var shell := InteriorCityShell.reaching_into(city, flat, AABB(Vector3.ZERO, Vector3(8, 3, 8)))
	shell.set_shown(false)
	assert_eq((mm.get_meta(InteriorCityShell.META_OFF) as Dictionary).keys(), [0, 1])
	shell.set_shown(true)
	assert_eq((mm.get_meta(InteriorCityShell.META_OFF) as Dictionary).keys(), [0])
	city.free()


## The drive-through of the hospital and the ground before the police garage lie within the
## outline, but whoever stands there is outside.
func test_open_ground_of_a_station_is_outside() -> void:
	var cat := InteriorCatalog.load_file()
	var spots := {
		"wachen/bld_klinik": [Vector3(-7.0, 0.05, -5.0), Vector3(-7.0, 0.05, 2.0)],
		"wachen/bld_polizei": [Vector3(-7.0, 0.05, -5.5), Vector3(-7.0, 0.05, 0.0)],
	}
	for key: String in spots:
		var entry := cat.entry(key)
		var scene := load(BuildingAssets.path(key)) as PackedScene
		var room := InteriorRoom.new()
		room.model = InteriorModel.from_scene(key, scene, entry)
		assert_true(bool(entry["ganz"]), "one piece: its hall is higher than a storey")
		assert_false(room.model.pieces.is_empty(), "furniture list")
		assert_false(room.contains(spots[key][0]), "%s: open ground" % key)
		assert_true(room.contains(spots[key][1]), "%s: room" % key)
		assert_true(room.contains(spots[key][1] + Vector3.UP * 4.0), "%s: upper floor" % key)
		room.free()


func test_a_station_has_all_its_doors() -> void:
	var cat := InteriorCatalog.load_file()
	assert_eq((cat.entry("wachen/bld_klinik")["tueren"] as Array).size(), 4)
	var side: Vector3 = cat.entry("wachen/bld_rettungswache")["tueren"][0]["richtung"]
	assert_true(side.is_equal_approx(Vector3.LEFT), "door at the side")


## In a house with a lift only one floor stands, but its stairwell is closed all the way up:
## from the middle of the stairs no line runs into the open, and the floor follows the figure.
func test_stairwell_is_closed_on_every_floor() -> void:
	var cat := InteriorCatalog.load_file()
	for key: String in ["stadtbauten/gruenderzeit", "stadtbauten/altbau_eck", "vergnuegen/karaoke"]:
		var scene := load(BuildingAssets.path(key)) as PackedScene
		var m := InteriorModel.from_scene(key, scene, cat.entry(key))
		assert_true(m.stairwell != null, key)
		for index: int in [0, 1, m.floors - 1]:
			var gaps := _open_ways(m, m.floor_data(index, false), index)
			assert_eq(gaps, 0, "%s Etage %d: Blicke ins Freie" % [key, index])
		assert_eq(m.stairwell.floor_for(1.0, 0, m.floors), 0)
		assert_eq(m.stairwell.floor_for(2.4, 0, m.floors), 1)
		assert_eq(m.stairwell.floor_for(2.4, 1, m.floors), 1)
		assert_eq(m.stairwell.floor_for(99.0, 1, m.floors), m.floors - 1)


## Rays from the stairs up and to the sides that hit nothing of what stands.
func _open_ways(m: InteriorModel, data: Dictionary, index: int) -> int:
	var tris := PackedVector3Array()
	for shape: ConcavePolygonShape3D in data["formen"]:
		tris.append_array(shape.get_faces())
	for leaf: Dictionary in m.leaves:
		if leaf["treppe"]:
			var mesh: ArrayMesh = leaf["mesh"]
			for v: Vector3 in mesh.get_faces():
				tris.append(v + (leaf["pos"] as Vector3))
	var solid := TriangleMesh.new()
	solid.create_from_faces(tris)
	var mid := m.stairwell.ground.get_center()
	var from := Vector3(mid.x, index * m.floor_height + 2.0, mid.y)
	var gaps := 0
	for up: int in 5:
		for turn: int in 16:
			var flat := Vector3.RIGHT.rotated(Vector3.UP, turn * TAU / 16.0)
			var way := (flat + Vector3.UP * (up * 0.7)).normalized()
			gaps += int(solid.intersect_segment(from, from + way * 100.0).is_empty())
	return gaps
