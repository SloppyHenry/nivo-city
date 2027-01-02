class_name LaneNet
extends RefCounted
## Lane network of the AI cars on the [StreetGraph]. Pure data:
## pieces ([Piece]) are lanes along the edges (right-hand traffic, speed per
## class) or turn paths through node areas and around squares
## ([LaneLinks]). Every piece knows its possible successors.
## Cars only drive on [constant CAR_CLASSES] for now.

enum Kind { LANE, LINK }

## Classes with AI traffic: residential streets and lanes not yet.
const CAR_CLASSES: Array[int] = [
	StreetGraph.Class.MAIN,
	StreetGraph.Class.BOULEVARD,
	StreetGraph.Class.COLLECTOR,
	StreetGraph.Class.GRID,
]
## Lanes per direction per class, as painted ([StreetMarkings]): only the boulevard has a
## line between two lanes, the main road just its centre and edge lines.
const LANES := {
	StreetGraph.Class.MAIN: 1,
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
## Spacing of a lane's points (m).
const STEP := 4.0
## Half width of the boulevard median.
const MEDIAN_HALF := StreetMarkings.MEDIAN_HALF


## A drivable piece: polyline with arc lengths.
class Piece:
	extends RefCounted
	var kind: int = Kind.LANE
	var points := PackedVector3Array()
	var cum := PackedFloat32Array()
	var length: float = 0.0
	## Erlaubtes Tempo (m/s).
	var speed: float = 8.3
	## Successor pieces.
	var next := PackedInt32Array()
	## Lane: edge and lane index (0 = inner); node at the lane end; cluster at the end.
	var edge: int = -1
	var lane: int = 0
	var lanes: int = 1
	var end_node: int = -1
	var group: int = -1
	## Vehicle light at the lane end (index in [TrafficLayout]) or -1.
	var light: int = -1
	## Crossing at the lane end / lane start ([GraphSidewalks]) or -1.
	var cw_in: int = -1
	var cw_out: int = -1
	## Turn path: lane it comes from (-1 for lanes).
	## Lane: parallel neighbor lane in the same direction (-1 if single-lane).
	var side: int = -1
	var src: int = -1


var pieces: Array[Piece] = []
## Right of way at nodes without traffic lights ([JunctionGate]); set after [method build].
var gate: JunctionGate = null
## Only while building: cluster per node and (node, edge) -> traffic light.
var _groups := PackedInt32Array()
var _lights := {}
var _crossings := {}
## Cluster key -> incoming lanes / outgoing lanes.
var incoming := {}
var outgoing := {}


## Builds lanes and turn paths; traffic lights from [layout], crossings from
## [crossings] (Vector2i(node, edge) -> crossing, [member GraphSidewalks.crossings]).
## Streets through one of the [param no_go] areas get no lanes ([NoGo]).
static func build(
	graph: StreetGraph,
	plan: StreetPlanData,
	layout: TrafficLayout,
	crossings: Dictionary = {},
	no_go: Array[PackedVector2Array] = []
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
		if CAR_CLASSES.has(e.cls) and sp.s1 - sp.s0 > 1.0 and not _closed(e, sp, no_go):
			net._add_lanes(e, sp)
	LaneLinks.build(net, graph, plan, net._groups)
	net.gate = JunctionGate.build(net)
	return net


## True if the middle of the span runs through one of the [param areas].
static func _closed(
	e: StreetGraph.Edge, sp: StreetSpans.Span, areas: Array[PackedVector2Array]
) -> bool:
	if areas.is_empty():
		return false
	var line := PackedVector2Array()
	var count := maxi(1, ceili((sp.s1 - sp.s0) / 4.0))
	for j: int in count + 1:
		var p: Vector3 = StreetSpans.frame_at(e, lerpf(sp.s0, sp.s1, float(j) / count), 0.0)[0]
		line.append(Vector2(p.x, p.z))
	return NoGo.crosses(line, areas)


## Cluster per node: node area cluster from [StreetJunction], otherwise its own.
static func group_of_nodes(graph: StreetGraph) -> PackedInt32Array:
	var jd := StreetJunction.junction_data(graph)
	var out := PackedInt32Array()
	var base := graph.nodes.size()
	for n: int in graph.nodes.size():
		out.append(base + int(jd[n]["cluster"]) if jd.has(n) else n)
	return out


## All lanes of an edge in both directions.
func _add_lanes(e: StreetGraph.Edge, sp: StreetSpans.Span) -> void:
	var count: int = LANES[e.cls]
	var first := pieces.size()
	for k: int in count:
		var off := lane_offset(e.cls, k, count)
		var fwd := _lane(e, sp.s0, sp.s1, -off)
		var back := _lane(e, sp.s1, sp.s0, off)
		_finish(fwd, e, sp.edge, Vector2i(k, count), e.b)
		_finish(back, e, sp.edge, Vector2i(k, count), e.a)
	if count == 2:  # order: forward 0, back 0, forward 1, back 1
		for d: int in 2:
			pieces[first + d].side = first + d + 2
			pieces[first + d + 2].side = first + d


## Lateral offset of the lane center [k] (0 = inner) from the roadway center.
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


## Finish lane [p]; [lane] = (lane index, lanes per direction).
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


## Appends a piece (arc lengths are computed); returns: index.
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


## Point at arc length [s] on piece [i].
func point_at(i: int, s: float) -> Vector3:
	var p := pieces[i]
	var j := clampi(p.cum.bsearch(s) - 1, 0, p.points.size() - 2)
	var seg := p.cum[j + 1] - p.cum[j]
	var t := 0.0 if seg < 1e-6 else clampf((s - p.cum[j]) / seg, 0.0, 1.0)
	return p.points[j].lerp(p.points[j + 1], t)


## Driving direction (xz, normalized) at arc length [s] on piece [i].
func heading_at(i: int, s: float) -> Vector2:
	var p := pieces[i]
	return _seg_dir(p, clampi(p.cum.bsearch(s) - 1, 0, p.points.size() - 2))


## Display direction: blends between neighboring segment directions (segment middle =
## own direction, corner = mean), so cars turn smoothly. Not used by the simulation.
func smooth_heading_at(i: int, s: float) -> Vector2:
	var p := pieces[i]
	var j := clampi(p.cum.bsearch(s) - 1, 0, p.points.size() - 2)
	var seg := p.cum[j + 1] - p.cum[j]
	var t := 0.5 if seg < 1e-6 else clampf((s - p.cum[j]) / seg, 0.0, 1.0)
	var d := _seg_dir(p, j)
	var k := j - 1 if t < 0.5 else j + 1
	if k >= 0 and k < p.points.size() - 1:
		d = d.lerp(_seg_dir(p, k), absf(t - 0.5))
	return d.normalized() if d.length_squared() > 1e-8 else _seg_dir(p, j)


func _seg_dir(p: Piece, j: int) -> Vector2:
	var d := p.points[j + 1] - p.points[j]
	var v := Vector2(d.x, d.z)
	return v.normalized() if v.length_squared() > 1e-8 else Vector2(0, 1)


## Indices of all lanes (without turn paths).
func lane_indices() -> PackedInt32Array:
	var out := PackedInt32Array()
	for i: int in pieces.size():
		if pieces[i].kind == Kind.LANE:
			out.append(i)
	return out


## Total length of all lanes (without junction links) in m.
func lane_length() -> float:
	var total := 0.0
	for p: Piece in pieces:
		if p.kind == Kind.LANE:
			total += p.length
	return total
