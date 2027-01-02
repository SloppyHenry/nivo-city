class_name StreetJunctionChain
extends RefCounted
## Stations of the curb/sidewalk sweep along a junction outline run ([StreetJunctionMesh]).

## The sidewalk between two different widths is at most this many times the wider one.
const MAX_WALK := 1.6
## Sidewalks narrower than this (m) end instead of tapering further.
const MIN_WALK := 0.5
## Spacing of the stations along straight pieces of a run whose sidewalk changes (m).
const WALK_STEP := 1.5


## Profile scale and sidewalk width at both ends of a run: [s0, w0, s1, w1]. Ends that
## are no mouth take the other end's values (or none).
static func end_profiles(chain: PackedInt32Array, tags: PackedInt32Array, mouths: Array) -> Array:
	var out: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var ends: Array[int] = [tags[chain[0]], tags[chain[chain.size() - 1]]]
	for k: int in 2:
		var t := ends[k] if ends[k] >= 0 else ends[1 - k]
		if t >= 0:
			var cls: int = (mouths[t / 2] as StreetJunctionMesh.Mouth).cls
			out[k * 2] = StreetSweep.scale_of(cls)
			out[k * 2 + 1] = StreetSweep.walk_of(cls)
	return out


## Fall of the outer edge per station of a run: each arm keeps its own at its mouth, the corner
## between them takes the smaller one.
static func falls(
	chain: PackedInt32Array, tags: PackedInt32Array, mouths: Array
) -> PackedFloat64Array:
	var n := chain.size()
	var ends: Array[float] = [-1.0, -1.0]
	for k: int in 2:
		var t := tags[chain[k * (n - 1)]]
		if t >= 0:
			ends[k] = (mouths[t / 2] as StreetJunctionMesh.Mouth).fall
	var first := maxf(ends[0] if ends[0] >= 0.0 else ends[1], 0.0)
	var last := maxf(ends[1] if ends[1] >= 0.0 else ends[0], 0.0)
	var out := PackedFloat64Array()
	out.resize(n)
	out.fill(minf(first, last))
	out[0] = first
	out[n - 1] = last
	return out


## Gives the stations of [param st] from number [param from] on the fall [param fall]; returns
## how many there are now.
static func lower(st: PackedFloat64Array, from: int, fall: float) -> int:
	var n := st.size() / StreetSweep.STRIDE
	for i: int in range(from, n):
		st[(i + 1) * StreetSweep.STRIDE - 1] = fall
	return n


## Sidewalk width per station of a run ([param ends]: [method end_profiles]). Between two
## different widths each arm keeps its own up to the corner; there the outer edge follows
## the outer outline [param hull] of the cluster, a smooth curve from one arm's edge to the
## other's. At an arm without sidewalk that is the straight building line up to its roadway.
static func walks(
	ring: PackedVector2Array, chain: PackedInt32Array, ends: Array, sign: float, hull: Array
) -> PackedFloat64Array:
	var n := chain.size()
	var lo := minf(ends[1], ends[3])
	var hi := maxf(ends[1], ends[3])
	var out := PackedFloat64Array()
	out.resize(n)
	out.fill(hi)
	if hi - lo < 1e-3:
		return out
	out[0] = ends[1]
	out[n - 1] = ends[3]
	for q: int in range(1, n - 1):
		var b := ring[chain[q]]
		var d1 := (b - ring[chain[q - 1]]).normalized()
		var d2 := (ring[chain[q + 1]] - b).normalized()
		var t := (d1 + d2).normalized()
		var ray := Vector2(t.y, -t.x) * sign
		var reach := (hi + StreetRules.CURB_WIDTH) * MAX_WALK
		var w := INF
		for poly: PackedVector2Array in hull:
			for k: int in poly.size():
				var hit: Variant = Geometry2D.segment_intersects_segment(
					b + ray * (lo - 0.2), b + ray * reach, poly[k], poly[(k + 1) % poly.size()]
				)
				if hit != null:
					w = minf(w, b.distance_to(hit))
		if lo <= 0.0 and not _inside(hull, b + ray * (StreetRules.CURB_WIDTH + 0.05)):
			w = 0.0
		if is_inf(w):  # beyond the outline: the building line of an arm without sidewalk
			w = hi + StreetRules.CURB_WIDTH if lo > 0.0 else 0.0
		w = maxf(lo, w - StreetRules.CURB_WIDTH)
		out[q] = w if w >= MIN_WALK else 0.0
	return out


## true if [param p] lies in one of the outlines [param hull] (else the block starts there).
static func _inside(hull: Array, p: Vector2) -> bool:
	for poly: PackedVector2Array in hull:
		if Geometry2D.is_point_in_polygon(p, poly):
			return true
	return false


## Stations at an outline corner [b] between directions [d1] and [d2]; [sign] +1 for a
## counterclockwise outline. Convex corners get a fan, reflex ones a miter.
static func corner(
	st: PackedFloat64Array,
	b: Vector2,
	y: float,
	d1: Vector2,
	d2: Vector2,
	sign: float,
	s: float,
	w: float
) -> void:
	var n1 := Vector2(d1.y, -d1.x) * sign
	var n2 := Vector2(d2.y, -d2.x) * sign
	var turn := d1.cross(d2) * sign
	var ang := n1.angle_to(n2)
	if turn > 1e-6 and absf(ang) > deg_to_rad(1.0):
		var steps := ceili(absf(ang) / deg_to_rad(StreetJunctionMesh.FAN_STEP_DEG))
		for k: int in steps + 1:
			StreetSweep.station(st, b, y, n1.rotated(ang * float(k) / steps), 1.0, s, w)
		return
	var n := (n1 + n2).normalized()
	if n == Vector2.ZERO:
		n = n1
	var m := minf(1.0 / maxf(n.dot(n1), 1e-3), StreetJunctionMesh.MAX_MITER)
	StreetSweep.station(st, b, y, n, m, s, w)


## Stations at a mouth end of a run: the arm's cross-section ([along] = roadway edge
## direction there, as the run travels), plus a fan towards the run's first piece [piece]
## where the outline turns outward (turnaround circles). [first]: start of the run.
static func mouth(
	st: PackedFloat64Array,
	b: Vector2,
	y: float,
	along: Vector2,
	piece: Vector2,
	first: bool,
	sign: float,
	s: float,
	w: float
) -> void:
	var d1 := along if first else piece
	var d2 := piece if first else along
	if d1.cross(d2) * sign > 1e-6 and absf(d1.angle_to(d2)) > deg_to_rad(1.0):
		corner(st, b, y, d1, d2, sign, s, w)
	else:
		StreetSweep.station(st, b, y, Vector2(along.y, -along.x) * sign, 1.0, s, w)


## Signed area (> 0: counterclockwise in x/z as plane coordinates).
static func area_signed(poly: PackedVector2Array) -> float:
	var o := poly[0]
	var sum := 0.0
	for i: int in poly.size():
		sum += (poly[i] - o).cross(poly[(i + 1) % poly.size()] - o)
	return sum * 0.5
