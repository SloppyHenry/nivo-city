class_name StaffSight
extends RefCounted
## Whose rooms one can see into: people two walls away need no body. Works on the room list of
## the building ([InteriorRooms]): one sees one's own room and those next to it.

## Rooms closer together than this (m) are neighbours: a wall lies between them.
const WALL := 0.7
## Feet may be this far (m) below the floor of the list.
const SILL := 0.6
const HIGH := 3.0
## Eyes above the feet (m).
const EYES := 1.6


## Whether somebody at [param feet] can be seen from [param eye], both in the space of the
## model with [param rooms]. Who is in no room (platforms, streets) is seen and sees everything.
static func between(rooms: Array, eye: Vector3, feet: Vector3) -> bool:
	var mine := room_at(rooms, eye - Vector3.UP * EYES)
	var theirs := room_at(rooms, feet)
	if mine < 0 or theirs < 0 or mine == theirs:
		return true
	return box(rooms[mine]).grow(WALL * 0.5).intersects(box(rooms[theirs]).grow(WALL * 0.5))


## Index of the room around [param feet], -1 without one.
static func room_at(rooms: Array, feet: Vector3) -> int:
	for i: int in rooms.size():
		if box(rooms[i]).has_point(feet + Vector3.UP * SILL):
			return i
	return -1


## The room [param r] in the space of the model; storeys do not touch each other.
static func box(r: Dictionary) -> AABB:
	var x: Array = r.get("x", [0.0, 0.0])
	var y: Array = r.get("y", [0.0, 0.0])
	var from := Vector3(float(x[0]), float(r.get("boden_z", 0.0)), -float(y[1]))
	var size := Vector3(float(x[1]) - from.x, 0.0, -float(y[0]) - from.z)
	size.y = maxf(float(r.get("hoehe_m", HIGH)) - WALL, 1.0)
	return AABB(from, size)
