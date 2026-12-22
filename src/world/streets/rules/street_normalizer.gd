class_name StreetNormalizer
extends RefCounted
## Applies the network rules to the graph (see `docs/tech/STREET_RULES.md`).
## The network is built by hand (street editor): nothing is connected
## over long distances, merged or cut away any more, only leftovers are cleaned up:
##   1. stubs (dead-end edges < [constant StreetRules.MIN_STUB]) are dropped,
##   1b. ends just next to another edge or just before its edge
##       snap onto it (T node, like snapping in Cities: Skylines) unless it is a bridge
##       above or a tunnel below,
##   1c. grid leftovers at the edge of a Broadway square (dead end < DEAD_END_MAX
##       at a junction with 4 arms) are dropped, + becomes T,
##   2. nodes with two edges of the same class dissolve into a polyline,
##      except at a kink (>= [constant StreetRules.KNICK_MIN_DEG]): that
##      stays a corner node as in Cities: Skylines,
##   3. turnarounds are marked,
##   4. curves: straight approaches at junctions, rounding of small kinks.


## Normalisiert [graph] in Place.
static func apply(graph: StreetGraph, plan: StreetPlanData) -> void:
	drop_stubs(graph, plan.cut_ends)
	snap_near_ends(graph, plan.cut_ends)
	StreetPlazaEnds.prune_stubs(graph)
	dissolve_bends(graph)
	graph.compact()
	mark_culs(graph, plan)
	shape_curves(graph)
	graph.compact()


## Loose ends (degree 1) near another edge (see [method _end_target])
## snap there; the other edge is split at the meeting point.
static func snap_near_ends(graph: StreetGraph, cut: Dictionary = {}) -> void:
	for n: int in graph.nodes.size():
		if graph.degree_of(n) != 1 or StreetCutEnds.has(cut, graph, n):
			continue
		var found := _end_target(graph, n)
		if found.is_empty():
			continue
		var own: int = found[0]
		var best: int = found[1]
		var at: Array = found[2]
		var m := _snap_target(graph, graph.edges[own], n, graph.edges[best], at)
		var own_edge := graph.edges[own]
		if m == -2 or m == own_edge.a or m == own_edge.b:
			continue
		if m == -1:
			m = graph.nodes.size()
			graph.nodes.append(Vector3(at[0].x, graph.edges[best].points[at[1]].y, at[0].y))
			_split(graph, best, m, at[1])
		var oe := graph.edges[own]
		if oe.a == n:
			oe.a = m
			oe.points[0] = graph.nodes[m]
		else:
			oe.b = m
			oe.points[oe.points.size() - 1] = graph.nodes[m]


## Target for loose end [n]: [own edge, target edge, [foot point, segment]].
## First another edge closer than NEAR_END_SNAP, otherwise the street the
## end runs straight toward (up to its sidewalk edge + NEAR_LOOSE). Empty = none.
static func _end_target(graph: StreetGraph, n: int) -> Array:
	var p := Vector2(graph.nodes[n].x, graph.nodes[n].z)
	var own := -1
	var best := -1
	var best_d := StreetRules.NEAR_END_SNAP
	for i: int in graph.edges.size():
		var e := graph.edges[i]
		if e.a == n or e.b == n:
			own = i
			continue
		var d := StreetGraph.polyline_distance(p, e.points)
		if d < best_d and _same_level(graph.nodes[n], e):
			best_d = d
			best = i
	if own < 0:
		return []
	if best >= 0:
		return [own, best, StreetGraph.closest_point_on_polyline(p, graph.edges[best].points)]
	if graph.anchored_ends.has(n):
		return []  # endet gewollt (Platzrand, Tor, Wendehammer)
	return _extension_hit(graph, n, own, p)


## false if [param edge] runs far above or below [param end] at its nearest point (bridge,
## tunnel): the end doesn't snap onto it.
static func _same_level(end: Vector3, edge: StreetGraph.Edge) -> bool:
	var at := StreetGraph.closest_point_on_polyline(Vector2(end.x, end.z), edge.points)
	var a := edge.points[at[1]]
	var b := edge.points[at[1] + 1]
	var run := Vector2(b.x - a.x, b.z - a.z).length()
	var t := Vector2(a.x, a.z).distance_to(at[0]) / maxf(run, 1e-6)
	return absf(lerpf(a.y, b.y, minf(t, 1.0)) - end.y) < StreetKind.MIN_GAP


## Extends end [n] straight up to the first other edge.
static func _extension_hit(graph: StreetGraph, n: int, own: int, p: Vector2) -> Array:
	var e := graph.edges[own]
	var near := e.points[1] if e.a == n else e.points[e.points.size() - 2]
	var dir := (p - Vector2(near.x, near.z)).normalized()
	var reach := StreetGraph.band_half(StreetGraph.Class.HIGHWAY) + StreetRules.NEAR_LOOSE
	var best: Array = []
	var best_t := INF
	for i: int in graph.edges.size():
		var t_edge := graph.edges[i]
		if i == own or not _same_level(graph.nodes[n], t_edge):
			continue
		var pts := t_edge.points
		for k: int in pts.size() - 1:
			var a := Vector2(pts[k].x, pts[k].z)
			var hit: Variant = Geometry2D.segment_intersects_segment(
				p, p + dir * reach, a, Vector2(pts[k + 1].x, pts[k + 1].z)
			)
			if hit == null:
				continue
			var t := p.distance_to(hit)
			var limit := StreetGraph.band_half(t_edge.cls) + StreetRules.NEAR_LOOSE
			if t < best_t and t <= limit:
				best_t = t
				best = [own, i, [hit, k]]
	return best


## Target node for snapping [own] (end [n]) onto [target]: existing
## end node if the foot point [at] is closer than MIN_STUB to an end,
## -1 for "new node", -2 if [own] runs onto [target] at a flat angle (< 30 degrees).
static func _snap_target(
	graph: StreetGraph, own: StreetGraph.Edge, n: int, target: StreetGraph.Edge, at: Array
) -> int:
	var foot: Vector2 = at[0]
	var len := StreetMesher.path_length(target.points)
	var arc := StreetMesher.path_length(target.points.slice(0, at[1] + 1))
	arc += Vector2(target.points[at[1]].x, target.points[at[1]].z).distance_to(foot)
	var pts := own.points
	var near := pts[1] if own.a == n else pts[pts.size() - 2]
	var d_own := (
		(Vector2(graph.nodes[n].x, graph.nodes[n].z) - Vector2(near.x, near.z)).normalized()
	)
	var tangent: Vector2 = StreetMesher.point_at(target.points, arc)[1]
	if absf(d_own.cross(tangent)) < 0.5:
		return -2
	if arc < StreetRules.MIN_STUB:
		return target.a
	if len - arc < StreetRules.MIN_STUB:
		return target.b
	return -1


## Splits edge [ei] at the new node [m] after segment [seg].
static func _split(graph: StreetGraph, ei: int, m: int, seg: int) -> void:
	var e := graph.edges[ei]
	var left := e.points.slice(0, seg + 1)
	left.append(graph.nodes[m])
	var right := e.points.slice(seg)
	right[0] = graph.nodes[m]
	var tail := StreetGraph.Edge.new()
	tail.a = m
	tail.b = e.b
	tail.cls = e.cls
	tail.points = right
	e.b = m
	e.points = left
	graph.edges.append(tail)


## Removes edges with an unconnected end that are shorter than
## [constant StreetRules.MIN_STUB] (repeated until none are left).
static func drop_stubs(graph: StreetGraph, cut: Dictionary = {}) -> void:
	var changed := true
	while changed:
		changed = false
		for i: int in graph.edges.size():
			var e := graph.edges[i]
			var short := StreetMesher.path_length(e.points) < StreetRules.MIN_STUB
			var loose_a := graph.degree_of(e.a) == 1 and not StreetCutEnds.has(cut, graph, e.a)
			var loose_b := graph.degree_of(e.b) == 1 and not StreetCutEnds.has(cut, graph, e.b)
			if short and (loose_a or loose_b):
				graph.edges.remove_at(i)
				changed = true
				break


## Dissolves nodes with exactly two edges of the same class into a polyline;
## kinks from [constant StreetRules.KNICK_MIN_DEG] stay nodes (corner).
static func dissolve_bends(graph: StreetGraph) -> void:
	var changed := true
	while changed:
		changed = false
		for n: int in graph.nodes.size():
			var inc: Array[int] = []
			for i: int in graph.edges.size():
				if graph.edges[i].a == n or graph.edges[i].b == n:
					inc.append(i)
			if inc.size() == 2 and _merge_at(graph, n, inc[0], inc[1]):
				changed = true
				break


static func _merge_at(graph: StreetGraph, n: int, i: int, j: int) -> bool:
	var e1 := graph.edges[i]
	var e2 := graph.edges[j]
	if e1.cls != e2.cls or e1.a == e1.b or e2.a == e2.b:
		return false
	var p1: Array[Vector3] = e1.points.duplicate()
	var other1 := e1.a
	if e1.a == n:
		p1.reverse()
		other1 = e1.b
	var p2: Array[Vector3] = e2.points.duplicate()
	var other2 := e2.b
	if e2.b == n:
		p2.reverse()
		other2 = e2.a
	if other1 == other2 or is_knick(p1[p1.size() - 2], p1[p1.size() - 1], p2[1]):
		return false
	p1.append_array(p2.slice(1))
	var merged := StreetGraph.Edge.new()
	merged.a = other1
	merged.b = other2
	merged.cls = e1.cls
	merged.points = p1
	graph.edges.remove_at(maxi(i, j))
	graph.edges.remove_at(mini(i, j))
	graph.edges.append(merged)
	return true


## true if the path [a] -> [b] -> [c] bends at [b] by at least
## [constant StreetRules.KNICK_MIN_DEG].
static func is_knick(a: Vector3, b: Vector3, c: Vector3) -> bool:
	var d0 := Vector2(b.x - a.x, b.z - a.z)
	var d1 := Vector2(c.x - b.x, c.z - b.z)
	if d0.length_squared() < 1e-9 or d1.length_squared() < 1e-9:
		return false
	return absf(d0.angle_to(d1)) >= deg_to_rad(StreetRules.KNICK_MIN_DEG)


## Marks degree-1 nodes within 3 m of a plan turnaround.
static func mark_culs(graph: StreetGraph, plan: StreetPlanData) -> void:
	graph.cul_nodes = {}
	for c: StreetPlanData.Point in plan.cul_de_sacs:
		var p := Vector2(c.point.x, c.point.z)
		var best := -1
		var best_d := 3.0
		for n: int in graph.nodes.size():
			var d := Vector2(graph.nodes[n].x, graph.nodes[n].z).distance_to(p)
			if (
				d < best_d
				and graph.degree_of(n) == 1
				and not StreetCutEnds.has(plan.cut_ends, graph, n)
			):
				best_d = d
				best = n
		if best >= 0:
			graph.cul_nodes[best] = true


## Curve rules: straight approaches (length = sidewalk cutback + [constant
## StreetRules.LEAD_BLEND]) and rounding of the kinks per edge. Absorbed
## (short) edges stay unchanged.
static func shape_curves(graph: StreetGraph) -> void:
	var jd := StreetJunction.junction_data(graph)
	var gone := StreetJunction.absorbed(graph)
	for i: int in graph.edges.size():
		var e := graph.edges[i]
		var lead_a := _lead(jd, gone, e.a, i)
		var lead_b := _lead(jd, gone, e.b, i)
		var pts := StreetCurves.straighten(e.points, lead_a, lead_b)
		var keep_a := lead_a - StreetRules.LEAD_BLEND if lead_a > 0.0 else 0.0
		var keep_b := lead_b - StreetRules.LEAD_BLEND if lead_b > 0.0 else 0.0
		e.points = StreetCurves.round_corners(pts, e.cls, keep_a, keep_b)
	graph.junction_cache = {}


static func _lead(jd: Dictionary, gone: Dictionary, n: int, i: int) -> float:
	if gone.has(i) or not jd.has(n):
		return 0.0
	return float(jd[n]["pull_sw"].get(i, 0.0)) + StreetRules.LEAD_BLEND
