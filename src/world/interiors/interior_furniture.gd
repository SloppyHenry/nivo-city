class_name InteriorFurniture
extends RefCounted
## Furniture of empty shop and pub rooms. Where what goes is decided in Rust
## ([code]InteriorPlanNative.furnish[/code]); here: collision boxes (thread-safe)
## and the models (main thread).

const NATIVE := &"InteriorPlanNative"
const DIR := "res://assets/models/innen/moebel/%s_solide.glb"
## Room types of the models that count as the shop floor.
const ROOM_TYPES: PackedStringArray = ["laden", "diner"]
const FLOOR := 0.25

static var _scenes: Dictionary = {}


## Pieces {part, pos: Vector2, turns, size, height} for the shop rooms on the
## ground floor of [rooms] (Blender x/y); empty without a shop in [entry].
static func plan(rooms: Array, entry: Dictionary) -> Array:
	var kind := str(entry.get("geschaeft", ""))
	if kind.is_empty() or not ClassDB.class_exists(NATIVE):
		return []
	var doors: Array = entry.get("tueren", [])
	var door_x := (doors[0]["pos"] as Vector3).x if not doors.is_empty() else 0.0
	var out := []
	for r: Variant in rooms:
		var room := r as Dictionary
		if int(room.get("etage", 0)) != 0 or not ROOM_TYPES.has(str(room.get("typ", ""))):
			continue
		var xs: Array = room["x"]
		var ys: Array = room["y"]
		var rect := Rect2(xs[0], -float(ys[1]), xs[1] - xs[0], ys[1] - ys[0])
		out.append_array(furnish(rect, door_x, kind == HouseKind.PUB))
	return out


static func furnish(rect: Rect2, door_x: float, pub_room: bool) -> Array:
	if not ClassDB.class_exists(NATIVE):
		return []
	return ClassDB.class_call_static(NATIVE, &"furnish", rect, door_x, pub_room)


## Collision of the pieces on [param body]: one box each. Not part of the building mesh, as
## the figure climbs steps there but no furniture ([InteriorWalk]).
static func add_shapes(pieces: Array, body: StaticBody3D) -> void:
	for p: Dictionary in pieces:
		var at: Vector2 = p["pos"]
		var size: Vector2 = p["size"]
		var box := BoxShape3D.new()
		box.size = Vector3(size.x, float(p["height"]), size.y)
		var cs := CollisionShape3D.new()
		cs.shape = box
		cs.position = Vector3(at.x, FLOOR + box.size.y * 0.5, at.y)
		body.add_child(cs)


## Hangs the models of [pieces] under [parent].
static func place(pieces: Array, parent: Node3D) -> void:
	for p: Dictionary in pieces:
		var part := str(p["part"])
		if not _scenes.has(part):
			_scenes[part] = load(DIR % part)
		var node := (_scenes[part] as PackedScene).instantiate() as Node3D
		var at: Vector2 = p["pos"]
		node.position = Vector3(at.x, FLOOR, at.y)
		node.rotation.y = int(p["turns"]) * PI * 0.5
		InteriorLook.tune_node(node)
		parent.add_child(node)


## Loads the furniture models ahead, so the first shop causes no stutter.
static func preload_models() -> void:
	for part: String in ["tisch", "schrank", "stuhl"]:
		_scenes[part] = load(DIR % part)
