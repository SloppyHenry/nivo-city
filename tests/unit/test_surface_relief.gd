extends "res://tests/test_case.gd"
## Tiled walls and floors: the picture survives the merging of models, the relief gets tangents.


func _tiled() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = PlaceholderTexture2D.new()
	mat.normal_enabled = true
	return mat


func _house(mat: Material) -> Node3D:
	var root := Node3D.new()
	for m: Material in [mat, StandardMaterial3D.new(), StandardMaterial3D.new()]:
		var a: Array = []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
		a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
		a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.UP])
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mesh.surface_set_material(0, m)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		root.add_child(mi)
	return root


func _surface_of(mesh: ArrayMesh, mat: Material) -> Array:
	for s: int in mesh.get_surface_count():
		if mesh.surface_get_material(s) == mat:
			return mesh.surface_get_arrays(s)
	return []


func _check(mesh: ArrayMesh, mat: Material, label: String) -> void:
	assert_eq(mesh.get_surface_count(), 2, "%s: tiles apart, the rest in one" % label)
	var arrays := _surface_of(mesh, mat)
	assert_true(not arrays.is_empty(), "%s: tiles are kept" % label)
	if arrays.is_empty():
		return
	assert_eq((arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array)[1], Vector2.RIGHT, label)
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	assert_eq(tangents.size(), 12, "%s: tangents" % label)
	assert_true(tangents[0] > 0.99, "%s: tangent follows the tile to the right" % label)


func test_the_picture_survives_the_merging() -> void:
	var mat := _tiled()
	var root := _house(mat)
	var flat := GlbFlattener.flatten(root, PackedStringArray(), true)
	root.free()
	_check(flat, mat, "flattened")
	flat.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, flat.surface_get_arrays(1))
	flat.surface_set_material(2, StandardMaterial3D.new())
	_check(SurfaceMerger.merge(flat), mat, "merged")


func test_an_interior_gets_tangents() -> void:
	var mat := _tiled()
	var root := _house(mat)
	var surfs := GlbFlattener.surfaces_of(root, PackedStringArray(), {})
	root.free()
	var arrays := _surface_of(InteriorMesh.to_mesh(surfs), mat)
	assert_eq((arrays[Mesh.ARRAY_TANGENT] as PackedFloat32Array).size(), 12, "tangents")


func test_plain_materials_stay_as_they_are() -> void:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	assert_true(SurfaceRelief.with_tangents(arrays, StandardMaterial3D.new()) == arrays)
