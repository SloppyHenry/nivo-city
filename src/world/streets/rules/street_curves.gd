class_name StreetCurves
extends RefCounted
## Curve rules for polylines (xz, y is carried along): straight approaches at
## junctions and rounding of all kink points with the class minimum radius
## ([StreetRules.min_curve_radius]) as quadratic Bézier arcs.

## Length (m) over which the approach direction is measured (a drawn
## stroke often wobbles by centimeters on the first stretch).
const AIM_LEN := 4.0
## If the chord up to the end of the approach deviates at most this much (degrees) from that
## direction, the approach follows the chord and stays on a flat curve.
const CHORD_MAX_DEG := 12.0

## Sample spacing and height tolerance of the straight approach in m.
const APPROACH_STEP := 2.0
const APPROACH_EPS := 0.02


## Replaces the first/last [lead_a]/[lead_b] m of the polyline with a
## straight approach along the end tangent and blends it into the course over
## [constant StreetRules.BLEND_LEN] with a cubic curve
## (tangent-continuous). Edges that are too short stay unchanged.
static func straighten(pts: Array[Vector3], lead_a: float, lead_b: float) -> Array[Vector3]:
	var len := StreetMesher.path_length(pts)
	var room := len - lead_a - lead_b
	if pts.size() < 3 or room < 2.0 * StreetRules.END_CLEAR + 2.0:
		return pts
	var blend := minf(StreetRules.BLEND_LEN, room * 0.4)
	var head := _head(pts, lead_a, blend)
	var rev: Array[Vector3] = pts.duplicate()
	rev.reverse()
	var tail := _head(rev, lead_b, blend)
	var out: Array[Vector3] = head["points"].duplicate()
	var lo: float = head["end_arc"] + StreetRules.END_CLEAR
	var hi: float = len - float(tail["end_arc"]) - StreetRules.END_CLEAR
	var acc := 0.0
	for j: int in range(1, pts.size() - 1):
		acc += _flat(pts[j - 1], pts[j])
		if acc > lo and acc < hi:
			out.append(pts[j])
	var back: Array[Vector3] = tail["points"].duplicate()
	back.reverse()
	out.append_array(back)
	return out


## Start of the polyline: node, approach point at distance [lead] and blend curve
## up to the course point at [lead] + [blend]. Without approach only the node.
static func _head(pts: Array[Vector3], lead: float, blend: float) -> Dictionary:
	if lead <= 0.0:
		return {"points": [pts[0]] as Array[Vector3], "end_arc": 0.0}
	var d := _lead_dir(pts, lead)
	var y: float = StreetMesher.point_at(pts, lead)[0].y
	var p0 := Vector3(pts[0].x + d.x * lead, y, pts[0].z + d.y * lead)
	var out := _approach(pts, d, lead)
	if blend < 4.0:
		return {"points": out, "end_arc": lead}
	var target: Array = StreetMesher.point_at(pts, lead + blend)
	var p3: Vector3 = target[0]
	var t3: Vector2 = target[1]
	var k := Vector2(p3.x - p0.x, p3.z - p0.z).length() / 3.0
	var c1 := Vector3(p0.x + d.x * k, p0.y, p0.z + d.y * k)
	var c2 := Vector3(p3.x - t3.x * k, p3.y, p3.z - t3.y * k)
	# Sample densely (every BLEND_STEP m): the blend curve replaces the points of the
	# drawn arc, otherwise a curve turns into a coarse polyline.
	var n := maxi(3, ceili(k * 3.0 / StreetRules.BLEND_STEP))
	for s: int in range(1, n + 1):
		var u := float(s) / n
		var w := 1.0 - u
		out.append(
			p0 * (w * w * w) + c1 * (3.0 * w * w * u) + c2 * (3.0 * w * u * u) + p3 * (u * u * u)
		)
	return {"points": out, "end_arc": lead + blend}


## Straight approach from the node along [param d] up to [param lead] m that keeps the
## height profile of the line (flat junction plateau, then the grade): heights every
## [constant APPROACH_STEP] m, points thinned to what the profile needs.
static func _approach(pts: Array[Vector3], d: Vector2, lead: float) -> Array[Vector3]:
	var out: Array[Vector3] = [pts[0]]
	var s := APPROACH_STEP
	while s < lead - 0.5:
		var y: float = StreetMesher.point_at(pts, s)[0].y
		out.append(Vector3(pts[0].x + d.x * s, y, pts[0].z + d.y * s))
		s += APPROACH_STEP
	var y_end: float = StreetMesher.point_at(pts, lead)[0].y
	out.append(Vector3(pts[0].x + d.x * lead, y_end, pts[0].z + d.y * lead))
	return simplify(out, APPROACH_EPS)


## Direction of the straight approach. Long first stretch (generated street):
## its direction. Densely drawn line: chord up to [lead] if it is close to
## the direction over the first AIM_LEN m, otherwise that direction.
static func _lead_dir(pts: Array[Vector3], lead: float) -> Vector2:
	if _flat(pts[0], pts[1]) >= AIM_LEN:
		return _dir(pts[0], pts[1])
	var aim := _dir(pts[0], StreetMesher.point_at(pts, minf(lead, AIM_LEN))[0])
	var chord := _dir(pts[0], StreetMesher.point_at(pts, lead)[0])
	if absf(rad_to_deg(aim.angle_to(chord))) <= CHORD_MAX_DEG:
		return chord
	return aim


## Rounds all kink points. Per kink the arc uses at most
## [ROUND_MAX_SHARE] of the adjacent segments; the approaches ([protect_a] /
## [protect_b] m at the start/end) stay straight.
static func round_corners(
	pts: Array[Vector3], cls: int, protect_a: float, protect_b: float
) -> Array[Vector3]:
	if pts.size() < 3:
		return pts
	pts = simplify(pts, 0.03)
	if pts.size() < 3:
		return pts
	var r_min := StreetRules.min_curve_radius(cls)
	var out: Array[Vector3] = [pts[0]]
	var last := pts.size() - 1
	for j: int in range(1, last):
		var d0 := _dir(pts[j - 1], pts[j])
		var d1 := _dir(pts[j], pts[j + 1])
		var turn := absf(d0.angle_to(d1))
		if turn < deg_to_rad(StreetRules.ROUND_MIN_DEG):
			out.append(pts[j])
			continue
		var l0 := _flat(pts[j - 1], pts[j])
		var l1 := _flat(pts[j], pts[j + 1])
		var av0 := l0 * StreetRules.ROUND_MAX_SHARE
		if j == 1 and protect_a > 0.0:
			av0 = maxf(0.0, l0 - protect_a)
		var av1 := l1 * StreetRules.ROUND_MAX_SHARE
		if j == last - 1 and protect_b > 0.0:
			av1 = maxf(0.0, l1 - protect_b)
		var t := minf(minf(av0, av1), r_min * StreetRules.BEZIER_K * tan(turn * 0.5))
		var ya := lerpf(pts[j].y, pts[j - 1].y, minf(1.0, t / maxf(l0, 1e-6)))
		var yc := lerpf(pts[j].y, pts[j + 1].y, minf(1.0, t / maxf(l1, 1e-6)))
		_bezier(out, pts[j], Vector4(d0.x, d0.y, d1.x, d1.y), Vector3(t, ya, yc), turn)
	out.append(pts[last])
	return out


## Douglas-Peucker: removes points that deviate less than [eps] m (3D) from the
## line between their neighbors; straights thus become long segments.
static func simplify(pts: Array[Vector3], eps: float) -> Array[Vector3]:
	if pts.size() < 3:
		return pts
	var keep := PackedByteArray()
	keep.resize(pts.size())
	keep[0] = 1
	keep[pts.size() - 1] = 1
	_dp(pts, 0, pts.size() - 1, eps, keep)
	var out: Array[Vector3] = []
	for j: int in pts.size():
		if keep[j] == 1:
			out.append(pts[j])
	return out


static func _dp(pts: Array[Vector3], i: int, j: int, eps: float, keep: PackedByteArray) -> void:
	var worst := 0.0
	var at := -1
	for k: int in range(i + 1, j):
		var d := _seg_dist(pts[k], pts[i], pts[j])
		if d > worst:
			worst = d
			at = k
	if at >= 0 and worst > eps:
		keep[at] = 1
		_dp(pts, i, at, eps, keep)
		_dp(pts, at, j, eps, keep)


static func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := (
		0.0
		if ab.length_squared() < 1e-12
		else clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	)
	return p.distance_to(a + ab * t)


## Quadratic arc around kink [p]: from p - d0·t via control point p to p + d1·t.
static func _bezier(out: Array[Vector3], p: Vector3, d: Vector4, tyy: Vector3, turn: float) -> void:
	var t := tyy.x
	if t < 0.05:
		out.append(p)
		return
	# Height of the arc ends along the neighboring segments: no height step in the arc
	var a := Vector3(p.x - d.x * t, tyy.y, p.z - d.y * t)
	var c := Vector3(p.x + d.z * t, tyy.z, p.z + d.w * t)
	var mid := Vector3(p.x, (tyy.y + tyy.z) * 0.5, p.z)
	var n := maxi(2, ceili(turn / deg_to_rad(StreetRules.CURVE_STEP_DEG)))
	for k: int in n + 1:
		var u := float(k) / n
		out.append(a * ((1.0 - u) * (1.0 - u)) + mid * (2.0 * u * (1.0 - u)) + c * (u * u))


static func _dir(a: Vector3, b: Vector3) -> Vector2:
	var d := Vector2(b.x - a.x, b.z - a.z)
	return d.normalized() if d.length_squared() > 1e-12 else Vector2(1, 0)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(b.x - a.x, b.z - a.z).length()
