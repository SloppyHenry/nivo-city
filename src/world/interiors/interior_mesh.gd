class_name InteriorMesh
extends RefCounted
## Interior geometry from a building GLB: gets `_innen` and
## `_aussen`, cuts floors (triangles touching the height band) and counts
## triangles. Pure: only creates meshes, no nodes in the tree.

const INNEN := "_innen"
const AUSSEN := "_aussen"
## Furniture of the rooms, a mesh of its own (older models have it in [constant INNEN]).
const MOEBEL := "_moebel"
const LIFT_PARTS := {
	"kabine": "_kabine_1",
	"tuer_l": "_lifttuer_e0_1_l",
	"tuer_r": "_lifttuer_e0_1_r",
	"anzeige": "_liftanzeige_1",
	"ruf": "_liftruf_1",
}
## Tolerance at the band edges (m), so floor and ceiling faces are included.
const EPS := 0.01
const ATTRS: Array[int] = [
	Mesh.ARRAY_VERTEX,
	Mesh.ARRAY_NORMAL,
	Mesh.ARRAY_TANGENT,
	Mesh.ARRAY_COLOR,
	Mesh.ARRAY_TEX_UV,
	Mesh.ARRAY_TEX_UV2,
]


## The mesh of the first descendant whose name ends in [suffix]; null if none.
static func part(root: Node, suffix: String) -> ArrayMesh:
	var node := _node(root, suffix)
	return null if node == null else node.mesh as ArrayMesh


static func _node(root: Node, suffix: String) -> MeshInstance3D:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		if String(node.name).ends_with(suffix):
			return node as MeshInstance3D
	return null


## The surfaces [param surfs] of the part [param suffix], moved to where its node stands in the
## model (most stand at its origin).
static func placed(root: Node3D, suffix: String, surfs: Array) -> Array:
	var node := _node(root, suffix)
	var way := Vector3.ZERO if node == null else _place_in(root, node).origin
	if way.is_zero_approx():
		return surfs
	var out := []
	for surf: Array in surfs:
		var arrays: Array = (surf[0] as Array).duplicate()
		var moved := Transform3D(Basis(), way) * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		arrays[Mesh.ARRAY_VERTEX] = moved
		out.append([arrays, surf[1]])
	return out


## Meshes of the first elevator of a building: {kabine, tuer_l, tuer_r, anzeige, ruf}; {}
## without a cabin and door.
static func lift_parts(root: Node) -> Dictionary:
	var out := {}
	for id: String in LIFT_PARTS:
		var mesh := part(root, LIFT_PARTS[id])
		if mesh != null:
			out[id] = mesh
	return out if out.has_all(["kabine", "tuer_l", "tuer_r"]) else {}


## Interior-only model (apartments, `aufteilung="innen"`): all meshes together.
static func all_meshes(root: Node) -> Array[ArrayMesh]:
	var out: Array[ArrayMesh] = []
	var nodes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		nodes.push_front(root)
	for node: Node in nodes:
		var mesh := (node as MeshInstance3D).mesh as ArrayMesh
		if mesh != null:
			out.append(mesh)
	return out


static func triangle_count(mesh: Mesh) -> int:
	if mesh == null:
		return 0
	var n := 0
	for s: int in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		n += (idx.size() if not idx.is_empty() else verts.size()) / 3
	return n


## Part of [mesh] with all triangles whose heights touch [y0, y1].
## Materials are kept per surface; empty surfaces are dropped.
static func slice(mesh: Mesh, y0: float, y1: float) -> ArrayMesh:
	return to_mesh(slice_surfaces(surfaces(mesh), y0, y1))


## Surfaces of [mesh] as an in-memory copy: [[arrays, material], …]. Read once per
## model: `surface_get_arrays` waits for the RenderingServer, which stalled
## the main thread while building floors in the thread (stutter during the elevator ride).
## [read]: copies already made by [InteriorReader].
static func surfaces(mesh: Mesh, read := {}) -> Array:
	if read.has(mesh):
		return read[mesh]
	var out := []
	if mesh == null:
		return out
	for s: int in mesh.get_surface_count():
		out.append([mesh.surface_get_arrays(s), mesh.surface_get_material(s)])
	return out


## Like [method slice], but on [method surfaces] lists (without RenderingServer).
## Computes in Rust ([InteriorSliceRust]) if loaded.
static func slice_surfaces(surfs: Array, y0: float, y1: float) -> Array:
	var out := []
	for surf: Array in surfs:
		if InteriorSliceRust.active():
			var cut := InteriorSliceRust.slice(surf[0], y0 - EPS, y1 + EPS)
			if not cut.is_empty():
				out.append([cut, surf[1]])
			continue
		var keep := _band_indices(surf[0], y0 - EPS, y1 + EPS)
		if not keep.is_empty():
			out.append([_compact(surf[0], keep), surf[1]])
	return out


## Box around all vertices of [surfs].
static func bounds_of(surfs: Array) -> AABB:
	var out := AABB()
	var first := true
	for surf: Array in surfs:
		for v: Vector3 in (surf[0] as Array)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			out = AABB(v, Vector3.ZERO) if first else out.expand(v)
			first = false
	return out


## Box around all meshes under [param root] except the far stage. [param placed]: the parts
## sit at their nodes (revolving door, entrance trim); apartments draw every mesh at the origin.
static func bounds_in(root: Node3D, placed: bool) -> AABB:
	var out := AABB()
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		if mesh == null or mesh.resource_name.ends_with("_fern"):
			continue
		var box := mesh.get_aabb()
		if placed:
			box = _place_in(root, node as Node3D) * box
		out = box if out.size == Vector3.ZERO else out.merge(box)
	return out


## Transform of [param node] relative to [param root] (works outside the tree).
static func _place_in(root: Node3D, node: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	while node != null and node != root:
		xf = node.transform * xf
		node = node.get_parent() as Node3D
	return xf


static func to_mesh(surfs: Array) -> ArrayMesh:
	var out := ArrayMesh.new()
	for surf: Array in surfs:
		var arrays := SurfaceRelief.with_tangents(surf[0], surf[1])
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(out.get_surface_count() - 1, surf[1])
	return out


static func surface_triangles(surfs: Array) -> int:
	var n := 0
	for surf: Array in surfs:
		var idx: PackedInt32Array = (surf[0] as Array)[Mesh.ARRAY_INDEX]
		var verts: PackedVector3Array = (surf[0] as Array)[Mesh.ARRAY_VERTEX]
		n += (idx.size() if not idx.is_empty() else verts.size()) / 3
	return n


## Floor of a point at [height] per floor (floor of each level slightly raised).
static func floor_of(y: float, height: float, floors: int) -> int:
	return clampi(floori((y + 0.1) / height), 0, maxi(floors - 1, 0))


## Indices (three per triangle) of all triangles touching the band.
static func _band_indices(arrays: Array, lo: float, hi: float) -> PackedInt32Array:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if idx.is_empty():
		idx = PackedInt32Array(range(verts.size()))
	var keep := PackedInt32Array()
	for t: int in range(0, idx.size() - 2, 3):
		var a := verts[idx[t]].y
		var b := verts[idx[t + 1]].y
		var c := verts[idx[t + 2]].y
		if minf(a, minf(b, c)) <= hi and maxf(a, maxf(b, c)) >= lo:
			keep.append(idx[t])
			keep.append(idx[t + 1])
			keep.append(idx[t + 2])
	return keep


## New surface arrays with only the used vertices (renumbered).
static func _compact(arrays: Array, keep: PackedInt32Array) -> Array:
	var remap := {}
	var order := PackedInt32Array()
	var new_idx := PackedInt32Array()
	new_idx.resize(keep.size())
	for i: int in keep.size():
		var old := keep[i]
		if not remap.has(old):
			remap[old] = order.size()
			order.append(old)
		new_idx[i] = remap[old]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for a: int in ATTRS:
		if arrays[a] != null:
			out[a] = _pick(arrays[a], order, 4 if a == Mesh.ARRAY_TANGENT else 1)
	out[Mesh.ARRAY_INDEX] = new_idx
	return out


## Picks entries [order] from a packed array ([stride] values per vertex).
static func _pick(src: Variant, order: PackedInt32Array, stride: int) -> Variant:
	var dst: Variant = src.duplicate()
	dst.resize(order.size() * stride)
	for i: int in order.size():
		for k: int in stride:
			dst[i * stride + k] = src[order[i] * stride + k]
	return dst
