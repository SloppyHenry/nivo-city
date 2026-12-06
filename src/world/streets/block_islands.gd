class_name BlockIslands
extends RefCounted
## Times Square islands: blocks the Broadway cuts at an angle
## become neither square nor green, but a lot for a narrow tower.
## Detection: the block lies at a MAIN edge (corner within band width),
## is not a rectangle and has a fitting area. The model is chosen
## by area from the Times Square tower models.

## Area limits in m²: below them the tip stays sidewalk/square.
const MIN_AREA := 60.0
const MAX_AREA := 2400.0
## Distance of a corner to the MAIN center line: band width + tolerance.
const MAIN_TOL := 0.6
## From this deviation from 90° a corner counts as slanted.
const SKEW_DEG := 5.0
## The sharpest corner must be sharper, otherwise it's an almost rectangular block.
const MAX_TIP_DEG := 75.0
## Corners below this angle are numeric leftovers or slivers, not a building lot.
const MIN_TIP_DEG := 10.0
## Models by area (upper limit in m², name). The largest island of the city
## gets the landmark [LANDMARK].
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


## Model name for an island area [area] (m²).
static func model_for(area: float) -> String:
	for m: Array in MODELS:
		if area <= m[0]:
			return m[1]
	return ""


## At least one corner deviates clearly from 90°.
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
