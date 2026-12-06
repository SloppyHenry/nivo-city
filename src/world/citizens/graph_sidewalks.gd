class_name GraphSidewalks
extends RefCounted
## Sidewalk graph of the new city: for each edge with a sidewalk, two lines in
## the sidewalk center (nodes every [constant STEP] m); around every node cluster the
## corners between neighboring arms are connected (dead ends: both sides).
## Zebra crossings at traffic light nodes become crossings with [Crosswalk]: nodes on both
## sidewalks at the zebra center, the edge as the crossing, axis and junction like the
## pedestrian light. [member crossings] maps (node, edge) to the crossing.

const STEP := 12.0

var graph := SidewalkGraph.new()
var crosswalks: Array[Crosswalk] = []
## Vector2i(street node, edge) -> crossing index.
var crossings := {}
## Arm ends per cluster: list of [angle position (Vector2), edge, left, right, node].
var _ends := {}


static func build(sg: StreetGraph, layout: TrafficLayout) -> GraphSidewalks:
	var out := GraphSidewalks.new()
	out.graph.sidewalk_y = StreetMesher.Y_OFFSET + StreetMesher.SIDEWALK_LIFT
	var zebras := _zebras(sg, layout)
	var groups := LaneNet.group_of_nodes(sg)
	for sp: StreetSpans.Span in StreetSpans.all(sg):
		var e := sg.edges[sp.edge]
		if StreetGraph.SIDEWALK_WIDTH[e.cls] > 0.0 and sp.s1 - sp.s0 > 2.0:
			out._edge(sg, sp, zebras, groups)
	out._corners()
	return out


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
	var off := (
		StreetGraph.road_half(e.cls)
		+ StreetRules.CURB_WIDTH
		+ StreetGraph.SIDEWALK_WIDTH[e.cls] * 0.5
	)
	var left := _line(e, marks, off)
	var right := _line(e, marks, -off)
	for n: int in zebra_at:
		var j := marks.find(float(zebra_at[n]))
		_crossing(left[j], right[j], n, sp.edge, zebras[Vector2i(n, sp.edge)])
	_end(groups[e.a], sg, e, e.a, left[0], right[0])
	_end(groups[e.b], sg, e, e.b, left[left.size() - 1], right[right.size() - 1])


func _line(e: StreetGraph.Edge, marks: PackedFloat64Array, lateral: float) -> PackedInt32Array:
	var ids := PackedInt32Array()
	for s: float in marks:
		var p: Vector3 = StreetSpans.frame_at(e, s, lateral)[0]
		var id := graph.add_node(Vector2(p.x, p.z))
		if not ids.is_empty():
			graph.connect_nodes(ids[ids.size() - 1], id)
		ids.append(id)
	return ids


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


## Corners: arms sorted around the cluster center; the right side of one arm
## joins the left of the next (dead end: left with right).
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
		if arms.size() == 1:
			graph.connect_nodes(arms[0][2], arms[0][3])
			continue
		for k: int in arms.size():
			var nxt: Array = arms[(k + 1) % arms.size()]
			graph.connect_nodes(arms[k][3], nxt[2])
