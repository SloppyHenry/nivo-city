class_name GraphHeights
extends RefCounted
## Adapt the heights of a finished [StreetGraph] to a new street plan without rebuilding
## the graph (terrain change: the shape in xz stays). Where the plan bends up or down between
## two points of the graph, the graph gets a point too: otherwise it would lie beside the street
## until the map is saved with its profiles. The rebuild takes ≈ 4 s, the update a fraction.

## Edge length of the search cells in m.
const CELL := 32.0
## Largest distance to a plan line within which its height is taken, in m.
const MAX_DIST := 2.0
## Distances this close count as equal: of streets above each other the one nearer in
## height wins.
const SAME := 0.05

var _grid := {}
## Cell -> points of the plan lines between their ends.
var _bends := {}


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
	out.stops = plan.stops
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
		ne.points = h._with_bends(ne.points)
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
		for i: int in range(1, r.points.size() - 1):
			var p := r.points[i]
			var at := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
			_bends.get_or_add(at, []).append(Vector2(p.x, p.z))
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


## [param points] with a point wherever the plan has one on the way.
func _with_bends(points: Array[Vector3]) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i: int in points.size() - 1:
		out.append(points[i])
		for t: float in _bends_between(points[i], points[i + 1]):
			var p := points[i].lerp(points[i + 1], t)
			p.y = _height(p)
			out.append(p)
	if not points.is_empty():
		out.append(points[-1])
	return out


## Shares of the way from [param a] to [param b] where the plan has points, in order.
func _bends_between(a: Vector3, b: Vector3) -> Array[float]:
	var from := Vector2(a.x, a.z)
	var way := Vector2(b.x, b.z) - from
	var length := way.length()
	var found: Array[float] = []
	if length <= 2.0 * SAME:
		return found
	var box := Rect2(from, Vector2.ZERO).expand(from + way).grow(SAME)
	for cx: int in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
		for cz: int in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
			for p: Vector2 in _bends.get(Vector2i(cx, cz), []):
				var along := (p - from).dot(way) / length
				var beside := absf((p - from).cross(way)) / length
				if beside < SAME and along > SAME and along < length - SAME:
					found.append(along / length)
	found.sort()
	var out: Array[float] = []
	for t: float in found:
		if out.is_empty() or (t - out[-1]) * length > SAME:
			out.append(t)
	return out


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
