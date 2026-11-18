class_name BlockIslands
extends RefCounted
## Times-Square-Inseln (E3 S2.7): Blöcke, die der Broadway schräg anschneidet,
## werden nicht Platz oder Grün, sondern Grundstück für einen schmalen Turm.
## Erkennung: Block liegt an einer MAIN-Kante (Ecke im Abstand Bandbreite),
## ist kein Rechteck und hat eine passende Fläche. Das Modell kommt aus dem
## Blender-Auftrag `docs/pakete/times_square_tuerme.md` (B22) nach Fläche.

## Flächengrenzen in m²: darunter bleibt die Spitze Gehweg/Platz.
const MIN_AREA := 60.0
const MAX_AREA := 2400.0
## Abstand Ecke zur MAIN-Mittellinie: Bandbreite + Toleranz.
const MAIN_TOL := 0.6
## Ab dieser Abweichung von 90° gilt eine Ecke als schräg.
const SKEW_DEG := 5.0
## Spitzeste Ecke muss schärfer sein, sonst ist es ein fast rechteckiger Block.
const MAX_TIP_DEG := 75.0
## Ecken unter diesem Winkel sind Rechenreste oder Splitter, kein Bauplatz.
const MIN_TIP_DEG := 10.0
## Modelle nach Fläche (obere Grenze in m², Name). Die größte Insel der Stadt
## bekommt das Wahrzeichen [LANDMARK].
const MODELS: Array = [
	[150.0, "insel_flach"],
	[450.0, "insel_keil_s"],
	[800.0, "insel_keil_m"],
	[1800.0, "insel_trapez_m"],
	[MAX_AREA, "insel_trapez_l"],
]
const LANDMARK := "insel_keil_l"


## Setzt [member BlockFinder.Block.island], [code]tip[/code], [code]tip_angle[/code].
static func classify(blocks: Array[BlockFinder.Block], graph: StreetGraph) -> void:
	var best: BlockFinder.Block = null
	for b: BlockFinder.Block in blocks:
		if b.outer or b.area < MIN_AREA or b.area > MAX_AREA:
			continue
		if not _skewed(b.polygon) or not _at_main(b.polygon, graph):
			continue
		_set_tip(b)
		if b.tip_angle >= MAX_TIP_DEG:
			continue
		b.island = model_for(b.area)
		if best == null or b.area > best.area:
			best = b
	if best != null:
		best.island = LANDMARK


## Modellname für eine Inselfläche [area] (m²).
static func model_for(area: float) -> String:
	for m: Array in MODELS:
		if area <= m[0]:
			return m[1]
	return ""


## Mindestens eine Ecke weicht deutlich von 90° ab.
static func _skewed(poly: PackedVector2Array) -> bool:
	for i: int in poly.size():
		if absf(_angle(poly, i) - 90.0) > SKEW_DEG:
			return true
	return false


static func _at_main(poly: PackedVector2Array, graph: StreetGraph) -> bool:
	var reach := StreetGraph.band_half(StreetGraph.Class.MAIN) + MAIN_TOL
	for e: StreetGraph.Edge in graph.edges:
		if e.cls != StreetGraph.Class.MAIN:
			continue
		for j: int in e.points.size() - 1:
			var a := Vector2(e.points[j].x, e.points[j].z)
			var c := Vector2(e.points[j + 1].x, e.points[j + 1].z)
			for v: Vector2 in poly:
				if Geometry2D.get_closest_point_to_segment(v, a, c).distance_to(v) < reach:
					return true
	return false


static func _set_tip(b: BlockFinder.Block) -> void:
	for i: int in b.polygon.size():
		var ang := _angle(b.polygon, i)
		if ang > MIN_TIP_DEG and ang < b.tip_angle:
			b.tip_angle = ang
			b.tip = b.polygon[i]


## Innenwinkel an Ecke [i] in Grad.
static func _angle(poly: PackedVector2Array, i: int) -> float:
	var n := poly.size()
	var a := poly[(i - 1 + n) % n] - poly[i]
	var c := poly[(i + 1) % n] - poly[i]
	return rad_to_deg(absf(a.angle_to(c)))
