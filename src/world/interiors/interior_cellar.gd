class_name InteriorCellar
extends RefCounted
## Rooms below the street of a house model: a part of its own (node `…_ug`, like `_innen`) with
## its small parts below it, and the rooms in the root extra `raeume_json` ([{name, rect_m: [x, y,
## x, y], ebene?}], Blender metres; `ebene` "eg" is the ground floor, all others lie below).
## The house is one piece with it: one walks down its stairs. Thread-safe.

const PART := "_ug"
## Its ceiling is a part with the same ending.
const CEILING := "_decke_ug"
const ROOMS := "raeume_json"
const LEVELS := "ebenen_json"
const STREET := "eg"
## Entrance rope of a closed area: open for everybody.
const ROPE := "_kordel_tuer"
## Lamps of a show, no light to see by.
const SHOW := "_movinghead_"
const SPOT := "_ug_licht_spot_"
## The rear row of them stands this much further back, above the pins (m).
const TO_PINS := 3.6


## The cellar below [param root]; null without one.
static func part(root: Node) -> MeshInstance3D:
	for node: Node in root.find_children("*" + PART, "MeshInstance3D", true, false):
		if not String(node.name).ends_with(CEILING):
			return node as MeshInstance3D
	return null


## Meshes of the cellar with all its parts.
static func meshes(root: Node) -> Array[ArrayMesh]:
	var out: Array[ArrayMesh] = []
	var cellar := part(root)
	if cellar != null:
		out = InteriorMesh.all_meshes(cellar)
	return out


## [[arrays, material], …] of the cellar in the language of the game, without the leaves
## [param doors] that [InteriorLeaves] hangs; [] without one. [param read]: [InteriorBake]. The
## part itself sits at the origin of the house.
static func surfaces(root: Node3D, doors: PackedStringArray, read: Dictionary) -> Array:
	var cellar := part(root)
	if cellar == null:
		return []
	var skip := BuildingAssets.FAR_AND_MID + doors + PackedStringArray([ROPE])
	var out := InteriorMesh.surfaces(cellar.mesh, read).duplicate()
	out.append_array(GlbFlattener.surfaces_of(cellar, skip, read))
	return out


## The rooms below the street as entries of the extra `raeume`; [] without any.
static func rooms(extras: Dictionary) -> Array:
	var out := []
	var levels: Variant = InteriorModel._json(extras, LEVELS)
	var list: Variant = InteriorModel._json(extras, ROOMS)
	if not levels is Dictionary or not list is Array:
		return out
	var floor_z := float((levels as Dictionary).get("ug_m", 0.0))
	var high := float((levels as Dictionary).get("ug_decke_m", 0.0)) - floor_z
	if high <= 0.0:
		return out
	for r: Dictionary in list:
		if str(r.get("ebene", "")) == STREET:
			continue
		var box: Array = r["rect_m"]
		(
			out
			. append(
				{
					"etage": -1,
					"typ": str(r["name"]),
					"x": [box[0], box[2]],
					"y": [box[1], box[3]],
					"boden_z": floor_z,
					"hoehe_m": high,
				}
			)
		)
	return out


## [param lights] of the model without those of a show and with every second lamp of a dense grid
## of spots, in turns from row to row: only the nearest few are lit at once
## ([InteriorLightPicker]), and they should reach the whole hall.
static func thinned(lights: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var columns: Array[float] = []
	var rows: Array[float] = []
	for l: Dictionary in lights:
		var name := str(l.get("name", ""))
		if not name.contains(PART + "_"):
			out.append(l)
			continue
		if name.contains(SHOW):
			continue
		if name.contains(SPOT):
			var at: Vector3 = l["pos"]
			var row := _place(rows, at.z)
			if (_place(columns, at.x) + row) % 2 == 1:
				continue
			l = l.duplicate()
			l["pos"] = at + Vector3(0.0, 0.0, -TO_PINS if row > 0 else 0.0)
		out.append(l)
	return out


## Index of [param value] in [param known], added if it is new.
static func _place(known: Array[float], value: float) -> int:
	for i: int in known.size():
		if absf(known[i] - value) < 0.1:
			return i
	known.append(value)
	return known.size() - 1
