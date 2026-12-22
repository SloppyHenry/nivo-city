class_name CarStimuli
extends RefCounted
## Reports what only the game knows about the player's car to the Rust simulations as
## street events (Rust `stimulus`): horn, crash, howling engine and squealing tyres, driving
## against the lane. Who reacts how is decided in Rust; here nothing but the report.

## Event codes of the crowd (order of Rust `Cause`).
const CRASH := 0
const HORN := 2
const LOUD := 3
const WRONG_WAY := 5
## Hard acceleration or braking (share of the car's maximum) counts as loud above this speed.
const LOUD_SHARE := 0.8
const LOUD_SPEED := 3.0
## Hard steering at speed (rad times m/s) squeals too.
const SQUEAL_TURN := 6.0
## Reports of the same kind at most this often (s).
const EVERY := 0.4

var _last_speed := 0.0
var _horn_was := false
var _wait := {}


## One physics step of [param car]; [param crowd] and [param traffic] may be null.
func step(car: PlayerCar, crowd: Object, traffic: Object, delta: float) -> void:
	var physics := car.physics
	var vel := physics.forward() * physics.speed
	for k: int in _wait:
		_wait[k] = float(_wait[k]) - delta
	if traffic != null:
		traffic.call(&"set_player", physics.position, physics.yaw, vel)
	if crowd == null:
		_last_speed = physics.speed
		return
	var at := physics.position
	var horn: bool = car.horn != null and car.horn.playing
	if horn and not _horn_was:
		_report(crowd, HORN, at, 1.0)
	_horn_was = horn
	var accel := (physics.speed - _last_speed) / maxf(delta, 0.001)
	_last_speed = physics.speed
	var hard := maxf(accel / CarPhysics.ACCEL, -accel / CarPhysics.BRAKE)
	var turn := absf(physics.steer_angle * physics.speed)
	if absf(physics.speed) > LOUD_SPEED and (hard > LOUD_SHARE or turn > SQUEAL_TURN):
		_report(crowd, LOUD, at, clampf(maxf(hard, turn / SQUEAL_TURN) - 0.5, 0.3, 1.0))
	if traffic != null and bool(traffic.call(&"wrong_way")):
		_report(crowd, WRONG_WAY, at, 1.0)


## A crash of [param closing] m/s at [param at].
func crash(crowd: Object, at: Vector2, closing: float) -> void:
	if crowd != null:
		_report(crowd, CRASH, at, clampf(closing / 15.0, 0.3, 1.0))


func _report(crowd: Object, cause: int, at: Vector2, strength: float) -> void:
	if float(_wait.get(cause, 0.0)) > 0.0:
		return
	_wait[cause] = EVERY
	crowd.call(&"stimulus", cause, at, strength, -1)


## Nobody drives any more.
static func stop(traffic: Object) -> void:
	if traffic != null:
		traffic.call(&"clear_player")
