class_name StreetGrades
extends RefCounted
## Steigungsgrenzen je Straßenklasse und ihre Prüfung.
##
## [const MAX_GRADE] ist D9 (Stadt 1, flach). Ein Plan kann in `meta.max_grade`
## eigene Grenzen je Klassenname setzen (Kronhöhe: Stadt am Berg, steiler);
## [method for_plan] liefert dann die Tabelle mit diesen Werten.

## D9: MAIN/BOULEVARD 6 %, COLLECTOR/GRID 8 %, RESIDENTIAL/LANE 10 %, FOOTPATH 12 %,
## GRAVEL 14 %, FOREST 25 %, HIGHWAY 5 %, RAMP 6 %, STAIRS 70 % (≈ 35°).
const MAX_GRADE: Array[float] = [
	0.06, 0.06, 0.08, 0.08, 0.10, 0.10, 0.12, 0.14, 0.25, 0.05, 0.06, 0.7
]


## Grenzen aus `meta.max_grade` ({Klassenname: Anteil}) über D9 gelegt.
static func from_meta(meta: Dictionary) -> Array[float]:
	var out: Array[float] = MAX_GRADE.duplicate()
	var over: Dictionary = meta.get("max_grade", {})
	for key: String in over:
		if StreetPlanData.CLASS_NAMES.has(key):
			out[int(StreetPlanData.CLASS_NAMES[key])] = float(over[key])
	return out


## Kanten der Klasse [cls] in [graph], deren Steigung [limits] überschreitet.
static func violations(graph: StreetGraph, cls: int, limits: Array[float]) -> Array[int]:
	var limit: float = limits[clampi(cls, 0, limits.size() - 1)]
	var out: Array[int] = []
	for i: int in graph.edges_of(cls):
		if max_grade(graph.edges[i].points) > limit + 1e-6:
			out.append(i)
	return out


## Plan-Straßen (auch Wege und Treppen, die nicht im Graphen sind) über ihrer
## Grenze: je Verstoß "Klasse Name: x,x % > y %".
static func plan_violations(plan: StreetPlanData, limits: Array[float]) -> Array[String]:
	var out: Array[String] = []
	for r: StreetPlanData.Poly in plan.roads:
		var g := max_grade(r.points)
		var limit: float = limits[clampi(r.cls, 0, limits.size() - 1)]
		if g > limit + 1e-3:
			out.append("%d %s: %.1f %% > %.0f %%" % [r.cls, r.name, g * 100.0, limit * 100.0])
	return out


## Maximale Steigung einer Polylinie: größtes |dy| / horizontale Länge.
static func max_grade(pts: Array[Vector3]) -> float:
	var worst := 0.0
	for j: int in pts.size() - 1:
		var dy := absf(pts[j + 1].y - pts[j].y)
		var run := Vector2(pts[j + 1].x - pts[j].x, pts[j + 1].z - pts[j].z).length()
		if run > 1e-6:
			worst = maxf(worst, dy / run)
	return worst
