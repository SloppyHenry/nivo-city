class_name StairsMesher
extends RefCounted
## Stairs (class STAIRS, Kronhöhe): steps along the polyline.
##
## Every step is [const RUN] m deep; its height is the path height at the center
## of the step, rounded to [const RISE]. Where the path gets flatter, steps of
## the same height follow each other and form landings by themselves. A neon edge at the front of
## every step that has a rise.

## Auftritt (Stufentiefe) in m.
const RUN := 0.3
## Rise per step in m.
const RISE := 0.17
## Height of the stairs above the path height (against z-fighting with the terrain).
const LIFT := 0.03
## Depth of the neon edge in m.
const NOSE := 0.06


## {"surface": Surface (Auftritte + Setzstufen), "glow": Surface (Kanten)}.
static func build(plan: StreetPlanData) -> Dictionary:
	var out := {"surface": StreetMesher.Surface.new(), "glow": StreetMesher.Surface.new()}
	for road: StreetPlanData.Poly in plan.roads:
		if road.cls == StreetGraph.Class.STAIRS and road.points.size() >= 2:
			stairs(out["surface"], out["glow"], road.points, StreetGraph.road_half(road.cls))
	return out


## A staircase along [pts] with half width [half].
static func stairs(
	surf: StreetMesher.Surface, glow: StreetMesher.Surface, pts: Array[Vector3], half: float
) -> void:
	var length := StreetMesher.path_length(pts)
	var n := maxi(1, ceili(length / RUN))
	var run := length / n
	var y0: float = pts[0].y
	var prev := y0
	for i: int in n:
		var mid: Vector3 = StreetMesher.point_at(pts, (i + 0.5) * run)[0]
		var y := y0 + roundf((mid.y - y0) / RISE) * RISE + LIFT
		var a := _edge(pts, i * run, half)
		var b := _edge(pts, (i + 1) * run, half)
		surf.add_quad(_at(a[0], y), _at(b[0], y), _at(b[1], y), _at(a[1], y))
		if i > 0 and absf(y - prev) > 1e-3:
			surf.add_quad(_at(a[0], prev), _at(a[1], prev), _at(a[1], y), _at(a[0], y))
			var front := y > prev
			var c := _edge(pts, i * run + (NOSE if front else -NOSE), half)
			var gy := maxf(y, prev) + 0.01
			glow.add_quad(_at(a[0], gy), _at(c[0], gy), _at(c[1], gy), _at(a[1], gy))
		prev = y


## Left and right edge point (xz) at arc length [s].
static func _edge(pts: Array[Vector3], s: float, half: float) -> Array[Vector2]:
	var at := StreetMesher.point_at(pts, s)
	var p: Vector3 = at[0]
	var d: Vector2 = at[1]
	var nrm := Vector2(-d.y, d.x) * half
	return [Vector2(p.x, p.z) - nrm, Vector2(p.x, p.z) + nrm]


static func _at(v: Vector2, y: float) -> Vector3:
	return Vector3(v.x, y, v.y)
