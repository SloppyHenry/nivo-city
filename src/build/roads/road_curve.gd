class_name RoadCurve
extends RefCounted
## Polyline helpers for road building: quadratic Bézier curve (test tracks), minimum radius
## and length. The curve tool itself builds alignments ([RoadCurveTool]). Pure, in m (xz).

## Spacing of the support points on the curve in m.
const STEP := 6.0
const MAX_POINTS := 80


## Polyline of the curve from [p0] via [c] to [p1] (ends included).
static func bezier(p0: Vector2, c: Vector2, p1: Vector2) -> PackedVector2Array:
	var approx := p0.distance_to(c) + c.distance_to(p1)
	var n := clampi(ceili(approx / STEP), 4, MAX_POINTS)
	var out := PackedVector2Array()
	for i: int in n + 1:
		var t := float(i) / float(n)
		out.append(p0.lerp(c, t).lerp(c.lerp(p1, t), t))
	return out


## Smallest curvature radius of the polyline (circumcircle of three neighbors); INF for straight lines.
static func min_radius(line: PackedVector2Array) -> float:
	var best := INF
	for i: int in range(1, line.size() - 1):
		var r := _circumradius(line[i - 1], line[i], line[i + 1])
		best = minf(best, r)
	return best


static func _circumradius(a: Vector2, b: Vector2, c: Vector2) -> float:
	var ab := a.distance_to(b)
	var bc := b.distance_to(c)
	var ca := c.distance_to(a)
	var area2 := absf((b - a).cross(c - a))
	if area2 < 1e-6:
		return INF
	return ab * bc * ca / (2.0 * area2)


## Length of the polyline.
static func length(line: PackedVector2Array) -> float:
	var s := 0.0
	for i: int in line.size() - 1:
		s += line[i].distance_to(line[i + 1])
	return s

