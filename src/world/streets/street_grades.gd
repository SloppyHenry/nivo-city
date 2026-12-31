class_name StreetGrades
extends RefCounted
## Grade limits per street class and their check.
##
## [const MAX_GRADE] is the default (city 1, flat). A plan can set its own limits
## per class name in `meta.max_grade` (Kronhöhe: city on a mountain, steeper);
## [method for_plan] then returns the table with these values.

## D9: MAIN/BOULEVARD 6 %, COLLECTOR/GRID 8 %, RESIDENTIAL/LANE 10 %, FOOTPATH 12 %,
## GRAVEL 14 %, FOREST 25 %, HIGHWAY 5 %, RAMP 6 %, STAIRS 70 % (≈ 35°),
## PEDESTRIAN 8 %.
const MAX_GRADE: Array[float] = [
	0.06, 0.06, 0.08, 0.08, 0.10, 0.10, 0.12, 0.14, 0.25, 0.05, 0.06, 0.7, 0.08
]
## Classes a map can store its own limit for ([member MapData.max_grade]).
const STORED := 12


## Limits from `meta.max_grade` ({class name: share}) laid over the defaults.
static func from_meta(meta: Dictionary) -> Array[float]:
	var out: Array[float] = MAX_GRADE.duplicate()
	var over: Dictionary = meta.get("max_grade", {})
	for key: String in over:
		if StreetPlanData.CLASS_NAMES.has(key):
			out[int(StreetPlanData.CLASS_NAMES[key])] = float(over[key])
	return out


## [param limits] of a map or plan, complete: classes it doesn't know get the default.
static func filled(limits: Array[float]) -> Array[float]:
	return limits + MAX_GRADE.slice(limits.size())


## Edges of class [cls] in [graph] whose grade exceeds [limits].
static func violations(graph: StreetGraph, cls: int, limits: Array[float]) -> Array[int]:
	var limit: float = limits[clampi(cls, 0, limits.size() - 1)]
	var out: Array[int] = []
	for i: int in graph.edges_of(cls):
		if max_grade(graph.edges[i].points) > limit + 1e-6:
			out.append(i)
	return out


## Plan streets (also paths and stairs that aren't in the graph) above their
## limit: per violation "class name: x.x % > y %".
static func plan_violations(plan: StreetPlanData, limits: Array[float]) -> Array[String]:
	var out: Array[String] = []
	for r: StreetPlanData.Poly in plan.roads:
		var g := max_grade(r.points)
		var limit: float = limits[clampi(r.cls, 0, limits.size() - 1)]
		if g > limit + 1e-3:
			out.append("%d %s: %.1f %% > %.0f %%" % [r.cls, r.name, g * 100.0, limit * 100.0])
	return out


## Maximum grade of a polyline: largest |dy| / horizontal length.
static func max_grade(pts: Array[Vector3]) -> float:
	var worst := 0.0
	for j: int in pts.size() - 1:
		var dy := absf(pts[j + 1].y - pts[j].y)
		var run := Vector2(pts[j + 1].x - pts[j].x, pts[j + 1].z - pts[j].z).length()
		if run > 1e-6:
			worst = maxf(worst, dy / run)
	return worst
