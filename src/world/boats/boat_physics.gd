class_name BoatPhysics
extends RefCounted
## One boat's motion on the water, computed in Rust ([code]BoatNative[/code]): sluggish start,
## planing, sideways drift, current, and what stops the hull (banks, shallows, piers, low
## bridges, other boats). Positions are xz, facing as everywhere (0 = +z, the bow).

const NATIVE := &"BoatNative"
## Top speed through still water (m/s) and the fastest current it may ride on top (m/s);
## the server's speed limit ([MovementRules]).
const MAX_SPEED := 18.0
const MAX_FLOW := 2.0
## Largest distance from the hull for getting in (m).
const REACH := 3.5
## Length, width and draught of the hull (m), for the waves.
const HULL := Vector3(8.0, 2.54, 0.45)

var position := Vector2.ZERO
var yaw := 0.0
var velocity := Vector2.ZERO
## Speed ahead through the water (m/s), negative backwards.
var ahead := 0.0
var spin := 0.0
## Engine power -1..1, following the throttle.
var power := 0.0
## Speed lost against something in the last step (m/s).
var knock := 0.0

var _boat: RefCounted = null


func _init() -> void:
	if ClassDB.class_exists(NATIVE):
		_boat = ClassDB.instantiate(NATIVE) as RefCounted


## The water of [WaterQuery] and the solid things ([method SolidWorld.native], null = none).
func use_world(solids: RefCounted) -> void:
	if _boat != null:
		_boat.call(&"use_world", WaterQuery.native(), solids)


## Road triangles near the boat (three corners each): it must fit under them.
func set_decks(corners: PackedVector3Array) -> void:
	if _boat != null:
		_boat.call(&"set_decks", corners)


func place(at: Vector2, facing: float) -> void:
	position = at
	yaw = facing
	if _boat != null:
		_boat.call(&"place", at, facing)
		_read()


## One physics step. [param gas] and [param steer] -1..1 (positive = ahead, right);
## [param boats] = the others near by as Vector3(x, z, yaw).
func step(
	delta: float, gas: float, steer: float, brake: bool, boats := PackedVector3Array()
) -> void:
	if _boat != null:
		_boat.call(&"step", delta, gas, steer, brake, boats)
		_read()


## A boat somebody else drives, seen at [param at] after [param delta] s.
func follow(at: Vector2, facing: float, delta: float) -> void:
	position = at
	yaw = facing
	if _boat != null:
		_boat.call(&"follow", at, facing, delta)
		_read()


## Rise (m), bow up and lean to the left (rad) for the picture at [param time].
func attitude(time: float, seed_value: float) -> Vector3:
	return Vector3.ZERO if _boat == null else _boat.call(&"attitude", time, seed_value)


func fits(at: Vector2, facing: float, boats := PackedVector3Array()) -> bool:
	return _boat != null and _boat.call(&"fits", at, facing, boats)


## Berth next to [param p] along the bank as (x, z, yaw); [constant Vector3.INF] without water.
func berth(p: Vector2) -> Vector3:
	var b: PackedFloat32Array = (
		PackedFloat32Array() if _boat == null else _boat.call(&"berth", p) as PackedFloat32Array
	)
	return Vector3.INF if b.is_empty() else Vector3(b[0], b[1], b[2])


## Where the driver gets out: x, z and 1 = land, 0 = water. [param radii] of the figure to
## walls and things.
func exit_spot(radii: Vector2) -> Vector3:
	if _boat == null:
		return Vector3(position.x, position.y, 0.0)
	return _boat.call(&"exit_spot", radii)


## Distance (m) from [param p] to the hull at [param pose] (x, z, yaw), 0 inside.
static func distance(pose: Vector3, p: Vector2) -> float:
	if not ClassDB.class_exists(NATIVE):
		return INF
	return ClassDB.class_call_static(NATIVE, &"distance", pose, p)


## Where the hull at [param pose] pushes a swimmer of radius [param r] at [param p].
static func shove(pose: Vector3, p: Vector2, r: float) -> Vector2:
	if not ClassDB.class_exists(NATIVE):
		return p
	return ClassDB.class_call_static(NATIVE, &"shove", pose, p, r)


func _read() -> void:
	var s: PackedFloat32Array = _boat.call(&"state")
	position = Vector2(s[0], s[1])
	yaw = s[2]
	velocity = Vector2(s[3], s[4])
	ahead = s[5]
	spin = s[6]
	power = s[7]
	knock = s[8]
