class_name CarWater
extends Node
## A player car in the water ([PlayerCar]): slower in the shallows; over an edge or in deep
## water [CarPlunge] takes it over: it falls, floats, sinks and stays on the bed until the tow
## service fetches it ([OwnCarDesk]).

const NATIVE := &"CarWaterNative"
## Depth (m) at which a parked car counts as lying in the water (Rust `ENGINE_OFF`), and how
## often a parked car looks (s).
const ENGINE_OFF := 0.8
const CHECK_EVERY := 0.5
## With the roof under water this long (s) the driver gets out by themselves.
const OUT_AFTER := 0.8
## Camera shake: per m/s of the impact (m), most, and how fast it fades (1/s).
const SHAKE := 0.03
const SHAKE_MOST := 0.35
const SHAKE_FADE := 4.0
## Turning rates taken over from the street are no higher than this (rad/s).
const RATE_MOST := 2.0

## The car hit the water with [param speed] m/s.
signal plunged(speed: float)

## true once the driver should be out (the roof went under a while ago).
var wants_out := false
var water := WaterSample.new()
## The car in deep water; null on land and in the shallows.
var plunge: CarPlunge

var _car: PlayerCar
var _lit := true
var _check := 0.0
var _under_for := 0.0
var _shake := 0.0
## Throttle and place of the driver in the last step.
var _pressed := false
var _parked := false
## Place and turn after the last driven step, for the speeds the fall starts with.
var _last := Vector3.INF
var _last_turn := Vector3.ZERO
var _bubbles: CarBubbles


static func attach(car: PlayerCar) -> CarWater:
	var w := CarWater.new()
	w.name = "Wasser"
	w._car = car
	car.add_child(w)
	UnderwaterHaze.attach(car.camera)
	CityMirror.leave_out(car)
	return w


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


func engine_dead() -> bool:
	return plunge != null and plunge.wet_time > 0.0


## Before a driving step, the ground under the wheels is known: over deep water the fall takes
## over. true: the car is not driven in this step.
func takes_over(delta: float, throttle := 0.0) -> bool:
	var pressed := throttle != 0.0
	if plunge != null and (_parked or (pressed and not _pressed)):
		plunge.wake()  # someone got in or stepped on the throttle
	_pressed = pressed
	_parked = false
	if plunge == null and not _goes_over(delta):
		return false
	_fall(delta)
	return plunge != null


func _goes_over(delta: float) -> bool:
	var phys := _car.physics
	var p := _car.position
	if not CarPlunge.leaves(p.y, phys.ground, _car.model, phys.position, phys.yaw):
		return false
	var r := _car.rotation
	var turn := Vector3(phys.yaw, r.x, r.z)
	var vel := Vector3(sin(phys.yaw), 0.0, cos(phys.yaw)) * phys.speed
	var rates := Vector3.ZERO
	if _last != Vector3.INF and _last.distance_to(p) < 3.0 and delta > 0.0:
		vel.y = clampf((p.y - _last.y) / delta, -20.0, 12.0)
		rates = ((turn - _last_turn) / delta).clampf(-RATE_MOST, RATE_MOST)
	var size := CarPlunge.size_of(phys, _car.model)
	plunge = CarPlunge.begin(_car.road, size, p, turn, vel, rates)
	return true


func _fall(delta: float) -> void:
	plunge.step(delta)
	if plunge.landed():
		_dry()
		if _car.physics.native != null:  # its springs are still up at the edge
			_car.physics.native.call(&"place", _car.physics.position, _car.physics.yaw)
		return
	plunge.show_on(_car)
	if _car.parts != null and not plunge.rests():
		_car.parts.animate(_car.physics, delta)
	var phys := _car.physics
	phys.position = Vector2(plunge.position.x, plunge.position.z)
	phys.yaw = plunge.turn.x
	phys.speed = plunge.ahead
	plunge.report(_car)
	if plunge.hit > 0.0:
		_impact()
	if plunge.wet_time > 0.0:
		if _bubbles == null:
			_bubbles = CarBubbles.attach(_car)
		_bubbles.show_for(plunge)
		_lights(plunge.lit)
	_under_for = _under_for + delta if _gone_down() else 0.0
	wants_out = _under_for >= OUT_AFTER


## Under for good; not while it only dives in from the fall.
func _gone_down() -> bool:
	return plunge.phase >= CarPlunge.Phase.SINK and plunge.roof_under > 0.25


func _impact() -> void:
	if _car.engine != null:
		_car.engine.stop()
	var hard := clampf(plunge.hit / 14.0, 0.2, 1.0)
	_shake = minf(plunge.hit * SHAKE, SHAKE_MOST)
	if not _car.is_parked():
		PadRumble.pulse(hard * 0.7, hard, 0.35)
	plunged.emit(plunge.hit)


## After a driving step: speed limit and height on the bed in the shallows.
func after_drive(_delta: float) -> void:
	_last = _car.position
	_last_turn = Vector3(_car.physics.yaw, _car.rotation.x, _car.rotation.z)
	if not available():
		return
	var p := _car.position
	water = WaterQuery.at(p)
	var road_y := _car.road.height_at(p.x, p.z, p.y) if _car.road != null else NAN
	var on_road := not is_nan(road_y) and water.wet() and road_y >= water.level - 0.05
	if not water.wet() or on_road or p.y > water.level:
		WaterQuery.bodies.report(_car, p, Vector3.ZERO, 0.0, water.level)
		return
	var phys := _car.physics
	var share: float = ClassDB.class_call_static(NATIVE, &"top_share", water.depth)
	var top := CarPhysics.MAX_SPEED * share
	phys.speed = clampf(phys.speed, -top, top)
	_car.position.y = water.bed
	var vel := Vector3(sin(phys.yaw), 0.0, cos(phys.yaw)) * phys.speed
	WaterQuery.bodies.report(_car, _car.position, vel, water.depth, water.level)


func _process(delta: float) -> void:
	if _shake <= 0.0 and _car.camera.h_offset == 0.0:
		return
	_shake = maxf(_shake * exp(-SHAKE_FADE * delta) - 0.002 * delta, 0.0)
	if _shake < 0.004:
		_shake = 0.0
	var t := Time.get_ticks_msec() * 0.001
	_car.camera.h_offset = sin(t * 41.0) * _shake * 0.6
	_car.camera.v_offset = sin(t * 53.0 + 1.0) * _shake


func _physics_process(delta: float) -> void:
	if not _car.is_parked():
		return
	_parked = true
	if plunge != null:
		_fall(delta)
		return
	_check -= delta
	if _check <= 0.0 and CarPlunge.available():
		_check = CHECK_EVERY
		_parked_in_water()


## A parked car put down in deep water (stored there, left by its owner) lies on the bed.
func _parked_in_water() -> void:
	var p := _car.position
	var w := CarPlunge.over(_car.road, p)
	if w == null:
		return
	var size := CarPlunge.size_of(_car.physics, _car.model)
	plunge = CarPlunge.sunk(_car.road, size, Vector3(p.x, w.bed, p.z), _car.physics.yaw)


func _lights(on: bool) -> void:
	if on != _lit:
		_lit = on
		CarPlunge.light(_car, on)


## Put somewhere else ([method PlayerCar.place]): out of the water.
func reset() -> void:
	_last = Vector3.INF
	if plunge != null:
		_dry()


func _dry() -> void:
	WaterQuery.bodies.report(_car, _car.position, Vector3.ZERO, 0.0, water.level)
	var was_wet := engine_dead()
	plunge = null
	_under_for = 0.0
	wants_out = false
	if _bubbles != null:
		_bubbles.queue_free()
		_bubbles = null
	_lit = true
	CarPlunge.light(_car, not _car.is_parked())
	if was_wet and _car.engine != null and not _car.is_parked():
		_car.engine.play()


## Where the driver gets out: beside the door with open water, the driver's side first.
func way_out() -> Vector2:
	var at := _car.physics.position
	var left := Vector2(cos(_car.physics.yaw), -sin(_car.physics.yaw))
	for side: Vector2 in [left, -left]:
		var spot := at + side * PlayerModeSwitch.EXIT_SIDE * 0.7
		if WaterQuery.at(spot).wet():
			return spot
	return at
