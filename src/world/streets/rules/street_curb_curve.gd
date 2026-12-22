class_name StreetCurbCurve
extends RefCounted
## Curb line between two arm mouths of a swept junction as one smooth curve: it leaves the
## first mouth and reaches the second one in the direction of their roadway edges. Corners
## become circular arcs, nearly straight runs with a sideways shift an S-curve. The flatter
## the turn, the larger the radius: a flat turn rounded with a corner radius looks like a
## kink.

## Up to this turn (radians) the whole run is one S-curve instead of a corner.
const FLAT_TURN := 0.2
## A flat corner gets the radius that moves the curb this far (m) off its tip; the second
## value applies where neither arm has a sidewalk (houses stand close to the roadway).
const SOFT_CUT := 1.5
const SOFT_CUT_BARE := 0.4
## Longest tangent (m) of an arc at flat turns ([constant SOFT_DEG]) and at sharp ones
## ([constant SHARP_DEG]).
const SOFT_TANGENT := 18.0
const SHARP_TANGENT := 10.0
const SOFT_DEG := 30.0
## From this turn on the corner radius of the classes applies: it no longer looks like a
## kink there, and a larger one would push the sidewalk into the houses at the corner.
const SOFT_END_DEG := 42.0
const SHARP_DEG := 65.0
## Largest turn between two curve points (degrees) and their largest spacing (m).
const STEP_DEG := 5.0
const STEP_M := 2.0
## Runs that leave the straight line by less than this slope stay straight.
const STRAIGHT := 0.005
## Kinks of a merged outline above this turn (degrees) are rounded over up to
## [constant REACH] m of the outline on both sides ([method smooth_ring]).
const KINK_DEG := 7.0
const REACH := 6.0


## Longest tangent for a corner turning by [param turn] (radians, positive).
static func max_tangent(turn: float) -> float:
	var f := smoothstep(deg_to_rad(SOFT_DEG), deg_to_rad(SHARP_DEG), turn)
	return lerpf(SOFT_TANGENT, SHARP_TANGENT, f)


## Corner radius for a turn of [param turn] radians with the corner radius [param base] of
## the class pair; [param walks]: at least one arm has a sidewalk.
static func radius(turn: float, base: float, walks: bool) -> float:
	var cut := SOFT_CUT if walks else SOFT_CUT_BARE
	cut *= 1.0 - smoothstep(deg_to_rad(SOFT_DEG), deg_to_rad(SOFT_END_DEG), turn)
	var soft := cut / maxf(1.0 / cos(minf(turn, 3.0) * 0.5) - 1.0, 1e-4)
	var r := maxf(base, soft)
	return maxf(minf(r, max_tangent(turn) / tan(turn * 0.5)), 0.05)


## Points strictly between [param p0] and [param p1]; [param d0] and [param d1]: travel
## directions there (unit), [param r]: wanted corner radius.
static func between(
	p0: Vector2, d0: Vector2, p1: Vector2, d1: Vector2, r: float
) -> PackedVector2Array:
	var turn := absf(d0.angle_to(d1))
	if p0.distance_to(p1) < 0.05:
		return PackedVector2Array()
	var den := d0.cross(d1)
	if turn < FLAT_TURN or absf(den) < 1e-6:
		return _s_curve(p0, d0, p1, d1)
	var a := (p1 - p0).cross(d1) / den
	var b := (p1 - p0).cross(d0) / den
	var tip := p0 + d0 * a
	b = -b if (p1 - tip).dot(d1) * b < 0.0 else b
	if a < 0.05 or b < 0.05:
		return _s_curve(p0, d0, p1, d1)
	var t := minf(minf(a, b), r * tan(turn * 0.5))
	return _arc(tip - d0 * t, d0, d0.angle_to(d1), t / tan(turn * 0.5))


## Arc from [param p] in direction [param d], turning by [param turn] radians.
static func _arc(p: Vector2, d: Vector2, turn: float, r: float) -> PackedVector2Array:
	var side := Vector2(-d.y, d.x) * signf(turn)
	var c := p + side * r
	var n := maxi(3, ceili(absf(turn) / deg_to_rad(STEP_DEG)))
	n = maxi(n, ceili(absf(turn) * r / STEP_M))
	var out := PackedVector2Array()
	for k: int in n + 1:
		out.append(c - side.rotated(turn * float(k) / n) * r)
	return out


## Cubic curve from mouth to mouth (tangent at both ends).
static func _s_curve(p0: Vector2, d0: Vector2, p1: Vector2, d1: Vector2) -> PackedVector2Array:
	var len := p0.distance_to(p1)
	var out := PackedVector2Array()
	var chord := (p1 - p0) / len
	if absf(chord.cross(d0)) < STRAIGHT and absf(chord.cross(d1)) < STRAIGHT:
		return out
	var c0 := p0 + d0 * len * 0.4
	var c1 := p1 - d1 * len * 0.4
	var turns := absf(d0.angle_to(chord)) + absf(chord.angle_to(d1))
	var n := clampi(ceili(turns * 4.0 / deg_to_rad(STEP_DEG)), 4, maxi(4, ceili(len)))
	for k: int in range(1, n):
		out.append(p0.bezier_interpolate(c0, c1, p1, float(k) / n))
	return out


## Rounds the kinks left in a closed outline [param ring] (where two merged outlines cross
## or a turning circle meets a corner). [param fixed]: per vertex true for mouth points,
## they stay; a rounding never reaches past them.
static func smooth_ring(ring: PackedVector2Array, fixed: Array[bool]) -> PackedVector2Array:
	var n := ring.size()
	var kinks: Array[int] = []
	for j: int in n:
		if not fixed[j] and absf(_turn_at(ring, j)) > deg_to_rad(KINK_DEG):
			kinks.append(j)
	if kinks.is_empty():
		return ring
	var gone := {}
	var into := {}
	for j: int in kinks:
		var back := _walk(ring, fixed, kinks, j, -1)
		var ahead := _walk(ring, fixed, kinks, j, 1)
		if back["len"] < 0.1 or ahead["len"] < 0.1:
			continue
		var p0: Vector2 = back["at"]
		var p1: Vector2 = ahead["at"]
		var pts := PackedVector2Array([p0])
		pts.append_array(between(p0, -back["dir"], p1, ahead["dir"], INF))
		pts.append(p1)
		for q: int in back["passed"] + ahead["passed"]:
			gone[q] = true
		gone[j] = true
		into[j] = pts
	var out := PackedVector2Array()
	for j: int in n:
		if into.has(j):
			out.append_array(into[j])
		elif not gone.has(j):
			out.append(ring[j])
	return out


static func _turn_at(ring: PackedVector2Array, j: int) -> float:
	var n := ring.size()
	var d0 := ring[j] - ring[(j + n - 1) % n]
	var d1 := ring[(j + 1) % n] - ring[j]
	return d0.angle_to(d1)


## Walks from kink [param j] along the outline (step [param dir]) up to [constant REACH] m,
## half way to the next kink or to the next fixed vertex: end point, direction there (as
## walked), length and the vertices passed.
static func _walk(
	ring: PackedVector2Array, fixed: Array[bool], kinks: Array[int], j: int, dir: int
) -> Dictionary:
	var n := ring.size()
	var free := 0.0
	var q := j
	var shared := false
	while free < REACH * 2.0:
		var next := (q + dir + n) % n
		free += ring[q].distance_to(ring[next])
		q = next
		if fixed[q] or q == j:
			break
		if kinks.has(q):
			shared = true
			break
	var want := minf(REACH, free * 0.5 if shared else free)
	var passed: Array[int] = []
	var run := 0.0
	q = j
	while true:
		var next := (q + dir + n) % n
		var d := ring[next] - ring[q]
		if run + d.length() >= want - 1e-4 or fixed[next]:
			var at := ring[q] + d.normalized() * minf(want - run, d.length())
			return {"at": at, "dir": d.normalized(), "len": want, "passed": passed}
		run += d.length()
		passed.append(next)
		q = next
	return {}
