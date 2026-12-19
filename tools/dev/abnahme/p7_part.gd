class_name P7Part
extends RefCounted
## One test piece of the street engine run: its share of the surfaces, center lines and
## junction hulls, checked on its own ([StreetSeamCheck]).

var layers: Array[StreetMesher.Surface] = [
	StreetMesher.Surface.new(), StreetMesher.Surface.new(), StreetMesher.Surface.new()
]
var pts: Array[PackedVector3Array] = []
var info := PackedFloat64Array()
var hulls: Array[PackedVector2Array] = []

## Piece rects by name ([member P7Strecke.rects]); set before splitting.
static var rects := {}


## Name of the piece whose rect holds (x, z), or "".
static func key_of(x: float, z: float) -> String:
	var p := Vector2(x, z)
	for n: String in rects:
		if (rects[n] as Rect2).grow(30.0).has_point(p):
			return n
	return ""


## Distributes the triangles of asphalt, curb and sidewalk by their first corner.
static func split(meshes: StreetMesher.MeshSet, parts: Dictionary) -> void:
	var src: Array[StreetMesher.Surface] = [meshes.asphalt, meshes.curb, meshes.sidewalk]
	for layer: int in 3:
		var s := src[layer]
		for t: int in range(0, s.indices.size(), 3):
			var a := s.verts[s.indices[t]]
			var part: P7Part = parts.get(key_of(a.x, a.z))
			if part == null:
				continue
			var dst := part.layers[layer]
			var base := dst.verts.size()
			for j: int in 3:
				dst.verts.append(s.verts[s.indices[t + j]])
				dst.indices.append(base + j)
			dst.tris += 1


## Center lines and hulls the same way (lines by their middle point).
static func split_graph(graph: StreetGraph, parts: Dictionary) -> void:
	var all_pts: Array[PackedVector3Array] = []
	var all_info := PackedFloat64Array()
	StreetSeamCheck._lines(graph, all_pts, all_info)
	for i: int in all_pts.size():
		var p := all_pts[i]
		var m := p[p.size() / 2]
		var part: P7Part = parts.get(key_of(m.x, m.z))
		if part != null:
			part.pts.append(p)
			part.info.append_array(all_info.slice(i * 6, i * 6 + 6))
	var was := StreetSweep.begin(graph, StreetSweep.wanted())  # hulls as the mesh sees them
	for cl: StreetJunction.Cluster in StreetJunction.clusters(graph):
		for h: PackedVector2Array in cl.hull:
			var part: P7Part = parts.get(key_of(h[0].x, h[0].y))
			if part != null:
				part.hulls.append(h)
	StreetSweep.finish(graph, was)


func check() -> Dictionary:
	var verts: Array[PackedVector3Array] = []
	var indices: Array[PackedInt32Array] = []
	for s: StreetMesher.Surface in layers:
		verts.append(s.verts)
		indices.append(s.indices)
	return ClassDB.class_call_static(
		StreetSeamCheck.NATIVE, &"measure", verts, indices, pts, info, hulls
	)
