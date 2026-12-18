class_name StreetPlazaRim
extends RefCounted
## Square paving next to street bands (swept meshing): the paving grows by [constant GROW]
## where a street band is that close, so a round square meeting a straight sidewalk
## leaves no sliver of ground between them (the bands are cut out afterwards).

## Growth of the paving towards nearby street bands (m).
const GROW := 0.5


## [parts] plus the ring of width [constant GROW] around them where it touches a street
## band (edges within [reach] of [c]).
static func grown(parts: Array, graph: StreetGraph, c: Vector2, reach: float) -> Array:
	var near: Array = []
	for e: StreetGraph.Edge in graph.edges:
		if StreetGraph.polyline_distance(c, e.points) <= reach:
			near.append(StreetCluster.strip(e, StreetGraph.band_half(e.cls) + GROW))
	if near.is_empty():
		return parts
	var out: Array = parts.duplicate()
	for part: PackedVector2Array in parts:
		for ring: PackedVector2Array in Geometry2D.offset_polygon(part, GROW):
			for band: PackedVector2Array in near:
				for piece: PackedVector2Array in Geometry2D.intersect_polygons(ring, band):
					if not Geometry2D.is_polygon_clockwise(piece):
						out.append(piece)
	return StreetPolygons.union(out)
