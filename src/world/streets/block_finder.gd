class_name BlockFinder
extends RefCounted
## Blocks of the planar car graph: faces via halfedge walk (rightmost
## turn; inner faces have positive area), every edge offset inward by its
## half band width (roadway + sidewalk, [StreetGraph.band_half]).
## The outer face is clipped to the city square as an
## edge block ([Block.outer]), so blocks + street bands cover the map.
## Pure data, no nodes.

## Blocks below this area (m²) are discarded.
const MIN_BLOCK_AREA: float = 30.0

const TWO_PI: float = 6.283185307179586


## Ein Block: geschrumpftes Face-Polygon.
class Block:
	extends RefCounted
	## Corner points in the xz plane (CCW).
	var polygon: PackedVector2Array = PackedVector2Array()
	## Area in m².
	var area: float = 0.0
	## Name of the area ([StreetPlanData.Area]) at the centroid.
	var area_name: String = ""
	## Mean terrain height at the corners.
	var base_height: float = 0.0
	## true for the outer face (edge strip outside the graph).
	var outer: bool = false
	## Times-Square-Insel ([BlockIslands]): Modellname, leer = normaler Block.
	var island: String = ""
	## Islands: sharpest corner (anchor point of the model) and its angle (degrees).
	var tip: Vector2 = Vector2.ZERO
	var tip_angle: float = 180.0


## Largest distance of a block to an area rectangle (m).
const AREA_REACH := 30.0


## All blocks of car graph [graph]; areas from [plan], heights from [ground].
static func find(graph: StreetGraph, plan: StreetPlanData, ground: GroundHeight) -> Array[Block]:
	_bands = StreetBandBoxes.new(graph)
	var blocks: Array[Block] = []
	var half := plan.half_extent
	for face: Dictionary in _faces(graph):
		var outer: bool = face["signed"] < 0.0
		if not outer and absf(face["signed"]) < MIN_BLOCK_AREA:
			continue
		var block := _shrink_face(graph, face, outer)
		if block == null:
			continue
		if outer:
			block.polygon = _clip_rect(block.polygon, Rect2(-half, -half, half * 2.0, half * 2.0))
			block.area = absf(_shoelace(block.polygon))
			block.outer = true
		if block.area < 1e-6:
			continue
		block.area_name = _area_name(plan, _centroid(block.polygon))
		block.base_height = _mean_height(block.polygon, ground)
		blocks.append(block)
	_bands = null
	blocks = BlockPlazaCut.apply(blocks, plan, graph)
	BlockIslands.classify(blocks, graph)
	return blocks


## All faces of the graph as {"nodes": Array[int], "edges": Array[int],
## "signed": float} (node sequence of the walk, signed = shoelace of the area).
static func _faces(graph: StreetGraph) -> Array:
	if ClassDB.class_exists(&"BlockFinderNative"):
		var n_xz := PackedVector2Array()
		n_xz.resize(graph.nodes.size())
		for i: int in graph.nodes.size():
			n_xz[i] = Vector2(graph.nodes[i].x, graph.nodes[i].z)
		var e_ab := PackedInt32Array()
		e_ab.resize(graph.edges.size() * 2)
		for i: int in graph.edges.size():
			e_ab[i * 2] = graph.edges[i].a
			e_ab[i * 2 + 1] = graph.edges[i].b
		return ClassDB.class_call_static(&"BlockFinderNative", &"extract_faces", n_xz, e_ab)
	var he_count := graph.edges.size() * 2
	var he_from: Array[int] = []
	var he_edge: Array[int] = []
	var he_angle: Array[float] = []
	var out_he := {}
	for i: int in graph.edges.size():
		var e := graph.edges[i]
		for k in 2:
			var id := i * 2 + k
			var a: int = e.a if k == 0 else e.b
			var b: int = e.b if k == 0 else e.a
			he_from.append(a)
			he_edge.append(i)
			var d := Vector2(
				graph.nodes[b].x - graph.nodes[a].x, graph.nodes[b].z - graph.nodes[a].z
			)
			he_angle.append(atan2(d.y, d.x))
			if not out_he.has(a):
				out_he[a] = []
			out_he[a].append(id)
	var visited := PackedByteArray()
	visited.resize(he_count)
	var faces: Array = []
	for start in he_count:
		if visited[start]:
			continue
		var nodes: Array[int] = []
		var edges: Array[int] = []
		var cur := start
		for _guard in he_count + 1:
			visited[cur] = 1
			nodes.append(he_from[cur])
			edges.append(he_edge[cur])
			cur = _next_he(cur, he_from, he_angle, out_he)
			if cur == start:
				break
		var poly := PackedVector2Array()
		for n: int in nodes:
			poly.append(Vector2(graph.nodes[n].x, graph.nodes[n].z))
		faces.append({"nodes": nodes, "edges": edges, "signed": _shoelace(poly)})
	return faces


## Next halfedge in the face walk: at node to(cur) the edge with the
## smallest clockwise turn from the reverse direction (the own reverse edge
## counts as a full turn, so degree-1 nodes keep going).
static func _next_he(
	cur: int, he_from: Array[int], he_angle: Array[float], out_he: Dictionary
) -> int:
	var v: int = he_from[cur ^ 1]
	var back := he_angle[cur] + PI
	var best := -1
	var best_turn := TWO_PI + 1.0
	for g: int in out_he.get(v, []):
		var turn := wrapf(back - he_angle[g], 0.0, TWO_PI)
		if turn < 1e-6:
			turn = TWO_PI
		if turn < best_turn:
			best_turn = turn
			best = g
	return best


## Face offset by band_half per edge (intersection of the offset lines at every
## corner, then push-out from other street bands). Inner faces (CCW)
## shrink inward with [flip]=false, the outer face (CW) with [flip]=true
## outward. null for a degenerate area.
static func _shrink_face(graph: StreetGraph, face: Dictionary, flip: bool = false) -> Block:
	var nodes: Array = face["nodes"]
	var edges: Array = face["edges"]
	var n := nodes.size()
	var s := -1.0 if flip else 1.0
	var pts := PackedVector2Array()
	for i: int in n:
		pts.append(Vector2(graph.nodes[nodes[i]].x, graph.nodes[nodes[i]].z))
	var out := PackedVector2Array()
	var prev_e: int = edges[n - 1]
	for i: int in n:
		var cur_e: int = edges[i]
		var b_prev := StreetGraph.band_half(graph.edges[prev_e].cls) * s
		var b_cur := StreetGraph.band_half(graph.edges[cur_e].cls) * s
		var corner := _offset_corner(pts, i, b_prev, b_cur)
		out.append(_push_out(corner, graph))
		prev_e = cur_e
	var block := Block.new()
	block.polygon = out
	block.area = absf(_shoelace(out))
	if block.area < 1e-6:
		return null
	return block


## Offset corner at pts[i]: intersection of the lines of both edges offset inward
## by [b_prev]/[b_cur] (left of the edge direction, the face is CCW).
static func _offset_corner(pts: PackedVector2Array, i: int, b_prev: float, b_cur: float) -> Vector2:
	var n := pts.size()
	var p := pts[i]
	var p0 := pts[(i - 1 + n) % n]
	var p1 := pts[(i + 1) % n]
	var d_prev := (p - p0).normalized()
	var d_cur := (p1 - p).normalized()
	var n_cur := Vector2(-d_cur.y, d_cur.x)
	var a_prev := p0 + Vector2(-d_prev.y, d_prev.x) * b_prev
	var a_cur := p + n_cur * b_cur
	var denom := d_prev.x * d_cur.y - d_prev.y * d_cur.x
	if absf(denom) < 1e-9:
		return a_cur
	var t: float = ((a_cur - a_prev).x * d_cur.y - (a_cur - a_prev).y * d_cur.x) / denom
	t = clampf(t, -50.0 * maxf(b_prev, b_cur), 50.0 * maxf(b_prev, b_cur))
	return a_prev + d_prev * t


## Pushes [q] out of all street bands (offset tips reaching into tight
## junctions): closer than band_half to an edge -> onto its band edge.
## Band pre-test, only set during [method find].
static var _bands: StreetBandBoxes = null


static func _push_out(q: Vector2, graph: StreetGraph) -> Vector2:
	var p := q
	if _min_gap(p, graph) >= -0.01:
		return p
	for _pass in 60:
		var worst := -1
		var worst_gap := -0.01
		var worst_at := Vector2.ZERO
		for i: int in graph.edges.size():
			if _bands != null and _bands.far(p, i):
				continue
			var e := graph.edges[i]
			var b := StreetGraph.band_half(e.cls)
			var at := StreetGraph.closest_point_on_polyline(p, e.points)
			var gap := p.distance_to(at[0]) - b
			if gap < worst_gap:
				worst_gap = gap
				worst = i
				worst_at = at[0]
		if worst < 0:
			break
		var n: Vector2 = p - worst_at
		if n.length_squared() < 1e-9:
			n = Vector2(0, -1)
		p = worst_at + n.normalized() * StreetGraph.band_half(graph.edges[worst].cls)
	return p


## Smallest distance minus band_half over all edges (negative = inside the band).
static func _min_gap(p: Vector2, graph: StreetGraph) -> float:
	var worst := 1e9
	for i: int in graph.edges.size():
		if _bands != null and _bands.far(p, i):
			continue
		var e := graph.edges[i]
		var b := StreetGraph.band_half(e.cls)
		var at := StreetGraph.closest_point_on_polyline(p, e.points)
		worst = minf(worst, p.distance_to(at[0]) - b)
	return worst


## Clips the polygon to [rect] via Sutherland-Hodgman.
static func _clip_rect(poly: PackedVector2Array, rect: Rect2) -> PackedVector2Array:
	var out := poly
	out = _clip_halfplane(out, Vector2(1, 0), rect.position.x)
	out = _clip_halfplane(out, Vector2(-1, 0), -rect.end.x)
	out = _clip_halfplane(out, Vector2(0, 1), rect.position.y)
	out = _clip_halfplane(out, Vector2(0, -1), -rect.end.y)
	return out


## Clips to the half plane dot(p, n) >= [d].
static func _clip_halfplane(poly: PackedVector2Array, n: Vector2, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var m := poly.size()
	if m == 0:
		return out
	for i in m:
		var a := poly[i]
		var b := poly[(i + 1) % m]
		var da := a.dot(n) - d
		var db := b.dot(n) - d
		if da >= 0.0:
			out.append(a)
		if (da >= 0.0) != (db >= 0.0):
			out.append(a.lerp(b, da / (da - db)))
	return out


## Signed area (shoelace), positive = CCW.
static func _shoelace(poly: PackedVector2Array) -> float:
	var sum := 0.0
	for i: int in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		sum += a.x * b.y - b.x * a.y
	return sum * 0.5


## Centroid (mean of the corners) in the xz plane.
static func _centroid(poly: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for p: Vector2 in poly:
		c += p
	return c / float(poly.size())


## Name of the area whose outline contains [c] (regions outside the square),
## otherwise whose rectangle contains [c]; otherwise the nearest rectangle up to [AREA_REACH] m
## away, farther out (motorway, countryside) empty.
static func _area_name(plan: StreetPlanData, c: Vector2) -> String:
	for a: StreetPlanData.Area in plan.areas:
		if not a.polygon.is_empty() and Geometry2D.is_point_in_polygon(c, a.polygon):
			return a.name
	var best := ""
	var best_d := AREA_REACH
	for a: StreetPlanData.Area in plan.areas:
		if not a.polygon.is_empty():
			continue
		var d := c.distance_to(c.clamp(a.rect.position, a.rect.end))
		if d < best_d:
			best_d = d
			best = a.name
	return best


## Mean terrain height at the corners.
static func _mean_height(poly: PackedVector2Array, ground: GroundHeight) -> float:
	var sum := 0.0
	for p: Vector2 in poly:
		sum += ground.height_at(p.x, p.y)
	return sum / float(poly.size())
