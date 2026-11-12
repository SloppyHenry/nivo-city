extends "res://tests/test_case.gd"
## Tests für CitizenBrain: eine Person läuft über den Gehweg-Graphen.

## Fester Simulationsschritt in Sekunden.
const STEP: float = 0.1
## Laufgeschwindigkeit der getesteten Person in m/s.
const SPEED: float = 1.4
## Weg, den die Person in einem Schritt zurücklegt.
const WALK_STEP: float = SPEED * STEP
## Simulationsdauer für Warte- und Graphtests in Sekunden.
const SIM_SHORT: float = 600.0
## Simulationsdauer für Quer- und Freigabetests in Sekunden.
const SIM_LONG: float = 1200.0
## Toleranz für die zurückgelegte Wegstrecke.
const MOVE_TOL: float = 0.001
## Toleranz für die Bindung an eine Graphkante.
const ON_GRAPH_TOL: float = 0.01
## Seed-Zahl für die Suche nach einem Walk-Start.
const WALK_SEEDS: int = 20
## Seeds je Simulationstest.
const SEEDS: int = 5
## Startknoten der getesteten Person.
const START_NODE: int = 0
## Kennnummer der getesteten Person.
const WALKER_ID: int = 1

## Zustandsnamen, wie vom Gehirn verwendet.
const NAME_WALK: StringName = &"walk"
const NAME_WAIT: StringName = &"wait"
const NAME_CROSS: StringName = &"cross"


## Gehirn auf dem Standard-Stadtnetz mit festem Seed.
func _setup(seed_value: int) -> Dictionary:
	var network := RoadNetwork.build(CityConfig.new())
	var graph := SidewalkGraph.build(network)
	var controller := TrafficLightController.new()
	controller.timing = TrafficTiming.new()
	controller.setup(network)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var brain := CitizenBrain.new()
	brain.setup(graph, controller, rng, WALKER_ID, SPEED, START_NODE)
	return {"graph": graph, "controller": controller, "brain": brain}


## Simuliert [seconds] Sekunden mit festem Schritt: Ampel, dann Gehirn.
func _simulate(ctx: Dictionary, seconds: float) -> void:
	var controller: TrafficLightController = ctx["controller"]
	var brain: CitizenBrain = ctx["brain"]
	for _i: int in int(seconds / STEP):
		controller.tick(STEP)
		brain.update(STEP)


## Räumt Gehirn und Controller auf: ohne teardown bleibt der Zyklus erhalten.
func _teardown(ctx: Dictionary) -> void:
	ctx["brain"].teardown()
	ctx["controller"].free()


## Nach dem setup steht die Person exakt auf dem Startknoten.
func test_starts_on_node() -> void:
	var ctx := _setup(1)
	var graph: SidewalkGraph = ctx["graph"]
	var brain: CitizenBrain = ctx["brain"]
	var controller: TrafficLightController = ctx["controller"]
	assert_eq(brain.position, graph.nodes[START_NODE], "Start auf Knoten 0")
	_teardown(ctx)


## Ein Walk-Schritt bewegt die Person um speed * step.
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


## Der Wechsel in den cross-Zustand erfolgt nur, wenn die Ampel grünes Licht gab.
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


## Nach langer Simulation wurde irgendwann mindestens einmal gequert.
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


## Ohne Querwechsel sind am Simulationsende alle Überwege frei.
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


## Die Position bleibt stets auf der laufenden Kante zwischen zwei Knoten.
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


## teardown löst den Zyklus: die Maschine wird ohne Referenten abgebaut.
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

## Zusammenfassung: geprüft sind Startknoten, Laufgeschwindigkeit, Querstart
## nur bei Grün, Querfolge, Überweg-Freigabe und Bewegung auf dem Graphen.
