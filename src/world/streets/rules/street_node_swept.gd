class_name StreetNodeSwept
extends RefCounted
## Corner gaps of a swept junction outline ([StreetNodeShape] with mouths): every arm is
## taken as the straight line through its mouth, in the direction it has there, instead
## of the line from the node center. So fillets meet curved arms exactly at their mouths.
## The corner radius is at least the sidewalk width plus [constant
## StreetNodeShape.WALK_ROOM], so the sidewalk's outer corner stays a real arc.


## Gaps ([StreetGap.compute]) of all neighboring arm pairs for half widths [widths].
static func gaps(s: StreetNodeShape, widths: Array[float]) -> Array:
	var n := s.arms.size()
	var out: Array = []
	for k: int in n:
		var m := (k + 1) % n
		var r := StreetRules.corner_radius(s.arms[k]["cls"], s.arms[m]["cls"])
		r = maxf(r, maxf(s.w_walk(k), s.w_walk(m)) + StreetNodeShape.WALK_ROOM)
		r = maxf(StreetRules.MIN_CORNER_RADIUS, r)
		var tk := _t(s, k)
		var tm := _t(s, m)
		var wk := widths[k] + _side(s, k)
		var wm := widths[m] - _side(s, m)
		out.append(StreetGap.compute(tk, tm, wk, wm, r, _reach(s, k), _reach(s, m)))
	return out


## Direction of arm [k] at its mouth, away from the node.
static func _t(s: StreetNodeShape, k: int) -> Vector2:
	var lat: Vector2 = s.arms[k]["lat"]
	return Vector2(lat.y, -lat.x)


## Lateral offset of arm [k]'s mouth center from the node center (along its left).
static func _side(s: StreetNodeShape, k: int) -> float:
	return (s.arms[k]["at"] - s.center).dot(s.arms[k]["lat"])


## Distance of arm [k]'s mouth from the node center along its mouth direction.
static func _reach(s: StreetNodeShape, k: int) -> float:
	return (s.arms[k]["at"] - s.center).dot(_t(s, k))
