class_name StreetNetCheck
extends RefCounted
## Check of the hand-built network (street editor): only what matters for the
## city. 1. Every street hangs on the main network ("nicht_angebunden"), loose ends
## just next to a street are almost connected ("fast_angebunden").
## 2. Between two streets there is enough room for houses ("bauplatz").

## Spacing of the check points along an edge (m).
const STEP := 4.0
## From this parallelism (|cos| of the angle) two streets take away building room.
const PARALLEL_COS := 0.96
## Grid spacing of the segment index (m).
const CELL := 48.0


## All three rules on [graph].
static func run(report: StreetReport, graph: StreetGraph) -> void:
	_islands(report, graph)
	_near_loose(report, graph)
	var index := _segment_index(graph)
	for i: int in graph.edges.size():
		_lot_space(report, graph, i, index)


## Edges outside the largest connected component.
static func _islands(report: StreetReport, graph: StreetGraph) -> void:
	var comp := PackedInt32Array()
	comp.resize(graph.nodes.size())
	comp.fill(-1)
	var sizes: Array[int] = []
	for start: int in graph.nodes.size():
		if comp[start] >= 0:
			continue
		var count := 0
		var queue: Array[int] = [start]
		comp[start] = sizes.size()
		while not queue.is_empty():
			var n: int = queue.pop_back()
			count += 1
			for m: int in graph.neighbors(n):
				if comp[m] < 0:
					comp[m] = sizes.size()
					queue.append(m)
		sizes.append(count)
	if sizes.size() < 2:
		return
	var big := sizes.find(sizes.max())
	for e: StreetGraph.Edge in graph.edges:
		if comp[e.a] != big:
			var mid: Vector3 = (
				StreetMesher.point_at(e.points, StreetMesher.path_length(e.points) * 0.5)[0]
			)
			report.add(
				"nicht_angebunden", Vector2(mid.x, mid.z), "Straße hängt nicht am Straßennetz"
			)


## Loose ends (without turnaround) just next to another street.
static func _near_loose(report: StreetReport, graph: StreetGraph) -> void:
	for n: int in graph.nodes.size():
		if graph.degree_of(n) != 1 or graph.cul_nodes.has(n) or graph.anchored_ends.has(n):
			continue
		var p := Vector2(graph.nodes[n].x, graph.nodes[n].z)
		for e: StreetGraph.Edge in graph.edges:
			if e.a == n or e.b == n:
				continue
			var gap := StreetGraph.polyline_distance(p, e.points) - StreetGraph.band_half(e.cls)
			if gap < StreetRules.NEAR_LOOSE:
				var msg := (
					"Ende %.1f m neben einer Straße, aber nicht angeschlossen" % maxf(gap, 0.0)
				)
				report.add("fast_angebunden", p, msg)
				break


## Perpendicular to edge [i] on both sides: nearest other street. If the
## free strip between the sidewalk edges is smaller than MIN_LOT_DEPTH, there is
## no room for houses (negative = streets overlap).
static func _lot_space(report: StreetReport, graph: StreetGraph, i: int, index: Dictionary) -> void:
	var e := graph.edges[i]
	var length := StreetMesher.path_length(e.points)
	var own := StreetGraph.band_half(e.cls)
	var reach := (
		own + StreetRules.MIN_LOT_DEPTH + StreetGraph.band_half(StreetGraph.Class.BOULEVARD)
	)
	var s := STEP * 0.5
	while s < length:
		var at: Array = StreetMesher.point_at(e.points, s)
		var p := Vector2(at[0].x, at[0].z)
		var normal := Vector2(-at[1].y, at[1].x)
		for side: float in [1.0, -1.0]:
			var hit := _ray(graph, i, p, normal * side, reach, index)
			if hit.is_empty():
				continue
			var gap: float = hit["t"] - own - StreetGraph.band_half(graph.edges[hit["edge"]].cls)
			# Sharp angles at junctions are normal; only parallel streets
			# take away building room (overlapping always counts).
			var parallel := absf(at[1].dot(hit["dir"])) >= PARALLEL_COS
			if gap < 0.0 or (parallel and gap < StreetRules.MIN_LOT_DEPTH):
				report.add("bauplatz", p, _lot_msg(gap))
		s += STEP


static func _lot_msg(gap: float) -> String:
	if gap < 0.0:
		return "Straßen überlappen sich (%.1f m)" % -gap
	return "Nur %.1f m Platz für Häuser (mind. %.0f m)" % [gap, StreetRules.MIN_LOT_DEPTH]


## First hit of the ray [p] + [dir]·t (0 < t <= [reach]) with another
## edge: {"t", "edge", "dir"}. Hits on streets that meet [own] nearby
## don't count (that's the junction, not building room).
static func _ray(
	graph: StreetGraph, own: int, p: Vector2, dir: Vector2, reach: float, index: Dictionary
) -> Dictionary:
	var q := p + dir * reach
	var best := {}
	var best_t := INF
	for seg: Array in _candidates(index, p, q):
		var j: int = seg[0]
		if j == own:
			continue
		var hit: Variant = Geometry2D.segment_intersects_segment(p, q, seg[1], seg[2])
		if hit == null:
			continue
		var t := p.distance_to(hit)
		var seg_dir: Vector2 = (seg[2] - seg[1]).normalized()
		# At a sharp angle the wedge of a junction reaches farther: length until
		# the streets are reach apart again.
		var wedge := reach / maxf(absf(dir.dot(seg_dir)), 0.1)
		if t < best_t and not _meets_near(graph, own, j, hit, wedge):
			best_t = t
			best = {"t": t, "edge": j, "dir": seg_dir}
	return best


## Do [i] and [j] meet nearby (shared node or an end of one
## lies on the other)? Then the narrow area is a junction wedge.
static func _meets_near(graph: StreetGraph, i: int, j: int, at: Vector2, r: float) -> bool:
	var a := graph.edges[i]
	var b := graph.edges[j]
	var touch := StreetGraph.band_half(a.cls) + StreetGraph.band_half(b.cls)
	for pair: Array in [[b, a], [a, b]]:
		var from: StreetGraph.Edge = pair[0]
		var onto: StreetGraph.Edge = pair[1]
		for n: int in [from.a, from.b]:
			var q := Vector2(graph.nodes[n].x, graph.nodes[n].z)
			if q.distance_to(at) >= r:
				continue
			if n == onto.a or n == onto.b or StreetGraph.polyline_distance(q, onto.points) <= touch:
				return true
	return false


## Segments per grid cell: cell -> array of [edge, A, B].
static func _segment_index(graph: StreetGraph) -> Dictionary:
	var index := {}
	for i: int in graph.edges.size():
		var pts := graph.edges[i].points
		for k: int in pts.size() - 1:
			var a := Vector2(pts[k].x, pts[k].z)
			var b := Vector2(pts[k + 1].x, pts[k + 1].z)
			for key: Vector2i in _cells(a, b):
				if not index.has(key):
					index[key] = []
				(index[key] as Array).append([i, a, b])
	return index


static func _candidates(index: Dictionary, a: Vector2, b: Vector2) -> Array:
	var out: Array = []
	for key: Vector2i in _cells(a, b):
		out.append_array(index.get(key, []))
	return out


## Cells of the bounding rectangle of the segment [a]–[b].
static func _cells(a: Vector2, b: Vector2) -> Array[Vector2i]:
	var lo := Vector2i(floori(minf(a.x, b.x) / CELL), floori(minf(a.y, b.y) / CELL))
	var hi := Vector2i(floori(maxf(a.x, b.x) / CELL), floori(maxf(a.y, b.y) / CELL))
	var out: Array[Vector2i] = []
	for x: int in range(lo.x, hi.x + 1):
		for z: int in range(lo.y, hi.y + 1):
			out.append(Vector2i(x, z))
	return out
