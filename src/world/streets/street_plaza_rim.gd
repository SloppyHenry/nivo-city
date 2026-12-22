class_name StreetPlazaRim
extends RefCounted
## Square paving next to street bands (swept meshing): the paving grows by [constant GROW]
## where a street band is that close, so a round square meeting a straight sidewalk
## leaves no sliver of ground between them (the bands are cut out afterwards).

## The paving reaches this far under the sidewalk edge (m), so no hairline stays open;
## it lies [constant SINK] lower there to avoid flicker.
const TUCK := 0.03
const SINK := 0.005
## Extra search distance for junction clusters whose surfaces may reach into a square (m).
const CLUSTER_REACH := 60.0
## Growth of the paving towards nearby street bands (m).
const GROW := 0.5


## [parts] plus the ring of width [constant GROW] around them where it touches a street
## band or junction (edges within [reach] of [c]).
static func grown(parts: Array, graph: StreetGraph, c: Vector2, reach: float) -> Array:
	var near: Array = []
	for e: StreetGraph.Edge in graph.edges:
		if StreetGraph.polyline_distance(c, e.points) <= reach:
			near.append(StreetCluster.strip(e, StreetGraph.band_half(e.cls) + GROW))
	for cl: StreetJunction.Cluster in StreetJunction.clusters(graph):
		if StreetGraph.polyline_distance(c, graph.edges[cl.edges[0]].points) <= reach:
			for hull: PackedVector2Array in cl.hull:
				near.append_array(Geometry2D.offset_polygon(hull, GROW))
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


## [parts] minus the built surfaces of node [n]'s junction cluster (once per cluster,
## [done] remembers it): the paving meets the swept sidewalk corner exactly.
static func cut_junction(
	parts: Array, graph: StreetGraph, n: int, jd: Dictionary, done: Dictionary
) -> Array:
	var idx: int = jd.get(n, {}).get("cluster", -1)
	if idx < 0 or done.has(idx):
		return parts
	done[idx] = true
	var ms := StreetMesher.MeshSet.new()
	StreetJunctionMesh.build(ms, graph, StreetJunction.clusters(graph)[idx], jd)
	var out := parts
	for surf: StreetMesher.Surface in [ms.asphalt, ms.curb, ms.sidewalk]:
		for tri: PackedVector2Array in StreetClip.surface_tris(surf):
			if absf((tri[1] - tri[0]).cross(tri[2] - tri[0])) > 1e-6:
				var next: Array = []
				for part: PackedVector2Array in out:
					next.append_array(Geometry2D.clip_polygons(part, tri))
				out = StreetPolygons.solid(next)
	return out


## [parts] minus edge [i]'s band between its mouths (grown into squares like its ribbon).
static func cut_ribbon(parts: Array, graph: StreetGraph, i: int, jd: Dictionary) -> Array:
	var e := StreetSweepConflicts.at_square(graph, i)
	var len := StreetMesher.path_length(e.points)
	var s0 := StreetMesher._cut(jd, "pull_sw", e.a, i)
	var s1 := len - StreetMesher._cut(jd, "pull_sw", e.b, i)
	if s1 - s0 < 0.05:
		return parts
	var band := StreetCluster.strip(e, StreetGraph.band_half(e.cls) - TUCK, s0, s1)
	var out: Array = []
	for part: PackedVector2Array in parts:
		out.append_array(Geometry2D.clip_polygons(part, band))
	return StreetPolygons.solid(out)
