class_name GraphSnap
extends RefCounted
## Snap schwebender Grad-1-Enden eines [StreetGraph] (S1.3): Enden, die weder
## Gate/Wendehammer noch Rand noch Platz sind, hängen per neuer Snap-Kante an
## der nächsten fremden Kante (< 30 m).

## Maximaler Snap-Abstand in Metern.
const MAX_SNAP_M: float = 30.0


## Hängt schwebende Grad-1-Enden an die nächste Kante.
static func snap_loose_ends(
	graph: StreetGraph, anchors: Array[Vector2], plazas: Array[Vector2], half: float
) -> void:
	for n: int in graph.nodes.size():
		if graph.degree_of(n) != 1:
			continue
		var p := Vector2(graph.nodes[n].x, graph.nodes[n].z)
		if _near_any(p, anchors, 2.0) or _near_any(p, plazas, 25.0):
			continue
		if absf(p.x) >= half - 3.0 or absf(p.y) >= half - 3.0:
			continue
		var own := -1
		var best := -1
		var best_d := MAX_SNAP_M
		for i: int in graph.edges.size():
			if graph.edges[i].a == n or graph.edges[i].b == n:
				own = i
				continue
			var d := StreetGraph.polyline_distance(p, graph.edges[i].points)
			if d < best_d:
				best_d = d
				best = i
		if best >= 0:
			_snap_to_edge(graph, n, best, own)


## Teilt Kante [ei] an der Projektion von Knoten [n] und hängt [n] daran.
static func _snap_to_edge(graph: StreetGraph, n: int, ei: int, own: int) -> void:
	var p := Vector2(graph.nodes[n].x, graph.nodes[n].z)
	var e: StreetGraph.Edge = graph.edges[ei]
	var at := StreetGraph.closest_point_on_polyline(p, e.points)
	var m := graph.nodes.size()
	graph.nodes.append(Vector3(at[0].x, e.points[at[1]].y, at[0].y))
	var left := e.points.slice(0, at[1] + 1)
	left.append(graph.nodes[m])
	var right := e.points.slice(at[1])
	right[0] = graph.nodes[m]
	var cls := e.cls
	graph.edges.remove_at(ei)
	var e1 := StreetGraph.Edge.new()
	e1.a = e.a
	e1.b = m
	e1.cls = cls
	e1.points = left
	var e2 := StreetGraph.Edge.new()
	e2.a = m
	e2.b = e.b
	e2.cls = cls
	e2.points = right
	graph.edges.append(e1)
	graph.edges.append(e2)
	var link := StreetGraph.Edge.new()
	link.a = n
	link.b = m
	link.cls = graph.edges[own].cls if own >= 0 else cls
	link.points = [graph.nodes[n], graph.nodes[m]]
	graph.edges.append(link)


## true, wenn [p] innerhalb [tol] an einem der [points] liegt.
static func _near_any(p: Vector2, points: Array[Vector2], tol: float) -> bool:
	for a: Vector2 in points:
		if p.distance_to(a) < tol:
			return true
	return false


## Entfernt Kanten außerhalb der größten zusammenhängenden Komponente
## (Reste, die das Plaza-Clipping vom Netz getrennt hat).
static func drop_islands(graph: StreetGraph) -> void:
	var comp := PackedInt32Array()
	comp.resize(graph.nodes.size())
	comp.fill(-1)
	var sizes: Array[int] = []
	for start: int in graph.nodes.size():
		if comp[start] >= 0:
			continue
		var id := sizes.size()
		var count := 0
		var queue: Array[int] = [start]
		comp[start] = id
		while not queue.is_empty():
			var n: int = queue.pop_back()
			count += 1
			for m: int in graph.neighbors(n):
				if comp[m] < 0:
					comp[m] = id
					queue.append(m)
		sizes.append(count)
	if sizes.size() < 2:
		return
	var big := sizes.find(sizes.max())
	for i: int in range(graph.edges.size() - 1, -1, -1):
		if comp[graph.edges[i].a] != big:
			graph.edges.remove_at(i)
