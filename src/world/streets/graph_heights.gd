class_name GraphHeights
extends RefCounted
## Adapt the heights of a finished [StreetGraph] to a new street plan without rebuilding
## the graph (terrain change: only y changes, the shape in xz stays). The rebuild takes
## ≈ 4 s, the update a fraction of that.

## Edge length of the search cells in m.
const CELL := 32.0
## Largest distance to a plan line within which its height is taken, in m.
const MAX_DIST := 2.0
## Distances this close count as equal: of streets above each other the one nearer in
## height wins.
const SAME := 0.05

var _grid := {}


## Copy of [param graph] with the heights from [param plan]; null if [param graph] is null.
static func patched(graph: StreetGraph, plan: StreetPlanData) -> StreetGraph:
	if graph == null:
		return null
	var h := GraphHeights.new()
	h._index(plan)
	var out := StreetGraph.new()
	out.node_classes = graph.node_classes.duplicate()
	out.cul_nodes = graph.cul_nodes.duplicate()
	out.anchored_ends = graph.anchored_ends.duplicate()
	var sum: Array[float] = []
	var cnt: Array[int] = []
	for i: int in graph.nodes.size():
		sum.append(0.0)
		cnt.append(0)
	for e: StreetGraph.Edge in graph.edges:
		var ne := StreetGraph.Edge.new()
		ne.a = e.a
		ne.b = e.b
		ne.cls = e.cls
		ne.points = e.points.duplicate()
		for i: int in ne.points.size():
			ne.points[i].y = h._height(ne.points[i])
		sum[e.a] += ne.points[0].y
		cnt[e.a] += 1
		sum[e.b] += ne.points[ne.points.size() - 1].y
		cnt[e.b] += 1
		out.edges.append(ne)
	for i: int in graph.nodes.size():
		var n := graph.nodes[i]
		out.nodes.append(Vector3(n.x, sum[i] / cnt[i] if cnt[i] > 0 else n.y, n.z))
	for e: StreetGraph.Edge in out.edges:
		e.points[0] = out.nodes[e.a]
		e.points[e.points.size() - 1] = out.nodes[e.b]
	return out


## Search index over the street lines of [param plan] (for [method height_near]).
static func index_of(plan: StreetPlanData) -> GraphHeights:
	var h := GraphHeights.new()
	h._index(plan)
	return h


## Height of the nearest indexed street line within [constant MAX_DIST] of (x, z);
## [param fallback] without one.
func height_near(p: Vector2, fallback: float) -> float:
	return _height(Vector3(p.x, fallback, p.y))


func _index(plan: StreetPlanData) -> void:
	for r: StreetPlanData.Poly in plan.roads:
		if not StreetGraph.GRAPH_CLASSES.has(r.cls):
			continue
		for i: int in r.points.size() - 1:
			var a := r.points[i]
			var b := r.points[i + 1]
			var lo := Vector2i(floori(minf(a.x, b.x) / CELL), floori(minf(a.z, b.z) / CELL))
			var hi := Vector2i(floori(maxf(a.x, b.x) / CELL), floori(maxf(a.z, b.z) / CELL))
			for cx: int in range(lo.x, hi.x + 1):
				for cz: int in range(lo.y, hi.y + 1):
					var key := Vector2i(cx, cz)
					if not _grid.has(key):
						_grid[key] = []
					_grid[key].append([a, b])


func _height(p: Vector3) -> float:
	var best := MAX_DIST
	var y := p.y
	var found := false
	for seg: Array in _grid.get(Vector2i(floori(p.x / CELL), floori(p.z / CELL)), []):
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var ap := Vector2(p.x - a.x, p.z - a.z)
		var t := clampf(ap.dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
		var d := (ap - ab * t).length()
		var h := lerpf(a.y, b.y, t)
		var level := found and absf(d - best) < SAME
		if (absf(h - p.y) < absf(y - p.y)) if level else (d < best):
			found = true
			best = d
			y = h
	return y
