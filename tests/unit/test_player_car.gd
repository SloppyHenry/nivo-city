extends "res://tests/test_case.gd"
## Tests für PlayerCar und die Trefferauswahl des DriveControllers.

## Schrittweite der Simulation in Sekunden.
const DT: float = 0.1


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
