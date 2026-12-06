class_name GreeneryMask
extends RefCounted
## Exclusion mask for greenery (street bands, park paths, building footprints).
## A grid index ([constant CELL]) keeps only the nearby segments and
## polygons per cell, so large areas are checked quickly too.

## Edge length of the index cells (m).
const CELL := 32.0
## Largest distance for which the index is complete (m).
const MAX_MARGIN := 6.0
## Half blocking width of the park paths (m).
const PATH_HALF := 1.5

var segments: Array[PackedVector2Array] = []
var half_widths: PackedFloat32Array = PackedFloat32Array()
var blocked_polys: Array[PackedVector2Array] = []
## Cell (Vector2i) -> array of [line, segment] (segment -1 = polygon line).
var _seg_cells: Dictionary = {}
var _poly_cells: Dictionary = {}


func add_line(points: PackedVector2Array, half_width: float) -> void:
	var li := segments.size()
	segments.append(points)
	half_widths.append(half_width)
	for j: int in points.size() - 1:
		var r := Rect2(points[j], Vector2.ZERO).expand(points[j + 1])
		_index(_seg_cells, r.grow(half_width + MAX_MARGIN), Vector2i(li, j))


func add_polygon(poly: PackedVector2Array) -> void:
	if poly.is_empty():
		return
	var r := Rect2(poly[0], Vector2.ZERO)
	for v: Vector2 in poly:
		r = r.expand(v)
	_index(_poly_cells, r.grow(MAX_MARGIN), Vector2i(blocked_polys.size(), 0))
	blocked_polys.append(poly)


func _index(cells: Dictionary, r: Rect2, entry: Vector2i) -> void:
	var a := _cell(r.position)
	var b := _cell(r.end)
	for x: int in range(a.x, b.x + 1):
		for y: int in range(a.y, b.y + 1):
			var c := Vector2i(x, y)
			if not cells.has(c):
				cells[c] = [] as Array[Vector2i]
			(cells[c] as Array[Vector2i]).append(entry)


static func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))


## true if [p] is free by at least [margin] (≤ [constant MAX_MARGIN]).
func is_free(p: Vector2, margin: float) -> bool:
	var c := _cell(p)
	for e: Vector2i in _seg_cells.get(c, [] as Array[Vector2i]):
		var pts := segments[e.x]
		var closest := Geometry2D.get_closest_point_to_segment(p, pts[e.y], pts[e.y + 1])
		if p.distance_to(closest) < half_widths[e.x] + margin:
			return false
	for e: Vector2i in _poly_cells.get(c, [] as Array[Vector2i]):
		var poly := blocked_polys[e.x]
		if Geometry2D.is_point_in_polygon(p, poly):
			return false
		for j: int in poly.size():
			var q := Geometry2D.get_closest_point_to_segment(
				p, poly[j], poly[(j + 1) % poly.size()]
			)
			if p.distance_to(q) < margin:
				return false
	return true


static func from_graph(graph: StreetGraph) -> GreeneryMask:
	var mask := GreeneryMask.new()
	for edge: Variant in graph.edges:
		var pts := PackedVector2Array()
		for v: Vector3 in edge.points:
			pts.append(Vector2(v.x, v.z))
		mask.add_line(pts, StreetGraph.band_half(edge.cls))
	return mask


## Block the park paths (FOOTPATH, GRAVEL, FOREST) from the plan.
func add_plan_paths(plan: StreetPlanData) -> void:
	if plan == null:
		return
	var classes: Array[int] = [
		StreetGraph.Class.FOOTPATH, StreetGraph.Class.GRAVEL, StreetGraph.Class.FOREST
	]
	for r: StreetPlanData.Poly in plan.roads:
		if r.cls in classes:
			var line := PackedVector2Array()
			for v: Vector3 in r.points:
				line.append(Vector2(v.x, v.z))
			add_line(line, PATH_HALF)
