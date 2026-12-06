class_name StreetPolygons
extends RefCounted
## Polygon tool for the junction areas: union and difference on
## lists of polygons, resolving holes (the result is always hole-free),
## triangulation with an area check. Godot convention: holes run
## clockwise ([method Geometry2D.is_polygon_clockwise]).


## Area of the polygon (always >= 0).
static func area(poly: PackedVector2Array) -> float:
	if poly.is_empty():
		return 0.0
	# Relative to the first point: absolute coordinates (~1 km) cost several percent
	# of area in 32-bit float with narrow curbs.
	var o := poly[0]
	var sum := 0.0
	for i: int in poly.size():
		sum += (poly[i] - o).cross(poly[(i + 1) % poly.size()] - o)
	return absf(sum) * 0.5


## Union of all polygons from [polys] (hole-free result).
## Leftovers from subtraction below this area (m²) are numeric leftovers, not an area.
const CLIP_REST := 0.2


static func union(polys: Array) -> Array:
	var items: Array = []
	for item: Variant in polys:
		var poly: PackedVector2Array = item
		if poly.size() < 3:
			continue
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		var cur := {"poly": poly, "holes": []}
		var changed := true
		while changed:
			changed = false
			for k: int in items.size():
				var merged := _merge(cur, items[k])
				if not merged.is_empty():
					cur = merged
					items.remove_at(k)
					changed = true
					break
		items.append(cur)
	var outers: Array = []
	var holes: Array = []
	for it: Dictionary in items:
		outers.append(it["poly"])
		holes.append_array(it["holes"])
	return _flatten(outers, holes)


## Merges two entries {"poly", "holes"}; empty if they stay separate.
static func _merge(a: Dictionary, b: Dictionary) -> Dictionary:
	var m: Array[PackedVector2Array] = Geometry2D.merge_polygons(a["poly"], b["poly"])
	var outs := _outers(m)
	if outs.size() != 1:
		return {}
	var holes: Array = _holes(m)
	for pair: Array in [[a, b], [b, a]]:
		for h: PackedVector2Array in pair[0]["holes"]:
			if not _covers(pair[1], _centroid(h)):
				holes.append(h)
	return {"poly": outs[0], "holes": holes}


static func _covers(entry: Dictionary, p: Vector2) -> bool:
	if not Geometry2D.is_point_in_polygon(p, entry["poly"]):
		return false
	for h: PackedVector2Array in entry["holes"]:
		if Geometry2D.is_point_in_polygon(p, h):
			return false
	return true


static func _centroid(poly: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for v: Vector2 in poly:
		c += v / poly.size()
	return c


## [a] minus [b] (both lists of polygons), hole-free.
static func subtract(a: Array, b: Array) -> Array:
	var parts: Array = a.duplicate()
	for cutter: Variant in b:
		var next: Array = []
		for part: Variant in parts:
			next.append_array(Geometry2D.clip_polygons(part, cutter))
		parts = next
	return drop_rests(solid(parts))


## Polygons without numeric leftovers (area < [constant CLIP_REST]).
static func drop_rests(polys: Array) -> Array:
	var out: Array = []
	for part: PackedVector2Array in polys:
		if area(part) >= CLIP_REST:
			out.append(part)
	return out


## Resolves holes: every polygon with a hole is split by a cut into
## hole-free parts. Only counterclockwise polygons stay.
static func solid(polys: Array) -> Array:
	var outers := _outers(polys)
	var holes := _holes(polys)
	return _flatten(outers, holes) if not holes.is_empty() else outers


static func _outers(polys: Array) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for p: Variant in polys:
		var poly: PackedVector2Array = p
		if poly.size() >= 3 and not Geometry2D.is_polygon_clockwise(poly) and area(poly) > 1e-4:
			out.append(poly)
	return out


static func _holes(polys: Array) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for p: Variant in polys:
		var poly: PackedVector2Array = p
		if poly.size() >= 3 and Geometry2D.is_polygon_clockwise(poly):
			out.append(poly)
	return out


## Splits every outline into hole-free parts by cutting out all holes
## that touch it.
static func _flatten(outers: Array, holes: Array) -> Array:
	var result: Array = []
	for o: Variant in outers:
		result.append_array(_cut_free(o, holes, 0))
	return result


## Cuts the holes out of [piece]: split at the vertical line through the
## hole center, then subtract the hole and continue with the remaining holes.
static func _cut_free(piece: PackedVector2Array, holes: Array, depth: int) -> Array:
	var hole := PackedVector2Array()
	var rest: Array = []
	for h: Variant in holes:
		if hole.is_empty() and _overlaps(piece, h):
			hole = h
		elif _overlaps(piece, h):
			rest.append(h)
	if hole.is_empty() or depth > 24:
		return [piece]
	var lo := piece[0]
	var hi := piece[0]
	for v: Vector2 in piece:
		lo = lo.min(v)
		hi = hi.max(v)
	var mid_x := _centroid(hole).x
	var ccw_hole := hole.duplicate()
	ccw_hole.reverse()
	var out: Array = []
	for box: PackedVector2Array in [
		_box(lo - Vector2.ONE, Vector2(mid_x, hi.y + 1.0)),
		_box(Vector2(mid_x, lo.y - 1.0), hi + Vector2.ONE)
	]:
		for half: PackedVector2Array in Geometry2D.intersect_polygons(piece, box):
			if Geometry2D.is_polygon_clockwise(half):
				continue
			for cut: PackedVector2Array in Geometry2D.clip_polygons(half, ccw_hole):
				if not Geometry2D.is_polygon_clockwise(cut) and area(cut) > 1e-4:
					out.append_array(_cut_free(cut, rest, depth + 1))
	return out


static func _overlaps(piece: PackedVector2Array, hole: PackedVector2Array) -> bool:
	for v: Vector2 in hole:
		if Geometry2D.is_point_in_polygon(v, piece):
			return true
	for v: Vector2 in piece:
		if Geometry2D.is_point_in_polygon(v, hole):
			return true
	return false


static func _box(a: Vector2, b: Vector2) -> PackedVector2Array:
	return PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])


## Entfernt aufeinanderfolgende (fast) gleiche Punkte samt Schlusspunkt.
static func clean(poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in poly:
		if out.is_empty() or out[out.size() - 1].distance_to(p) > 1e-3:
			out.append(p)
	while out.size() > 1 and out[0].distance_to(out[out.size() - 1]) <= 1e-3:
		out.remove_at(out.size() - 1)
	return out


## Triangles of the polygon as a list of PackedVector2Array(3). Empty if the
## triangulation fails or the triangle area doesn't match the area.
static func triangles(raw: PackedVector2Array) -> Array:
	var out: Array = []
	var poly := clean(raw)
	if poly.size() < 3:
		return out
	var idx := Geometry2D.triangulate_polygon(poly)
	var sum := 0.0
	for t: int in range(0, idx.size(), 3):
		var a := poly[idx[t]]
		var b := poly[idx[t + 1]]
		var c := poly[idx[t + 2]]
		var ar := absf((b - a).cross(c - a)) * 0.5
		if ar < 2e-4:
			continue
		sum += ar
		out.append(PackedVector2Array([a, b, c]))
	if absf(sum - area(poly)) > 0.02 * area(poly) + 0.01:
		return []
	return out


## Removes narrow leftovers (shards): opening (first shrink by [constant
## StreetRules.MIN_PIECE_WIDTH]/2, then grow again) and parts below
## [constant StreetRules.MIN_PIECE_AREA]. Holes (clockwise) are kept.
static func open_parts(parts: Array) -> Array:
	var r := StreetRules.MIN_PIECE_WIDTH * 0.5
	var out: Array = []
	for part: PackedVector2Array in parts:
		if Geometry2D.is_polygon_clockwise(part):
			continue
		for shrunk: PackedVector2Array in Geometry2D.offset_polygon(
			part, -r, Geometry2D.JOIN_MITER
		):
			if Geometry2D.is_polygon_clockwise(shrunk):
				continue
			for grown: PackedVector2Array in Geometry2D.offset_polygon(
				shrunk, r, Geometry2D.JOIN_MITER
			):
				if Geometry2D.is_polygon_clockwise(grown):
					continue
				for piece: PackedVector2Array in Geometry2D.intersect_polygons(grown, part):
					if (
						not Geometry2D.is_polygon_clockwise(piece)
						and area(piece) >= StreetRules.MIN_PIECE_AREA
					):
						out.append(piece)
	return out
