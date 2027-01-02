class_name CarPlunge
extends RefCounted
## A car falling over an edge into deep water, floating, sinking and lying on the bed. Rust
## computes it (`CarPlungeNative`); here it gets street and water under its points, and a node
## gets its pose. Used by the player's car ([CarWater]), the cars of the other players
## ([RemotePlunge]) and cars left in the water ([CarAfloat]).

const NATIVE := &"CarPlungeNative"
## So deep in the water (m) the picture of a car has gone down with the drawn surface.
const SETTLED := 0.6
enum Phase { FALL, FLOAT, SINK, REST }

var phase: int = Phase.FALL
## Seconds in the water, 0 before the impact.
var wet_time := 0.0
## Speed of the impact (m/s) in the step it happened, else 0.
var hit := 0.0
## Share of the cabin full of water.
var flood := 0.0
var lit := true
var ahead := 0.0
## Roof below the surface (m, negative above).
var roof_under := -10.0
var position := Vector3.ZERO
## Yaw, pitch, roll.
var turn := Vector3.ZERO
var velocity := Vector3.ZERO
## Seconds since the start.
var time := 0.0

var _road: RoadHeight
var _native: RefCounted


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


## Size for Rust from the car's driving data and model.
static func size_of(physics: CarPhysics, model: VehicleModels.Model) -> PackedFloat32Array:
	var v := VehicleBuild.size(model)
	var mass := physics.hitter().x if physics != null else 1400.0
	var cg := float(VehicleBuild.spec(model.typ).get("cg", 0.5)) if model != null else 0.5
	return PackedFloat32Array([mass, v[1], v[0], v[2], v[3], cg])


## Does a car at height [param y] with [param ground] under its wheels ([method
## VehicleBuild.ground]) at [param at] (xz) leave the land for deep water?
static func leaves(
	y: float, ground: PackedFloat32Array, m: VehicleModels.Model, at: Vector2, yaw: float
) -> bool:
	if ground.size() < 4 or not available():
		return false
	var base := (m.radstand_m if m != null else 2.6) * 0.5
	var side := VehicleBuild.size(m)[3] * 0.5
	var f := Vector2(sin(yaw), cos(yaw)) * base
	var s := Vector2(cos(yaw), -sin(yaw)) * side
	var pts := PackedVector2Array([at + f + s, at + f - s, at - f + s, at - f - s])
	return ClassDB.class_call_static(NATIVE, &"leaves", y, ground, WaterQuery.at_many(pts))


## Water over a car standing at [param at], deep enough to cover it; null on land, in the
## shallows and on a bridge.
static func over(road: RoadHeight, at: Vector3) -> WaterSample:
	var w := WaterQuery.at(at)
	if not available() or not w.wet() or w.depth < CarWater.ENGINE_OFF or at.y > w.level:
		return null
	var y := road.height_at(at.x, at.z, at.y) if road != null else NAN
	return w if is_nan(y) or y < w.level - 0.05 else null


## Takes over a car at [param at] turned [param p_turn] (yaw, pitch, roll) with its velocity
## and its [param rates] of turning.
static func begin(
	road: RoadHeight,
	size: PackedFloat32Array,
	at: Vector3,
	p_turn: Vector3,
	vel: Vector3,
	rates := Vector3.ZERO
) -> CarPlunge:
	var p := _make(road)
	p._native.call(&"start", size, at, p_turn, vel, rates)
	p._read()
	return p


## A car that has been lying on the bed below [param at] for long.
static func sunk(road: RoadHeight, size: PackedFloat32Array, at: Vector3, yaw: float) -> CarPlunge:
	var p := _make(road)
	p._native.call(&"start_sunk", size, at, yaw)
	p._read()
	return p


static func _make(road: RoadHeight) -> CarPlunge:
	var p := CarPlunge.new()
	p._road = road
	p._native = ClassDB.instantiate(NATIVE) as RefCounted
	return p


func step(delta: float) -> void:
	var points: PackedVector3Array = _native.call(&"points")
	var flat := PackedVector2Array()
	for p: Vector3 in points:
		flat.append(Vector2(p.x, p.z))
	var water := WaterQuery.at_many(flat)
	_native.call(&"step", _streets(points, water), water, delta)
	time += delta
	_read()


## Street under each point; on land without one the terrain, over water NAN.
func _streets(points: PackedVector3Array, water: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i: int in points.size():
		var p := points[i]
		var y := _road.height_at(p.x, p.z, p.y) if _road != null else NAN
		if is_nan(y) and is_nan(water[i * WaterQuery.STRIDE]):
			y = _road.ground_at(p.x, p.z) if _road != null else 0.0
		out.append(y)
	return out


func _read() -> void:
	var s: PackedFloat32Array = _native.call(&"state")
	phase = int(s[0])
	wet_time = s[1]
	hit = s[2]
	flood = s[3]
	lit = s[4] > 0.5
	ahead = s[5]
	roof_under = s[6]
	position = _native.call(&"position")
	turn = _native.call(&"turn")
	velocity = _native.call(&"velocity")


## Moves the car a little towards where another machine has it.
func nudge(by: Vector3, yaw: float) -> void:
	_native.call(&"nudge", by, yaw)


## Someone gets in or steps on the throttle: a car at rest is computed again.
func wake() -> void:
	_native.call(&"wake")


## Left the edge but came down on land or in the shallows: it may drive on.
func landed() -> bool:
	var dry := wet_time <= 0.0
	if not dry and wet_time > 1.0 and roof_under < -0.5:
		dry = WaterQuery.at(position).depth < CarWater.ENGINE_OFF
	return (
		dry
		and time > 0.5
		and absf(velocity.y) < 0.4
		and absf(turn.y) < 0.35
		and absf(turn.z) < 0.35
	)


## Lying full and still on the bed: Rust leaves it there until something moves or wakes it.
func rests() -> bool:
	return phase == Phase.REST


## The picture: in map water it goes down with the surface, which is drawn below its level.
func show_on(car: Node3D) -> void:
	var w := WaterQuery.at(position)
	var deep := w.immersion(position.y)
	car.position = position
	if deep > 0.0:
		car.position.y -= (
			(w.level - WaterQuery.surface_at(position, w.level)) * minf(deep / SETTLED, 1.0)
		)
	car.rotation = Vector3(turn.y, turn.x, turn.z)


## Tells waves, splashes and sounds where [param car] is in the water.
func report(car: Node3D) -> void:
	var w := WaterQuery.at(position)
	var deep := w.immersion(position.y)
	if wet_time > 0.0:
		deep = maxf(deep, 0.05)
	WaterQuery.bodies.report(car, position, velocity, deep, w.level, roof_under > 0.1)


## Lamps of [param car] on or off, its light cones too.
static func light(car: Node3D, on: bool) -> void:
	for l: Node in car.find_children("*", "Light3D", true, false):
		var replaced := CarLight.enabled and l.is_in_group(CarLight.PATCHES)
		(l as Light3D).visible = on and not replaced
	for cone: Node in car.find_children("*", "PlayerCarLights", true, false):
		(cone as Node3D).visible = on
	var parts := car.get_meta(PlayerCarModel.LAMPS, null) as PlayerCarModel
	if parts != null:
		parts.light(on)
