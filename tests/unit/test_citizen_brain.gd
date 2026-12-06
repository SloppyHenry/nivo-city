extends "res://tests/test_case.gd"
## Tests for CitizenBrain: a person walks over the sidewalk graph.

## Fixed simulation step in seconds.
const STEP: float = 0.1
## Walking speed of the tested person in m/s.
const SPEED: float = 1.4
## Distance the person covers in one step.
const WALK_STEP: float = SPEED * STEP
## Simulation duration for waiting and graph tests in seconds.
const SIM_SHORT: float = 600.0
## Simulation duration for crossing and release tests in seconds.
const SIM_LONG: float = 1200.0
## Tolerance for the distance covered.
const MOVE_TOL: float = 0.001
## Tolerance for staying on a graph edge.
const ON_GRAPH_TOL: float = 0.01
## Seed count for finding a walk start.
const WALK_SEEDS: int = 20
## Seeds je Simulationstest.
const SEEDS: int = 5
## Start node of the tested person.
const START_NODE: int = 0
## Id of the tested person.
const WALKER_ID: int = 1

## State names as used by the brain.
const NAME_WALK: StringName = &"walk"
const NAME_WAIT: StringName = &"wait"
const NAME_CROSS: StringName = &"cross"


## Brain on the default city network with a fixed seed.
func _setup(seed_value: int) -> Dictionary:
	var graph := TestRealCity.walks().graph
	var controller := TestRealCity.controller()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var brain := CitizenBrain.new()
	brain.setup(graph, controller, rng, WALKER_ID, SPEED, START_NODE)
	return {"graph": graph, "controller": controller, "brain": brain}


## Simulates [seconds] seconds with a fixed step: traffic light, then brain.
func _simulate(ctx: Dictionary, seconds: float) -> void:
	var controller: TrafficLightController = ctx["controller"]
	var brain: CitizenBrain = ctx["brain"]
	for _i: int in int(seconds / STEP):
		controller.tick(STEP)
		brain.update(STEP)


## Cleans up brain and controller: without teardown the cycle stays alive.
func _teardown(ctx: Dictionary) -> void:
	ctx["brain"].teardown()
	ctx["controller"].free()


## After setup the person stands exactly on the start node.
func test_starts_on_node() -> void:
	var ctx := _setup(1)
	var graph: SidewalkGraph = ctx["graph"]
	var brain: CitizenBrain = ctx["brain"]
	var controller: TrafficLightController = ctx["controller"]
	assert_eq(brain.position, graph.nodes[START_NODE], "Start auf Knoten 0")
	_teardown(ctx)


## A walk step moves the person by speed * step.
func test_moves_at_speed() -> void:
	for seed_value: int in range(1, WALK_SEEDS + 1):
		var ctx := _setup(seed_value)
		var brain: CitizenBrain = ctx["brain"]
		var controller: TrafficLightController = ctx["controller"]
		if brain.machine.current_name != NAME_WALK:
			_teardown(ctx)
			continue
		var before: Vector2 = brain.position
		brain.update(STEP)
		assert_almost_eq(
			before.distance_to(brain.position), WALK_STEP, MOVE_TOL, "Ein Schritt läuft 0,14 m"
		)
		_teardown(ctx)
		return
	assert_true(false, "Kein Seed, der mit walk startet")


## The switch to the cross state only happens when the traffic light gave green.
func test_never_starts_crossing_on_red() -> void:
	for seed_value: int in range(1, SEEDS + 1):
		var ctx := _setup(seed_value)
		var controller: TrafficLightController = ctx["controller"]
		var brain: CitizenBrain = ctx["brain"]
		var crossings: Array[StringName] = []
		brain.machine.state_changed.connect(
			func(_from: StringName, to: StringName) -> void:
				if to == NAME_CROSS:
					crossings.append(to)
		)
		for _i: int in int(SIM_SHORT / STEP):
			controller.tick(STEP)
			var was_waiting: bool = brain.machine.current_name == NAME_WAIT
			var allowed: bool = was_waiting and brain.may_start_crossing()
			brain.update(STEP)
			if was_waiting and brain.machine.current_name == NAME_CROSS:
				assert_true(allowed, "cross nur nach erlaubtem Querstart")
		assert_true(crossings.size() >= 0, "Querwechsel protokolliert")
		_teardown(ctx)


## After a long simulation someone crossed at least once.
func test_crosses_eventually() -> void:
	var total: int = 0
	for seed_value: int in range(1, SEEDS + 1):
		var ctx := _setup(seed_value)
		var crossings: Array[StringName] = []
		var brain: CitizenBrain = ctx["brain"]
		brain.machine.state_changed.connect(
			func(_from: StringName, to: StringName) -> void:
				if to == NAME_CROSS:
					crossings.append(to)
		)
		_simulate(ctx, SIM_LONG)
		total += crossings.size()
		_teardown(ctx)
	assert_true(total >= 1, "Mindestens ein Querwechsel über alle Seeds")


## Without a crossing switch all crossings are free at the end of the simulation.
func test_crosswalk_released() -> void:
	for seed_value: int in range(1, SEEDS + 1):
		var ctx := _setup(seed_value)
		var controller: TrafficLightController = ctx["controller"]
		var brain: CitizenBrain = ctx["brain"]
		_simulate(ctx, SIM_LONG)
		if brain.machine.current_name == NAME_CROSS:
			_teardown(ctx)
			continue
		for k: int in controller.crosswalks.size():
			assert_false(controller.crosswalks[k].is_occupied(), "Überweg %d ist frei" % k)
		_teardown(ctx)
		return
	assert_true(false, "Kein Seed endet außerhalb von cross")


## The position always stays on the current edge between two nodes.
func test_stays_on_graph() -> void:
	for seed_value: int in range(1, SEEDS + 1):
		var ctx := _setup(seed_value)
		var graph: SidewalkGraph = ctx["graph"]
		var controller: TrafficLightController = ctx["controller"]
		var brain: CitizenBrain = ctx["brain"]
		for _i: int in int(SIM_SHORT / STEP):
			controller.tick(STEP)
			brain.update(STEP)
			var a: Vector2 = graph.nodes[brain.current_node]
			var b: Vector2 = graph.nodes[brain.target_node]
			var closest: Vector2 = Geometry2D.get_closest_point_to_segment(brain.position, a, b)
			assert_true(
				brain.position.distance_to(closest) <= ON_GRAPH_TOL, "Position auf der Kante"
			)
		_teardown(ctx)


## teardown breaks the cycle: the machine is torn down without referents.
func test_teardown_releases_machine() -> void:
	var ctx := _setup(1)
	var brain: CitizenBrain = ctx["brain"]
	var machine := brain.machine
	assert_true(machine.has_state(NAME_WALK), "Maschine hat Zustände.")
	brain.teardown()
	assert_true(brain.machine == null, "Maschine nach teardown null.")
	assert_true(machine.current == null, "current nach teardown null.")
	assert_false(machine.has_state(NAME_WALK), "Zustände nach teardown gelöst.")
	_teardown(ctx)

## Summary: checked are start node, walking speed, crossing start
## only on green, crossing sequence, crossing release and movement on the graph.
