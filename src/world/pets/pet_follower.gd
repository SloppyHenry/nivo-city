class_name PetFollower
extends Node3D
## A pet walking with a figure (own or another player's): the walk comes from Rust
## ([PetWalkNative], `pet_walk.rs`), the body is a [PetBody]. The mouse sits on the shoulder.

const NATIVE := &"PetWalkNative"
## Hand and shoulder of the figure relative to its feet (m; x right, y up, z ahead).
const HAND := Vector3(0.28, 0.85, 0.1)
const SHOULDER := Vector3(0.3, 1.34, 0.0)
## Shoulder pets scale with their kind; walking ones are built at their size in [PetParts].
const SHOULDER_SCALE: float = 1.0

## What is shown: {art, fell, name}.
var shown: Dictionary = {}
var body: PetBody
var _walk: RefCounted
var _last := Vector2.INF
var _on_shoulder := false
var _water := PetWater.new()
var _ground := FootSnap.new()
var _size := 1.0


## Whether pets can walk here (the Rust library is loaded).
static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


## Builds the pet [param p_shown] ({art, fell, name}); [param seed] keeps its rolls apart.
func setup(p_shown: Dictionary, seed: int) -> void:
	shown = p_shown.duplicate()
	var kind := PetRules.kind(str(shown.get("art", "")))
	var mode := str(kind.get("mitnahme", "leine"))
	_on_shoulder = mode == "schulter"
	_size = float(kind.get("groesse", 1.0))
	body = PetBody.new()
	body.name = "Tier"
	add_child(body)
	body.setup(
		str(shown.get("art", "hund")),
		str(shown.get("fell", "")),
		mode == "leine",
		str(kind.get("laut", ""))
	)
	_walk = ClassDB.instantiate(NATIVE)
	_walk.call(
		&"setup",
		str(kind.get("eigenheit", "")),
		float(kind.get("tempo", 1.0)),
		float(kind.get("groesse", 1.0)),
		mode == "leine",
		seed
	)


## Follows a figure standing at [param feet] facing [param yaw]; [param speed] in m/s.
func follow(feet: Vector3, yaw: float, speed: float, delta: float) -> void:
	if _walk == null:
		return
	var heading := Vector2(sin(yaw), cos(yaw))
	var out: PackedFloat32Array = _walk.call(
		&"step", Vector2(feet.x, feet.z), heading, speed, delta
	)
	if out.size() < 4:
		return
	var basis := Basis(Vector3.UP, yaw)
	if _on_shoulder:
		body.show_at(Vector2(feet.x, feet.z), feet.y, PetBody.Act.SHOULDER, delta)
		body.position = feet + basis * Vector3(-SHOULDER.x, SHOULDER.y, SHOULDER.z)
		body.face(yaw)
	else:
		var art := str(shown.get("art", ""))
		var at := _water.place(Vector2(out[0], out[1]), feet, art, _size, delta)
		var y := at.y
		# Only where its figure stands on the open ground: indoors, on a boat or a floor of
		# its own the pet stays at the figure's height.
		if _water.posture == 0 and FootSnap.on_ground(feet):
			y = _ground.height(at.x, at.z, y)
		body.show_at(Vector2(at.x, at.z), y, int(out[2]), delta)
		body.update_leash(feet + basis * HAND)
	if out[3] > 0.5:
		body.speak()


## Hides or shows the pet (it rides along in a car, waits outside a door).
func set_shown(on: bool) -> void:
	body.visible = on
	if body.leash != null:
		body.leash.visible = on


## Speed of a figure from its last and current spot.
func speed_of(feet: Vector3, delta: float) -> float:
	var at := Vector2(feet.x, feet.z)
	var v := 0.0 if _last == Vector2.INF or delta <= 0.0 else _last.distance_to(at) / delta
	_last = at
	return v
