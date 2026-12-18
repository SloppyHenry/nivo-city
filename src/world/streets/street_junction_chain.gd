class_name StreetJunctionChain
extends RefCounted
## Stations of the curb/sidewalk sweep along a junction outline run ([StreetJunctionMesh]).

## Sidewalks narrower than this (m) end instead of tapering further.
const MIN_WALK := 0.5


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


## Blend factor 0..1 per station: the profile of the first end holds up to the first
## turning vertex, the second end's from the last one on; in between by arc length.
static func blend(ring: PackedVector2Array, chain: PackedInt32Array) -> PackedFloat64Array:
	var n := chain.size()
	var acc := PackedFloat64Array([0.0])
	for q: int in range(1, n):
		acc.append(acc[q - 1] + ring[chain[q - 1]].distance_to(ring[chain[q]]))
	var first := n - 1
	var last := 0
	for q: int in range(1, n - 1):
		var d1 := ring[chain[q]] - ring[chain[q - 1]]
		var d2 := ring[chain[q + 1]] - ring[chain[q]]
		if absf(d1.angle_to(d2)) > deg_to_rad(1.0):
			first = mini(first, q)
			last = maxi(last, q)
	var out := PackedFloat64Array()
	for q: int in n:
		if last <= first:
			out.append(0.0 if q <= n / 2 else 1.0)
		else:
			out.append(clampf((acc[q] - acc[first]) / maxf(acc[last] - acc[first], 1e-6), 0.0, 1.0))
	return out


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


## Sidewalk width at blend [f] between the run's ends ([method end_profiles]): narrower
## than [constant MIN_WALK] means none (the sidewalk ends at one station, no taper slivers).
static func walk_at(ends: Array, f: float) -> float:
	var w := lerpf(ends[1], ends[3], f)
	return w if w >= MIN_WALK else 0.0


## Signed area (> 0: counterclockwise in x/z as plane coordinates).
static func area_signed(poly: PackedVector2Array) -> float:
	var o := poly[0]
	var sum := 0.0
	for i: int in poly.size():
		sum += (poly[i] - o).cross(poly[(i + 1) % poly.size()] - o)
	return sum * 0.5
