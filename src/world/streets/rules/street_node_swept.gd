class_name StreetNodeSwept
extends RefCounted
## Roadway outline of a swept junction ([StreetNodeShape] with mouths): between two
## neighboring arms the curb runs from mouth to mouth as one smooth curve
## ([StreetCurbCurve]), in the direction each arm has at its mouth. So curves meet curved
## arms exactly, and the curb has no kink anywhere.

## Radius of the sidewalk's outer corner between two different widths (m): houses stand
## right in that corner.
const BLOCK_CORNER := 0.3


## Curves ({"mid"}, points relative to the node center) of all neighboring arm pairs for
## half widths [widths] (beyond the roadway's half widths: concentric curves).
static func gaps(s: StreetNodeShape, widths: Array[float]) -> Array:
	var n := s.arms.size()
	var out: Array = []
	for k: int in n:
		var m := (k + 1) % n
		var lat_k: Vector2 = s.arms[k]["lat"]
		var lat_m: Vector2 = s.arms[m]["lat"]
		var p0: Vector2 = s.arms[k]["at"] + lat_k * widths[k]
		var p1: Vector2 = s.arms[m]["at"] - lat_m * widths[m]
		var d0 := Vector2(-lat_k.y, lat_k.x)
		var d1 := Vector2(lat_m.y, -lat_m.x)
		var alpha := fposmod(d1.angle() - (-d0).angle(), TAU)
		var r := corner(s, k, m, alpha)
		var out_by := minf(widths[k] - s.arms[k]["half"], widths[m] - s.arms[m]["half"])
		r = maxf(r + (out_by if alpha > PI else -out_by), 0.05)
		var uneven := widths[k] + widths[m] - _road(s, k, m) - out_by * 2.0 > 0.05
		if uneven and alpha < PI - deg_to_rad(StreetCurbCurve.SOFT_DEG):
			r = minf(r, BLOCK_CORNER if out_by > 0.0 else 0.05)
		var mid := PackedVector2Array()
		for p: Vector2 in StreetCurbCurve.between(p0, d0, p1, d1, r):
			mid.append(p - s.center)
		out.append({"mid": mid})
	return out


## Curb radius between arms [k] and [m] with the angle [alpha] between them: at least the
## sidewalk width plus [constant StreetNodeShape.WALK_ROOM], so the sidewalk's outer corner
## stays a real arc. On the outside of a bend (alpha > 180°) the roadway lies in between:
## the outer curb runs concentric to the inner one.
static func corner(s: StreetNodeShape, k: int, m: int, alpha: float) -> float:
	var walk := maxf(s.w_walk(k), s.w_walk(m))
	var r := StreetRules.corner_radius(s.arms[k]["cls"], s.arms[m]["cls"])
	r = maxf(r, walk + StreetNodeShape.WALK_ROOM if walk > 0.0 else StreetRules.MIN_CORNER_RADIUS)
	var turn := absf(alpha - PI)
	r = StreetCurbCurve.radius(turn, r, walk > 0.0)
	if alpha > PI:
		r += _road(s, k, m)
	return r


static func _road(s: StreetNodeShape, k: int, m: int) -> float:
	return float(s.arms[k]["half"]) + float(s.arms[m]["half"])


## Cutbacks {"need_i", "need_j"} per neighboring pair so that the curve fits between the
## mouths (along the straight arm directions).
static func needs(s: StreetNodeShape) -> Array:
	var n := s.arms.size()
	var out: Array = []
	for k: int in n:
		var m := (k + 1) % n
		var dk: Vector2 = s.arms[k]["dir"]
		var dm: Vector2 = s.arms[m]["dir"]
		var alpha := fposmod(dm.angle() - dk.angle(), TAU)
		var turn := absf(alpha - PI)
		var row := {"need_i": 0.0, "need_j": 0.0}
		var tip: Variant = StreetGap.corner(dk, dm, s.arms[k]["half"], s.arms[m]["half"])
		if turn < StreetCurbCurve.FLAT_TURN or tip == null:
			var shift := absf(float(s.arms[k]["half"]) - float(s.arms[m]["half"]))
			if minf(s.w_walk(k), s.w_walk(m)) > 0.0:  # else houses stand along the bare arm
				shift = maxf(shift, absf(float(s.arms[k]["band"]) - float(s.arms[m]["band"])))
			if shift > 0.05:
				var len := StreetRules.taper_length(shift) * 1.5
				row["need_i" if s.arms[k]["half"] < s.arms[m]["half"] else "need_j"] = len
		elif alpha > 0.05:
			var t := corner(s, k, m, alpha) * tan(turn * 0.5)
			row["need_i"] = maxf(0.0, (tip as Vector2).dot(dk) + t)
			row["need_j"] = maxf(0.0, (tip as Vector2).dot(dm) + t)
		out.append(row)
	return out
