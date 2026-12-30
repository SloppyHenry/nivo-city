class_name HouseList
extends RefCounted
## The furniture list of a house: root extra `einrichtung_json` of its GLB,
## {"teile": [name, …], "orte": [[teil, e, x, y, z, grad(, motiv)], …]} in Blender metres, grad
## counter-clockwise, 0 = as exported, e = floor. Houses carry no furniture meshes of their own;
## [HouseFurniture] puts up what this class sorts. Thread-safe.

const EXTRA := "einrichtung_json"
## Root extra of a house without power, and the field it gives its groups: no screen and no lamp of
## the furniture is lit.
const DEAD := "strom_aus"
## Pieces are drawn together within cells of this size (m).
const CELL := 8.0
const FIELDS := 6
## Entries that would stand in the way, by the extra `prop` of the house: [floor, x, y] as listed.
const LEFT_OUT := {
	# foot and head of the stairs in the rear wing
	"xxl_control_tower_hq": [[1, -13.005, -29.13], [1, -13.097, -29.913], [2, -13.005, -27.13]],
}


## The list of the root [param extras] as groups that are drawn together: [{teil, motiv,
## e (floor), saal (hall whose light it is, [HallLights]), mid (Vector3),
## xfs (Array[Transform3D])}, …] in model space.
static func read(extras: Dictionary) -> Array[Dictionary]:
	var raw: Variant = extras.get(EXTRA, "")
	var data: Variant = JSON.parse_string(raw) if raw is String and not raw.is_empty() else raw
	var out: Array[Dictionary] = []
	if not data is Dictionary:  # none, or the older list of the bowling centre
		return out
	var names: Array = (data as Dictionary).get("teile", [])
	var groups := {}
	var halls := HallLights.lamps(extras)
	var index := -1
	for v: Variant in (data as Dictionary).get("orte", []):
		var o := v as Array
		index += 1
		if o == null or o.size() < FIELDS or int(o[0]) < 0 or int(o[0]) >= names.size():
			continue
		if _in_the_way(str(extras.get("prop", "")), o):
			continue
		_sort_in(groups, str(names[int(o[0])]), o, halls.get(index, 0))
	for g: Dictionary in groups.values():
		var sum := Vector3.ZERO
		for xf: Transform3D in g["xfs"]:
			sum += xf.origin
		g[DEAD] = bool(extras.get(DEAD, false))
		g["mid"] = sum / float((g["xfs"] as Array).size())
		out.append(g)
	return out


static func _in_the_way(house: String, o: Array) -> bool:
	return (LEFT_OUT.get(house, []) as Array).any(
		func(e: Array) -> bool:
			var off := Vector2(float(o[2]) - float(e[1]), float(o[3]) - float(e[2]))
			return int(o[1]) == int(e[0]) and off.length() < 0.05
	)


## The groups that belong to floor [param index]; [param whole]: the house is one piece with all
## its floors. What stands in the cellar belongs to the ground floor.
static func on_floor(groups: Array[Dictionary], index: int, whole: bool) -> Array[Dictionary]:
	if whole:
		return groups
	return groups.filter(func(g: Dictionary) -> bool: return maxi(int(g["e"]), 0) == index)


## Place of the piece closest to [param at] whose name begins with [param prefix];
## [constant Vector3.INF] if there is none.
static func nearest(groups: Array[Dictionary], prefix: String, at: Vector3) -> Vector3:
	var best := Vector3.INF
	for g: Dictionary in groups:
		if not str(g["teil"]).begins_with(prefix):
			continue
		for xf: Transform3D in g["xfs"]:
			if best == Vector3.INF or xf.origin.distance_to(at) < best.distance_to(at):
				best = xf.origin
	return best


static func _sort_in(groups: Dictionary, piece: String, o: Array, hall: int) -> void:
	var at := Vector3(float(o[2]), float(o[4]), -float(o[3]))
	var motif := str(o[6]) if o.size() > FIELDS and o[6] != null else ""
	var cell := Vector3i(floori(at.x / CELL), int(o[1]), floori(at.z / CELL))
	var key := [piece, motif, cell, hall]
	if not groups.has(key):
		var xfs: Array[Transform3D] = []
		groups[key] = {"teil": piece, "motiv": motif, "e": int(o[1]), "saal": hall, "xfs": xfs}
	var turn := Basis(Vector3.UP, deg_to_rad(float(o[5])))
	(groups[key]["xfs"] as Array[Transform3D]).append(Transform3D(turn, at))
