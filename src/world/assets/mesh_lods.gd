class_name MeshLods
extends RefCounted
## Coarser index lists for meshes built at load time. Imported GLBs get theirs from the importer,
## but flattening and merging builds new meshes without any: trees then drew all of their
## triangles up to the end of their near stage. The engine picks the list whose error stays below
## one pixel ([member Viewport.mesh_lod_threshold]), so the silhouette does not change.

## Surfaces with fewer triangles are not worth it.
const MIN_TRIS := 60
## Angle (degrees) up to which the simplifier may join neighbouring normals.
const MERGE_ANGLE := 60.0
const SPLIT_ANGLE := 25.0
## Suffix of the coarse part in the street GLBs.
const FERN := "_fern"


## Copy of [param mesh] with coarser stages per surface; the mesh itself if none is worth it.
## [param steps]: also the stages of [MeshStages] for these grids (m).
static func auto(mesh: ArrayMesh, steps := PackedFloat32Array()) -> ArrayMesh:
	if mesh == null or _heaviest(mesh) < MIN_TRIS:
		return mesh
	var tool := ImporterMesh.new()
	for s: int in mesh.get_surface_count():
		tool.add_surface(
			mesh.surface_get_primitive_type(s),
			indexed(mesh.surface_get_arrays(s)),
			[],
			{},
			mesh.surface_get_material(s),
			mesh.surface_get_name(s)
		)
	tool.generate_lods(MERGE_ANGLE, SPLIT_ANGLE, [])
	return tool.get_mesh() if steps.is_empty() else MeshStages.mesh(tool, steps)


## [param arrays] of a triangle surface with equal corners shared: the same picture from fewer
## vertices. [method ImporterMesh.generate_lods] silently skips surfaces without an index list.
static func indexed(arrays: Array) -> Array:
	var had: Variant = arrays[Mesh.ARRAY_INDEX]
	if had != null and not (had as PackedInt32Array).is_empty():
		return arrays
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.index()
	return tool.commit_to_arrays()


## Copy of the flattened street model [param near] whose plain surface switches to the coarse
## `_fern` part of [param root] as soon as one of its voxels is smaller than a pixel. Both live in
## one mesh, so no shifted second copy can show up. Glowing surfaces keep their shape.
static func with_fern(root: Node3D, near: ArrayMesh) -> ArrayMesh:
	var voxel := float(GlbMeta.lod(root).get("voxel_fern_m", 0.0))
	if voxel <= 0.0:
		return near
	return combine(near, GlbFlattener.flatten_suffix(root, FERN, true), voxel)


## [param near] with the plain surface of [param coarse] as its stage for errors up to
## [param error] m.
static func combine(near: ArrayMesh, coarse: ArrayMesh, error: float) -> ArrayMesh:
	var far := _plain_surface(coarse)
	var own := _plain_surface(near)
	if far < 0 or own < 0 or triangles(coarse, far) >= triangles(near, own):
		return near
	var out := ArrayMesh.new()
	for s: int in near.get_surface_count():
		var arrays := near.surface_get_arrays(s)
		var lods := {}
		if s == own:
			var first := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			var extra := coarse.surface_get_arrays(far)
			lods[error] = _shifted(extra[Mesh.ARRAY_INDEX], first)
			arrays = _joined(arrays, extra)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
		out.surface_set_material(s, near.surface_get_material(s))
	return out


## Index of the shared surface with vertex colors; -1 without one.
static func _plain_surface(mesh: ArrayMesh) -> int:
	for s: int in mesh.get_surface_count():
		if mesh.surface_get_material(s) == GlbFlattener.plain_material():
			return s
	return -1


## Vertices of both surfaces, indices of [param a] only.
static func _joined(a: Array, b: Array) -> Array:
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	for slot: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR]:
		out[slot] = a[slot] + b[slot]
	out[Mesh.ARRAY_INDEX] = a[Mesh.ARRAY_INDEX]
	return out


static func _shifted(indices: PackedInt32Array, by: int) -> PackedInt32Array:
	var out := indices.duplicate()
	for i: int in out.size():
		out[i] += by
	return out


static func _heaviest(mesh: ArrayMesh) -> int:
	var most := 0
	for s: int in mesh.get_surface_count():
		most = maxi(most, triangles(mesh, s))
	return most


## Triangles of surface [param s] at full detail.
static func triangles(mesh: ArrayMesh, s: int) -> int:
	var indices := mesh.surface_get_array_index_len(s)
	return (indices if indices > 0 else mesh.surface_get_array_len(s)) / 3
