class_name CarImpact
extends RefCounted
## Hands the player's car to the simulation every physics step: Rust decides which AI cars
## are knocked away, who jumps aside and who is knocked out. Here only the car loses speed,
## walls stop sliding wrecks and the effects are started.

## Speed the player's car keeps after a very hard hit, and after hitting a person.
const HARD_HIT_LOSS := 0.3
const PERSON_KEEP := 0.93
## Footprints lower than this (m) are no walls for thrown people and wrecks.
const WALL_MIN_TOP := 1.0

## Per AI car: 0 on its lane, 1 knocked off and lying, 2 still tumbling.
var knocked := PackedByteArray()
## How wrecked the player's car is, 0 to 1.
var player_damage: float = 0.0
var fx: CrashFx = null
var _city: CityLife
var _dents := PlayerCarDents.new()


func _init(city: CityLife, drive: DriveController) -> void:
	_city = city
	if city == null:
		return
	fx = CrashFx.new()
	fx.name = "CrashFx"
	fx.drive = drive
	drive.add_child(fx)


## true: the AI cars run in Rust here (not as a guest), so they can be knocked away.
func cars_live() -> bool:
	var t := _city.vehicles if _city != null else null
	return t != null and t.sim != null and not t.mirrored


## true: the people run in Rust here, so they dodge and fall instead of blocking.
func people_live() -> bool:
	var p := _city.citizens if _city != null else null
	return p != null and p.crowd != null and not p.mirrored


func step(car: PlayerCar, delta: float) -> void:
	var physics := car.physics
	var vel := physics.forward() * physics.speed
	if cars_live():
		_hand_walls(_city.vehicles.sim)
		_cars(car, vel, delta)
	if people_live():
		var crowd := _city.citizens.crowd
		_hand_walls(crowd)
		crowd.call(&"set_car", physics.position, physics.yaw, vel)
		var down: int = crowd.call(&"take_knocked")
		if down > 0:
			physics.speed *= pow(PERSON_KEEP, down)
			PadRumble.pulse(0.3, 0.5, 0.2)


func _cars(car: PlayerCar, vel: Vector2, delta: float) -> void:
	var physics := car.physics
	var t := _city.vehicles
	fx.traffic = t
	var closing: float = t.sim.call(&"ram", physics.position + vel * delta * 1.5, physics.yaw, vel)
	if closing > 0.0:
		var hard := clampf(closing / 20.0, 0.0, 1.0)
		physics.speed *= 1.0 - HARD_HIT_LOSS * hard
		PadRumble.pulse(hard * 0.6, hard, 0.2 + 0.25 * hard)
		var front := physics.forward() * signf(physics.speed) * 2.2
		fx.burst(car.position + Vector3(front.x, 0.8, front.y), closing)
	var values: PackedFloat32Array = t.sim.call(&"player_damage")
	player_damage = values[0] if not values.is_empty() else 0.0
	_dents.show_on(car, values)
	knocked = t.sim.call(&"knocked")


## Hands the building footprints to [param sim] once; Rust keeps bodies out of them.
func _hand_walls(sim: Object) -> void:
	if bool(sim.call(&"has_walls")):
		return
	for poly: PackedVector2Array in _city.walls.polys(WALL_MIN_TOP):
		sim.call(&"add_wall", poly)


## A new car is not damaged.
func repair() -> void:
	player_damage = 0.0
	if cars_live():
		_city.vehicles.sim.call(&"repair_player")


## Nobody drives any more.
func stop() -> void:
	if people_live():
		_city.citizens.crowd.call(&"clear_car")
