extends "res://tests/test_case.gd"
## Tests für den Vordermann in der Kreuzungs-Kurve (Mode.TURN).

## Fester Simulationsschritt in Sekunden.
const STEP: float = 0.1
## Knapper Abstand zum Vordermann in der Kreuzung und Simulationsdauer.
const TURN_GAP: float = VehicleDriver.MIN_GAP
const TURN_WAIT: float = 2.0
## Max. Schritte, bis das Auto die Kreuzung erreicht.
const TURN_LIMIT: int = 2000
## Toleranzen der Tempo-Assertions.
const STOP_TOL: float = 0.05
const CRUISE_TOL: float = 0.001
const TURN_SPEED_TOL: float = 0.2
## Wiederfahrt nach dem Halt in der Kreuzung.
const DRIVE_ON: float = 1.0
## Seeds der drei Tests.
const SEED_BRAKE: int = 1
const SEED_CRUISE: int = 2
const SEED_GHOST: int = 3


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
	driver.setup(graph, controller, rng, 0)
	return {"controller": controller, "driver": driver}


## Ein Simulationsschritt: Ampel weiter, dann das Auto mit dem gegebenen Gap.
func _step(w: Dictionary, gap: float) -> void:
	var controller: TrafficLightController = w["controller"]
	var driver: VehicleDriver = w["driver"]
	controller.tick(STEP)
	driver.update(STEP, gap)


## Der Ampel-Controller ist eine Node; hier wieder frei geben.
func _free(w: Dictionary) -> void:
	var controller: TrafficLightController = w["controller"]
	controller.free()


## Fahrt höchstens TURN_LIMIT Schritte ohne Hindernis bis in die Kreuzung.
func _into_turn(w: Dictionary) -> bool:
	var driver: VehicleDriver = w["driver"]
	for _i: int in TURN_LIMIT:
		_step(w, INF)
		if driver.mode == VehicleDriver.Mode.TURN:
			return true
	return false


## In der Kreuzung bremst das Auto den Vordermann; ohne ihn fährt es wieder.
func test_turn_brakes_for_lead() -> void:
	var w := _setup(SEED_BRAKE)
	var driver: VehicleDriver = w["driver"]
	assert_true(_into_turn(w), "Auto ist in der Kreuzung")
	for _i: int in int(TURN_WAIT / STEP):
		_step(w, TURN_GAP)
	assert_almost_eq(driver.speed, 0.0, STOP_TOL, "bremst auf Stillstand")
	for _i: int in int(TURN_WAIT / STEP):
		_step(w, INF)
	assert_true(driver.speed > DRIVE_ON, "fährt wieder")
	_free(w)


## Ohne Vordermann hält das Auto in der Kreuzung das Kreuzungstempo.
func test_turn_keeps_speed_without_lead() -> void:
	var w := _setup(SEED_CRUISE)
	var driver: VehicleDriver = w["driver"]
	assert_true(_into_turn(w), "Auto ist in der Kreuzung")
	for _i: int in int(TURN_WAIT / STEP):
		_step(w, INF)
	assert_true(driver.speed <= VehicleDriver.TURN_SPEED + CRUISE_TOL, "Tempo begrenzt")
	assert_true(driver.speed > TURN_SPEED_TOL, "fährt das Kreuzungstempo")
	_free(w)


## Ein Geister bremst in der Kreuzung vor dem Vordermann.
func test_ghost_respects_lead_in_turn() -> void:
	var w := _setup(SEED_GHOST)
	var driver: VehicleDriver = w["driver"]
	assert_true(_into_turn(w), "Auto ist in der Kreuzung")
	driver.ghost = true
	for _i: int in int(TURN_WAIT / STEP):
		_step(w, TURN_GAP)
	assert_almost_eq(driver.speed, 0.0, STOP_TOL, "Geister bremst in der Kurve")
	_free(w)


## Zusammenfassung: Kurven bremsen den Vordermann (auch Geister), halten ohne
## ihn das Kreuzungstempo und fahren nach dem Halt wieder.
