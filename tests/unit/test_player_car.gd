extends "res://tests/test_case.gd"
## Tests für PlayerCar und die Trefferauswahl des DriveControllers.

## Schrittweite der Simulation in Sekunden.
const DT: float = 0.1
## Abstand der Hindernisse voraus in m und Toleranz der Steh-Assertion.
const BLOCK_CAR_Z: float = 6.0
const BLOCK_PED_Z: float = 4.0
const STOP_TOL: float = 0.01
## Fahrschritte der Hindernis- und der freien Fahrt.
const BLOCK_STEPS: int = 30
const FREE_STEPS: int = 20


## Auto mit Standardwerten ohne Hindernisse.
func _car() -> PlayerCar:
	var car := PlayerCar.new()
	var lots: Array[Rect2] = []
	car.setup(NeonPalette.NEON_CYAN, lots, 100.0)
	return car


## Gas bewegt das Auto vorwärts und die Node-Position folgt der Physik.
func test_drive_moves_node() -> void:
	var car: PlayerCar = _car()
	for _i: int in 20:
		car.drive(DT, 1.0, 0.0, false)
	assert_true(car.position.z > 5.0, "Auto fährt nach +z")
	assert_almost_eq(car.position.z, car.physics.position.y, 0.0001, "Pose = Physik")
	car.free()


## Lenken dreht das Auto auf der Node-Rotation.
func test_steer_rotates_node() -> void:
	var car: PlayerCar = _car()
	for _i: int in 10:
		car.drive(DT, 1.0, -1.0, false)
	assert_true(car.rotation.y > 0.0, "Links lenken erhöht yaw")
	car.free()


## Die Kamera hängt am Auto, ist aber vom Auto entkoppelt.
func test_camera_is_top_level() -> void:
	var car: PlayerCar = _car()
	assert_true(car.camera.top_level, "Kamera folgt selbst")
	car.free()


## Der nächste Punkt innerhalb des Radius gewinnt; sonst −1.
func test_pick_index() -> void:
	var pts: Array[Vector2] = [Vector2(100, 100), Vector2(10, 10), Vector2(30, 30)]
	assert_eq(DriveController.pick_index(pts, Vector2(12, 12), 20.0), 1, "nächster")
	assert_eq(DriveController.pick_index(pts, Vector2(500, 500), 20.0), -1, "keiner")
	var none: Array[Vector2] = []
	assert_eq(DriveController.pick_index(none, Vector2.ZERO, 20.0), -1, "leer")


## Gasfahrt endet vor einem Auto: losgefahren, aber davor stehengeblieben.
func test_drive_stops_before_car() -> void:
	var car: PlayerCar = _car()
	car.place(Vector2.ZERO, 0.0)
	car.car_centers = [Vector2(0.0, BLOCK_CAR_Z)]
	for _i: int in BLOCK_STEPS:
		car.drive(DT, 1.0, 0.0, false)
	assert_true(car.position.z > 0.0, "fährt los")
	assert_true(
		car.position.z <= BLOCK_CAR_Z - CarPhysics.CAR_HIT_DISTANCE + STOP_TOL,
		"bleibt vor dem Auto stehen"
	)
	car.free()


## Gasfahrt endet vor einer Person: Abstand PED_HIT_DISTANCE bleibt eingehalten.
func test_drive_stops_before_pedestrian() -> void:
	var car: PlayerCar = _car()
	car.place(Vector2.ZERO, 0.0)
	car.ped_centers = [Vector2(0.0, BLOCK_PED_Z)]
	for _i: int in BLOCK_STEPS:
		car.drive(DT, 1.0, 0.0, false)
	assert_true(
		car.position.z <= BLOCK_PED_Z - CarPhysics.PED_HIT_DISTANCE + STOP_TOL,
		"bleibt vor der Person stehen"
	)
	car.free()


## Ohne Hindernisse fährt das Auto ungeteilt weiter.
func test_empty_blockers_drive() -> void:
	var car: PlayerCar = _car()
	car.place(Vector2.ZERO, 0.0)
	for _i: int in FREE_STEPS:
		car.drive(DT, 1.0, 0.0, false)
	assert_true(car.position.z > 5.0, "fährt ungeteilt")
	car.free()


## Die Stadt ist flach: das Auto steht immer auf y = 0, ohne Nick und Roll.
func test_pose_is_flat() -> void:
	var car: PlayerCar = _car()
	car.physics.place(Vector2(30.0, -12.0), 0.7)
	car.apply_pose()
	assert_eq(car.position.y, 0.0, "y = 0")
	assert_eq(car.rotation.x, 0.0, "kein Nick")
	assert_eq(car.rotation.z, 0.0, "kein Roll")
	assert_almost_eq(car.rotation.y, 0.7, 0.0001, "Gierwinkel aus der Physik")
	car.free()


## Abgestellt steht das Auto still, ohne Licht und Motor; wieder eingestiegen läuft es.
func test_park_and_unpark() -> void:
	var car: PlayerCar = _car()
	car.physics.speed = 5.0
	car.park()
	assert_true(car.is_parked(), "abgestellt")
	assert_eq(car.physics.speed, 0.0, "steht")
	assert_false((car.get_node("Scheinwerfer") as SpotLight3D).visible, "Licht aus")
	assert_false(car.engine.playing, "Motor aus")
	car.unpark()
	assert_false(car.is_parked(), "wieder unterwegs")
	assert_true((car.get_node("Scheinwerfer") as SpotLight3D).visible, "Licht an")
	car.free()


## Mit echten Grundrissen prallt das Auto erst an der schrägen Wand ab, nicht am Hüllrechteck.
func test_walls_follow_rotated_building() -> void:
	var car: PlayerCar = _car()
	car.walls = FootprintGrid.new()
	car.walls.add(
		PackedVector2Array([Vector2(0, 10), Vector2(10, 20), Vector2(0, 30), Vector2(-10, 20)])
	)
	car.place(Vector2(7.0, 10.0), 0.0)
	for _i: int in 10:
		car.drive(DT, 1.0, 0.0, false)
	assert_true(car.position.z > 13.0, "fährt in die freie Ecke des Hüllrechtecks")
	car.free()
