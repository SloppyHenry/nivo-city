class_name SurfaceRelief
extends RefCounted
## Tiled surfaces of walls, floors and ceilings (`vx_flaeche_*`, see tools/dev/surfaces.py): they
## keep their picture when models are merged, and their relief gets the tangents it needs.


## Whether [param mat] shows a tiled picture with relief.
static func is_tiled(mat: Material) -> bool:
	var std := mat as StandardMaterial3D
	return std != null and std.normal_enabled and std.albedo_texture != null


## [param arrays] with tangents if [param mat] has relief; otherwise unchanged. Pure, thread-safe.
static func with_tangents(arrays: Array, mat: Material) -> Array:
	if not is_tiled(mat) or arrays[Mesh.ARRAY_TANGENT] != null:
		return arrays
	if arrays[Mesh.ARRAY_TEX_UV] == null or arrays[Mesh.ARRAY_NORMAL] == null:
		return arrays
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.generate_tangents()
	return tool.commit_to_arrays()
