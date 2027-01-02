class_name StreetJunctionMesh
extends RefCounted
## Surfaces of one junction cluster without cutting the arms: every arm ends in a mouth
## (its cross-section at the cutback), the roadway outline of the cluster runs through
## exactly these mouth points, and between two mouths the curb and sidewalk profile
## ([StreetSweep]) is swept along the outline. Arm ribbons and junction meet in
## identical vertices and heights.

## Mouth points closer than this snap onto the outline vertex (m).
const SNAP := 0.02
## Largest angle per fan station around convex outline corners (degrees).
const FAN_STEP_DEG := 15.0
## Outline points closer than this to the line through their neighbors are not corners (m).
const FLAT := 0.002
## Largest miter scale at reflex corners (the fold takes over beyond).
const MAX_MITER := 20.0


## One arm end: center [p], ends [a] (left of the edge direction) and [b], their
## outward normals, height and class.
class Mouth:
	extends RefCounted
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	var na := Vector2.ZERO
	var nb := Vector2.ZERO
	var y := 0.0
	var cls := 0
	## Of the outer edge of its sidewalk ([StreetRim]).
	var fall := 0.0


## Builds roadway, curb and sidewalk of cluster [cl] into [meshes].
static func build(
	meshes: StreetMesher.MeshSet, graph: StreetGraph, cl: StreetJunction.Cluster, jd: Dictionary
) -> void:
	var mouths := mouths_of(graph, cl, jd)
	for poly: PackedVector2Array in _untangled(cl.asphalt):
		var ring := outline(poly, mouths)
		var tags := _snap(ring, mouths)
		var ys := _heights(graph, cl, ring, tags, mouths)
		_roadway(meshes.asphalt, ring, ys)
		for chain: PackedInt32Array in _chains(ring, tags):
			_sweep(meshes, ring, ys, chain, tags, mouths, cl.hull)


## Outline [param poly] ready for the sweep: runs whose sidewalk changes its width get
## stations every [constant StreetJunctionChain.WALK_STEP] m on their straight pieces.
static func outline(poly: PackedVector2Array, mouths: Array) -> PackedVector2Array:
	var ring := StreetPolygons.clean(poly)
	var tags := _snap(ring, mouths)
	var parts := {}
	for chain: PackedInt32Array in _chains(ring, tags):
		var ends := StreetJunctionChain.end_profiles(chain, tags, mouths)
		if absf(ends[1] - ends[3]) > 1e-3:
			for q: int in chain.size() - 1:
				var len := ring[chain[q]].distance_to(ring[chain[q + 1]])
				parts[chain[q]] = ceili(len / StreetJunctionChain.WALK_STEP)
	if parts.is_empty():
		return ring
	var out := PackedVector2Array()
	for j: int in ring.size():
		var n: int = parts.get(j, 1)
		for k: int in maxi(n, 1):
			out.append(ring[j].lerp(ring[(j + 1) % ring.size()], float(k) / maxi(n, 1)))
	return out


## Counterclockwise outlines without self-crossings (a fillet computed along the straight
## arm direction can poke past the mouth of a curved arm).
static func _untangled(polys: Array) -> Array:
	var out: Array = []
	for poly: PackedVector2Array in polys:
		if poly.size() < 3 or Geometry2D.is_polygon_clockwise(poly):
			continue
		for part: PackedVector2Array in Geometry2D.offset_polygon(
			poly, 0.001, Geometry2D.JOIN_MITER
		):
			if part.size() >= 3 and not Geometry2D.is_polygon_clockwise(part):
				out.append(part)
	return out


## Mouths of all arms of the cluster that keep their own ribbon.
static func mouths_of(graph: StreetGraph, cl: StreetJunction.Cluster, jd: Dictionary) -> Array:
	var out: Array = []
	for n: int in cl.nodes:
		var cut: Dictionary = jd.get(n, {}).get("pull_sw", {})
		for i: int in cut:
			if cl.absorbed.has(i) or cl.inner.has(i):
				continue
			var e := graph.edges[i]
			var len := StreetMesher.path_length(e.points)
			var s: float = cut[i] if e.a == n else len - float(cut[i])
			var at := StreetMesher.point_at(e.points, s)
			var p: Vector3 = at[0]
			var left := Vector2(-at[1].y, at[1].x)
			var half := StreetGraph.road_half(e.cls)
			var m := Mouth.new()
			m.a = Vector2(p.x, p.z) + left * half
			m.b = Vector2(p.x, p.z) - left * half
			m.na = left
			m.nb = -left
			m.y = p.y + StreetMesher.Y_OFFSET
			m.cls = e.cls
			m.fall = StreetRim.fall_at(graph, p, e.cls)
			out.append(m)
	return out


## Per outline vertex: -1, or 2 * mouth index (+1 for its b end). Snaps the vertex.
static func _snap(ring: PackedVector2Array, mouths: Array) -> PackedInt32Array:
	var tags := PackedInt32Array()
	tags.resize(ring.size())
	tags.fill(-1)
	for j: int in ring.size():
		for k: int in mouths.size():
			var m: Mouth = mouths[k]
			for end: int in 2:
				var q: Vector2 = m.a if end == 0 else m.b
				if ring[j].distance_to(q) < SNAP:
					ring[j] = q
					tags[j] = 2 * k + end
	return tags


static func _heights(
	graph: StreetGraph,
	cl: StreetJunction.Cluster,
	ring: PackedVector2Array,
	tags: PackedInt32Array,
	mouths: Array
) -> PackedFloat64Array:
	var ys := StreetCluster.heights_at(graph, cl, ring)
	for j: int in ring.size():
		if tags[j] >= 0:
			ys[j] = (mouths[tags[j] / 2] as Mouth).y
		else:
			ys[j] += StreetMesher.Y_OFFSET
	return ys


static func _roadway(
	surf: StreetMesher.Surface, ring: PackedVector2Array, ys: PackedFloat64Array
) -> void:
	var keep := _corners(ring)
	var flat := PackedVector2Array()
	for j: int in keep:
		flat.append(ring[j])
	var idx: PackedInt32Array = ClassDB.class_call_static(
		StreetSweep.NATIVE, &"improve", flat, Geometry2D.triangulate_polygon(flat)
	)
	for t: int in range(0, idx.size(), 3):
		var v: Array[Vector3] = []
		for q: int in 3:
			var j := keep[idx[t + q]]
			v.append(Vector3(ring[j].x, ys[j], ring[j].y))
		if absf(StreetMesher.Surface.turn(v[0], v[1], v[2])) > 1e-6:
			surf.add_tri(v[0], v[1], v[2])


## Outline vertices that are real corners: a vertex is left out while it and all others left
## out since the last kept one lie within [constant FLAT] of the line to the next vertex.
## Those only carry the curb and stay out of the triangulation.
static func _corners(ring: PackedVector2Array) -> PackedInt32Array:
	var keep := PackedInt32Array()
	var n := ring.size()
	var last := n - 1
	for j: int in n:
		if not _straight(ring, last, j, (j + 1) % n):
			keep.append(j)
			last = j
	return keep if keep.size() >= 3 else PackedInt32Array(range(n))


## Do all vertices after [param last] up to [param j] lie on the line from it to [param next]?
static func _straight(ring: PackedVector2Array, last: int, j: int, next: int) -> bool:
	var a := ring[last]
	var d := ring[next] - a
	if d.length() < 1e-6:
		return false
	var q := (last + 1) % ring.size()
	while true:
		if absf(d.cross(ring[q] - a)) / d.length() > FLAT:
			return false
		if q == j:
			return true
		q = (q + 1) % ring.size()
	return true


## Vertex index runs between mouth edges (an edge whose two ends are the two ends of one
## mouth). A ring without mouths is one closed run.
static func _chains(ring: PackedVector2Array, tags: PackedInt32Array) -> Array:
	var n := ring.size()
	var mouth_edge := func(j: int) -> bool:
		var t0 := tags[j]
		var t1 := tags[(j + 1) % n]
		return t0 >= 0 and t1 >= 0 and t0 / 2 == t1 / 2 and t0 != t1
	var start := -1
	for j: int in n:
		if mouth_edge.call(j):
			start = (j + 1) % n
			break
	var out: Array = []
	if start < 0:
		var all := PackedInt32Array(range(n))
		all.append(0)
		out.append(all)
		return out
	var cur := PackedInt32Array([start])
	for q: int in range(1, n + 1):
		var j := (start + q) % n
		var prev := (start + q - 1) % n
		if mouth_edge.call(prev):
			if cur.size() >= 2:
				out.append(cur)
			cur = PackedInt32Array()
		cur.append(j)
	if cur.size() >= 2:
		out.append(cur)
	return out


## Curb and sidewalk along one outline run.
static func _sweep(
	meshes: StreetMesher.MeshSet,
	ring: PackedVector2Array,
	ys: PackedFloat64Array,
	chain: PackedInt32Array,
	tags: PackedInt32Array,
	mouths: Array,
	hull: Array
) -> void:
	var sign := 1.0 if StreetJunctionChain.area_signed(ring) > 0.0 else -1.0
	var ends := StreetJunctionChain.end_profiles(chain, tags, mouths)
	var walks := StreetJunctionChain.walks(ring, chain, ends, sign, hull)
	var falls := StreetJunctionChain.falls(chain, tags, mouths)
	var done := 0
	var st := PackedFloat64Array()
	for q: int in chain.size():
		if q > 0:
			done = StreetJunctionChain.lower(st, done, falls[q - 1])
		var j := chain[q]
		var s := maxf(ends[0], ends[2])
		var w := walks[q]
		var b := ring[j]
		if tags[j] >= 0 and (q == 0 or q == chain.size() - 1):
			var m: Mouth = mouths[tags[j] / 2]
			var n: Vector2 = m.na if tags[j] % 2 == 0 else m.nb
			var along := Vector2(-n.y, n.x) * sign
			var next := ring[chain[1]] - b if q == 0 else b - ring[chain[q - 1]]
			StreetJunctionChain.mouth(st, b, ys[j], along, next.normalized(), q == 0, sign, s, w)
			continue
		var d1 := (b - ring[chain[q - 1]]).normalized() if q > 0 else Vector2.ZERO
		var d2 := (ring[chain[q + 1]] - b).normalized() if q < chain.size() - 1 else d1
		if d1 == Vector2.ZERO:
			d1 = d2
		StreetJunctionChain.corner(st, b, ys[j], d1, d2, sign, s, w)
	StreetJunctionChain.lower(st, done, falls[falls.size() - 1])
	StreetSweep.emit(meshes, st)
