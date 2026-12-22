class_name StreetNodeCul
extends RefCounted
## Turnaround roadway of a swept junction ([StreetNodeShape] with mouths).


## Turnaround roadway: the arm's exact mouth corners, with [fillet] a fillet of
## [constant StreetNodeShape.CUL_FILLET] from each arm edge into the circle, and the circle the long way.
static func disc(
	s: StreetNodeShape, radius: float, width: float, fillet: bool
) -> PackedVector2Array:
	var center := s.center
	var arms := s.arms
	var at: Vector2 = arms[0]["at"]
	var lat: Vector2 = arms[0]["lat"]
	var a := at + lat * width
	var b := at - lat * width
	var fa := a + lat * StreetNodeShape.CUL_FILLET
	var fb := b - lat * StreetNodeShape.CUL_FILLET
	var pts := (
		_arc(fa, a - fa, center - fa, StreetNodeShape.CUL_FILLET)
		if fillet
		else PackedVector2Array([a])
	)
	var ta := (fa - center).angle() if fillet else (a - center).angle()
	var tb := (fb - center).angle() if fillet else (b - center).angle()
	var d := fposmod(tb - ta, TAU)
	if absf(angle_difference(ta + d * 0.5, (at - center).angle())) < PI * 0.5:
		d -= TAU
	var n := maxi(4, ceili(absf(d) / deg_to_rad(StreetCurbCurve.STEP_DEG)))
	for k: int in range(1, n):
		pts.append(center + Vector2.from_angle(ta + d * float(k) / n) * radius)
	if fillet:
		pts.append_array(_arc(fb, center - fb, b - fb, StreetNodeShape.CUL_FILLET))
	else:
		pts.append(b)
	return _spaced(pts)


## [pts] without points closer than 0.25 m to the previous kept one (first and last stay).
static func _spaced(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array([pts[0]])
	for k: int in range(1, pts.size() - 1):
		if (
			pts[k].distance_to(out[out.size() - 1]) > 0.25
			and pts[k].distance_to(pts[pts.size() - 1]) > 0.25
		):
			out.append(pts[k])
	out.append(pts[pts.size() - 1])
	return out


## Points on the circle around [c] with radius [r] from direction [u0] to [u1] (short way).
static func _arc(c: Vector2, u0: Vector2, u1: Vector2, r: float) -> PackedVector2Array:
	var a0 := u0.angle()
	var d := angle_difference(a0, u1.angle())
	var n := maxi(2, ceili(absf(d) / deg_to_rad(StreetCurbCurve.STEP_DEG)))
	var out := PackedVector2Array()
	for k: int in n + 1:
		out.append(c + Vector2.from_angle(a0 + d * float(k) / n) * r)
	return out
