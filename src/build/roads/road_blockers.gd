class_name RoadBlockers
extends RefCounted
## What stands in the way of a new street: houses (footprint intersects the area), small stuff
## and plants (center inside the area), props and plants of the map. Plus removing them
## from the map data ([MapData]). [BuildingHider] hides them in the scene.

## Extra clearance of the area around the street in m.
const MARGIN := 1.0
## Room kept free at a tunnel mouth (portal and retaining walls), in m.
const MOUTH := 12.0


## Areas (xz polygons) of the lines [lines] ({"line", "cls"}) including sidewalk and edge.
## Over a tunnel ([StreetKind]) houses and trees may stay, except near the mouths.
static func zones(lines: Array) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for d: Dictionary in lines:
		var half := StreetGraph.band_half(RoadRules.class_index(d["cls"])) + MARGIN
		for line: PackedVector2Array in _open_parts(d):
			for poly: PackedVector2Array in Geometry2D.offset_polyline(
				line, half, Geometry2D.JOIN_MITER, Geometry2D.END_BUTT
			):
				out.append(poly)
	return out


## Parts of line [param d] that need room: all but the tunnel inside (beyond
## [constant MOUTH] m from a mouth).
static func _open_parts(d: Dictionary) -> Array[PackedVector2Array]:
	var kinds: PackedFloat32Array = d.get("kinds", PackedFloat32Array())
	var line: PackedVector2Array = d["line"]
	var runs := StreetKind.runs(kinds, StreetKind.TUNNEL)
	if runs.is_empty() or not d.has("abs"):
		return [line]
	var pts: Array[Vector3] = d["abs"]
	var total := StreetKindCut.length(pts)
	var out: Array[PackedVector2Array] = []
	var from := 0.0
	for r: Array in runs:
		var a := float(r[0]) + MOUTH
		var b := float(r[1]) - MOUTH
		if b <= a:
			continue
		out.append(_xz(StreetKindCut.between(pts, from, a)))
		from = b
	out.append(_xz(StreetKindCut.between(pts, from, total)))
	return out.filter(func(l: PackedVector2Array) -> bool: return l.size() >= 2)


static func _xz(pts: Array[Vector3]) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector3 in pts:
		out.append(Vector2(p.x, p.z))
	return out


## Treffer in [zones]: {"houses": Array[GlbPlacement], "kit": Array[GlbPlacement],
## "props": Array[int], "green": Array[int]} (Indizes in `map.props` / `map.greenery_objects`).
static func find(
	map: MapData,
	houses: Array[GlbPlacement],
	kit: Array[GlbPlacement],
	skip: Dictionary,
	area: Array[PackedVector2Array]
) -> Dictionary:
	var out := {"houses": [], "kit": [], "props": [], "green": []}
	if area.is_empty():
		return out
	var boxes := _boxes(area)
	for p: GlbPlacement in houses:
		if not skip.has(p) and _hits(p, area, boxes):
			out["houses"].append(p)
	for p: GlbPlacement in kit:
		if (
			not skip.has(p)
			and _point_in(Vector2(p.transform.origin.x, p.transform.origin.z), area, boxes)
		):
			out["kit"].append(p)
	for i: int in map.props.size():
		var d: Dictionary = map.props[i]
		if _point_in(Vector2(float(d["x"]), float(d["z"])), area, boxes):
			out["props"].append(i)
	for i: int in map.greenery_objects.size():
		var d: Dictionary = map.greenery_objects[i]
		if _point_in(Vector2(float(d["x"]), float(d["z"])), area, boxes):
			out["green"].append(i)
	return out


static func count(found: Dictionary) -> int:
	return (
		(found["houses"] as Array).size()
		+ (found["kit"] as Array).size()
		+ (found["props"] as Array).size()
		+ (found["green"] as Array).size()
	)


static func _boxes(area: Array[PackedVector2Array]) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for poly: PackedVector2Array in area:
		var r := Rect2(poly[0], Vector2.ZERO)
		for v: Vector2 in poly:
			r = r.expand(v)
		out.append(r)
	return out


static func _hits(p: GlbPlacement, area: Array[PackedVector2Array], boxes: Array[Rect2]) -> bool:
	if p.footprint.is_empty():
		return _point_in(Vector2(p.transform.origin.x, p.transform.origin.z), area, boxes)
	var fb := Rect2(p.footprint[0], Vector2.ZERO)
	for v: Vector2 in p.footprint:
		fb = fb.expand(v)
	for i: int in area.size():
		if boxes[i].intersects(fb, true):
			for part: PackedVector2Array in Geometry2D.intersect_polygons(p.footprint, area[i]):
				if absf(GlbPlacement._area(part)) > 0.25:
					return true
	return false


static func _point_in(pt: Vector2, area: Array[PackedVector2Array], boxes: Array[Rect2]) -> bool:
	for i: int in area.size():
		if boxes[i].has_point(pt) and Geometry2D.is_point_in_polygon(pt, area[i]):
			return true
	return false


## Removes the found things from the map data: generator houses go into
## `buildings_removed`, placed houses drop out of `buildings_placed`, props and plants are
## removed, signs on a wall go with their house.
static func remove_from_map(map: MapData, found: Dictionary) -> void:
	for p: GlbPlacement in found["houses"]:
		for i: int in WallMount.on_house(map.greenery_objects, p.footprint):
			if not found["green"].has(i):
				found["green"].append(i)
		var o := Vector2(p.transform.origin.x, p.transform.origin.z)
		var own := _placed_index(map, o)
		if own >= 0:
			map.buildings_placed.remove_at(own)
		else:
			var c := BuildingOverrides.centroid_of(p.footprint) if not p.footprint.is_empty() else o
			map.buildings_removed.append({"x": snappedf(c.x, 0.01), "z": snappedf(c.y, 0.01)})
	for list_key: String in ["props", "green"]:
		var idx: Array = found[list_key]
		idx.sort()
		idx.reverse()
		for i: int in idx:
			if list_key == "props":
				map.props.remove_at(i)
			else:
				map.greenery_objects.remove_at(i)


static func _placed_index(map: MapData, o: Vector2) -> int:
	for i: int in map.buildings_placed.size():
		var d: Dictionary = map.buildings_placed[i]
		if Vector2(float(d["x"]), float(d["z"])).distance_to(o) <= 1.5:
			return i
	return -1
