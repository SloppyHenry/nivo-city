class_name LeafSwing
extends RefCounted
## How the leaves of a street door open: they turn outward on their hinge, so none of them slides
## into the wall. The hinge is on the side away from the middle of the entrance; a single leaf has
## it opposite its handle. Gates and very wide leaves slide in front of the wall instead.

const ANGLE := deg_to_rad(86.0)
## Wider leaves (m) slide.
const WIDEST := 1.9
## A sliding leaf stands this far (m) in front of the wall.
const FRONT := 0.12
## A leaf belongs to an entrance this near (m).
const REACH := 3.0

static var _known: Dictionary[String, Dictionary] = {}


## Name of leaf -> {"pivot": Vector3, "angle": float} or {"aside": Vector3} in the space of model
## [param key]. Gates that go up are missing.
static func of(key: String) -> Dictionary:
	if not _known.has(key):
		_known[key] = read(EntranceDoors.parts(key), BuildingAssets.entrances(key))
	return _known[key]


static func read(parts: Array, entrances: Array[Dictionary]) -> Dictionary:
	var out := {}
	for part: Dictionary in parts:
		var leaf := str(part["name"])
		if leaf.contains(EntranceDoors.HANDLE) or (part["slide"] as Vector3).y > 0.0:
			continue
		var e := _nearest(part["center"], entrances)
		if e.is_empty():
			continue
		var way := _way(part, e, _handle(leaf, parts))
		out[leaf] = way
		for other: Dictionary in parts:
			if str(other["name"]).replace(EntranceDoors.HANDLE, "_") == leaf:
				out[other["name"]] = way
	return out


## Where a leaf that rests at [param base] stands while it is open by [param share] (0..1).
static func pose(
	base: Transform3D, house: Transform3D, way: Dictionary, share: float
) -> Transform3D:
	if way.has("aside"):
		var aside: Vector3 = way["aside"]
		var first := minf(share * 6.0, 1.0)
		var off: Vector3 = way["front"] * first + aside * share
		return Transform3D(base.basis, base.origin + house.basis * off)
	var pivot: Vector3 = house * (way["pivot"] as Vector3)
	var turn := Basis(Vector3.UP, float(way["angle"]) * share)
	return Transform3D(turn * base.basis, pivot + turn * (base.origin - pivot))


static func _way(part: Dictionary, e: Dictionary, handle: Variant) -> Dictionary:
	var out := Vector3(e["dir"].x, 0.0, e["dir"].y).normalized()
	var right := Vector3.UP.cross(out)
	var box: AABB = (part["xf"] as Transform3D) * (part["mesh"] as Mesh).get_aabb()
	var middle := box.get_center()
	var width := absf(box.size.dot(right.abs()))
	var beside := (middle - (e["pos"] as Vector3)).dot(right)
	if absf(beside) < 0.2 and handle != null:
		beside = (middle - (handle as Vector3)).dot(right)
	var side := -1.0 if beside < 0.0 else 1.0
	if width > WIDEST:
		var share := width * EntranceDoors.SLIDE_SHARE
		var deep := absf(box.size.dot(out.abs()))
		return {"aside": right * side * share, "front": out * (deep + FRONT)}
	var pivot := middle + right * side * width * 0.5
	# Turning about the upright axis by +90 degrees takes `right` to `-out`.
	return {"pivot": pivot, "angle": ANGLE * side}


static func _handle(leaf: String, parts: Array) -> Variant:
	for part: Dictionary in parts:
		var name := str(part["name"])
		if name != leaf and name.replace(EntranceDoors.HANDLE, "_") == leaf:
			var box: AABB = (part["xf"] as Transform3D) * (part["mesh"] as Mesh).get_aabb()
			return box.get_center()
	return null


static func _nearest(at: Vector3, entrances: Array[Dictionary]) -> Dictionary:
	var best := {}
	var least := REACH
	for e: Dictionary in entrances:
		var d := at.distance_to((e["pos"] as Vector3) + Vector3.UP)
		if d < least and (e["dir"] as Vector2).length() > 0.5:
			least = d
			best = e
	return best
