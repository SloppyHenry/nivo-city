class_name CarPhysics
extends RefCounted
## Driving physics of the player car (bicycle model, arcade values).
##
## Pure logic without nodes: position and facing in the xz plane as
## [Vector2] (x = world x, y = world z). Facing from the angle:
## [method forward] returns [code]Vector2(sin(yaw), cos(yaw))[/code];
## yaw 0 points to +z, increasing yaw turns left.
## [method step] simulates one step, [method collide] resolves the
## collision with building lots and the map edge.

## Top speed forward and backward (m/s).
const MAX_SPEED: float = 24.0
const MAX_REVERSE: float = 7.0
## Top speed with an empty battery (m/s): enough to crawl to a charging station.
const RESERVE_SPEED: float = 4.0
## Acceleration and braking deceleration (m/s²).
const ACCEL: float = 10.0
const BRAKE: float = 16.0
## Coasting deceleration without throttle (m/s²).
const FRICTION: float = 3.0
## Wheelbase of the bicycle model (m).
const WHEELBASE: float = 2.6
## Track width of the bicycle model (m).
const TRACK: float = 1.8
## Maximum steering angle (rad) and approach speed (rad/s).
const MAX_STEER: float = 0.55
const STEER_SPEED: float = 3.0
## Lenkausschlagverlust je Tempo-Anteil (0..1).
const SPEED_STEER_LOSS: float = 0.6
## Collision radius, speed behavior after a collision and switch threshold.
const HIT_RADIUS: float = 1.3
const HIT_SPEED_KEEP: float = 0.4
const STAND_SPEED: float = 0.5
## Minimum distance from car to person or dog (m).
const PED_HIT_DISTANCE: float = 1.6
## Speed damping after a collision with a person (0..1).
const PED_SPEED_KEEP: float = 0.2
## Small distance for determining the direction when pushing out.
const HIT_EPSILON: float = 0.0001
## Rust class of the typed driving ([method use_type]).
const NATIVE := &"CarDynamicsNative"

## Position of the car in the xz plane.
## Current top speed forward (m/s); lower with an empty battery.
var limit: float = MAX_SPEED
## Tuning factors from [method TuningRules.values]; 1.0 = factory car.
var accel_factor: float = 1.0
var brake_factor: float = 1.0
var steer_factor: float = 1.0
var position: Vector2 = Vector2.ZERO
## Facing (rad): 0 = +z, increasing turns left.
var yaw: float = 0.0
## Speed along the facing (m/s), negative = backward.
var speed: float = 0.0
## Aktueller Lenkwinkel (rad), positiv = rechts.
var steer_angle: float = 0.0
## Road heights under the wheels (front +x, front -x, rear +x, rear -x) for the next step;
## only the typed driving ([method use_type]) reads them.
var ground := PackedFloat32Array()
## Typed driving in Rust ([code]CarDynamicsNative[/code]); null = the arcade model here.
var native: RefCounted = null


## Drives like vehicle type [param typ] with the model's [param size] (length, width,
## wheelbase, track in m): mass, power, brakes, grip, body springs, flying and tipping.
## Without the Rust library the arcade model stays.
func use_type(typ: StringName, size: PackedFloat32Array) -> void:
	if not ClassDB.class_exists(NATIVE):
		return
	if native == null:
		native = ClassDB.instantiate(NATIVE) as RefCounted
	native.call(&"configure", String(typ), size)
	native.call(&"place", position, yaw)


## Body pose from the typed driving: Vector3(height, rotation.x, rotation.z); NAN without it.
func body_pose() -> Vector3:
	return native.call(&"pose") if native != null else Vector3(NAN, NAN, NAN)


## Part of [method body_pose] from the springs (rotation.x, rotation.z), without the wheels.
func springs() -> Vector2:
	return native.call(&"springs") if native != null else Vector2.ZERO


## Skid, wheel spin, braking, airborne, rolled over, landing speed, forward acceleration
## ([code]CarDynamicsNative.feel[/code]); empty without the typed driving.
func feel() -> PackedFloat32Array:
	return native.call(&"feel") if native != null else PackedFloat32Array()


## A crash: velocity change [param dv] (xz) and turn rate change [param spin].
func knock(dv: Vector2, spin: float) -> void:
	if native == null:
		speed = maxf(0.0, speed + dv.dot(forward()))
		return
	native.call(&"sync", position, yaw, speed)
	native.call(&"knock", dv, spin)
	_take_native()


## Mass (kg) and half width and half length (m) for crashes.
func hitter() -> Vector3:
	return native.call(&"hitter") if native != null else Vector3(1400.0, 0.95, 2.05)


## Facing as a vector from the yaw.
## Takes over the driving factors of a tuned build ([method TuningRules.values]).
func tune(values: Dictionary) -> void:
	accel_factor = float(values.get("beschleunigung", 1.0))
	brake_factor = float(values.get("bremse", 1.0))
	steer_factor = float(values.get("lenkung", 1.0))


func forward() -> Vector2:
	return Vector2(sin(yaw), cos(yaw))


## Simulates one step: throttle -1..1 (positive = gas, negative =
## brake/reverse), steer_input -1..1 (positive = right), brake = full brake.
func step(delta: float, throttle: float, steer_input: float, brake: bool) -> void:
	if native != null:
		native.call(&"sync", position, yaw, speed)
		native.call(&"set_limits", limit, accel_factor, brake_factor, steer_factor)
		if native.has_method(&"set_wet"):
			native.call(&"set_wet", clampf(WeatherView.rain_now, 0.0, 1.0))
		if native.has_method(&"set_snow"):
			native.call(&"set_snow", clampf(WeatherView.snow_now, 0.0, 1.0))
		native.call(&"step", delta, throttle, steer_input, brake, ground)
		_take_native()
		return
	_update_speed(delta, throttle, brake)
	_update_steer(delta, steer_input)
	yaw -= speed / WHEELBASE * tan(steer_angle) * delta
	position += forward() * speed * delta


## Speed from gas, brake or reverse; without gas it coasts down.
func _update_speed(delta: float, throttle: float, brake: bool) -> void:
	if brake:
		speed = move_toward(speed, 0.0, BRAKE * brake_factor * delta)
		return
	if throttle > 0.0:
		if speed < -STAND_SPEED:
			speed = move_toward(speed, 0.0, BRAKE * brake_factor * delta)
		else:
			speed = minf(limit, speed + ACCEL * accel_factor * throttle * delta)
	elif speed > limit:
		speed = move_toward(speed, limit, BRAKE * brake_factor * delta)
	elif throttle < 0.0:
		if speed > STAND_SPEED:
			speed = move_toward(speed, 0.0, BRAKE * brake_factor * delta)
		else:
			speed = maxf(-MAX_REVERSE, speed + ACCEL * accel_factor * throttle * delta)
	else:
		speed = move_toward(speed, 0.0, FRICTION * delta)


## Approach of the steering angle to the target; at high speed less
## maximum deflection (see [constant SPEED_STEER_LOSS]).
func _update_steer(delta: float, steer_input: float) -> void:
	var loss: float = SPEED_STEER_LOSS * clampf(absf(speed) / MAX_SPEED, 0.0, 1.0)
	var limit: float = MAX_STEER * (1.0 - loss) * minf(steer_factor, 1.3)
	steer_angle = move_toward(steer_angle, steer_input * limit, STEER_SPEED * steer_factor * delta)


## Pushes the car out of the building lots [lots] and off the map edge
## (half edge length [half_extent]); every collision damps the speed.
func collide(lots: Array[Rect2], half_extent: float) -> void:
	for r: Rect2 in lots:
		var closest := Vector2(
			clampf(position.x, r.position.x, r.end.x), clampf(position.y, r.position.y, r.end.y)
		)
		var offset: Vector2 = position - closest
		var dist: float = offset.length()
		if dist >= HIT_RADIUS:
			continue
		if dist > HIT_EPSILON:
			position = closest + offset / dist * HIT_RADIUS
		else:
			_push_out_of(r)
		speed *= HIT_SPEED_KEEP
	_limit_bounds(half_extent)


## Like [method collide], but against the real footprints in [param walls] (rotated ones too).
func collide_walls(walls: FootprintGrid, half_extent: float) -> void:
	var out := walls.push_out(position, HIT_RADIUS)
	if out != position:
		position = out
		speed *= HIT_SPEED_KEEP
	_limit_bounds(half_extent)


## Stops the car at lamps, trunks, furniture and railings ([SolidWorld]); [param y]: height
## of the car. A hit off the middle turns it around the thing.
func collide_solids(solids: SolidWorld, y: float) -> void:
	var who := hitter()
	var hit := solids.bump(Vector3(position.x, position.y, yaw), Vector2(who.y, who.z), y)
	if hit.is_empty():
		return
	position += Vector2(hit[0], hit[1])
	if native == null:
		speed *= HIT_SPEED_KEEP
		return
	native.call(&"sync", position, yaw, speed)
	native.call(&"bump", Vector2(hit[2], hit[3]), Vector2(hit[4], hit[5]))
	_take_native()


## Pushes the car away from all centers [centers] to [min_distance]
## distance and damps the speed by the factor [keep].
func collide_circles(centers: Array[Vector2], min_distance: float, keep: float) -> void:
	for c: Vector2 in centers:
		var offset: Vector2 = position - c
		var dist: float = offset.length()
		if dist >= min_distance:
			continue
		if dist > HIT_EPSILON:
			position = c + offset / dist * min_distance
		else:
			position -= forward() * min_distance
		speed *= keep


## Box collision with other cars ([CarBoxHit]); [param poses]: Vector3(x, z, yaw) each.
func collide_cars(poses: Array[Vector3]) -> void:
	for other: Vector3 in poses:
		var out := CarBoxHit.push(Vector3(position.x, position.y, yaw), other)
		if out != Vector2.ZERO:
			position += out
			speed *= HIT_SPEED_KEEP


## Circle collision with citizens and dogs (see [constant PED_HIT_DISTANCE]).
func collide_pedestrians(centers: Array[Vector2]) -> void:
	collide_circles(centers, PED_HIT_DISTANCE, PED_SPEED_KEEP)


## The car center lies in the rectangle: push it out through the nearest edge
## and [constant HIT_RADIUS] beyond it.
func _push_out_of(r: Rect2) -> void:
	var dx_min: float = position.x - r.position.x
	var dx_max: float = r.end.x - position.x
	var dy_min: float = position.y - r.position.y
	var dy_max: float = r.end.y - position.y
	var best: float = minf(dx_min, minf(dx_max, minf(dy_min, dy_max)))
	if best == dx_min:
		position.x = r.position.x - HIT_RADIUS
	elif best == dx_max:
		position.x = r.end.x + HIT_RADIUS
	elif best == dy_min:
		position.y = r.position.y - HIT_RADIUS
	else:
		position.y = r.end.y + HIT_RADIUS


## Clamp the position to ±(half_extent − HIT_RADIUS); an actual
## clamp damps the speed as well.
func _limit_bounds(half_extent: float) -> void:
	var limit: float = half_extent - HIT_RADIUS
	var before: Vector2 = position
	position.x = clampf(position.x, -limit, limit)
	position.y = clampf(position.y, -limit, limit)
	if position != before:
		speed *= HIT_SPEED_KEEP


## Sets position and angle and resting driving values.
func place(p_position: Vector2, p_yaw: float) -> void:
	position = p_position
	yaw = p_yaw
	speed = 0.0
	steer_angle = 0.0
	if native != null:
		native.call(&"place", position, yaw)


## Takes position, yaw, speed and wheel angle from the typed driving.
func _take_native() -> void:
	var st: PackedFloat64Array = native.call(&"state")
	position = Vector2(st[0], st[1])
	yaw = st[2]
	speed = st[3]
	steer_angle = st[4]
