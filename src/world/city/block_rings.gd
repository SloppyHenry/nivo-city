class_name BlockRings
extends RefCounted
## Innenringe großer Blöcke für [BlockBuildingPlanner] (rein, keine Nodes).


## Große Blöcke: nach innen versetzte Ringe (Hinterhof-Reihen), damit die
## Mitte nicht leer bleibt; Überlappung prüft [BlockBuildingPlanner] wie am Rand.
static func inner(
	b: BlockFinder.Block, min_area: float, step: float, rings: int
) -> Array[BlockFinder.Block]:
	var out: Array[BlockFinder.Block] = []
	if b.area < min_area:
		return out
	for k: int in range(1, rings + 1):
		for poly: PackedVector2Array in Geometry2D.offset_polygon(b.polygon, -step * k):
			if Geometry2D.is_polygon_clockwise(poly) or absf(_poly_area(poly)) < 300.0:
				continue
			var ring := BlockFinder.Block.new()
			ring.polygon = poly
			ring.area = absf(_poly_area(poly))
			ring.area_name = b.area_name
			ring.base_height = b.base_height
			out.append(ring)
	return out


static func _poly_area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i: int in poly.size():
		a += poly[i].cross(poly[(i + 1) % poly.size()])
	return a * 0.5
