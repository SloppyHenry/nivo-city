class_name StreetSweep
extends RefCounted
## Street cross-section as one profile (Rust `StreetSweepNative`): roadway, then per
## side a vertical curb face looking at the roadway, the curb top and the sidewalk, all
## sharing their vertices. Used along the edges ([method edge]) and along the junction
## corners ([StreetJunctionMesh]), so both meet in identical cross-sections.

const NATIVE := &"StreetSweepNative"
## Curb height above the roadway; the sidewalk lies flush with the curb top.
const CURB_H := StreetMesher.SIDEWALK_LIFT
## Profile knots (lateral distance from the roadway edge, lift, layer to the next knot):
## curb face, curb top, sidewalk (the last knot gets the sidewalk width per station).
const PROFILE: Array[float] = [
	0.0,
	0.0,
	1.0,
	0.0,
	CURB_H,
	1.0,
	StreetRules.CURB_WIDTH,
	CURB_H,
	2.0,
	StreetRules.CURB_WIDTH,
	CURB_H,
	2.0,
]
## Numbers per station ([method station]).
const STRIDE := 9
## Meta key on a [StreetGraph]: swept meshing scope ([method begin]).
const SCOPE := &"sweep_scope"

## Can be switched off for before/after comparisons (old clipped meshing).
static var enabled := true


## Swept meshing is switched on and the Rust part is there.
static func wanted() -> bool:
	return enabled and ClassDB.class_exists(NATIVE)


## True only while swept surfaces of [param graph] are built ([method build_swept],
## [method begin]): the junction rules then shape for the mesh. Lanes, markings, walkways
## and building plots always see the classic junctions, so traffic stays the same with and
## without sweep. The scope is a mark on the graph, not a static flag: background threads
## build their own graphs at the same time.
static func active(graph: StreetGraph) -> bool:
	return bool(graph.get_meta(SCOPE, false)) and wanted()


## Sets the scope of [param graph] to [param on]; returns the previous value for [method finish].
static func begin(graph: StreetGraph, on: bool) -> bool:
	var was := bool(graph.get_meta(SCOPE, false))
	if on != was:
		graph.set_meta(SCOPE, on)
	return was


static func finish(graph: StreetGraph, was: bool) -> void:
	if bool(graph.get_meta(SCOPE, false)) != was:
		graph.set_meta(SCOPE, was)


## Junction data as the mesh sees it (swept if switched on), for checks against the mesh.
static func mesh_junctions(graph: StreetGraph) -> Dictionary:
	var was := begin(graph, wanted())
	var out := StreetJunction.junction_data(graph)
	finish(graph, was)
	return out


## Turn room and swept surfaces of the whole graph, in the meshing scope.
static func build_swept(
	graph: StreetGraph, plan: StreetPlanData, focus: Rect2
) -> StreetMesher.MeshSet:
	var was := begin(graph, true)
	StreetTurnRoom.apply(graph, plan)
	graph.set_meta(StreetRim.KEY, StreetRim.of(plan))
	var out := build_all(graph, focus)
	graph.remove_meta(StreetRim.KEY)
	finish(graph, was)
	return out


static func _index(cls: int) -> int:
	return clampi(cls, 0, StreetGraph.SIDEWALK_WIDTH.size() - 1)


## Profile scale of a class: 1 with curb and sidewalk, 0 without.
static func scale_of(cls: int) -> float:
	return 1.0 if StreetGraph.SIDEWALK_WIDTH[_index(cls)] > 0.0 else 0.0


## Sidewalk width of a class beyond the curb (curb plus sidewalk = the class's sidewalk
## width, as in [method StreetGraph.band_half]).
static func walk_of(cls: int) -> float:
	return maxf(0.0, StreetGraph.SIDEWALK_WIDTH[_index(cls)] - StreetRules.CURB_WIDTH)


## Appends one station: base point [b] (roadway edge), height [y], outward unit normal
## [n], miter scale [m], profile scale [s], sidewalk width [w], fall of its outer edge [fall].
static func station(
	out: PackedFloat64Array,
	b: Vector2,
	y: float,
	n: Vector2,
	m: float,
	s: float,
	w: float,
	fall := 0.0
) -> void:
	out.append_array(PackedFloat64Array([b.x, b.y, y, n.x, n.y, m, s, w, fall]))


## Sweeps the profile along [st] into curb and sidewalk of [meshes].
static func emit(meshes: StreetMesher.MeshSet, st: PackedFloat64Array) -> void:
	if st.size() < 2 * STRIDE:
		return
	var res: Array = ClassDB.class_call_static(NATIVE, &"sweep", st, PackedFloat64Array(PROFILE))
	_add(meshes.curb, res[1])
	_add(meshes.sidewalk, res[2])


static func _add(surf: StreetMesher.Surface, corners: PackedVector3Array) -> void:
	var base := surf.verts.size()
	surf.verts.append_array(corners)
	for v: Vector3 in corners:
		surf.uvs.append(Vector2(v.x, v.z))
	for k: int in corners.size():
		surf.indices.append(base + k)
	surf.tris += corners.size() / 3


## Roadway and both sides of edge [e] of [param graph] from arc [s0] to [s1].
static func edge(
	meshes: StreetMesher.MeshSet, graph: StreetGraph, e: StreetGraph.Edge, s0: float, s1: float
) -> void:
	if s1 - s0 < 1e-3:
		return
	var half := StreetGraph.road_half(e.cls)
	var fr := StreetRim.split(graph, frames(e.points, s0, s1), e.cls)
	var y0 := StreetMesher.Y_OFFSET
	var paved := e.cls == StreetGraph.Class.PEDESTRIAN
	var road := meshes.sidewalk if paved else meshes.asphalt
	for k: int in range(1, fr.size()):
		var a: Array = fr[k - 1]
		var b: Array = fr[k]
		var pa: Vector3 = a[0]
		var pb: Vector3 = b[0]
		var la: Vector2 = a[1] * half
		var lb: Vector2 = b[1] * half
		road.add_quad(
			Vector3(pa.x - la.x, pa.y + y0, pa.z - la.y),
			Vector3(pa.x + la.x, pa.y + y0, pa.z + la.y),
			Vector3(pb.x + lb.x, pb.y + y0, pb.z + lb.y),
			Vector3(pb.x - lb.x, pb.y + y0, pb.z - lb.y)
		)
	var s := scale_of(e.cls)
	if s <= 0.0:
		return
	for side: float in [1.0, -1.0]:
		var st := PackedFloat64Array()
		for f: Array in fr:
			var p: Vector3 = f[0]
			var off: Vector2 = f[1] * side
			var m := off.length()
			var b := Vector2(p.x, p.z) + off * half
			var fall := StreetRim.fall_at(graph, p, e.cls)
			station(st, b, p.y + y0, off / m, m, s, walk_of(e.cls), fall)
		emit(meshes, st)


## Cross-sections of [StreetMesher.frames] (ends perpendicular, corners mitered, extra
## sections with the exact normal of their piece).
static func frames(points: Array[Vector3], s0: float, s1: float) -> Array:
	return StreetMesher.frames(points, s0, s1)


## Edges without a ribbon: absorbed ones and those inside a cluster ([member
## StreetJunction.Cluster.inner]).
static func no_ribbon(graph: StreetGraph) -> Dictionary:
	var out := StreetJunction.absorbed(graph).duplicate()
	for cl: StreetJunction.Cluster in StreetJunction.clusters(graph):
		for i: int in cl.inner:
			out[i] = true
	return out


## All street surfaces of [graph]: ribbons of the edges between their cutbacks, junction
## clusters from their outlines ([StreetJunctionMesh]). No clipping.
static func build_all(graph: StreetGraph, focus: Rect2) -> StreetMesher.MeshSet:
	var meshes := StreetMesher.MeshSet.new()
	var jd := StreetJunction.junction_data(graph)
	var gone := StreetSweep.no_ribbon(graph)
	var all: Array[int] = []
	for i: int in graph.edges.size():
		if not gone.has(i):
			all.append(i)
	# Conflicts over the whole graph: a ribbon in the window may cross one outside it.
	var bad := StreetSweepConflicts.around(StreetSweepConflicts.find(graph, all, jd), focus)
	var apart := {}
	for i: int in all:
		if not bad.has(i) and MeshFocus.wanted(focus, MeshFocus.edge_box(graph.edges[i])):
			_ribbon(meshes, graph, StreetSweepConflicts.at_square(graph, i), i, jd)
	for grown: bool in [false, true]:  # Grown dead ends give way to everything else.
		for i: int in bad:
			var e: StreetGraph.Edge = bad[i]
			if (e.points.size() != graph.edges[i].points.size()) == grown:
				apart[i] = StreetMesher.MeshSet.new()
				_ribbon(apart[i], graph, e, i, jd)
	for cl: StreetJunction.Cluster in StreetJunction.clusters(graph):
		if MeshFocus.wanted(focus, MeshFocus.cluster_box(cl)):
			StreetJunctionMesh.build(meshes, graph, cl, jd)
	if not apart.is_empty():
		StreetSweepConflicts.clip_into(meshes, graph, apart)
	meshes.tri_counts = {
		"asphalt": meshes.asphalt.tris,
		"sidewalk": meshes.sidewalk.tris,
		"curb": meshes.curb.tris,
	}
	return meshes


static func _ribbon(
	into: StreetMesher.MeshSet, graph: StreetGraph, e: StreetGraph.Edge, i: int, jd: Dictionary
) -> void:
	var len := StreetMesher.path_length(e.points)
	edge(
		into,
		graph,
		e,
		StreetMesher._cut(jd, "pull_sw", e.a, i),
		len - StreetMesher._cut(jd, "pull_sw", e.b, i)
	)
