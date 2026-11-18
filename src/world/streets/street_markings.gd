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
## Abstand des Zebrastreifens zum Ribbon-Ende.
const STOP_GAP := 1.0
## Abstand der Haltelinie hinter dem Zebrastreifen.
const STOP_BACK := 0.8
## Länge der Zone am signalisierten Ende, in der keine Mittellinie liegt.
const CROSS_ZONE := STOP_GAP + ZEBRA_LEN + STOP_BACK + STOP_DEPTH + 0.7
## Reichweite eines Platzes für signalisierte Knoten (Zusatz zum Platzradius).
const PLAZA_REACH := 12.0
## Klassen, die Ampel-Knoten auslösen (S3.2-Regel).
## Autobahn: halber Mittelstreifen und Spurbreite in m.
const HIGHWAY_MEDIAN := 1.0
const HIGHWAY_LANE := 3.75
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
	var gone := StreetJunction.absorbed(graph)
	for i: int in graph.edges.size():
		if gone.has(i):
			continue
		var e := graph.edges[i]
		var len := StreetMesher.path_length(e.points)
		var s0: float = jd.get(e.a, {}).get("pull", {}).get(i, 0.0)
		var s1: float = len - jd.get(e.b, {}).get("pull", {}).get(i, 0.0)
		var at_a := _crossing_ok(jd, signalled, e.a, i, s0, s1)
		var at_b := _crossing_ok(jd, signalled, e.b, i, s0, s1)
		var ls0 := s0 + (CROSS_ZONE if at_a else 0.0)
		var ls1 := s1 - (CROSS_ZONE if at_b else 0.0)
		var es0 := s0 + (STOP_GAP + ZEBRA_LEN if at_a else 0.0)
		var es1 := s1 - (STOP_GAP + ZEBRA_LEN if at_b else 0.0)
		_lines(out, e, es0, es1, ls0, ls1)
		if at_a:
			_crossing(out, e, s0, s1, true)
		if at_b:
			_crossing(out, e, s0, s1, false)
	out.tri_counts = {"white": out.white.tris, "yellow": out.yellow.tris, "median": out.median.tris}
	return out


## Zebra + Haltelinie am Ende [n] der Kante [i]: nur an signalisierten Knoten,
## wenn das Ribbon lang genug ist und der Abzug nicht gekappt wurde (sonst
## läge der Zebrastreifen auf der Fahrbahn des Nachbararms).
static func _crossing_ok(
	jd: Dictionary, signalled: Dictionary, n: int, i: int, s0: float, s1: float
) -> bool:
	if not signalled.has(n) or s1 - s0 < CROSS_ZONE * 2.0 + 2.0:
		return false
	if not StreetRules.CROSSING_TYPES.has(jd.get(n, {}).get("type", StreetRules.NodeType.END)):
		return false
	return not jd.get(n, {}).get("capped", {}).get(i, false)


## Knoten mit >= 3 Armen, an denen MAIN/BOULEVARD/COLLECTOR enden, plus Knoten
## in Reichweite eines Platzes (Menge: Knoten-Index -> true).
static func _signalled_nodes(graph: StreetGraph, plan: StreetPlanData) -> Dictionary:
	var out := {}
	for n: int in graph.nodes.size():
		if graph.degree_of(n) < 3 or Array(graph.node_classes[n]).has(StreetGraph.Class.HIGHWAY):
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


## Mittel-, Rand- und Mittelstreifen-Linien einer Kante: Randlinien über
## [s0]..[s1] (enden am Zebrastreifen), Mittellinien nur über [ls0]..[ls1].
static func _lines(
	out: MarkingSet, e: StreetGraph.Edge, s0: float, s1: float, ls0: float, ls1: float
) -> void:
	if s1 - s0 < 4.0:
		return
	var half := StreetGraph.road_half(e.cls)
	var y := StreetMesher.Y_OFFSET + LINE_LIFT
	var center_ok := ls1 - ls0 > 4.0
	match e.cls:
		StreetGraph.Class.MAIN:
			if center_ok:
				StreetMesher.ribbon(out.yellow, e.points, -0.35, -0.2, y, ls0, ls1)
				StreetMesher.ribbon(out.yellow, e.points, 0.2, 0.35, y, ls0, ls1)
		StreetGraph.Class.BOULEVARD:
			var med_y := StreetMesher.Y_OFFSET + MEDIAN_LIFT
			StreetMesher.ribbon(
				out.median, e.points, -MEDIAN_HALF, MEDIAN_HALF, med_y, ls0 + 1.0, ls1 - 1.0
			)
			var mid := (half + MEDIAN_HALF) * 0.5
			_dashed(out.white, e.points, -mid, ls0, ls1)
			_dashed(out.white, e.points, mid, ls0, ls1)
		StreetGraph.Class.HIGHWAY:
			_highway(out, e, s0, s1)
			return
		_:
			_dashed(out.white, e.points, 0.0, ls0, ls1)
	if e.cls == StreetGraph.Class.MAIN or e.cls == StreetGraph.Class.BOULEVARD:
		var edge := half - 0.4
		StreetMesher.ribbon(out.white, e.points, -edge - LINE_W, -edge, y, s0, s1)
		StreetMesher.ribbon(out.white, e.points, edge, edge + LINE_W, y, s0, s1)


## Autobahn: grüner Mittelstreifen, Spurtrennung gestrichelt, Randlinien
## durchgehend am Standstreifen.
static func _highway(out: MarkingSet, e: StreetGraph.Edge, s0: float, s1: float) -> void:
	var y := StreetMesher.Y_OFFSET + LINE_LIFT
	var med_y := StreetMesher.Y_OFFSET + MEDIAN_LIFT
	StreetMesher.ribbon(out.median, e.points, -HIGHWAY_MEDIAN, HIGHWAY_MEDIAN, med_y, s0, s1)
	for side: float in [-1.0, 1.0]:
		_dashed(out.white, e.points, side * (HIGHWAY_MEDIAN + HIGHWAY_LANE), s0, s1)
		var edge := HIGHWAY_MEDIAN + HIGHWAY_LANE * 2.0
		var lo := edge if side > 0.0 else -edge - LINE_W
		StreetMesher.ribbon(out.white, e.points, lo, lo + LINE_W, y, s0, s1)


## Gestrichelte Linie bei Querversatz [lat], Strichlänge DASH_LEN.
static func _dashed(
	surf: StreetMesher.Surface, pts: Array[Vector3], lat: float, s0: float, s1: float
) -> void:
	var y := StreetMesher.Y_OFFSET + LINE_LIFT
	var s := s0 + 1.0
	while s + DASH_LEN <= s1 - 1.0:
		StreetMesher.ribbon(surf, pts, lat - LINE_W * 0.5, lat + LINE_W * 0.5, y, s, s + DASH_LEN)
		s += DASH_PERIOD


## Zebrastreifen (nahe am Knoten) und dahinter die Haltelinie auf der
## Einfahrseite (Rechtsverkehr) am Anfang ([at_a]) bzw. Ende der Kante.
static func _crossing(
	out: MarkingSet, e: StreetGraph.Edge, s0: float, s1: float, at_a: bool
) -> void:
	var half := StreetGraph.road_half(e.cls)
	var inner := MEDIAN_HALF + 0.3 if e.cls == StreetGraph.Class.BOULEVARD else 0.3
	var y := StreetMesher.Y_OFFSET + LINE_LIFT
	var z0 := s0 + STOP_GAP if at_a else s1 - STOP_GAP - ZEBRA_LEN
	var stop_a := z0 + ZEBRA_LEN + STOP_BACK if at_a else z0 - STOP_BACK - STOP_DEPTH
	var side := -1.0 if at_a else 1.0
	_lateral_band(out.white, e.points, inner, half - 0.3, side, y, stop_a, stop_a + STOP_DEPTH)
	var lat := -half + 0.5
	while lat + ZEBRA_BAR <= half - 0.5:
		if e.cls != StreetGraph.Class.BOULEVARD or absf(lat + ZEBRA_BAR * 0.5) > MEDIAN_HALF:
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
