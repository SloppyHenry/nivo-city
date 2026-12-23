class_name CarWater
extends Node
## A player car in the water ([PlayerCar]): slower in the shallows, the engine dies in deep
## water, the car floats a little and sinks slowly (rules: `CarWaterNative`, Rust). Some time
## after the driver got out it stands parked again at the nearest street by the shore.

enum State { DRIVE, FLOAT, SUNK }

const NATIVE := &"CarWaterNative"
## With the engine dead the driver gets out by themselves after this long (s).
const OUT_AFTER := 2.5
## Without a driver a flooded car comes back to the shore after this long (s).
const BACK_AFTER := 6.0
## Search for a street spot by the shore: radius and step (m).
const SEARCH := 160.0
const SEARCH_STEP := 3.0
## The car drifts with this share of the flow.
const DRIFT := 0.6
## Depth (m) at which a parked car counts as standing in the water (Rust `ENGINE_OFF`), and how
## often a parked car looks (s).
const ENGINE_OFF := 0.8
const CHECK_EVERY := 0.5
## Deeper than this (m, water level above the car's origin) the car counts as under water.
const UNDER := 1.4

## The car came back to the shore at [param at].
signal returned(at: Vector2)

var state: int = State.DRIVE
var _lit := true
var _check := 0.0
## true once the driver should be out (the engine died a while ago).
var wants_out := false
var water := WaterSample.new()

var _car: PlayerCar
var _t := 0.0
var _flooded := 0.0
## Height of the wheels while floating and sinking (the pose would put them back up).
var _y := 0.0
## Height in the last step, for the falling speed reported to the waves.
var _last_y := 0.0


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
	return state != State.DRIVE


## After a driving step: speed limit in the shallows, height on the bed, sinking.
func after_drive(delta: float) -> void:
	_step(delta, true)


func _physics_process(delta: float) -> void:
	if not _car.is_parked():
		return
	if state != State.DRIVE:
		_step(delta, false)
		return
	_check -= delta
	if _check <= 0.0 and available():
		_check = CHECK_EVERY
		_parked_in_water()


## A parked car put down in deep water (a stored spot, a placement) goes to the shore at once.
func _parked_in_water() -> void:
	var p := _car.position
	var w := WaterQuery.at(p)
	if not w.wet() or w.depth < ENGINE_OFF:
		return
	var road_y := _car.road.height_at(p.x, p.z, p.y) if _car.road != null else NAN
	if not is_nan(road_y) and road_y >= w.level - 0.05:
		return
	_back_to_shore()


func _step(delta: float, driven: bool) -> void:
	if not available():
		return
	var p := _car.position
	water = WaterQuery.at(p)
	var road_y := _car.road.height_at(p.x, p.z, p.y) if _car.road != null else NAN
	if not water.wet() or (not is_nan(road_y) and road_y >= water.level - 0.05):
		_dry()
		return
	var phys := _car.physics
	if state == State.DRIVE:
		var share: float = ClassDB.class_call_static(NATIVE, &"top_share", water.depth)
		var top := CarPhysics.MAX_SPEED * share
		phys.speed = clampf(phys.speed, -top, top)
	else:
		phys.speed = ClassDB.class_call_static(NATIVE, &"drift_speed", phys.speed, delta)
		var push := water.flow * DRIFT * delta
		if not driven:
			phys.position += Vector2(sin(phys.yaw), cos(phys.yaw)) * phys.speed * delta
		phys.position += push
	var y_now := p.y if state == State.DRIVE else _y
	var r: Vector3 = ClassDB.class_call_static(
		NATIVE, &"step", state, _t, y_now, water.level, water.bed, delta
	)
	if int(r.x) != State.DRIVE and state == State.DRIVE and _car.engine != null:
		_car.engine.stop()
	state = int(r.x)
	_t = r.y
	_y = r.z
	_car.position = Vector3(
		phys.position.x, r.z if state != State.DRIVE else water.bed, phys.position.y
	)
	if state != State.DRIVE:
		_car.rotation.x = ClassDB.class_call_static(NATIVE, &"pitch", state, r.z, water.level)
	_lights(not ClassDB.class_call_static(NATIVE, &"lights_out", state, r.z, water.level))
	_report(phys)
	if state != State.DRIVE:
		_flooded += delta
		wants_out = _flooded >= OUT_AFTER
		if not driven and _flooded >= OUT_AFTER + BACK_AFTER:
			_back_to_shore()


## Head-, roof- and sign lights of the car on or off (under water they go out).
func _lights(on: bool) -> void:
	if on == _lit:
		return
	_lit = on
	for l: Node in _car.find_children("*", "Light3D", true, false):
		(l as Light3D).visible = on and (l.name != "Scheinwerfer" or not _car.is_parked())


## Tells [member WaterQuery.bodies] where the car is in the water (waves, splashes, sounds).
func _report(phys: CarPhysics) -> void:
	var p := _car.position
	var dir := Vector2(sin(phys.yaw), cos(phys.yaw)) * phys.speed
	var vy := (p.y - _last_y) / maxf(get_physics_process_delta_time(), 0.001)
	_last_y = p.y
	var vel := Vector3(dir.x, vy, dir.y)
	var deep := water.level - p.y
	WaterQuery.bodies.report(_car, p, vel, deep, water.level, deep > UNDER)


func _dry() -> void:
	WaterQuery.bodies.report(_car, _car.position, Vector3.ZERO, 0.0, water.level)
	_last_y = _car.position.y
	if state != State.DRIVE and _car.engine != null and not _car.is_parked():
		_car.engine.play()
	state = State.DRIVE
	_lights(true)
	_t = 0.0
	_flooded = 0.0
	wants_out = false


## Parks the car at the nearest dry street spot; it stays where it is if none is found.
func _back_to_shore() -> void:
	var spot: Variant = street_by_shore(Vector2(_car.position.x, _car.position.z))
	if spot == null:
		_flooded = OUT_AFTER
		return
	var at: Vector2 = spot
	_car.place(at, _car.physics.yaw)
	_dry()
	returned.emit(at)


## Nearest point with a road surface and no water around [param from], or null.
func street_by_shore(from: Vector2) -> Variant:
	if _car.road == null:
		return null
	var r := SEARCH_STEP
	while r <= SEARCH:
		var n := ceili(TAU * r / SEARCH_STEP)
		for i: int in n:
			var q := from + Vector2.from_angle(TAU * i / n) * r
			if not is_nan(_car.road.height_at(q.x, q.y)) and not WaterQuery.at(q).wet():
				return q
		r += SEARCH_STEP
	return null
