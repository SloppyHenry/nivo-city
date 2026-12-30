class_name InteriorRooms
extends RefCounted
## Room list of an authored house (root extra `raeume`): {etage, x: [from, to], y: [from, to],
## boden_z, …} in Blender metres, y pointing to the front (Godot −z).

## Walls and doorways around a room (m).
const WALL := 0.6
## Up to this height one stands on the street, above on a floor or a roof of the house (m).
const STREET := 2.0
const HEADS := 2.4
## A room higher than this is a hall with galleries: there the lid lies on its ceiling (m).
const HALL := 4.5


## Lid for the house [param bounds] above the heads on its topmost floor: the last one at
## [param last] m or a room of [param rooms] far above it (a tower).
static func lid(bounds: AABB, rooms: Array, last: float) -> PackedVector3Array:
	for r: Dictionary in rooms:
		var high := float(r.get("hoehe_m", 0.0))
		var up := high - HEADS if high > HALL and not r.get("offen", false) else 0.0
		last = maxf(last, float(r.get("boden_z", 0.0)) + up)
	return InteriorBoxes.lid(bounds, last + HEADS)


## Root extra: this far above (below) their floor the rooms of the list stand in the model (m).
const OFFSET := "raeume_versatz_z_m"


## The room list [param rooms] at the height of the model with the root [param extras].
static func lifted(rooms: Array, extras: Dictionary) -> Array:
	var up := float(extras.get(OFFSET, 0.0))
	if is_zero_approx(up):
		return rooms
	var out := rooms.duplicate(true)
	for r: Dictionary in out:
		r["boden_z"] = float(r.get("boden_z", 0.0)) + up
	return out


## Whether [param p] (model local) is on open ground: at street level and in none of
## [param rooms], their walls included.
static func outdoors(rooms: Array, p: Vector3) -> bool:
	if p.y > STREET:
		return false
	for v: Variant in rooms:
		var r := v as Dictionary
		var x: Array = r.get("x", [0.0, 0.0])
		var y: Array = r.get("y", [0.0, 0.0])
		if float(r.get("boden_z", 0.0)) > STREET:
			continue
		if p.x < float(x[0]) - WALL or p.x > float(x[1]) + WALL:
			continue
		if -p.z >= float(y[0]) - WALL and -p.z <= float(y[1]) + WALL:
			return false
	return true


## [param inner] (model local) and the closed rooms that reach beyond it, such as the bridges of a
## pier to its aircraft. Only for a [param model] with open ground in its outline (`hof`): there
## the list of rooms tells what is inside. So it does in a tower with a riding cabin
## ([InteriorHoist]), whose walls belong to the shell; there the open walk on top counts as well.
static func around(model: InteriorModel, inner: AABB) -> AABB:
	var out := inner
	var hoist := not InteriorHoist.layout(model.key).is_empty()
	if not hoist and not bool(model.entry.get("hof", false)):
		return out
	for v: Variant in model.rooms():
		var r := v as Dictionary
		if (bool(r.get("offen", false)) and not hoist) or not r.has("x") or not r.has("y"):
			continue
		for i: int in 2:
			var y := float(r.get("boden_z", 0.0))
			out = out.expand(Vector3(float(r["x"][i]), y, -float(r["y"][i])))
	return out
