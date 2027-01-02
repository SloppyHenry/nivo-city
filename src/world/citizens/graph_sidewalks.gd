class_name GraphSidewalks
extends RefCounted
## Sidewalk graph of the new city: for each edge with a sidewalk, two lines in
## the sidewalk center (nodes every [constant STEP] m); around every node cluster the
## corners between neighboring arms are connected (dead ends: both sides).
## Zebra crossings at traffic light nodes become crossings with [Crosswalk]: nodes on both
## sidewalks at the zebra center, the edge as the crossing, axis and junction like the
## pedestrian light. [member crossings] maps (node, edge) to the crossing.
## Corners never cut over the asphalt: two sidewalks meet at the corner point of their
## lines, arms without a sidewalk are not walked around, and dead ends are not crossed.
## Alleys (class LANE: no kerb, no AI cars) are walked along both house fronts; at their ends
## the two sides meet, so a sidewalk passing the mouth of an alley goes on behind it. Where a
## house stands out into the alley the way leads around it, if there is room.

const STEP := 12.0
## A corner point further back than this (m) from an arm end is not used (sharp angles).
const CORNER_REACH := 20.0
## Links with more asphalt than this (m) under them do not exist.
const ASPHALT_MAX := 0.8
## In alleys somebody walks each way on trial: length (m) of a piece, how far aside they may
## be pushed and how close to its end they must get (m).
const LOOK := 2.0
const ASIDE := 1.2
const ARRIVED := 0.6
## Steps (m) in which the way around a house moves away from the front.
const DODGE := 0.4

var graph := SidewalkGraph.new()
var crosswalks: Array[Crosswalk] = []
## Vector2i(street node, edge) -> crossing index.
var crossings := {}
## Arm ends per cluster: list of [angle position (Vector2), direction, left, right];
## arms without a sidewalk have left = right = -1 (nobody walks around them).
var _ends := {}
## No-go areas nobody walks or drives through ([NoGo]).
var no_go: Array[PackedVector2Array] = []
## The asphalt the links keep off.
var roads: RoadCover
## Everything solid (null: unknown), and the nodes along alleys.
var _solids: SolidWorld
var _alley := {}


static func build(
	sg: StreetGraph, layout: TrafficLayout, solids: SolidWorld = null
) -> GraphSidewalks:
	var out := GraphSidewalks.new()
	out._solids = solids
	out.roads = RoadCover.new(sg, true)
	out.graph.roads = out.roads.data()
	out.graph.sidewalk_y = StreetMesher.Y_OFFSET + StreetMesher.SIDEWALK_LIFT
	var zebras := _zebras(sg, layout)
	var groups := LaneNet.group_of_nodes(sg)
	for sp: StreetSpans.Span in StreetSpans.all(sg):
		var e := sg.edges[sp.edge]
		if walk_width(e.cls) > 0.0 and sp.s1 - sp.s0 > 2.0:
			out._edge(sg, sp, zebras, groups)
		else:
			out._block(groups, sg, sp)
	out._corners()
	# A short piece between two merging streets can lie on asphalt completely.
	out.graph.drop_lonely()
	return out


## The lanes that go with these sidewalks: same crossings, same no-go areas.
func lane_net(sg: StreetGraph, plan: StreetPlanData, layout: TrafficLayout) -> LaneNet:
	return LaneNet.build(sg, plan, layout, crossings, no_go)


## Width (m) of the strip people walk on along each side of a street: its sidewalk, or the
## edge of an alley. 0 = nobody walks there.
static func walk_width(cls: int) -> float:
	if cls == StreetGraph.Class.LANE:
		return RoadCover.ALLEY_EDGE
	return StreetGraph.SIDEWALK_WIDTH[cls]


## Middle of that strip from the middle of the street (m).
static func _offset(cls: int) -> float:
	var half := StreetGraph.road_half(cls)
	if cls == StreetGraph.Class.LANE:
		return half - RoadCover.ALLEY_EDGE * 0.5
	return half + StreetRules.CURB_WIDTH + StreetGraph.SIDEWALK_WIDTH[cls] * 0.5


## Zebra centers per arm: Vector2i(node, edge) -> [light axis, junction].
static func _zebras(sg: StreetGraph, layout: TrafficLayout) -> Dictionary:
	var out := {}
	for k: int in layout.vehicle_count():
		var n: int = layout.intersection_nodes[layout.vehicle_intersections[k]]
		var i: int = layout.vehicle_edges[k]
		if StreetGraph.SIDEWALK_WIDTH[sg.edges[i].cls] > 0.0:
			out[Vector2i(n, i)] = [layout.vehicle_axes[k], layout.vehicle_intersections[k]]
	return out


## Two sidewalk lines of an edge, zebras as crossings, ends for the corners.
func _edge(
	sg: StreetGraph, sp: StreetSpans.Span, zebras: Dictionary, groups: PackedInt32Array
) -> void:
	var e := sg.edges[sp.edge]
	var marks := PackedFloat64Array()
	var zebra_at := {}
	for n: int in [e.a, e.b]:
		if zebras.has(Vector2i(n, sp.edge)):
			var s := StreetSpans.s_from(
				e, n, StreetSpans.pull(sg, n, sp.edge) + GraphTrafficLayout.ZEBRA_MID
			)
			zebra_at[n] = s
	var count := maxi(1, ceili((sp.s1 - sp.s0) / STEP))
	for j: int in count + 1:
		marks.append(lerpf(sp.s0, sp.s1, float(j) / float(count)))
	for s: float in zebra_at.values():
		marks.append(s)
	marks.sort()
	var off := _offset(e.cls)
	var left := _line(e, marks, off)
	var right := _line(e, marks, -off)
	for n: int in zebra_at:
		var j := marks.find(float(zebra_at[n]))
		_crossing(left[j], right[j], n, sp.edge, zebras[Vector2i(n, sp.edge)])
	if e.cls == StreetGraph.Class.LANE:
		_link(left[0], right[0])
		_link(left[left.size() - 1], right[right.size() - 1])
	_end(groups[e.a], sg, e, e.a, left[0], right[0])
	_end(groups[e.b], sg, e, e.b, left[left.size() - 1], right[right.size() - 1])


func _line(e: StreetGraph.Edge, marks: PackedFloat64Array, lateral: float) -> PackedInt32Array:
	var ids := PackedInt32Array()
	# People stand a kerb above the node height; alleys have none.
	var drop := StreetMesher.SIDEWALK_LIFT if e.cls == StreetGraph.Class.LANE else 0.0
	for s: float in marks:
		var p: Vector3 = StreetSpans.frame_at(e, s, lateral)[0]
		var id := graph.add_node(Vector2(p.x, p.z), p.y - drop, walk_width(e.cls) * 0.5)
		if e.cls == StreetGraph.Class.LANE:
			_alley[id] = true
		if not ids.is_empty():
			var last := ids[ids.size() - 1]
			if not _link(last, id) and _alley.has(id) and _solids != null:
				_around(e, marks[ids.size() - 1], s, lateral, last, id)
		ids.append(id)
	return ids


## Way from [param a] to [param b] along an alley past a house standing out: every
## [constant LOOK] m as far from the middle as there is room. No way if there is none.
func _around(e: StreetGraph.Edge, s0: float, s1: float, lateral: float, a: int, b: int) -> void:
	var n := maxi(2, ceili((s1 - s0) / LOOK))
	var y := graph.heights[a]
	var pts: Array[Vector2] = [graph.nodes[a]]
	for j: int in range(1, n):
		var spot := Vector2.INF
		for k: int in ceili(absf(lateral) / DODGE) + 1:
			var side := move_toward(lateral, 0.0, k * DODGE)
			var p: Vector3 = StreetSpans.frame_at(e, lerpf(s0, s1, float(j) / n), side)[0]
			if _solids.is_open(Vector2(p.x, p.z), y):
				spot = Vector2(p.x, p.z)
				break
		if spot == Vector2.INF:
			return
		pts.append(spot)
	pts.append(graph.nodes[b])
	for j: int in n:
		if not _free(pts[j], pts[j + 1], y):
			return
	var last := a
	for j: int in range(1, n):
		var id := graph.add_node(pts[j], y, DODGE)
		_alley[id] = true
		graph.connect_nodes(last, id)
		last = id
	graph.connect_nodes(last, b)


func _crossing(a: int, b: int, n: int, edge: int, info: Array) -> void:
	var k := crosswalks.size()
	var pa := graph.nodes[a]
	var pb := graph.nodes[b]
	var area := Rect2(pa, Vector2.ZERO).expand(pb).grow(1.5)
	crosswalks.append(Crosswalk.new(k, area, int(info[0]), int(info[1])))
	graph.set_crossing(a, b, k)
	crossings[Vector2i(n, edge)] = k


## Records an arm end: direction away from the node; left/right in that direction.
func _end(g: int, sg: StreetGraph, e: StreetGraph.Edge, n: int, l: int, r: int) -> void:
	var t := StreetJunction.end_tangent(e, n, sg).normalized()
	var at_a := n == e.a
	var mid := (graph.nodes[l] + graph.nodes[r]) * 0.5
	if not _ends.has(g):
		_ends[g] = []
	(_ends[g] as Array).append([mid, t, l if at_a else r, r if at_a else l])


## An arm without a sidewalk (or too short for one): it stops the corners around it.
func _block(groups: PackedInt32Array, sg: StreetGraph, sp: StreetSpans.Span) -> void:
	var e := sg.edges[sp.edge]
	for n: int in [e.a, e.b]:
		var g := groups[n]
		var s := sp.s0 if n == e.a else sp.s1
		var p: Vector3 = StreetSpans.frame_at(e, clampf(s, 0.0, sp.s1), 0.0)[0]
		if not _ends.has(g):
			_ends[g] = []
		(_ends[g] as Array).append([Vector2(p.x, p.z), Vector2.ZERO, -1, -1])


## Corners: arms sorted around the cluster center; the right side of one arm joins the
## left of the next, unless one of them has no sidewalk. Dead ends stay open.
func _corners() -> void:
	for g: int in _ends:
		var arms: Array = _ends[g]
		var c := Vector2.ZERO
		for a: Array in arms:
			c += a[0] as Vector2
		c /= float(arms.size())
		arms.sort_custom(
			func(x: Array, y: Array) -> bool:
				return ((x[0] as Vector2) - c).angle() < ((y[0] as Vector2) - c).angle()
		)
		if arms.size() < 2:
			continue
		for k: int in arms.size():
			var cur: Array = arms[k]
			var nxt: Array = arms[(k + 1) % arms.size()]
			if int(cur[3]) >= 0 and int(nxt[2]) >= 0:
				_join(int(cur[3]), cur[1], int(nxt[2]), nxt[1])


## Joins arm ends [a] and [b] (directions [ta], [tb] away from the junction) over the
## point where their sidewalk lines meet, if that lies behind both ends; else directly.
func _join(a: int, ta: Vector2, b: int, tb: Vector2) -> void:
	var pa := graph.nodes[a]
	var pb := graph.nodes[b]
	var det := ta.cross(tb)
	if absf(det) > 0.15:
		var d := pb - pa
		var s := d.cross(tb) / det
		var u := d.cross(ta) / det
		if s < -0.5 and u < -0.5 and s > -CORNER_REACH and u > -CORNER_REACH:
			var h := (graph.heights[a] + graph.heights[b]) * 0.5
			var p := pa + ta * s
			var clear := (
				not (_alley.has(a) or _alley.has(b)) or (_free(pa, p, h) and _free(p, pb, h))
			)
			if clear and roads.over(pa, p, h) + roads.over(p, pb, h) <= ASPHALT_MAX:
				var k := graph.add_node(p, h, minf(graph.room[a], graph.room[b]))
				graph.connect_nodes(a, k)
				graph.connect_nodes(k, b)
				return
	_link(a, b)


## Connects two nodes unless the way between them leads over a roadway, or in an alley
## through a house.
func _link(a: int, b: int) -> bool:
	var h := (graph.heights[a] + graph.heights[b]) * 0.5
	var pa := graph.nodes[a]
	var pb := graph.nodes[b]
	if (_alley.has(a) or _alley.has(b)) and not _free(pa, pb, h):
		return false
	if roads.over(pa, pb, h) > ASPHALT_MAX:
		return false
	graph.connect_nodes(a, b)
	return true


## Whether somebody gets from [param a] to [param b] past everything solid.
func _free(a: Vector2, b: Vector2, y: float) -> bool:
	if _solids == null:
		return true
	var n := maxi(1, ceili(a.distance_to(b) / LOOK))
	var at := _solids.free_spot(a, y)
	if at.distance_to(a) > ASIDE:
		return false
	var none := PackedVector3Array()
	for j: int in range(1, n + 1):
		var p := a.lerp(b, float(j) / n)
		at = _solids.walk(at, p, y, none)
		if at.distance_to(p) > ASIDE:
			return false
	return at.distance_to(_solids.free_spot(b, y)) < ARRIVED
