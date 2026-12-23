extends "res://tests/test_case.gd"
## Tests for CitizenSpawner: people are created and walk over the graph.

## Fixed simulation step in seconds.
const STEP: float = 0.1
## Number of citizens per test.
const COUNT: int = 12
## Simulation duration in seconds.
const SIM_SECONDS: float = 20.0
## Minimum distance a citizen has to cover.
const MOVE_MIN: float = 1.0
## Tolerance for the facing in rad.
const HEADING_TOL: float = 0.5
## Tolerance for the ground height because of float32 rounding in Vector3.
const GROUND_TOL: float = 0.001
## Seed for all tests.
const SEED: int = 7
## Citizen count for the companion test.
const FOLLOW_COUNT: int = 30
## Maximum distance of a companion from the leader in m (xz plane): the third one of a
## dog owner's group walks behind on the left (crowd_groups.rs: 0.45 m aside, 1 m back).
const FOLLOW_MAX: float = 1.15
## Lower limit of the sidewalk height set by the graph in m.
const GRAPH_Y_MIN: float = 0.1
## Tolerance for the citizens' sidewalk height in m.
const GRAPH_Y_TOL: float = 0.0001


## World from network, graph, traffic light and randomness with a fixed seed.
func _world() -> Dictionary:
	var graph := TestRealCity.walks().graph
	var controller := TestRealCity.controller()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	return {
		"graph": graph,
		"controller": controller,
		"rng": rng,
		"sidewalk_y": graph.sidewalk_y,
	}


## The target count follows the density and is capped from above.
func test_target_count() -> void:
	assert_eq(CitizenSpawner.target_count(60, 1.0), 60, "volle Dichte")
	assert_eq(CitizenSpawner.target_count(60, 0.5), 30, "halbe Dichte")
	assert_eq(CitizenSpawner.target_count(60, 0.25), 15, "viertel Dichte")
	assert_eq(CitizenSpawner.target_count(60, 2.0), 60, "Dichte über 1")


## The spawner attaches exactly [count] citizens, each with a body child.
func test_spawn_creates_citizens() -> void:
	var world := _world()
	var root := Node.new()
	var spawner := CitizenSpawner.new()
	root.add_child(spawner)
	spawner.spawn(COUNT, world["graph"], world["controller"], world["rng"])
	assert_eq(spawner.get_child_count(), COUNT, "12 Bürger eingehängt")
	assert_eq(spawner.citizens.size(), COUNT, "12 Bürger im Array")
	for citizen: Citizen in spawner.citizens:
		assert_true(citizen.body != null, "Bürger hat ein Körper-Kind")
	root.free()
	(world["controller"] as TrafficLightController).free()


## The sidewalk height comes from the graph; all citizens use the same height.
func test_sidewalk_y_from_graph() -> void:
	var world := _world()
	var graph: SidewalkGraph = world["graph"]
	assert_true(graph.sidewalk_y >= GRAPH_Y_MIN, "Graph-Höhe fehlt")
	var controller: TrafficLightController = world["controller"]
	var root := Node.new()
	var spawner := CitizenSpawner.new()
	root.add_child(spawner)
	spawner.spawn(COUNT, graph, controller, world["rng"])
	for citizen: Citizen in spawner.citizens:
		assert_almost_eq(citizen.sidewalk_y, graph.sidewalk_y, GRAPH_Y_TOL, "Höhe folgt dem Graph")
	root.free()
	controller.free()


## After 20 s at least one citizen has walked over 1 m; the height always stays
## between street and sidewalk.
func test_citizens_move_and_stay_grounded() -> void:
	var world := _world()
	var sidewalk_y: float = world["sidewalk_y"]
	var controller: TrafficLightController = world["controller"]
	var root := Node.new()
	var spawner := CitizenSpawner.new()
	root.add_child(spawner)
	spawner.spawn(COUNT, world["graph"], controller, world["rng"])
	var starts: Array[Vector3] = []
	for citizen: Citizen in spawner.citizens:
		starts.append(citizen.position)
	var moved_any: bool = false
	for _step: int in int(SIM_SECONDS / STEP):
		controller.tick(STEP)
		for i: int in spawner.citizens.size():
			var citizen: Citizen = spawner.citizens[i]
			citizen.advance(STEP)
			assert_true(
				(
					citizen.position.y >= 0.0 - GROUND_TOL
					and citizen.position.y <= sidewalk_y + GROUND_TOL
				),
				"Höhe zwischen 0 und Gehweg"
			)
			if starts[i].distance_to(citizen.position) > MOVE_MIN:
				moved_any = true
	assert_true(moved_any, "Mindestens ein Bürger lief über 1 m")
	root.free()
	controller.free()


## A walking citizen faces its heading direction after the simulation.
func test_citizen_faces_heading() -> void:
	var world := _world()
	var controller: TrafficLightController = world["controller"]
	var root := Node.new()
	var spawner := CitizenSpawner.new()
	root.add_child(spawner)
	spawner.spawn(COUNT, world["graph"], controller, world["rng"])
	for _step: int in int(SIM_SECONDS / STEP):
		controller.tick(STEP)
		for citizen: Citizen in spawner.citizens:
			citizen.advance(STEP)
	var facing: int = -1
	for i: int in spawner.citizens.size():
		if spawner.citizens[i].brain.moving:
			facing = i
			break
	assert_true(facing >= 0, "Es läuft mindestens ein Bürger")
	if facing >= 0:
		var citizen: Citizen = spawner.citizens[facing]
		var ziel: float = atan2(citizen.brain.heading.x, citizen.brain.heading.y)
		assert_true(
			angle_difference(citizen.rotation.y, ziel) <= HEADING_TOL, "Blick folgt dem Heading"
		)
	root.free()
	controller.free()


## After 10 s of simulation companions stay at most 1 m from their
## leader (xz plane).
func test_followers_stay_beside_leader() -> void:
	var world := _world()
	var controller: TrafficLightController = world["controller"]
	var root := Node.new()
	var spawner := CitizenSpawner.new()
	root.add_child(spawner)
	spawner.spawn(FOLLOW_COUNT, world["graph"], controller, world["rng"])
	var steps := int(10.0 / STEP)
	for _step: int in steps:
		controller.tick(STEP)
		for citizen: Citizen in spawner.citizens:
			citizen.advance(STEP)
	var followers: int = 0
	for citizen: Citizen in spawner.citizens:
		if citizen.leader == null:
			continue
		followers += 1
		var dx: float = citizen.brain.position.x - citizen.leader.brain.position.x
		var dy: float = citizen.brain.position.y - citizen.leader.brain.position.y
		assert_true(Vector2(dx, dy).length() <= FOLLOW_MAX, "Begleitung nahe Anführer:in")
	assert_true(followers > 0, "Es gibt mindestens eine Begleitung")
	root.free()
	controller.free()


## The offset to the camera that puts all citizens to sleep (over 360 m).
const FAR_OFFSET := Vector3(0.0, 0.0, 500.0)
## The offset to the camera that sets citizens to coarse instead of full (160..360 m).
const MID_OFFSET := Vector3(0.0, 0.0, 200.0)
## Tolerance for "stands still" in m.
const STILL_TOL: float = 0.0001
## Frame count for one full round of the coarse curve.
const ROUND: int = 8


## Sleeping citizens are invisible, no longer walk and stand still.
func test_activity_sleep_stops_and_hides() -> void:
	var world := _world()
	var controller: TrafficLightController = world["controller"]
	var root := Node.new()
	var spawner := CitizenSpawner.new()
	root.add_child(spawner)
	spawner.spawn(COUNT, world["graph"], controller, world["rng"])
	var starts: Array[Vector3] = []
	for citizen: Citizen in spawner.citizens:
		starts.append(citizen.global_position)
	spawner._apply_activity(spawner.citizens[0].global_position + FAR_OFFSET)
	for i: int in spawner.citizens.size():
		assert_false(spawner.citizens[i].visible, "Schlafende ist unsichtbar")
		assert_eq(
			spawner.citizens[i].process_mode, Node.PROCESS_MODE_DISABLED, "Schlafende läuft nicht"
		)
	for _tick: int in ROUND:
		spawner._process(STEP)
	for i: int in spawner.citizens.size():
		assert_true(
			spawner.citizens[i].global_position.distance_to(starts[i]) <= STILL_TOL,
			"Schlafende bleibt stehen"
		)
	root.free()
	controller.free()


## Coarse citizens stay visible and only advance every 4th frame.
func test_activity_coarse_skips_the_other_frames() -> void:
	var world := _world()
	var controller: TrafficLightController = world["controller"]
	var root := Node.new()
	var spawner := CitizenSpawner.new()
	root.add_child(spawner)
	spawner.spawn(COUNT, world["graph"], controller, world["rng"])
	spawner._apply_activity(spawner.citizens[0].global_position + MID_OFFSET)
	assert_eq(spawner._levels[0], ActivityLevel.COARSE, "200 m stuft grob")
	assert_true(spawner.citizens[0].visible, "Grobe bleibt sichtbar")
	assert_eq(spawner.citizens[0].process_mode, Node.PROCESS_MODE_DISABLED, "Grobe Framezeit aus")
	spawner._process(STEP)
	var after_first: Vector3 = spawner.citizens[0].global_position
	for _tick: int in ActivityLevel.COARSE_EVERY - 1:
		spawner._process(STEP)
	assert_true(
		spawner.citizens[0].global_position.distance_to(after_first) <= STILL_TOL,
		"Die Frames nach dem Tick bringen nichts"
	)
	root.free()
	controller.free()


## Summary: checked are target count, creation, movement with
## ground height, facing and companion distance; plus the activity levels.


## On the server people appear around a guest only where nobody sees them pop up: at a
## distance from every guest, but close enough to walk into the picture.
func test_guest_nodes_keep_their_distance_from_all_guests() -> void:
	var graph := SidewalkGraph.new()
	for x: int in 40:
		graph.nodes.append(Vector2(x * 10.0, 0.0))
	var guests: Array[Vector3] = [Vector3.ZERO, Vector3(200.0, 0.0, 0.0)]
	var got := CitizenRecycler.guest_nodes(graph, Vector2.ZERO, guests)
	assert_eq(got, PackedInt32Array([8, 9, 10, 11, 12]), "80 m von beiden Gästen")


## The people live by the game clock (single player), not forever at the start time.
func test_people_follow_the_game_clock() -> void:
	var world := _world()
	var spawner := CitizenSpawner.new()
	spawner.spawn(COUNT, world["graph"], world["controller"], world["rng"])
	if spawner.crowd != null:
		spawner.clock = func() -> float: return 150.0
		NativeCrowd.send_hours(spawner)
		assert_almost_eq(spawner.crowd.call(&"hours"), 23.5, 0.01, "halb zwölf")
	spawner.free()
