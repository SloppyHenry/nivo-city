class_name StairSpine
extends RefCounted
## The wall between the two flights of a staircase. The models give it the dark timber colour of
## the house, bare and close to black at night; indoors it gets the plaster of the other walls.
## Thread-safe.

const NATIVE := &"InteriorShaftNative"
const PLASTER: Material = preload("res://assets/materials/surfaces/laden_wand_putz.tres")
const NEAR := 0.01
const FAR := 1000.0


## [param surfs] ([method InteriorMesh.surfaces]) with a plastered wall in the stairwell; unchanged
## without two flights side by side (`treppenlaeufe` in [param extras]).
static func plastered(extras: Dictionary, surfs: Array) -> Array:
	var boxes := _boxes(extras)
	if boxes.is_empty() or not ClassDB.class_exists(NATIVE):
		return surfs
	var best := -1
	var most := 0
	for i: int in surfs.size():
		if SurfaceRelief.is_tiled(surfs[i][1]) or _is_rail(surfs[i][1]):
			continue
		var n := _call(&"count", surfs[i][0], boxes[0]) as int
		if n > most:
			most = n
			best = i
	if best < 0:
		return surfs
	var out := surfs.duplicate()
	var pair: Array = _call(&"tiled", surfs[best][0], boxes[1])
	out.remove_at(best)
	if not (pair[1] as Array).is_empty():
		out.append([pair[1], surfs[best][1]])
	out.append([pair[0], PLASTER])
	return out


## The box of the wall between the flights and that of the whole stairs; [] without.
static func _boxes(extras: Dictionary) -> Array[AABB]:
	var raw: Variant = JSON.parse_string(str(extras.get(InteriorStairwell.FLIGHTS, "[]")))
	if not raw is Array or (raw as Array).is_empty():
		return []
	var flight: Dictionary = raw[0]
	var way: Array = flight.get("weg", [])
	var half := float(flight.get("breite_m", 0.0)) / 2.0
	if way.size() < 8 or absf(float(way[0][0]) - float(way[7][0])) <= 2.0 * half:
		return []
	var left := minf(way[0][0], way[7][0])
	var right := maxf(way[0][0], way[7][0])
	var landing := float(flight.get("podest_m", 0.0))
	var front := -float(way[1][1])
	var back := -float(way[2][1])
	return [
		_box(left + half, right - half, front, back),
		_box(left - half, right + half, front - landing, back + landing)
	]


static func _box(x0: float, x1: float, z0: float, z1: float) -> AABB:
	var box := AABB(Vector3(x0 - NEAR, 0.0, z0 - NEAR), Vector3.ZERO)
	return box.expand(Vector3(x1 + NEAR, FAR, z1 + NEAR))


static func _is_rail(mat: Material) -> bool:
	return mat != null and mat.resource_name == "vx_9aa0a8"


static func _call(what: StringName, arrays: Array, box: AABB) -> Variant:
	return ClassDB.class_call_static(NATIVE, what, arrays, box.position, box.end)
