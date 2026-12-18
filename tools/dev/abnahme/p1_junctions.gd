class_name P1Junctions
extends RefCounted
## Helpers of the street height window run (`p1_strassenhoehen.gd`).


## Largest height difference between a junction node (three or more arms) and its arms
## [param d] m away from it, in m.
static func worst_step(graph: StreetGraph, d: float) -> float:
	var deg: Array[int] = []
	deg.resize(graph.nodes.size())
	for e: StreetGraph.Edge in graph.edges:
		deg[e.a] += 1
		deg[e.b] += 1
	var worst := 0.0
	for e: StreetGraph.Edge in graph.edges:
		if deg[e.a] >= 3:
			worst = maxf(worst, absf(_y_at(e.points, d) - graph.nodes[e.a].y))
		if deg[e.b] >= 3:
			var rev := e.points.duplicate()
			rev.reverse()
			worst = maxf(worst, absf(_y_at(rev, d) - graph.nodes[e.b].y))
	return worst


static func _y_at(pts: Array, s: float) -> float:
	var acc := 0.0
	for i: int in pts.size() - 1:
		var p: Vector3 = pts[i]
		var q: Vector3 = pts[i + 1]
		var l := Vector2(q.x - p.x, q.z - p.z).length()
		if acc + l >= s and l > 1e-6:
			return lerpf(p.y, q.y, (s - acc) / l)
		acc += l
	return (pts[pts.size() - 1] as Vector3).y


## Street with the largest grade relative to its limit (null for none).
static func steepest(plan: StreetPlanData) -> StreetPlanData.Poly:
	var best: StreetPlanData.Poly = null
	var share := 0.0
	for r: StreetPlanData.Poly in plan.roads:
		var lim := TerrainFollow.limit_of(plan, r.cls)
		var g := StreetGrades.max_grade(r.points) / maxf(lim, 1e-6)
		if g > share:
			share = g
			best = r
	return best


## Point inside [param bounds] with no street within 90 m and nearly level terrain over
## 120 m in +x (for building a test street).
static func free_spot(plan: StreetPlanData, f: HeightField, bounds: Rect2) -> Vector2:
	var best := bounds.get_center()
	var best_dz := INF
	for iz: int in range(2, 30):
		for ix: int in range(2, 30):
			var p := bounds.position + bounds.size * Vector2(ix, iz) / 32.0
			if _near_road(plan, p, 90.0) or _near_road(plan, p + Vector2(120, 0), 90.0):
				continue
			var dz := absf(f.height_at(p.x, p.y) - f.height_at(p.x + 120.0, p.y))
			if dz < best_dz:
				best_dz = dz
				best = p
	return best


static func _near_road(plan: StreetPlanData, p: Vector2, r: float) -> bool:
	for road: StreetPlanData.Poly in plan.roads:
		for q: Vector3 in road.points:
			if p.distance_to(Vector2(q.x, q.z)) < r:
				return true
	return false
