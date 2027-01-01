class_name RemotePlunge
extends RefCounted
## Another player's car going into the water: the same fall as for the own car ([CarPlunge]),
## started when the reported car leaves the street and drawn towards the reported place.

## Share of the distance to the reported place made up per second, and the height (m) from which
## it is corrected too.
const PULL := 2.0
const HEIGHT_OFF := 1.5

var plunge: CarPlunge
var _lit := true
var _before := Vector3.INF
var _vel := Vector3.ZERO
var _bubbles: CarBubbles


## Shows the car of [param p] reported at [param at] facing [param yaw]; true while it is in the
## hands of the fall, false: on the street as usual.
func drive(p: RemotePlayer, at: Vector2, yaw: float, delta: float, road: RoadHeight) -> bool:
	var y := p.water.reported_y
	if plunge == null and not _starts(p, at, yaw, y, delta, road):
		return false
	var off := Vector3(at.x - plunge.position.x, 0.0, at.y - plunge.position.z)
	if off.length() > 12.0:  # put elsewhere
		stop()
		return false
	if not is_nan(y) and absf(y - plunge.position.y) > HEIGHT_OFF:
		off.y = y - plunge.position.y
	var k := 1.0 - exp(-PULL * delta)
	plunge.nudge(off * k, wrapf(yaw - plunge.turn.x, -PI, PI) * k)
	plunge.step(delta)
	if plunge.landed():
		stop()
		return false
	plunge.show_on(p)
	plunge.report(p.car)
	if plunge.wet_time > 0.0:
		if _bubbles == null:
			_bubbles = CarBubbles.attach(p.car)
		_bubbles.show_for(plunge)
	if plunge.lit != _lit:
		_lit = plunge.lit
		CarPlunge.light(p.car, _lit)
	return true


func _starts(
	p: RemotePlayer, at: Vector2, yaw: float, y: float, delta: float, road: RoadHeight
) -> bool:
	var now := Vector3(at.x, y, at.y)
	if delta > 0.0 and _before != Vector3.INF and not is_nan(y) and not is_nan(_before.y):
		_vel = _vel.lerp((now - _before) / delta, 0.3).limit_length(45.0)
	_before = now
	if is_nan(y) or road == null or p.car_model == null or not p.visible:
		return false
	var m := p.car_model.model
	if not CarPlunge.leaves(y, VehicleBuild.ground(road, m, at, yaw, y), m, at, yaw):
		return false
	p.car.set_meta(WaveSources.CAR_META, true)
	var physics := CarPhysics.new()
	physics.use_type(m.typ, VehicleBuild.size(m))
	var turn := Vector3(yaw, p.rotation.x, p.rotation.z)
	plunge = CarPlunge.begin(road, CarPlunge.size_of(physics, m), now, turn, _vel)
	return true


## The driver got out: the car of [param p] drifts on without them.
func leave(p: RemotePlayer) -> void:
	if plunge == null or p.car == null:
		stop()
		return
	var car := p.car
	p.remove_child(car)
	p.car = null
	p.car_model = null
	p.get_parent().add_child(car)
	CarAfloat.leave(car, plunge, p.id)
	_bubbles = null
	stop()


func stop() -> void:
	plunge = null
	_before = Vector3.INF
	_vel = Vector3.ZERO
	_lit = true
	if is_instance_valid(_bubbles):
		_bubbles.queue_free()
	_bubbles = null
