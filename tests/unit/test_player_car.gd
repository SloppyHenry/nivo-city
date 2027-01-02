extends "res://tests/test_case.gd"
## Tests for PlayerCar and the DriveController's hit selection.

## Step size of the simulation in seconds.
const DT: float = 0.1
## Distance of the obstacles ahead in m and tolerance of the standing assertion.
const BLOCK_CAR_Z: float = 6.0
const BLOCK_PED_Z: float = 4.0
const STOP_TOL: float = 0.01
## Driving steps of the obstacle drive and the free drive.
const BLOCK_STEPS: int = 30
const FREE_STEPS: int = 20


## Car with default values without obstacles.
func _car() -> PlayerCar:
	var car := PlayerCar.new()
	var lots: Array[Rect2] = []
	car.setup(NeonPalette.NEON_CYAN, lots, 100.0)
	return car


## Gas moves the car forward and the node position follows the physics.
func test_drive_moves_node() -> void:
	var car: PlayerCar = _car()
	for _i: int in 20:
		car.drive(DT, 1.0, 0.0, false)
	assert_true(car.position.z > 5.0, "Auto fährt nach +z")
	assert_almost_eq(car.position.z, car.physics.position.y, 0.0001, "Pose = Physik")
	car.free()


## Steering turns the car on the node rotation.
func test_steer_rotates_node() -> void:
	var car: PlayerCar = _car()
	for _i: int in 10:
		car.drive(DT, 1.0, -1.0, false)
	assert_true(car.rotation.y > 0.0, "Links lenken erhöht yaw")
	car.free()


## The camera hangs on the car but is decoupled from it.
func test_camera_is_top_level() -> void:
	var car: PlayerCar = _car()
	assert_true(car.camera.top_level, "Kamera folgt selbst")
	car.free()


## The nearest point within the radius wins; otherwise −1.
func test_pick_index() -> void:
	var pts: Array[Vector2] = [Vector2(100, 100), Vector2(10, 10), Vector2(30, 30)]
	assert_eq(DriveController.pick_index(pts, Vector2(12, 12), 20.0), 1, "nächster")
	assert_eq(DriveController.pick_index(pts, Vector2(500, 500), 20.0), -1, "keiner")
	var none: Array[Vector2] = []
	assert_eq(DriveController.pick_index(none, Vector2.ZERO, 20.0), -1, "leer")


## A gas drive ends in front of a car: set off, but stopped before it.
func test_drive_stops_before_car() -> void:
	var car: PlayerCar = _car()
	car.place(Vector2.ZERO, 0.0)
	car.car_poses = [Vector3(0.0, BLOCK_CAR_Z, 0.0)]
	for _i: int in BLOCK_STEPS:
		car.drive(DT, 1.0, 0.0, false)
	assert_true(car.position.z > 0.0, "fährt los")
	assert_true(
		car.position.z <= BLOCK_CAR_Z - CarBoxHit.HALF.y * 2.0 + STOP_TOL,
		"bleibt vor dem Auto stehen"
	)
	car.free()


## A gas drive ends in front of a person: distance PED_HIT_DISTANCE is kept.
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


## Without obstacles the car keeps driving undisturbed.
func test_empty_blockers_drive() -> void:
	var car: PlayerCar = _car()
	car.place(Vector2.ZERO, 0.0)
	for _i: int in FREE_STEPS:
		car.drive(DT, 1.0, 0.0, false)
	assert_true(car.position.z > 5.0, "fährt ungeteilt")
	car.free()


## The city is flat: the car always stands at y = 0, without pitch and roll.
func test_pose_is_flat() -> void:
	var car: PlayerCar = _car()
	car.physics.place(Vector2(30.0, -12.0), 0.7)
	car.apply_pose()
	assert_eq(car.position.y, 0.0, "y = 0")
	assert_eq(car.rotation.x, 0.0, "kein Nick")
	assert_eq(car.rotation.z, 0.0, "kein Roll")
	assert_almost_eq(car.rotation.y, 0.7, 0.0001, "Gierwinkel aus der Physik")
	car.free()


## Parked, the car stands still, without light and engine; boarded again it runs.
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
	var light := car.get_node("Scheinwerfer") as SpotLight3D
	assert_true(light.visible, "Licht an")
	assert_true(-light.transform.basis.z.z > 0.9, "Licht nach vorn (+z)")
	car.free()


## Red and amber glass of the model that still glows.
func _tails_glow(car: Node3D) -> Array[bool]:
	var out: Array[bool] = []
	for mi: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		for i: int in mi.mesh.get_surface_count() if mi.mesh != null else 0:
			var base := mi.mesh.surface_get_material(i)
			var glass := [CarLook.TAIL_MATERIAL, CarLook.AMBER_MATERIAL]
			if base != null and base.resource_name in glass:
				out.append((mi.get_active_material(i) as StandardMaterial3D).emission_enabled)
	return out


func test_tail_lights_go_out_when_parked_or_sunk() -> void:
	var car: PlayerCar = _car()
	var other: PlayerCar = _car()
	assert_true(_tails_glow(car).has(true), "leuchten beim Fahren")
	car.parts.braking = true
	car.park()
	assert_false(_tails_glow(car).has(true), "aus, wenn geparkt")
	assert_false(car.parts.brake_lights[0].visible, "Bremslicht aus")
	assert_false(_tails_glow(other).has(false), "das andere Auto leuchtet weiter")
	car.unpark()
	assert_false(_tails_glow(car).has(false), "wieder an")
	CarPlunge.light(car, false)
	assert_false(_tails_glow(car).has(true), "aus, wenn versunken")
	car.free()
	other.free()


## With real footprints the car only bounces off the slanted wall, not at the bounding rectangle.
func test_walls_follow_rotated_building() -> void:
	var car: PlayerCar = _car()
	car.walls = FootprintGrid.new()
	car.walls.add(
		PackedVector2Array([Vector2(0, 10), Vector2(10, 20), Vector2(0, 30), Vector2(-10, 20)])
	)
	car.place(Vector2(7.0, 10.0), 0.0)
	for _i: int in 14:
		car.drive(DT, 1.0, 0.0, false)
	assert_true(car.position.z > 13.0, "fährt in die freie Ecke des Hüllrechtecks")
	car.free()
