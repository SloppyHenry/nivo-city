class_name StreetGap
extends RefCounted
## Gap between two angularly adjacent arms of a node (junction model).
## The edge of the junction area runs from the left edge of arm i to the
## right edge of arm j. Depending on the angle one rule applies:
##   FILLET (< 180°): curb rounding with radius ρ (inner corner),
##   TAPER  (≈ 180°): straight through, slanted transition on a width change,
##   MITER/BEVEL (> 180°): outer corner pointed, otherwise via the edge start
##   corners of the arms (union of the arm strips).
## Returns from [method compute]: {"kind", "need_i", "need_j", "mid"} — the
## minimum cutback lengths of both arms (from the node center) and the edge points
## between the two arm ends (relative to the node center, in edge order).


## Gap from arm i (direction [di], half width [wi]) counterclockwise
## to arm j ([dj], [wj]) with corner radius [rho]. [cap_i]/[cap_j]: longest
## available cutback lengths (edge lengths); the rounding is shrunk
## accordingly, otherwise a sharp corner or a chord remains.
static func compute(
	di: Vector2,
	dj: Vector2,
	wi: float,
	wj: float,
	rho: float,
	cap_i: float = INF,
	cap_j: float = INF
) -> Dictionary:
	var alpha := fposmod(dj.angle() - di.angle(), TAU)
	if alpha < 0.05:
		return {"kind": "degenerate", "need_i": 0.0, "need_j": 0.0, "mid": PackedVector2Array()}
	if alpha < PI - StreetRules.STRAIGHT_EPS:
		return _fillet(di, dj, wi, wj, rho, alpha, cap_i, cap_j)
	if alpha <= PI + StreetRules.STRAIGHT_EPS:
		return _taper(wi, wj)
	return _outer(di, dj, wi, wj, cap_i, cap_j)


## Intersection of the edge lines (left of i, right of j) relative to the center.
static func corner(di: Vector2, dj: Vector2, wi: float, wj: float) -> Variant:
	var li := Vector2(-di.y, di.x) * wi
	var lj := Vector2(-dj.y, dj.x) * wj
	return Geometry2D.line_intersects_line(li, di, -lj, dj)


static func _fillet(
	di: Vector2,
	dj: Vector2,
	wi: float,
	wj: float,
	rho: float,
	alpha: float,
	cap_i: float,
	cap_j: float
) -> Dictionary:
	var p: Variant = corner(di, dj, wi, wj)
	if p == null:
		return _taper(wi, wj)
	var pt: Vector2 = p
	var half := alpha * 0.5
	var si := pt.dot(di)
	var sj := pt.dot(dj)
	var room := minf(cap_i - si, cap_j - sj)
	var r := clampf(minf(rho, StreetRules.MAX_TANGENT * tan(half)), 0.05, rho)
	r = minf(r, room * tan(half))
	if r < StreetRules.MIN_CORNER_RADIUS * 0.5:
		return _sharp(pt, si, sj, cap_i, cap_j)
	var t := r / tan(half)
	var q := pt + (di + dj).normalized() * (r / sin(half))
	var u0 := ((pt + di * t) - q) / r
	var u1 := ((pt + dj * t) - q) / r
	var n := maxi(2, ceili((PI - alpha) / deg_to_rad(StreetRules.ARC_STEP_DEG)))
	var mid := PackedVector2Array()
	for k: int in n + 1:
		mid.append(q + u0.slerp(u1, float(k) / n) * r)
	return {"kind": "fillet", "need_i": si + t, "need_j": sj + t, "mid": mid}


## Sharp inner corner at [pt]; if it lies behind the arm end, the chord stays.
static func _sharp(pt: Vector2, si: float, sj: float, cap_i: float, cap_j: float) -> Dictionary:
	if si > cap_i or sj > cap_j:
		return {"kind": "chord", "need_i": si, "need_j": sj, "mid": PackedVector2Array()}
	return {"kind": "sharp", "need_i": si, "need_j": sj, "mid": PackedVector2Array([pt])}


## Width change: the transition lies fully on the narrower arm, the wide one
## ends at the node (so it doesn't collide with a nearby junction before it).
static func _taper(wi: float, wj: float) -> Dictionary:
	var delta := absf(wi - wj)
	var need := 0.0 if delta < 0.05 else StreetRules.taper_length(delta)
	var need_i := need if wi < wj else 0.0
	var need_j := need if wj < wi else 0.0
	return {"kind": "taper", "need_i": need_i, "need_j": need_j, "mid": PackedVector2Array()}


static func _outer(
	di: Vector2, dj: Vector2, wi: float, wj: float, cap_i: float, cap_j: float
) -> Dictionary:
	var p: Variant = corner(di, dj, wi, wj)
	if p != null:
		var pt: Vector2 = p
		var si := maxf(0.0, pt.dot(di))
		var sj := maxf(0.0, pt.dot(dj))
		if pt.length() <= StreetRules.MITER_LIMIT * maxf(wi, wj) and si <= cap_i and sj <= cap_j:
			return {"kind": "miter", "need_i": si, "need_j": sj, "mid": PackedVector2Array([pt])}
	var li := Vector2(-di.y, di.x) * wi
	var lj := Vector2(-dj.y, dj.x) * wj
	return {"kind": "bevel", "need_i": 0.0, "need_j": 0.0, "mid": PackedVector2Array([li, -lj])}
