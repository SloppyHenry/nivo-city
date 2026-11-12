extends "res://tests/test_case.gd"
## Tests für CarPhysics: die Arcade-Fahrphysik des Spielerautos.

## Fester Simulationsschritt in Sekunden.
const STEP: float = 0.1
## Simulationsdauern der Tests in Sekunden.
const SIM_FULL: float = 10.0
const SIM_1: float = 1.0
const SIM_2: float = 2.0
const SIM_5: float = 5.0
const SIM_HALF: float = 0.5
## Toleranzen und Schwellen.
const ACCEL_TOL: float = 0.01
const COAST_TOL: float = 0.05
const HIT_TOL: float = 0.001
const AXIS_TOL: float = 0.001
const MIN_RUN: float = 5.0
## Vergleichswerte für Tempo-Check.
const SPEED_20: float = 20.0
const FULL_SPEED: float = CarPhysics.ACCEL * SIM_1
## Rechteck, Testpositionen und halbe Kartenbreite.
const REKT: Rect2 = Rect2(10.0, -10.0, 20.0, 20.0)
const EDGE_POS: Vector2 = Vector2(9.5, 0.0)
const CENTER_POS: Vector2 = Vector2(15.0, 0.0)
const OVER_POS: Vector2 = Vector2(200.0, 0.0)
const MAP_HALF: float = 100.0


## Eine Zeit lang mit festen Steuerwerten simulieren.
func _run(car: CarPhysics, seconds: float, throttle: float, steer: float) -> void:
	for _i: int in int(seconds / STEP):
		car.step(STEP, throttle, steer, false)


## Abstand der Position zum Rechteck REKT (0 bei Überdeckung).
func _dist(pos: Vector2) -> float:
	var closest := Vector2(
		clampf(pos.x, REKT.position.x, REKT.end.x),
		clampf(pos.y, REKT.position.y, REKT.end.y)
	)
	return (pos - closest).length()


## Nach 1 s Vollgas das Tempo beschleunigt; nach 10 s erreicht es MAX_SPEED.
func test_accelerates_and_caps() -> void:
	var car := CarPhysics.new()
	_run(car, SIM_1, 1.0, 0.0)
	assert_almost_eq(car.speed, FULL_SPEED, ACCEL_TOL, "nach 1 s Vollgas")
	_run(car, SIM_FULL, 1.0, 0.0)
	assert_eq(car.speed, CarPhysics.MAX_SPEED, "Vollgas begrenzt")


## Bei yaw 0 fährt das Auto gerade nach +z; bei yaw π/2 gerade nach +x.
func test_moves_forward_along_yaw() -> void:
	var car := CarPhysics.new()
	_run(car, SIM_2, 1.0, 0.0)
	assert_true(car.position.y > MIN_RUN, "fährt nach +z")
	assert_true(absf(car.position.x) < AXIS_TOL, "kein Seitenversatz")
	car.place(Vector2.ZERO, PI * 0.5)
	_run(car, SIM_2, 1.0, 0.0)
	assert_true(car.position.x > MIN_RUN, "fährt nach +x")


## Ohne Gas läuft das Tempo mit FRICTION aus.
func test_coasting_slows_down() -> void:
	var car := CarPhysics.new()
	_run(car, SIM_5, 1.0, 0.0)
	var start: float = car.speed
	_run(car, SIM_2, 0.0, 0.0)
	assert_almost_eq(
		start - car.speed,
		CarPhysics.FRICTION * SIM_2,
		COAST_TOL,
		"Tempo-Verlust beim Auslaufen"
	)


## Vollbremse stoppt auf 0, niemals negativ.
func test_brake_stops() -> void:
	var car := CarPhysics.new()
	car.speed = SPEED_20
	for _i: int in int(SIM_2 / STEP):
		car.step(STEP, 0.0, 0.0, true)
	assert_eq(car.speed, 0.0, "bremst auf genau 0")


## Rückwärtsgas erreicht MAX_REVERSE und bleibt darunter.
func test_reverse() -> void:
	var car := CarPhysics.new()
	_run(car, SIM_5, -1.0, 0.0)
	assert_true(car.speed < 0.0, "fährt rückwärts")
	assert_true(car.speed >= -CarPhysics.MAX_REVERSE, "Rückwärts begrenzt")


## Gas rückwärts bremst erst das Vorwärtstempo herunter, bevor es rückwärts geht.
func test_throttle_back_brakes_first() -> void:
	var car := CarPhysics.new()
	car.speed = FULL_SPEED
	_run(car, SIM_HALF, -1.0, 0.0)
	assert_true(car.speed < FULL_SPEED, "bremst das Tempo")
	assert_true(car.speed > 0.0, "noch nicht rückwärts")


## Rechter Lenkwinkel dreht nach rechts (yaw sinkt), linker dreht nach links.
func test_steer_right_lowers_yaw() -> void:
	var car := CarPhysics.new()
	car.speed = FULL_SPEED
	_run(car, SIM_1, 0.0, 1.0)
	assert_true(car.yaw < 0.0, "rechts senkt den yaw")
	car.place(Vector2.ZERO, 0.0)
	car.speed = FULL_SPEED
	_run(car, SIM_1, 0.0, -1.0)
	assert_true(car.yaw > 0.0, "links hebt den yaw")


## Im Stillstand dreht das Auto nicht, auch wenn gelenkt wird.
func test_no_turn_when_standing() -> void:
	var car := CarPhysics.new()
	_run(car, SIM_2, 0.0, 1.0)
	assert_eq(car.yaw, 0.0, "yaw bleibt 0")


## Kollision von außen: das Auto wird auf HIT_RADIUS Abstand geschoben.
func test_collide_pushes_out() -> void:
	var car := CarPhysics.new()
	car.place(EDGE_POS, 0.0)
	car.speed = FULL_SPEED
	car.collide([REKT], MAP_HALF)
	assert_true(_dist(car.position) >= CarPhysics.HIT_RADIUS - HIT_TOL, "Abstand")
	assert_almost_eq(car.speed, FULL_SPEED * CarPhysics.HIT_SPEED_KEEP, ACCEL_TOL)


## Kollision von innen: das Auto wird zur nächsten Kante hinausgeschoben.
func test_collide_inside_rect() -> void:
	var car := CarPhysics.new()
	car.place(CENTER_POS, 0.0)
	car.collide([REKT], MAP_HALF)
	assert_true(_dist(car.position) >= CarPhysics.HIT_RADIUS - HIT_TOL, "außen")


## Der Kartenrand begrenzt die Position auf half_extent − HIT_RADIUS.
func test_bounds() -> void:
	var car := CarPhysics.new()
	car.place(OVER_POS, 0.0)
	car.collide([], MAP_HALF)
	assert_almost_eq(
		car.position.x,
		MAP_HALF - CarPhysics.HIT_RADIUS,
		HIT_TOL,
		"x begrenzt"
	)
	assert_eq(car.position.y, 0.0, "y unverändert")


## Auto-Kollision: trennt das Auto auf CAR_HIT_DISTANCE und dämpft das Tempo.
func test_car_hit_pushes_out() -> void:
	var car := CarPhysics.new()
	car.place(Vector2.ZERO, 0.0)
	car.speed = SPEED_20
	var blocker := Vector2(0.0, 3.0)
	car.collide_cars([blocker])
	assert_true((car.position - blocker).length() >= CarPhysics.CAR_HIT_DISTANCE - HIT_TOL, "Abstand")
	assert_true(car.position.y <= HIT_TOL, "bleibt vor dem Hindernis stehen")
	assert_almost_eq(car.speed, SPEED_20 * CarPhysics.HIT_SPEED_KEEP, HIT_TOL)


## Hindernis genau auf dem Auto: es wird rückwärts herausgeschoben (yaw 0 = +z).
func test_car_hit_on_same_point() -> void:
	var car := CarPhysics.new()
	car.place(Vector2.ZERO, 0.0)
	car.collide_cars([Vector2.ZERO])
	assert_true(
		car.position.y <= -CarPhysics.CAR_HIT_DISTANCE + HIT_TOL,
		"rückwärts herausgeschoben"
	)


## Personen-Kollision: kleinerer Abstand, stärkere Dämpfung.
func test_ped_hit_pushes_out() -> void:
	var car := CarPhysics.new()
	car.place(Vector2.ZERO, 0.0)
	car.speed = SPEED_20
	var blocker := Vector2(0.0, 1.2)
	car.collide_pedestrians([blocker])
	assert_true((car.position - blocker).length() >= CarPhysics.PED_HIT_DISTANCE - HIT_TOL, "Abstand")
	assert_true(car.position.y <= HIT_TOL, "bleibt vor der Person stehen")
	assert_almost_eq(car.speed, SPEED_20 * CarPhysics.PED_SPEED_KEEP, HIT_TOL)


## Weit entfernte Hindernisse ändern Position und Tempo nicht.
func test_hits_ignore_far() -> void:
	var car := CarPhysics.new()
	car.place(Vector2.ZERO, 0.0)
	car.speed = SPEED_20
	car.collide_cars([Vector2(0.0, 10.0)])
	car.collide_pedestrians([Vector2(2.0, 10.0)])
	assert_eq(car.position, Vector2.ZERO, "Position unverändert")
	assert_eq(car.speed, SPEED_20, "Tempo unverändert")


## Seiten-Fall: ein Auto seitlich der Blickachse wird seitlich hinausgeschoben.
func test_side_hit_pushes_out() -> void:
	var car := CarPhysics.new()
	car.place(Vector2(3.0, 0.0), 0.0)
	car.collide_cars([Vector2.ZERO])
	assert_true(car.position.x >= CarPhysics.CAR_HIT_DISTANCE - HIT_TOL, "seitlich hinaus")
	assert_eq(car.position.y, 0.0, "y unverändert")


## Zusammenfassung: geprüft sind Beschleunigung und Grenze, Fahrt entlang
## yaw, Auslaufen, Bremsen, Rückwärts, Bremsen vor Rückwärts, Lenken nach
## rechts und links, kein Drehen im Stillstand, Kollision von außen und
## innen sowie der Kartenrand; dazu Auto- und Personen-Kollision (Hinaus-
## schieben, Rückwärts-Stehen auf dem Hindernis, weite und seitliche Fälle).
