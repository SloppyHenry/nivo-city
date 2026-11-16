extends "res://tests/test_case.gd"
## Tests für VehicleDriver: die Fahrlogik eines KI-Autos auf dem RoadGraph.

## Fester Simulationsschritt in Sekunden.
const STEP: float = 0.1
## Simulationsdauern der Tests in Sekunden.
const SIM_RED: float = 600.0
const SIM_PEDEST: float = 120.0
const SIM_FOLLOW: float = 10.0
const SIM_GHOST: float = 20.0
const SIM_CRUISE: float = 20.0
const SIM_TURN: float = 600.0
## Seeds je Test.
const SETUP_SEEDS: int = 20
const RED_SEEDS: int = 6
const TURN_SEEDS: int = 3
const FOLLOW_SEEDS: int = 12
const GHOST_SEEDS: int = 12
## Mindestzahl Kreuzungsquerungen über alle Seeds.
const MIN_TURNS: int = 3
## Toleranzen und Schwellen.
const CRUISE_TOL: float = 0.001
const STOP_TOL: float = 0.05
const LANE_TOL: float = 0.01
const SPEED_EPS: float = 0.5
const MIN_CRUISE_SEEN: float = 5.0
const GHOST_RECOVER: float = 1.0
## Kennnummern: Auto und Test-Fußgänger.
const CAR_ID: int = 1
const PEDEST_ID: int = 99
## Dauerhaftes Gap zum Vordermann: frei (INF) oder knapper Stau.
const LEAD_GAP: float = 3.0
const STUCK_GAP: float = VehicleDriver.MIN_GAP


## Auto auf dem Standard-Stadtnetz mit festem Seed.
func _setup(seed_value: int) -> Dictionary:
	var network := RoadNetwork.build(CityConfig.new())
	var graph := RoadGraph.build(network)
	var controller := TrafficLightController.new()
	controller.timing = TrafficTiming.new()
	controller.setup(network)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var driver := VehicleDriver.new()
	driver.setup(graph, controller, rng, CAR_ID)
	return {"graph": graph, "controller": controller, "driver": driver}


## Ein Simulationsschritt: Ampel weiter, dann das Auto.
func _step(w: Dictionary, dt: float, gap: float) -> void:
	var controller: TrafficLightController = w["controller"]
	var driver: VehicleDriver = w["driver"]
	controller.tick(dt)
	driver.update(dt, gap)


## Der Ampel-Controller ist eine Node; hier wieder frei geben.
func _free(w: Dictionary) -> void:
	var controller: TrafficLightController = w["controller"]
	controller.free()


## Das Auto im Kontext.
func _driver(w: Dictionary) -> VehicleDriver:
	return w["driver"]


## Seitlicher Abstand der Position zur Fahrbahnmitte (x bzw. y).
func _lane_off(w: Dictionary, driver: VehicleDriver) -> float:
	var graph: RoadGraph = w["graph"]
	var pos: Vector2 = driver.position()
	var center: Vector2 = graph.center(driver.node)
	if driver.dir == 0 or driver.dir == 1:
		return absf(pos.x - center.x)
	return absf(pos.y - center.y)


## Nach setup steht das Auto auf einer Straße mit Nachbarn vor und hinten.
func test_setup_is_on_a_road() -> void:
	for seed_value: int in range(1, SETUP_SEEDS + 1):
		var w := _setup(seed_value)
		var graph: RoadGraph = w["graph"]
		var driver := _driver(w)
		var travel: float = graph.segment_travel(driver.dir)
		assert_true(driver.node >= 0 and driver.node < graph.size * graph.size, "Kreuzung gültig")
		assert_true(driver.s >= 0.0 and driver.s <= travel, "s im Segment")
		assert_true(driver.mode == VehicleDriver.Mode.SEGMENT, "Start im Segment")
		assert_true(
			graph.neighbor(driver.node, driver.dir) != RoadGraph.NO_NEIGHBOR,
			"Nachbar vor der Kreuzung"
		)
		_free(w)


## In SEGMENT liegt die Position seitlich 2,0 m rechts der Fahrbahnmitte.
func test_position_on_right_lane() -> void:
	for seed_value: int in range(1, SETUP_SEEDS + 1):
		var w := _setup(seed_value)
		var graph: RoadGraph = w["graph"]
		var driver := _driver(w)
		assert_almost_eq(
			_lane_off(w, driver), graph.lane_offset, LANE_TOL, "Spur seitlich versetzt"
		)
		_free(w)


## Auf freier Straße (keine Haltpflicht am Start) bleibt das Tempo <= cruise
## und nach 20 s war mindestens einmal Tempo über 5 m/s.
func test_cruises_on_empty_road() -> void:
	var chosen := -1
	for seed_value: int in range(1, SETUP_SEEDS + 1):
		var w := _setup(seed_value)
		if not _driver(w).must_stop():
			chosen = seed_value
		_free(w)
		if chosen >= 0:
			break
	assert_true(chosen >= 0, "Kein Seed ohne Haltpflicht am Start")
	if chosen < 0:
		return
	var w := _setup(chosen)
	var driver := _driver(w)
	var cruise: float = driver.cruise
	var seen: bool = false
	for _i: int in int(SIM_CRUISE / STEP):
		_step(w, STEP, INF)
		assert_true(driver.speed <= cruise + CRUISE_TOL, "Tempo nie über cruise")
		if driver.speed > MIN_CRUISE_SEEN:
			seen = true
	assert_true(seen, "Fuhr irgendwann schneller als 5 m/s")
	_free(w)


## Der Wechsel in die Kreuzung (TURN) geschieht nie bei Rot der Zufahrtsampel.
func test_never_enters_intersection_on_red() -> void:
	for seed_value: int in range(1, RED_SEEDS + 1):
		var w := _setup(seed_value)
		var controller: TrafficLightController = w["controller"]
		var driver := _driver(w)
		for _i: int in int(SIM_RED / STEP):
			controller.tick(STEP)
			var was_segment: bool = driver.mode == VehicleDriver.Mode.SEGMENT
			var light: TrafficPhaseModel.Light = controller.get_vehicle_signal(
				RoadGraph.approach_id(driver.node, driver.dir)
			)
			driver.update(STEP, INF)
			if driver.mode == VehicleDriver.Mode.TURN and was_segment:
				assert_true(light != TrafficPhaseModel.Light.RED, "TURN bei Rot")
		_free(w)


## Ein belegter Überweg hält das Auto dauerhaft: kein TURN, Tempo 0,
## Haltepunkt nicht überschritten.
func test_stops_for_pedestrian_on_crosswalk() -> void:
	for seed_value: int in range(1, RED_SEEDS + 1):
		var w := _setup(seed_value)
		var controller: TrafficLightController = w["controller"]
		var driver := _driver(w)
		var cw_id: int = RoadGraph.crosswalk_in(driver.node, driver.dir)
		controller.crosswalks[cw_id].enter(PEDEST_ID)
		for _i: int in int(SIM_PEDEST / STEP):
			driver.update(STEP, INF)
			assert_true(driver.mode == VehicleDriver.Mode.SEGMENT, "kein TURN bei belegtem Überweg")
		assert_true(driver.distance_to_stop() >= 0.0, "Haltepunkt nicht überschritten")
		assert_almost_eq(driver.speed, 0.0, STOP_TOL, "steht am Ende")
		_free(w)


## Ein dauerhaftes Gap von 3 m hält das Auto irgendwann: Tempo unter der
## Schwelle und der Haltepunkt bleibt erreicht oder unterschritten. Mindestens
## ein Seed innerhalb von 12 tut das nach 10 s.
func test_follows_lead_gap() -> void:
	var found := false
	for seed_value: int in range(1, FOLLOW_SEEDS + 1):
		var w := _setup(seed_value)
		var driver := _driver(w)
		for _i: int in int(SIM_FOLLOW / STEP):
			_step(w, STEP, LEAD_GAP)
		if (
			driver.speed < SPEED_EPS
			and driver.mode == VehicleDriver.Mode.SEGMENT
			and driver.distance_to_stop() >= 0.0
		):
			found = true
		_free(w)
	assert_true(found, "Kein Seed steht nach 10 s bei Gap 3 m")


## Das Bremslicht: bei knappem Gap verzögert das Auto (`braking` true), auf
## freier Straße verzögert es nicht (`braking` false). Beide Fälle über Seeds.
func test_braking_flag() -> void:
	var found_brake := false
	var found_cruise := false
	for seed_value: int in range(1, FOLLOW_SEEDS + 1):
		var w := _setup(seed_value)
		var driver := _driver(w)
		_step(w, STEP, LEAD_GAP)
		if driver.speed > SPEED_EPS and driver.braking:
			found_brake = true
		_free(w)
		var free := _setup(seed_value)
		var cruising := _driver(free)
		if not cruising.must_stop() and cruising.speed > SPEED_EPS:
			cruising.update(STEP, INF)
			if not cruising.braking:
				found_cruise = true
		_free(free)
	assert_true(found_brake, "Kein Seed verzögert bei Gap 3 m")
	assert_true(found_cruise, "Kein Seed fährt ohne Bremslicht")


## Ein Auto, das bei knappem Gap nicht weiterkommt, wird nach dem Stillstand
## zum Geister und fährt danach wieder.
func test_ghost_after_stuck() -> void:
	var found := false
	for seed_value: int in range(1, GHOST_SEEDS + 1):
		var w := _setup(seed_value)
		var driver := _driver(w)
		var ghost_seen := false
		var drive_later := false
		for _i: int in int(SIM_GHOST / STEP):
			_step(w, STEP, STUCK_GAP)
			if driver.ghost:
				ghost_seen = true
			if ghost_seen and driver.speed > GHOST_RECOVER:
				drive_later = true
		if ghost_seen and drive_later:
			found = true
		_free(w)
	assert_true(found, "Kein Seed wurde Geister und fuhr wieder")


## gap_to misst den freien Abstand vor mir im Korridor.
func test_gap_to() -> void:
	var heading := Vector2(0.0, 1.0)
	assert_eq(VehicleDriver.gap_to(Vector2.ZERO, heading, Vector2(0.0, 10.0)), 6.0)
	assert_true(
		VehicleDriver.gap_to(Vector2.ZERO, heading, Vector2(3.0, 10.0)) == INF, "seitlich außerhalb"
	)
	assert_true(
		VehicleDriver.gap_to(Vector2.ZERO, heading, Vector2(0.0, -5.0)) == INF, "hinter mir"
	)
	assert_true(
		VehicleDriver.gap_to(Vector2.ZERO, heading, Vector2(0.0, 19.0)) == INF,
		"außerhalb der Sichtweite"
	)


## Über alle Seeds 1..3 fährt das Auto in 600 s mindestens dreimal durch eine
## Kreuzung (gezählt werden die TURN -> SEGMENT-Wechsel).
func test_turn_completes() -> void:
	var total := 0
	for seed_value: int in range(1, TURN_SEEDS + 1):
		var w := _setup(seed_value)
		var driver := _driver(w)
		var was_turn := false
		for _i: int in int(SIM_TURN / STEP):
			_step(w, STEP, INF)
			var is_turn := driver.mode == VehicleDriver.Mode.TURN
			if was_turn and not is_turn:
				total += 1
			was_turn = is_turn
		_free(w)
	assert_true(total >= MIN_TURNS, "Mindestens drei Kreuzungsquerungen")

## Zusammenfassung: geprüft sind Start auf Straße, Rechtsverkehr, Tempo auf
## freier Straße, TURN nur bei Grün oder Gelb, Überweg-Halt, Vordermann-Gap,
## Bremslicht-Melde, Geister nach Stillstand, gap_to und Kreuzungsquerungen.
## Der Vordermann in der Kurve selbst ist in `test_vehicle_turn.gd` geprüft.
