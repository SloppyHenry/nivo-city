class_name RoadSubRing
extends RefCounted
## Closure of a partial plan: adds the roads touching the chosen ones, ring by ring.
## The graph splits a polyline where another one crosses or touches it, and a loose end
## snaps onto or is extended up to a nearby street ([StreetNormalizer]); an arm keeps its
## length from the whole plan only if every road meeting it that way is in the partial
## plan too (and, for the far end of the neighbors' arms, their neighbors).

## Distance (m) below which two roads count as touching (crossing 0.5 m, node merge 1 m).
const TOUCH := 1.5
## Grid cell edge in m.
const CELL := 16.0


## Reach (m) of a loose road end toward another street (snap or straight extension).
static func end_reach() -> float:
	return (
		maxf(
			StreetRules.NEAR_END_SNAP,
			StreetGraph.band_half(StreetGraph.Class.HIGHWAY) + StreetRules.NEAR_LOOSE
		)
		+ TOUCH
	)


## Marks in [chosen] (same index as [polys]) the roads touching chosen ones, [rings] times.
static func grow(polys: Array[StreetPlanData.Poly], chosen: Array[bool], rings: int) -> void:
	var reach := end_reach()
	for k: int in rings:
		var segs := _grid(polys, chosen, false, reach)
		var ends := _grid(polys, chosen, true, reach)
		var add: Array[int] = []
		for i: int in polys.size():
			if not chosen[i] and _touches(polys[i], segs, ends, reach):
				add.append(i)
		if add.is_empty():
			return
		for i: int in add:
			chosen[i] = true


## Cell -> Array of [a, b] (xz segments, or both ends as points when [only_ends]).
static func _grid(
	polys: Array[StreetPlanData.Poly], chosen: Array[bool], only_ends: bool, reach: float
) -> Dictionary:
	var grid := {}
	for i: int in polys.size():
		if not chosen[i]:
			continue
		for seg: Array in _pieces(polys[i], only_ends):
			for c: Vector2i in _cells(seg[0], seg[1], reach if only_ends else TOUCH):
				if not grid.has(c):
					grid[c] = []
				(grid[c] as Array).append(seg)
	return grid


## Segments of [p] as [a, b], or its two ends as zero-length pieces.
static func _pieces(p: StreetPlanData.Poly, only_ends: bool) -> Array:
	var pts := p.points
	var out: Array = []
	if only_ends:
		for v: Vector3 in [pts[0], pts[pts.size() - 1]]:
			out.append([Vector2(v.x, v.z), Vector2(v.x, v.z)])
		return out
	for s: int in pts.size() - 1:
		out.append([Vector2(pts[s].x, pts[s].z), Vector2(pts[s + 1].x, pts[s + 1].z)])
	return out


## Touching: segments within [constant TOUCH], or an end of one road within [reach] of
## the other road.
static func _touches(
	p: StreetPlanData.Poly, segs: Dictionary, ends: Dictionary, reach: float
) -> bool:
	for seg: Array in _pieces(p, false):
		if _near(seg, segs, TOUCH) or _near(seg, ends, reach):
			return true
	for end: Array in _pieces(p, true):
		if _near(end, segs, reach):
			return true
	return false


static func _near(seg: Array, grid: Dictionary, d: float) -> bool:
	var a: Vector2 = seg[0]
	var b: Vector2 = seg[1]
	for c: Vector2i in _cells(a, b, d):
		for other: Array in grid.get(c, []):
			var q := Geometry2D.get_closest_points_between_segments(a, b, other[0], other[1])
			if q[0].distance_to(q[1]) <= d:
				return true
	return false


## Cells met by the segment's bounding box grown by [margin].
static func _cells(a: Vector2, b: Vector2, margin: float) -> Array[Vector2i]:
	var lo := (a.min(b) - Vector2.ONE * margin) / CELL
	var hi := (a.max(b) + Vector2.ONE * margin) / CELL
	var out: Array[Vector2i] = []
	for cx: int in range(floori(lo.x), floori(hi.x) + 1):
		for cz: int in range(floori(lo.y), floori(hi.y) + 1):
			out.append(Vector2i(cx, cz))
	return out
