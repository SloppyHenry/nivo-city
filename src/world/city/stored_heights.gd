class_name StoredHeights
extends RefCounted
## Which streets have stored heights ([SegmentProfile]); things beside them ask. The
## street graph has those heights, so the plan puts them at their final height already; on all
## other streets they are planned flat and the terrain lifts them ([HouseCells]). Decided by the
## road itself, never by the height: a stored street may lie at 0 or below.

## Edge length of the search cells in m.
const CELL := 32.0
## The street graph smooths corners: so far (m) its line may be from the road of the plan.
const REACH := 8.0
## Streets above each other: the one at this height counts (m).
const LEVEL := 0.75

## Cell -> Array of [Vector3 a, Vector3 b, bool stored].
var _grid := {}


static func of(plan: StreetPlanData) -> StoredHeights:
	var out := StoredHeights.new()
	if not TerrainFollow.has_fixed(plan):
		return out
	for r: StreetPlanData.Poly in plan.roads:
		if StreetGraph.GRAPH_CLASSES.has(r.cls):
			out._add(r)
	return out


## Has the street with [param p] on its center line stored heights?
func at(p: Vector3) -> bool:
	var best := REACH
	var stored := false
	for seg: Array in _grid.get(_cell(p.x, p.z), []):
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var ap := Vector2(p.x - a.x, p.z - a.z)
		var t := clampf(ap.dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
		var d := (ap - ab * t).length()
		if d < best and absf(lerpf(a.y, b.y, t) - p.y) < LEVEL:
			best = d
			stored = seg[2]
	return stored


func _add(r: StreetPlanData.Poly) -> void:
	for i: int in r.points.size() - 1:
		var a := r.points[i]
		var b := r.points[i + 1]
		var lo := _cell(minf(a.x, b.x) - REACH, minf(a.z, b.z) - REACH)
		var hi := _cell(maxf(a.x, b.x) + REACH, maxf(a.z, b.z) + REACH)
		for x: int in range(lo.x, hi.x + 1):
			for z: int in range(lo.y, hi.y + 1):
				var key := Vector2i(x, z)
				if not _grid.has(key):
					_grid[key] = []
				_grid[key].append([a, b, r.fixed])


static func _cell(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL), floori(z / CELL))
