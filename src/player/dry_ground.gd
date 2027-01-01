class_name DryGround
extends RefCounted
## The nearest dry place for somebody stuck in the water ([AvatarSwim]).

## Search radius (m) and its steps.
const REACH := 80.0
const STEP := 2.0


## Nearest dry place around [param at] (rings of [constant STEP] m) or null;
## [param ground]: `func(x, z, near) -> float`, without it at the height of [param at].
static func nearest(at: Vector3, ground: Callable) -> Variant:
	var r := STEP
	while r <= REACH:
		var n := ceili(TAU * r / STEP)
		var pts := PackedVector2Array()
		for i: int in n:
			pts.append(Vector2(at.x, at.z) + Vector2.from_angle(TAU * i / n) * r)
		var s := WaterQuery.at_many(pts)
		for i: int in n:
			if is_nan(s[i * WaterQuery.STRIDE]):
				var y := at.y
				if ground.is_valid():
					y = float(ground.call(pts[i].x, pts[i].y, INF))
				return Vector3(pts[i].x, y, pts[i].y)
		r += STEP
	return null
