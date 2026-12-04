class_name LaneNet
extends RefCounted
## Fahrspurnetz der KI-Autos auf dem [StreetGraph] (E4 S3.3). Reine Daten:
## Stücke ([Piece]) sind Spuren entlang der Kanten (Rechtsverkehr, Tempo je
## Klasse, S3.3a) oder Abbiegewege durch Knotenflächen und um Plätze
## ([LaneLinks], S3.3b). Jedes Stück kennt seine möglichen Nachfolger.
## Autos fahren zuerst nur auf [constant CAR_CLASSES] (D8).

enum Kind { LANE, LINK }

## Klassen mit KI-Verkehr (D8): Wohnstraßen und Gassen erst ab E10.
const CAR_CLASSES: Array[int] = [
	StreetGraph.Class.MAIN,
	StreetGraph.Class.BOULEVARD,
	StreetGraph.Class.COLLECTOR,
	StreetGraph.Class.GRID,
]
## Spuren je Richtung je Klasse.
const LANES := {
	StreetGraph.Class.MAIN: 2,
	StreetGraph.Class.BOULEVARD: 2,
	StreetGraph.Class.COLLECTOR: 1,
	StreetGraph.Class.GRID: 1,
}
## Erlaubtes Tempo je Klasse (m/s): 50, 50, 40, 30 km/h.
const SPEED := {
	StreetGraph.Class.MAIN: 13.9,
	StreetGraph.Class.BOULEVARD: 13.9,
	StreetGraph.Class.COLLECTOR: 11.1,
	StreetGraph.Class.GRID: 8.3,
}
## Abstand der Stützpunkte einer Spur (m).
const STEP := 4.0
## Halbe Breite des Boulevard-Mittelstreifens.
const MEDIAN_HALF := StreetMarkings.MEDIAN_HALF


## Ein befahrbares Stück: Polylinie mit Bogenlängen.
class Piece:
	extends RefCounted
	var kind: int = Kind.LANE
	var points := PackedVector3Array()
	var cum := PackedFloat32Array()
	var length: float = 0.0
	## Erlaubtes Tempo (m/s).
	var speed: float = 8.3
	## Nachfolger-Stücke.
	var next := PackedInt32Array()
	## Spur: Kante und Spurindex (0 = innen); Knoten am Spurende; Verbund am Ende.
	var edge: int = -1
	var lane: int = 0
	var lanes: int = 1
	var end_node: int = -1
	var group: int = -1
	## Fahrzeugampel am Spurende (Index im [TrafficLayout]) oder -1.
	var light: int = -1
	## Überweg am Spurende / am Spuranfang ([GraphSidewalks]) oder -1.
	var cw_in: int = -1
	var cw_out: int = -1
	## Abbiegeweg: Spur, aus der er kommt (-1 bei Spuren).
	## Spur: parallele Nachbarspur gleicher Richtung (-1, wenn einspurig).
	var side: int = -1
	var src: int = -1


var pieces: Array[Piece] = []
## Vorfahrt an Knoten ohne Ampel ([JunctionGate]); nach [method build] gesetzt.
var gate: JunctionGate = null
## Nur beim Bau: Verbund je Knoten und (Knoten, Kante) -> Ampel.
var _groups := PackedInt32Array()
var _lights := {}
var _crossings := {}
## Verbund-Schlüssel -> ankommende Spuren / abgehende Spuren.
var incoming := {}
var outgoing := {}


## Baut Spuren und Abbiegewege; Ampeln aus [layout], Überwege aus
## [crossings] (Vector2i(Knoten, Kante) -> Überweg, [member GraphSidewalks.crossings]).
static func build(
	graph: StreetGraph, plan: StreetPlanData, layout: TrafficLayout, crossings: Dictionary = {}
) -> LaneNet:
	var net := LaneNet.new()
	net._crossings = crossings
	net._groups = group_of_nodes(graph)
	if layout != null:
		for k: int in layout.vehicle_count():
			var n: int = layout.intersection_nodes[layout.vehicle_intersections[k]]
			net._lights[Vector2i(n, layout.vehicle_edges[k])] = k
	for sp: StreetSpans.Span in StreetSpans.all(graph):
		var e := graph.edges[sp.edge]
		if CAR_CLASSES.has(e.cls) and sp.s1 - sp.s0 > 1.0:
			net._add_lanes(e, sp)
	LaneLinks.build(net, graph, plan, net._groups)
	net.gate = JunctionGate.build(net)
	return net


## Verbund je Knoten: Knotenflächen-Verbund aus [StreetJunction], sonst eigener.
static func group_of_nodes(graph: StreetGraph) -> PackedInt32Array:
	var jd := StreetJunction.junction_data(graph)
	var out := PackedInt32Array()
	var base := graph.nodes.size()
	for n: int in graph.nodes.size():
		out.append(base + int(jd[n]["cluster"]) if jd.has(n) else n)
	return out


## Alle Spuren einer Kante in beiden Richtungen.
func _add_lanes(e: StreetGraph.Edge, sp: StreetSpans.Span) -> void:
	var count: int = LANES[e.cls]
	var first := pieces.size()
	for k: int in count:
		var off := lane_offset(e.cls, k, count)
		var fwd := _lane(e, sp.s0, sp.s1, -off)
		var back := _lane(e, sp.s1, sp.s0, off)
		_finish(fwd, e, sp.edge, Vector2i(k, count), e.b)
		_finish(back, e, sp.edge, Vector2i(k, count), e.a)
	if count == 2:  # Reihenfolge: hin 0, zurück 0, hin 1, zurück 1
		for d: int in 2:
			pieces[first + d].side = first + d + 2
			pieces[first + d + 2].side = first + d


## Querversatz der Spurmitte [k] (0 = innen) von der Fahrbahnmitte.
static func lane_offset(cls: int, k: int, count: int) -> float:
	var inner := MEDIAN_HALF if cls == StreetGraph.Class.BOULEVARD else 0.0
	var half := StreetGraph.road_half(cls)
	return inner + (half - inner) * (float(k) + 0.5) / float(count)


func _lane(e: StreetGraph.Edge, s_from: float, s_to: float, lateral: float) -> Piece:
	var p := Piece.new()
	var total := absf(s_to - s_from)
	var n := maxi(1, ceili(total / STEP))
	var pts := PackedVector3Array()
	for j: int in n + 1:
		var s := lerpf(s_from, s_to, float(j) / float(n))
		pts.append(StreetSpans.frame_at(e, s, lateral)[0])
	p.points = pts
	return p


## Spur [p] fertigstellen; [lane] = (Spurindex, Spuren je Richtung).
func _finish(p: Piece, e: StreetGraph.Edge, edge: int, lane: Vector2i, end_node: int) -> void:
	p.kind = Kind.LANE
	p.speed = SPEED[e.cls]
	p.edge = edge
	p.lane = lane.x
	p.lanes = lane.y
	p.end_node = end_node
	p.group = _groups[end_node]
	p.light = _lights.get(Vector2i(end_node, edge), -1)
	var start := e.a if end_node == e.b else e.b
	p.cw_in = _crossings.get(Vector2i(end_node, edge), -1)
	p.cw_out = _crossings.get(Vector2i(start, edge), -1)
	var idx := add_piece(p)
	_push(incoming, p.group, idx)
	_push(outgoing, _groups[start], idx)


## Hängt ein Stück an (Bogenlängen werden berechnet); Rückgabe: Index.
func add_piece(p: Piece) -> int:
	var cum := PackedFloat32Array([0.0])
	for j: int in range(1, p.points.size()):
		cum.append(cum[j - 1] + p.points[j].distance_to(p.points[j - 1]))
	p.cum = cum
	p.length = cum[cum.size() - 1]
	pieces.append(p)
	return pieces.size() - 1


static func _push(d: Dictionary, key: int, idx: int) -> void:
	if not d.has(key):
		d[key] = PackedInt32Array()
	var arr: PackedInt32Array = d[key]
	arr.append(idx)
	d[key] = arr


## Punkt bei Bogenlänge [s] auf Stück [i].
func point_at(i: int, s: float) -> Vector3:
	var p := pieces[i]
	var j := clampi(p.cum.bsearch(s) - 1, 0, p.points.size() - 2)
	var seg := p.cum[j + 1] - p.cum[j]
	var t := 0.0 if seg < 1e-6 else clampf((s - p.cum[j]) / seg, 0.0, 1.0)
	return p.points[j].lerp(p.points[j + 1], t)


## Fahrtrichtung (xz, normiert) bei Bogenlänge [s] auf Stück [i].
func heading_at(i: int, s: float) -> Vector2:
	var p := pieces[i]
	var j := clampi(p.cum.bsearch(s) - 1, 0, p.points.size() - 2)
	var d := p.points[j + 1] - p.points[j]
	var v := Vector2(d.x, d.z)
	return v.normalized() if v.length_squared() > 1e-8 else Vector2(0, 1)


## Indizes aller Spuren (ohne Abbiegewege).
func lane_indices() -> PackedInt32Array:
	var out := PackedInt32Array()
	for i: int in pieces.size():
		if pieces[i].kind == Kind.LANE:
			out.append(i)
	return out
