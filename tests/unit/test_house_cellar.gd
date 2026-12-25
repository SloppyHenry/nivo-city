extends "res://tests/test_case.gd"
## A house with rooms below the street ([InteriorCellar]): the bowling centre.

const KEY := "freizeit/bowlingcenter"
const FLOOR := -4.2

var _model: InteriorModel = null


func _load() -> InteriorModel:
	if _model == null:
		var entry := InteriorCatalog.load_file().entry(KEY)
		_model = InteriorModel.from_scene(KEY, load(BuildingAssets.path(KEY)) as PackedScene, entry)
	return _model


func test_the_rooms_below_are_known() -> void:
	var below := _load().rooms().filter(func(r: Dictionary) -> bool: return int(r["etage"]) < 0)
	var names := below.map(func(r: Dictionary) -> String: return str(r["typ"]))
	assert_eq(below.size(), 11)
	for name: String in ["lobby", "bahnen", "theke", "schuhverleih", "vip", "billard"]:
		assert_true(names.has(name), name)
	assert_false(names.has("foyer"), "das Foyer liegt oben")
	for r: Dictionary in below:
		assert_almost_eq(float(r["boden_z"]), FLOOR)
		assert_almost_eq(float(r["hoehe_m"]), 3.75)


func test_the_foyer_stands_at_the_height_of_its_furniture() -> void:
	var m := _load()
	assert_almost_eq(m._door_floor(), 0.0)
	var low := INF
	for g: Dictionary in m.pieces:
		if int(g["e"]) == 0 and str(g["teil"]).begins_with("sofa"):
			for xf: Transform3D in g["xfs"]:
				low = minf(low, xf.origin.y)
	assert_almost_eq(low, 0.0)
	for part: Dictionary in EntranceDoors.parts(KEY):
		var box: AABB = (part["xf"] as Transform3D) * (part["mesh"] as Mesh).get_aabb()
		assert_almost_eq(box.position.y, 0.0, 0.01, str(part["name"]))


func test_lanes_and_machines_stand_below() -> void:
	var count := {}
	for g: Dictionary in _load().floor_data(0, false)["einrichtung"]:
		if int(g["e"]) >= 0:
			continue
		var part := str(g["teil"])
		var kind := "bahn" if part.begins_with("bowlingbahn") else part
		count[kind] = int(count.get(kind, 0)) + (g["xfs"] as Array).size()
		for xf: Transform3D in g["xfs"]:
			assert_true(xf.origin.y >= FLOOR - 0.01 and xf.origin.y <= FLOOR + 3.76, part)
	assert_eq(count["bahn"], 6)
	for kind: Array in [
		["billardtisch", 4], ["kicker", 2], ["flipper", 8], ["einarmiger_bandit", 6]
	]:
		assert_eq(count[kind[0]], kind[1], kind[0])
	assert_eq(count["spielautomat"], 4)


func test_the_cellar_has_a_floor_walls_and_doors() -> void:
	var m := _load()
	var low := InteriorMesh.bounds_of(m._extra_s.back())
	assert_almost_eq(low.position.y, -4.35, 0.01)
	assert_true(low.size.x > 25.0 and low.size.z > 40.0, str(low))
	var names := m.leaves.map(func(d: Dictionary) -> String: return str(d["name"]))
	for door: String in ["vip", "wc_damen", "wc_herren"]:
		assert_true(names.has("bowlingcenter_tuer_" + door), door)


## At most eight lamps are lit at once: those of the lanes have to be fewer.
func test_the_lanes_are_lit_along_their_whole_length() -> void:
	var lanes := AABB(Vector3(0.4, FLOOR, -40.7), Vector3(12.3, 3.75, 28.7))
	var at := _load()._lights.filter(
		func(l: Dictionary) -> bool: return lanes.has_point(l["pos"] as Vector3)
	)
	var front := at.filter(func(l: Dictionary) -> bool: return (l["pos"] as Vector3).z > -25.0)
	assert_true(at.size() <= 7, "%d Lampen" % at.size())
	assert_true(front.size() >= 3 and at.size() - front.size() >= 3, "vorn %d" % front.size())
	for l: Dictionary in at:
		assert_false(str(l["name"]).contains("movinghead"), str(l["name"]))


func test_the_street_side_knows_nothing_of_it() -> void:
	assert_true(BuildingAssets.aabb(KEY).position.y > -1.0, str(BuildingAssets.aabb(KEY)))


## Floor, furniture and stairs fit: the parts of the model stand a quarter of a metre lower than
## they are drawn. Without that the top step is too high to climb and one never gets out again.
func test_one_walks_down_and_up_again() -> void:
	var w := World3D.new()
	var body := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_space(body, w.space)
	var shapes: Array[Shape3D] = _load().floor_data(0, false)["formen"]
	for s: Shape3D in shapes:
		PhysicsServer3D.body_add_shape(body, s.get_rid())
	PhysicsServer3D.body_test_motion(body, PhysicsTestMotionParameters3D.new())
	var space := w.direct_space_state
	for pace: float in [0.04, 0.12, 0.3]:
		var p := Vector3(11.8, 0.0, -9.5)
		var way: Array[Vector3] = [
			Vector3(11.8, -2.1, -3.2), Vector3(9.7, -2.1, -3.2), Vector3(9.7, FLOOR, -9.5)
		]
		for goal: Vector3 in way:
			p = _walk(space, p, goal, pace)
			assert_true(p.distance_to(goal) < 0.6, "runter %s statt %s" % [p, goal])
		way.reverse()
		for goal: Vector3 in way.slice(1) + [Vector3(11.8, 0.0, -9.5)]:
			p = _walk(space, p, goal, pace)
			assert_true(p.distance_to(goal) < 0.6, "hoch %s statt %s" % [p, goal])
	PhysicsServer3D.free_rid(body)


func _walk(space: PhysicsDirectSpaceState3D, from: Vector3, goal: Vector3, pace: float) -> Vector3:
	var p := from
	for i: int in ceili(from.distance_to(goal) / pace) * 2:
		var way := Vector3(goal.x - p.x, 0.0, goal.z - p.z)
		if way.length() < pace:
			break
		p = InteriorBody.move(space, p, p + way.normalized() * pace)
	return p


## The ground is cut open where the stairs go down and under the floor, which lies as high.
func test_the_ground_is_open_above_the_stairs() -> void:
	var root := (load(BuildingAssets.path(KEY)) as PackedScene).instantiate()
	var stairs: Dictionary = InteriorModel._json(GlbMeta.extras(root), "treppe_json")
	root.free()
	var hole: Rect2 = ParkingModels.HOLES[KEY][0]
	for part: String in ["lauf_1", "podest", "lauf_2"]:
		var x: Array = stairs[part]["x_m"]
		var y: Array = stairs[part]["y_m"]
		for at: Vector2 in [Vector2(x[0], -float(y[0])), Vector2(x[1], -float(y[1]))]:
			assert_true(hole.grow(0.05).has_point(at), "%s %s" % [part, at])


func test_houses_without_a_cellar_have_none() -> void:
	assert_eq(InteriorCellar.rooms({}), [])
	assert_eq(
		InteriorCellar.rooms({"raeume_json": '[{"name": "saal", "rect_m": [0, 0, 1, 1]}]'}), []
	)
