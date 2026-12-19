class_name StreetTurnRoom
extends RefCounted
## Junction areas follow the turn paths: every turn path of the [LaneNet]
## sweeps a strip of car width plus margin, and the strips are added to the
## asphalt of its cluster. Sidewalk and curb give way there; where sidewalk or
## curb was before, a new curb runs along the widened edge. Runs once per graph
## (marker in the junction cache), before meshing and markings.

## Half the swept strip: half car width plus margin to the curb (m).
const HALF_SWEEP := 1.25
## Key in [member StreetGraph.junction_cache] marking a widened graph.
const DONE := "turn_room"
## Sidewalk width (m) at the outer edge that the sweeps never take.
const MIN_WALK := 3.0
## Width (m) of the hull edge strip that tells real sidewalk from islands.
const EDGE_PROBE := 0.2


## Widens the asphalt of all clusters by the swept turn paths.
static func apply(graph: StreetGraph, plan: StreetPlanData) -> void:
	StreetJunction.clusters(graph)
	var cache := StreetJunction.cache_of(graph)
	if cache.has(DONE):
		return
	cache[DONE] = true
	if StreetSweep.active(graph):
		return  # Swept junctions keep their exact outline (corner fillets give the room).
	var sweeps := sweeps_by_cluster(graph, plan)
	var list := StreetJunction.clusters(graph)
	for idx: int in sweeps:
		widen(list[idx], trim(graph, list[idx], sweeps[idx]))


## Cluster index -> swept polygons of its turn paths.
static func sweeps_by_cluster(graph: StreetGraph, plan: StreetPlanData) -> Dictionary:
	var net := LaneNet.build(graph, plan, null)
	var base := graph.nodes.size()
	var out := {}
	for p: LaneNet.Piece in net.pieces:
		if p.src < 0 or p.group < base or p.points.size() < 2:
			continue
		var line := PackedVector2Array()
		for q: Vector3 in p.points:
			line.append(Vector2(q.x, q.z))
		var polys: Array = out.get(p.group - base, [])
		polys.append_array(
			Geometry2D.offset_polyline(line, HALF_SWEEP, Geometry2D.JOIN_ROUND, Geometry2D.END_BUTT)
		)
		out[p.group - base] = polys
	return out


## Cuts the swept strips off at the arms' cutback lines: beyond them lie the
## edge ribbons, and a butt end poking a few cm over the line would leave
## jagged slivers that break the clipping of the ribbons.
static func trim(graph: StreetGraph, cl: StreetJunction.Cluster, sweeps: Array) -> Array:
	var jd := StreetJunction.junction_data(graph)
	var gone := StreetJunction.absorbed(graph)
	var beyond: Array = []
	for n: int in cl.nodes:
		var shape: StreetNodeShape = jd[n]["shape"]
		for k: int in shape.arms.size():
			var arm: Dictionary = shape.arms[k]
			if not gone.has(arm["i"]):
				var c: float = shape.cuts[k]
				var e := graph.edges[arm["i"]]
				var other: int = e.b if e.a == n else e.a
				var end: float = (
					float(arm["len"]) - float(jd.get(other, {}).get("pull", {}).get(arm["i"], 0.0))
				)
				var w := float(arm["band"]) + StreetRules.CURB_WIDTH
				beyond.append(
					StreetJunction.rect(shape.center, arm["dir"], c, maxf(c + 0.1, end), w)
				)
	beyond.append_array(edge_ring(cl.hull, MIN_WALK + StreetRules.CURB_WIDTH))
	return StreetPolygons.subtract(StreetPolygons.union(sweeps), beyond)


## Strip of width [w] along the inside of the outline [hull] (hole-free parts).
static func edge_ring(hull: Array, w: float) -> Array:
	var inner: Array = []
	for poly: PackedVector2Array in hull:
		inner.append_array(Geometry2D.offset_polygon(poly, -w, Geometry2D.JOIN_MITER))
	return StreetPolygons.subtract(hull, inner)


## Paved leftovers (sidewalk/curb minus [road]) that don't reach the hull
## edge: islands between the sweeps, they become roadway.
static func islands(cl: StreetJunction.Cluster, road: Array) -> Array:
	var edge := edge_ring(cl.hull, EDGE_PROBE)
	var out: Array = []
	for part: PackedVector2Array in StreetPolygons.subtract(
		StreetPolygons.union(cl.sidewalk + cl.curb), road
	):
		var touches := false
		for e: PackedVector2Array in edge:
			if not Geometry2D.intersect_polygons(part, e).is_empty():
				touches = true
				break
		if not touches:
			out.append(part)
	return out


## Adds [sweeps] to the asphalt of [cl] and moves sidewalk and curb back.
static func widen(cl: StreetJunction.Cluster, sweeps: Array) -> void:
	var road := StreetPolygons.drop_rests(StreetPolygons.union(cl.asphalt + sweeps))
	if _area(road) <= _area(cl.asphalt) + StreetPolygons.CLIP_REST:
		return
	var holes := islands(cl, road)
	if not holes.is_empty():
		road = StreetPolygons.drop_rests(StreetPolygons.union(road + holes))
	var paved: Array = cl.curb + cl.sidewalk
	var ring: Array = []
	for poly: PackedVector2Array in road:
		ring.append_array(
			Geometry2D.offset_polygon(poly, StreetRules.CURB_WIDTH, Geometry2D.JOIN_ROUND)
		)
	var curb_band: Array = []
	for r: PackedVector2Array in StreetPolygons.subtract(StreetPolygons.union(ring), road):
		for s: PackedVector2Array in paved:
			curb_band.append_array(Geometry2D.intersect_polygons(r, s))
	var walk := StreetPolygons.subtract(cl.sidewalk, road + curb_band)
	var curb := StreetPolygons.subtract(StreetPolygons.union(cl.curb + curb_band), road)
	for polys: Array in [road, walk, curb]:
		for poly: PackedVector2Array in polys:
			if StreetPolygons.triangles(poly).is_empty():
				return  # keep the old areas rather than leave holes
	# In place: the junction data of the nodes share these arrays.
	_assign(cl.asphalt, road)
	_assign(cl.sidewalk, walk)
	_assign(cl.curb, curb)


static func _assign(target: Array, values: Array) -> void:
	target.clear()
	target.append_array(values)


static func _area(polys: Array) -> float:
	var sum := 0.0
	for poly: PackedVector2Array in polys:
		sum += StreetPolygons.area(poly)
	return sum
