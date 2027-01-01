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
## Least height of the camera above the ground behind the car, and of the sight line to it (m).
const CLEAR: float = 1.2
const SIGHT_GAP: float = 0.3
## Ground this far above the car's own place is a roof over it (tunnel, garage) and does not count.
const ROOF: float = 1.0
## Never higher above the car than this (m): a wall beside the road is no hill.
const MAX_RISE: float = 8.0
const SAMPLES: int = 12
## Look direction in the driver's view: slightly down, in front of the car.
const INSIDE_PITCH: float = -0.08

var car: PlayerCar
## Height of the ground `func(x, z, near) -> float`; unset: that of the car's streets.
var ground := Callable()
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
	_free = raised(target())
	car.camera.position = _free
	_share = free_share()
	car.camera.position = raised(pivot().lerp(car.camera.position, _share))
	aim()


## Smooth camera follow; in front of buildings the camera moves closer to the car
## at once and only drifts back slowly.
func follow(delta: float) -> void:
	if car.inside:
		seat()
		return
	var t: float = 1.0 - exp(-CAM_FOLLOW * delta)
	_free = _free.lerp(raised(target()), t)
	var share := free_share()
	if share < _share:
		_share = share
	else:
		_share = lerpf(_share, share, 1.0 - exp(-OrbitCamera.GROW_RATE * 0.5 * delta))
	car.camera.position = raised(pivot().lerp(_free, _share))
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


## [param at] lifted until it is clear of the ground behind the car and sees the car: going
## downhill it climbs instead of diving under the road or coming very close.
func raised(at: Vector3) -> Vector3:
	var g := ground
	if not g.is_valid() and car.road != null:
		g = AvatarSwim.ground_at.bind(car.road)
	if not g.is_valid():
		return at
	var near := car.position.y
	if float(g.call(car.position.x, car.position.z, near)) > near + ROOF:
		return at
	var from := pivot()
	var y := at.y
	for i: int in range(1, SAMPLES + 1):
		var t := float(i) / float(SAMPLES)
		var p := from.lerp(at, t)
		var h := float(g.call(p.x, p.z, near))
		if h > car.position.y + MAX_RISE:
			continue
		near = h
		if i * 4 >= SAMPLES:
			var gap := CLEAR if i == SAMPLES else SIGHT_GAP
			y = maxf(y, from.y + (h + gap - from.y) / t)
	return Vector3(at.x, minf(y, maxf(at.y, car.position.y + MAX_RISE)), at.z)


## Points the camera at a spot in front of the car.
func aim() -> void:
	var f: Vector2 = car.physics.forward().rotated(-car.look.x)
	var look := Vector3(
		car.position.x + f.x * LOOK_AHEAD,
		car.position.y + LOOK_HEIGHT,
		car.position.z + f.y * LOOK_AHEAD
	)
	car.camera.look_at(look, Vector3.UP)
