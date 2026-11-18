class_name StreetMarkings
extends RefCounted
## Fahrbahnmarkierungen (S2.2): Mittellinien (MAIN doppelt gelb, COLLECTOR/GRID
## gestrichelt weiß), Randlinien (MAIN/BOULEVARD), Mittelstreifen (BOULEVARD),
## Haltelinien und Zebrastreifen an signalisierten Knoten und an Plätzen.
## Alles liegt zwischen den Ribbon-Enden, also auf dem Asphalt. Keine Nodes.

## Höhe der Linien über dem Asphalt-Band.
const LINE_LIFT := 0.02
## Mittelstreifen-Höhe über dem Asphalt-Band.
const MEDIAN_LIFT := 0.12
const MEDIAN_HALF := 1.5
const LINE_W := 0.15
const DASH_LEN := 3.0
const DASH_PERIOD := 9.0
const STOP_DEPTH := 0.5
const ZEBRA_LEN := 3.0
const ZEBRA_BAR := 0.5
const ZEBRA_PITCH := 1.0
## Abstand der Haltelinie zum Ribbon-Ende.
const STOP_GAP := 1.0
## Reichweite eines Platzes für signalisierte Knoten (Zusatz zum Platzradius).
const PLAZA_REACH := 12.0
## Klassen, die Ampel-Knoten auslösen (S3.2-Regel).
const SIGNAL_CLASSES: Array[int] = [
	StreetGraph.Class.MAIN, StreetGraph.Class.BOULEVARD, StreetGraph.Class.COLLECTOR
]


## Markierungsflächen plus Dreieckzahlen.
class MarkingSet:
	extends RefCounted
	var white := StreetMesher.Surface.new()
	var yellow := StreetMesher.Surface.new()
	var median := StreetMesher.Surface.new()
	var tri_counts := {}


static func build(graph: StreetGraph, plan: StreetPlanData) -> MarkingSet:
	var out := MarkingSet.new()
	var jd := StreetJunction.junction_data(graph)
	var signalled := _signalled_nodes(graph, plan)
	for i: int in graph.edges.size():
		var e := graph.edges[i]
		var len := StreetMesher.path_length(e.points)
		var s0: float = jd.get(e.a, {}).get("pull", {}).get(i, 0.0)
		var s1: float = len - jd.get(e.b, {}).get("pull", {}).get(i, 0.0)
		_lines(out, e, s0, s1)
		if signalled.has(e.a):
			_crossing(out, e, s0, s1, true)
		if signalled.has(e.b):
			_crossing(out, e, s0, s1, false)
	out.tri_counts = {"white": out.white.tris, "yellow": out.yellow.tris, "median": out.median.tris}
	return out


## Knoten mit >= 3 Armen, an denen MAIN/BOULEVARD/COLLECTOR enden, plus Knoten
## in Reichweite eines Platzes (Menge: Knoten-Index -> true).
static func _signalled_nodes(graph: StreetGraph, plan: StreetPlanData) -> Dictionary:
	var out := {}
	for n: int in graph.nodes.size():
		if graph.degree_of(n) < 3:
			continue
		var node_pos := Vector2(graph.nodes[n].x, graph.nodes[n].z)
		for cls: int in graph.node_classes[n]:
			if SIGNAL_CLASSES.has(cls):
				out[n] = true
		for p: StreetPlanData.Plaza in plan.plazas:
			var reach := maxf(p.radius, maxf(p.rx, p.ry)) + PLAZA_REACH
			if node_pos.distance_to(Vector2(p.center.x, p.center.z)) <= reach:
				out[n] = true
	return out


## Mittel-, Rand- und Mittelstreifen-Linien einer Kante zwischen [s0] und [s1].
static func _lines(out: MarkingSet, e: StreetGraph.Edge, s0: float, s1: float) -> void:
	if s1 - s0 < 8.0:
		return
	var half := StreetGraph.road_half(e.cls)
	var y := StreetMesher.Y_OFFSET + LINE_LIFT
	match e.cls:
		StreetGraph.Class.MAIN:
			StreetMesher.ribbon(out.yellow, e.points, -0.35, -0.2, y, s0, s1)
			StreetMesher.ribbon(out.yellow, e.points, 0.2, 0.35, y, s0, s1)
		StreetGraph.Class.BOULEVARD:
			StreetMesher.ribbon(
				out.median,
				e.points,
				-MEDIAN_HALF,
				MEDIAN_HALF,
				StreetMesher.Y_OFFSET + MEDIAN_LIFT,
				s0 + 3.0,
				s1 - 3.0
			)
			var mid := (half + MEDIAN_HALF) * 0.5
			_dashed(out.white, e.points, -mid, s0, s1)
			_dashed(out.white, e.points, mid, s0, s1)
		_:
			_dashed(out.white, e.points, 0.0, s0, s1)
	if e.cls == StreetGraph.Class.MAIN or e.cls == StreetGraph.Class.BOULEVARD:
		var edge := half - 0.4
		StreetMesher.ribbon(out.white, e.points, -edge - LINE_W, -edge, y, s0, s1)
		StreetMesher.ribbon(out.white, e.points, edge, edge + LINE_W, y, s0, s1)


## Gestrichelte Linie bei Querversatz [lat], Strichlänge DASH_LEN.
static func _dashed(
	surf: StreetMesher.Surface, pts: Array[Vector3], lat: float, s0: float, s1: float
) -> void:
	var y := StreetMesher.Y_OFFSET + LINE_LIFT
	var s := s0 + 1.0
	while s + DASH_LEN <= s1 - 1.0:
		StreetMesher.ribbon(surf, pts, lat - LINE_W * 0.5, lat + LINE_W * 0.5, y, s, s + DASH_LEN)
		s += DASH_PERIOD


## Haltelinie und Zebrastreifen auf der Einfahrseite (Rechtsverkehr) am Ende
## [at_a] (Anfang der Kante) bzw. am Ende (b).
static func _crossing(
	out: MarkingSet, e: StreetGraph.Edge, s0: float, s1: float, at_a: bool
) -> void:
	var half := StreetGraph.road_half(e.cls)
	var inner := MEDIAN_HALF + 0.3 if e.cls == StreetGraph.Class.BOULEVARD else 0.3
	var outer := half - 0.3
	var sign_a := -1.0 if at_a else 1.0
	var zebra_end := STOP_GAP + STOP_DEPTH + ZEBRA_LEN + 1.0
	if s1 - s0 < zebra_end * 2.0 + 2.0:
		return
	var y := StreetMesher.Y_OFFSET + LINE_LIFT
	var stop_a := s0 + STOP_GAP if at_a else s1 - STOP_GAP - STOP_DEPTH
	_lateral_band(out.white, e.points, inner, outer, sign_a, y, stop_a, stop_a + STOP_DEPTH)
	var z0 := s0 + STOP_GAP + STOP_DEPTH + 1.0 if at_a else s1 - zebra_end
	var lat := -half + 0.5
	while lat + ZEBRA_BAR <= half - 0.5:
		StreetMesher.ribbon(out.white, e.points, lat, lat + ZEBRA_BAR, y, z0, z0 + ZEBRA_LEN)
		lat += ZEBRA_PITCH


## Querband zwischen den Beträgen [inner] und [outer] auf der Seite [side].
static func _lateral_band(
	surf: StreetMesher.Surface,
	pts: Array[Vector3],
	inner: float,
	outer: float,
	side: float,
	y: float,
	sa: float,
	sb: float
) -> void:
	var lo := minf(inner * side, outer * side)
	var hi := maxf(inner * side, outer * side)
	StreetMesher.ribbon(surf, pts, lo, hi, y, sa, sb)
