class_name RoadSubRing
extends RefCounted
## Closure of a partial plan: adds the roads touching the chosen ones, ring by ring.
## The graph splits a polyline where another one crosses or touches it, so an arm keeps
## its length from the whole plan only if every road meeting it is in the partial plan
## too (and, for the far end of the neighbors' arms, their neighbors).

## Distance (m) below which two roads count as touching (crossing 0.5 m, node merge 1 m).
const TOUCH := 1.5
## Grid cell edge in m.
const CELL := 16.0


## Marks in [chosen] (same index as [polys]) the roads touching chosen ones, [rings] times.
static func grow(polys: Array[StreetPlanData.Poly], chosen: Array[bool], rings: int) -> void:
	for k: int in rings:
		var grid := _grid(polys, chosen)
		var add: Array[int] = []
		for i: int in polys.size():
			if not chosen[i] and _touches(polys[i], grid):
				add.append(i)
		if add.is_empty():
			return
		for i: int in add:
			chosen[i] = true


## Cell -> Array of [a, b] (xz segment) of the chosen roads.
static func _grid(polys: Array[StreetPlanData.Poly], chosen: Array[bool]) -> Dictionary:
	var grid := {}
	for i: int in polys.size():
		if not chosen[i]:
			continue
		var pts := polys[i].points
		for s: int in pts.size() - 1:
			var a := Vector2(pts[s].x, pts[s].z)
			var b := Vector2(pts[s + 1].x, pts[s + 1].z)
			for c: Vector2i in _cells(a, b):
				if not grid.has(c):
					grid[c] = []
				(grid[c] as Array).append([a, b])
	return grid


static func _touches(p: StreetPlanData.Poly, grid: Dictionary) -> bool:
	var pts := p.points
	for s: int in pts.size() - 1:
		var a := Vector2(pts[s].x, pts[s].z)
		var b := Vector2(pts[s + 1].x, pts[s + 1].z)
		for c: Vector2i in _cells(a, b):
			for seg: Array in grid.get(c, []):
				var q := Geometry2D.get_closest_points_between_segments(a, b, seg[0], seg[1])
				if q[0].distance_to(q[1]) <= TOUCH:
					return true
	return false


## Cells met by the segment's bounding box grown by [constant TOUCH].
static func _cells(a: Vector2, b: Vector2) -> Array[Vector2i]:
	var lo := (a.min(b) - Vector2.ONE * TOUCH) / CELL
	var hi := (a.max(b) + Vector2.ONE * TOUCH) / CELL
	var out: Array[Vector2i] = []
	for cx: int in range(floori(lo.x), floori(hi.x) + 1):
		for cz: int in range(floori(lo.y), floori(hi.y) + 1):
			out.append(Vector2i(cx, cz))
	return out
