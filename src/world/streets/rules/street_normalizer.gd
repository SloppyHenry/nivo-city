class_name StreetNormalizer
extends RefCounted
## Wendet die Netzregeln auf den Graphen an (siehe `docs/technik/STRASSENREGELN.md`).
## Das Netz wird von Hand gebaut (Straßeneditor): es wird nichts mehr
## weit verbunden, verschmolzen oder weggeschnitten, nur Reste aufgeräumt:
##   1. Stümpfe (Sackgassen-Kanten < [constant StreetRules.MIN_STUB]) entfallen,
##   1b. Enden knapp neben einer fremden Kante oder knapp vor ihrem Rand
##       rasten auf ihr ein (T-Knoten, wie das Einrasten in Cities: Skylines),
##   1c. Gitterreste am Rand eines Broadway-Platzes (Sackgasse < DEAD_END_MAX
##       an einer Kreuzung mit 4 Armen) entfallen, aus + wird T,
##   2. Knoten mit zwei Kanten gleicher Klasse lösen sich zur Polylinie auf,
##      außer an einem Knick (>= [constant StreetRules.KNICK_MIN_DEG]): der
##      bleibt ein Eckknoten wie in Cities: Skylines,
##   3. Wendehämmer werden markiert,
##   4. Kurven: gerade Zuläufe an Kreuzungen, Rundung kleiner Knicke.


## Normalisiert [graph] in Place.
static func apply(graph: StreetGraph, plan: StreetPlanData) -> void:
	drop_stubs(graph)
	snap_near_ends(graph)
	StreetPlazaEnds.prune_stubs(graph)
	dissolve_bends(graph)
	graph.compact()
	mark_culs(graph, plan)
	shape_curves(graph)
	graph.compact()


## Lose Enden (Grad 1) nahe einer fremden Kante (siehe [method _end_target])
## rasten dort ein; die fremde Kante wird am Treffpunkt geteilt.
static func snap_near_ends(graph: StreetGraph) -> void:
	for n: int in graph.nodes.size():
		if graph.degree_of(n) != 1:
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


## Ziel für das lose Ende [n]: [eigene Kante, Zielkante, [Fußpunkt, Segment]].
## Zuerst eine fremde Kante näher als NEAR_END_SNAP, sonst die Straße, auf die
## das Ende geradeaus zuläuft (bis an ihren Gehwegrand + NEAR_LOOSE). Leer = keins.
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
		if d < best_d:
			best_d = d
			best = i
	if own < 0:
		return []
	if best >= 0:
		return [own, best, StreetGraph.closest_point_on_polyline(p, graph.edges[best].points)]
	if graph.anchored_ends.has(n):
		return []  # endet gewollt (Platzrand, Tor, Wendehammer)
	return _extension_hit(graph, n, own, p)


## Verlängert das Ende [n] geradeaus bis zur ersten fremden Kante.
static func _extension_hit(graph: StreetGraph, n: int, own: int, p: Vector2) -> Array:
	var e := graph.edges[own]
	var near := e.points[1] if e.a == n else e.points[e.points.size() - 2]
	var dir := (p - Vector2(near.x, near.z)).normalized()
	var reach := StreetGraph.band_half(StreetGraph.Class.HIGHWAY) + StreetRules.NEAR_LOOSE
	var best: Array = []
	var best_t := INF
	for i: int in graph.edges.size():
		var t_edge := graph.edges[i]
		if i == own:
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


## Zielknoten für das Einrasten von [own] (Ende [n]) auf [target]: bestehender
## Endknoten, wenn der Fußpunkt [at] näher als MIN_STUB an einem Ende liegt,
## -1 für "neuen Knoten", -2 wenn [own] flach (< 30 Grad) auf [target] zuläuft.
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


## Teilt Kante [ei] am neuen Knoten [m] nach Segment [seg].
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


## Entfernt Kanten mit einem Ende ohne Anschluss, die kürzer als
## [constant StreetRules.MIN_STUB] sind (wiederholt, bis keine mehr da ist).
static func drop_stubs(graph: StreetGraph) -> void:
	var changed := true
	while changed:
		changed = false
		for i: int in graph.edges.size():
			var e := graph.edges[i]
			var short := StreetMesher.path_length(e.points) < StreetRules.MIN_STUB
			if short and (graph.degree_of(e.a) == 1 or graph.degree_of(e.b) == 1):
				graph.edges.remove_at(i)
				changed = true
				break


## Löst Knoten mit genau zwei Kanten gleicher Klasse zu einer Polylinie auf;
## Knicke ab [constant StreetRules.KNICK_MIN_DEG] bleiben Knoten (Ecke).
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


## true, wenn der Weg [a] -> [b] -> [c] bei [b] um mindestens
## [constant StreetRules.KNICK_MIN_DEG] abknickt.
static func is_knick(a: Vector3, b: Vector3, c: Vector3) -> bool:
	var d0 := Vector2(b.x - a.x, b.z - a.z)
	var d1 := Vector2(c.x - b.x, c.z - b.z)
	if d0.length_squared() < 1e-9 or d1.length_squared() < 1e-9:
		return false
	return absf(d0.angle_to(d1)) >= deg_to_rad(StreetRules.KNICK_MIN_DEG)


## Markiert Knoten mit Grad 1 in 3 m Umkreis eines Plan-Wendehammers.
static func mark_culs(graph: StreetGraph, plan: StreetPlanData) -> void:
	graph.cul_nodes = {}
	for c: StreetPlanData.Point in plan.cul_de_sacs:
		var p := Vector2(c.point.x, c.point.z)
		var best := -1
		var best_d := 3.0
		for n: int in graph.nodes.size():
			var d := Vector2(graph.nodes[n].x, graph.nodes[n].z).distance_to(p)
			if d < best_d and graph.degree_of(n) == 1:
				best_d = d
				best = n
		if best >= 0:
			graph.cul_nodes[best] = true


## Kurvenregeln: gerade Zuläufe (Länge = Gehweg-Abzug + [constant
## StreetRules.LEAD_BLEND]) und Rundung der Knicke je Kante. Absorbierte
## (kurze) Kanten bleiben unverändert.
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
