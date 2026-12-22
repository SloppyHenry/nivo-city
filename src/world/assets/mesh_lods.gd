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


## Copy of [param mesh] with coarser stages per surface; the mesh itself if none is worth it.
static func auto(mesh: ArrayMesh) -> ArrayMesh:
	if mesh == null or _heaviest(mesh) < MIN_TRIS:
		return mesh
	var tool := ImporterMesh.new()
	for s: int in mesh.get_surface_count():
		tool.add_surface(
			mesh.surface_get_primitive_type(s),
			mesh.surface_get_arrays(s),
			[],
			{},
			mesh.surface_get_material(s),
			mesh.surface_get_name(s)
		)
	tool.generate_lods(MERGE_ANGLE, SPLIT_ANGLE, [])
	return tool.get_mesh()


static func _heaviest(mesh: ArrayMesh) -> int:
	var most := 0
	for s: int in mesh.get_surface_count():
		most = maxi(most, triangles(mesh, s))
	return most


## Triangles of surface [param s] at full detail.
static func triangles(mesh: ArrayMesh, s: int) -> int:
	var indices := mesh.surface_get_array_index_len(s)
	return (indices if indices > 0 else mesh.surface_get_array_len(s)) / 3
