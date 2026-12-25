class_name BuildingEntrances
extends RefCounted
## Entrances from the root extra `eingaenge_json` of a building GLB:
## `[{art, x, y, z, breite_m, richtung, tueren}]` in Blender metres.
## Each entrance sits on the facade and faces outward along `richtung`; canopy,
## step and doormat stick out in front of it. The game keeps the doorways open
## (door leaves are not merged) and places the building by its facade, not by
## its canopy.

const KEY := &"eingaenge_json"
## Kind of the entrances of models whose `grundriss_json` is the exact outline.
const DOOR := "tuer"
## Root extra: this far above (below) the list the entrances and their leaves stand (m).
const OFFSET := &"eingaenge_json_versatz_z_m"


## Entrances in Godot local space: {"art", "pos": Vector3, "width", "dir": Vector2 (xz),
## "doors": PackedStringArray}. Empty if the GLB has none.
static func read(root: Node) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not GlbMeta.extras(root).has(KEY):
		return out
	var raw: Variant = GlbMeta.json_extra(root, KEY)
	if not raw is Array:
		return out
	for v: Variant in raw:
		if v is Dictionary and _on_foot(v):
			out.append(_entrance(v))
			out[-1]["pos"] += Vector3.UP * lift(root)
	return out


## How far the entrances of [param root] and their leaves have to be moved up (m).
static func lift(root: Node) -> float:
	return float(GlbMeta.extras(root).get(OFFSET, 0.0))


## Models with exact outlines name their leaves under `teil`; of those only the doors at street
## level count, neither gates (see [StationGates]) nor doors on the roof.
static func _on_foot(d: Dictionary) -> bool:
	return not d.has("teil") or str(d.get("art", "")) == DOOR


## Node suffixes of all door leaves (e.g. "_tuer_laden", "_drehtuer").
static func door_suffixes(entrances: Array[Dictionary]) -> PackedStringArray:
	var out := PackedStringArray()
	for e: Dictionary in entrances:
		for d: String in e["doors"]:
			var suffix := "_" + d
			if not out.has(suffix):
				out.append(suffix)
	return out


## [box] in xz, cut back to the facade on every side with an entrance, so that
## canopies and steps don't count as building. A [constant DOOR] may lie deep in the plot
## (drive-through of a hospital) and cuts nothing.
static func body_rect(box: AABB, entrances: Array[Dictionary]) -> Rect2:
	var lo := Vector2(box.position.x, box.position.z)
	var hi := lo + Vector2(box.size.x, box.size.z)
	for e: Dictionary in entrances:
		if str(e.get("art", "")) == DOOR:
			continue
		var pos: Vector3 = e["pos"]
		var dir: Vector2 = e["dir"]
		if dir.x > 0.5:
			hi.x = clampf(pos.x, lo.x, hi.x)
		elif dir.x < -0.5:
			lo.x = clampf(pos.x, lo.x, hi.x)
		elif dir.y > 0.5:
			hi.y = clampf(pos.z, lo.y, hi.y)
		elif dir.y < -0.5:
			lo.y = clampf(pos.z, lo.y, hi.y)
	return Rect2(lo, hi - lo)


static func _entrance(d: Dictionary) -> Dictionary:
	var r: Array = d.get("richtung", [0, 0, 0])
	var doors := PackedStringArray()
	for t: Variant in d.get("tueren", []):
		doors.append(str(t))
	return {
		"art": str(d.get("art", "")),
		# Blender (x, y, z) -> Godot (x, z, -y)
		"pos": Vector3(float(d.get("x", 0.0)), float(d.get("z", 0.0)), -float(d.get("y", 0.0))),
		"width": float(d.get("breite_m", 0.0)),
		"dir": Vector2(float(r[0]), -float(r[1])),
		"doors": doors,
	}
