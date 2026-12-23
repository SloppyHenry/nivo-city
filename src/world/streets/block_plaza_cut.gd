class_name BlockPlazaCut
extends RefCounted
## Subtracts the square areas ([StreetPlazas.outline]) from the blocks, so
## no buildings stand on squares. If a square lies fully inside a block (hole),
## the block is split at the square's center and each half is trimmed separately.

## Leftover pieces below this area (m²) are dropped.
const MIN_PIECE := BlockFinder.MIN_BLOCK_AREA


## New block list without square areas; properties pass on to the pieces.
## The outer face (not built on) stays unchanged.
static func apply(
	blocks: Array[BlockFinder.Block], plan: StreetPlanData, graph: StreetGraph
) -> Array[BlockFinder.Block]:
	var cutters: Array[PackedVector2Array] = []
	for p: StreetPlanData.Plaza in plan.plazas:
		cutters.append(StreetPlazas.outline(p))
		cutters.append_array(_bands_near(p, graph))
	var out: Array[BlockFinder.Block] = []
	for b: BlockFinder.Block in blocks:
		if b.outer:
			out.append(b)
			continue
		var polys: Array[PackedVector2Array] = [b.polygon]
		for c: PackedVector2Array in cutters:
			var next: Array[PackedVector2Array] = []
			for poly: PackedVector2Array in polys:
				next.append_array(cut(poly, c))
			polys = next
		if polys.size() == 1 and polys[0] == b.polygon:
			out.append(b)
			continue
		for poly: PackedVector2Array in polys:
			out.append(_piece(b, poly))
	return out


## [poly] without [cutter]; only pieces from [MIN_PIECE] m², never with a hole.
static func cut(poly: PackedVector2Array, cutter: PackedVector2Array) -> Array[PackedVector2Array]:
	var res: Array[PackedVector2Array] = []
	if Geometry2D.intersect_polygons(poly, cutter).is_empty():
		res.append(poly)
		return res
	var parts := Geometry2D.clip_polygons(poly, cutter)
	var cw := Geometry2D.is_polygon_clockwise(poly)
	for part: PackedVector2Array in parts:
		if parts.size() > 1 and Geometry2D.is_polygon_clockwise(part) != cw:
			return _split_cut(poly, cutter)
	for part: PackedVector2Array in parts:
		if absf(_area(part)) < MIN_PIECE:
			continue
		if _area(part) < 0.0:
			part.reverse()
		res.append(part)
	return res


## Splits [poly] perpendicular through the center of [cutter] and trims both halves.
static func _split_cut(
	poly: PackedVector2Array, cutter: PackedVector2Array
) -> Array[PackedVector2Array]:
	var res: Array[PackedVector2Array] = []
	var r := Rect2(poly[0], Vector2.ZERO)
	for p: Vector2 in poly:
		r = r.expand(p)
	var cx := 0.0
	for p: Vector2 in cutter:
		cx += p.x
	cx /= float(cutter.size())
	var big := r.grow(10.0)
	for half: Rect2 in [
		Rect2(big.position, Vector2(cx - big.position.x, big.size.y)),
		Rect2(Vector2(cx, big.position.y), Vector2(big.end.x - cx, big.size.y)),
	]:
		var box := PackedVector2Array(
			[
				half.position,
				Vector2(half.end.x, half.position.y),
				half.end,
				Vector2(half.position.x, half.end.y),
			]
		)
		for side: PackedVector2Array in Geometry2D.intersect_polygons(poly, box):
			res.append_array(cut(side, cutter))
	return res


## Street bands of the edges at squares (blocks must not reach
## over the roadway there when the square edge exposes them).
static func _bands_near(p: StreetPlanData.Plaza, graph: StreetGraph) -> Array[PackedVector2Array]:
	var res: Array[PackedVector2Array] = []
	var c := Vector2(p.center.x, p.center.z)
	var reach := maxf(p.radius, maxf(p.rx, p.ry)) + 10.0
	for e: StreetGraph.Edge in graph.edges:
		if StreetGraph.polyline_distance(c, e.points) > reach:
			continue
		var line := PackedVector2Array()
		for q: Vector3 in e.points:
			line.append(Vector2(q.x, q.z))
		res.append_array(Geometry2D.offset_polyline(line, StreetGraph.band_half(e.cls)))
	return res


static func _piece(src: BlockFinder.Block, poly: PackedVector2Array) -> BlockFinder.Block:
	var b := BlockFinder.Block.new()
	b.polygon = poly
	b.area = absf(_area(poly))
	b.area_name = src.area_name
	b.base_height = src.base_height
	b.outer = src.outer
	b.ring = src.ring
	return b


static func _area(poly: PackedVector2Array) -> float:
	var s := 0.0
	for i: int in poly.size():
		var a := poly[i]
		var c := poly[(i + 1) % poly.size()]
		s += a.x * c.y - c.x * a.y
	return s * 0.5
