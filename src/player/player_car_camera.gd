class_name PlayerCarCamera
extends RefCounted
## Camera of [PlayerCar]: on the driver's seat or smoothly behind the car; in front of
## buildings it moves closer to the car at once and only drifts back slowly.

## Camera distance behind the car in m.
const CAM_BACK: float = 9.0
## Camera height above the ground in m.
const CAM_HEIGHT: float = 2.4
## Look-at point above the car in m.
const LOOK_HEIGHT: float = 1.0
## Look-at point in front of the car in m.
const LOOK_AHEAD: float = 4.0
## Camera follow speed.
const CAM_FOLLOW: float = 5.0
## Look direction in the driver's view: slightly down, in front of the car.
const INSIDE_PITCH: float = -0.08

var car: PlayerCar
## Camera position without obstacles (smoothed) and the free fraction of the way to it.
var _free := Vector3.ZERO
var _share: float = 1.0


func _init(p_car: PlayerCar) -> void:
	car = p_car


## Puts the camera on the driver's seat, looking ahead with the car (pitch and roll too).
func seat() -> void:
	var xf := car.global_transform if car.is_inside_tree() else car.transform
	car.camera.transform = (
		xf
		* Transform3D(
			Basis(Vector3.UP, PI + car.look.x) * Basis(Vector3.RIGHT, INSIDE_PITCH + car.look.y),
			car.eye_local()
		)
	)


## The camera jumps behind the car (or onto the seat) immediately.
func snap() -> void:
	if car.inside:
		seat()
		return
	_free = target()
	car.camera.position = _free
	_share = free_share()
	car.camera.position = pivot().lerp(car.camera.position, _share)
	aim()


## Smooth camera follow; in front of buildings the camera moves closer to the car
## at once and only drifts back slowly.
func follow(delta: float) -> void:
	if car.inside:
		seat()
		return
	var t: float = 1.0 - exp(-CAM_FOLLOW * delta)
	_free = _free.lerp(target(), t)
	var share := free_share()
	if share < _share:
		_share = share
	else:
		_share = lerpf(_share, share, 1.0 - exp(-OrbitCamera.GROW_RATE * 0.5 * delta))
	car.camera.position = pivot().lerp(_free, _share)
	aim()


## Point above the car from which the camera's line of sight is checked.
func pivot() -> Vector3:
	return car.position + Vector3(0.0, LOOK_HEIGHT + 0.6, 0.0)


## Free fraction of the way from the pivot to the unobstructed camera position.
func free_share() -> float:
	var share := OrbitCamera.grid_share(car.walls, pivot(), _free)
	if car.walls == null and not car.lots.is_empty():
		var from := Vector2(car.position.x, car.position.z)
		var to := Vector2(_free.x, _free.z)
		for lot: Rect2 in car.lots:
			share = minf(share, OrbitCamera.entry_share(from, to, lot.grow(OrbitCamera.WALL_GAP)))
	return maxf(share, 0.15)


## Target camera position behind the car (above the terrain height).
func target() -> Vector3:
	var f: Vector2 = car.physics.forward().rotated(-car.look.x)
	return Vector3(
		car.position.x - f.x * CAM_BACK,
		car.position.y + CAM_HEIGHT - sin(car.look.y) * CAM_BACK,
		car.position.z - f.y * CAM_BACK
	)


## Points the camera at a spot in front of the car.
func aim() -> void:
	var f: Vector2 = car.physics.forward().rotated(-car.look.x)
	var look := Vector3(
		car.position.x + f.x * LOOK_AHEAD,
		car.position.y + LOOK_HEIGHT,
		car.position.z + f.y * LOOK_AHEAD
	)
	car.camera.look_at(look, Vector3.UP)
