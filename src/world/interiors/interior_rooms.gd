class_name InteriorRooms
extends RefCounted
## Room list of an authored house (root extra `raeume`): {etage, x: [from, to], y: [from, to],
## boden_z, …} in Blender metres, y pointing to the front (Godot −z).

## Walls and doorways around a room (m).
const WALL := 0.6
## Up to this height one stands on the street, above on a floor or a roof of the house (m).
const STREET := 2.0
## Room above the topmost floor (m).
const LID := 2.4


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
## the list of rooms tells what is inside.
static func around(model: InteriorModel, inner: AABB) -> AABB:
	var out := inner
	if not bool(model.entry.get("hof", false)):
		return out
	for v: Variant in model.rooms():
		var r := v as Dictionary
		if bool(r.get("offen", false)) or not r.has("x") or not r.has("y"):
			continue
		for i: int in 2:
			var y := float(r.get("boden_z", 0.0))
			out = out.expand(Vector3(float(r["x"][i]), y, -float(r["y"][i])))
	return out


## Lid over the floors of a house with the outline [param bounds]: above its topmost floor at
## [param top] m and above the highest of [param rooms] (the cab of a control tower stands far
## above the floors of the building).
static func lid(bounds: AABB, rooms: Array, top: float) -> PackedVector3Array:
	for v: Variant in rooms:
		top = maxf(top, float((v as Dictionary).get("boden_z", 0.0)))
	return InteriorBoxes.lid(bounds, top + LID)
