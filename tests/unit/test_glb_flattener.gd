extends "res://tests/test_case.gd"
## Merging surfaces that differ in their columns: one with UVs or vertex colors, one without,
## in any order. The engine used to reject such a merged surface, so the parts were missing.


func _part(columns: Array[int], mat: Material) -> MeshInstance3D:
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
	if columns.has(Mesh.ARRAY_TEX_UV):
		a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ONE, Vector2.ONE, Vector2.ONE])
	if columns.has(Mesh.ARRAY_COLOR):
		a[Mesh.ARRAY_COLOR] = PackedColorArray([Color.RED, Color.RED, Color.RED])
	var mi := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mesh.surface_set_material(0, mat)
	mi.mesh = mesh
	return mi


func test_mixed_columns_keep_every_part() -> void:
	var none: Array[int] = []
	for slot: int in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_COLOR]:
		var with: Array[int] = [slot]
		for order: Array in [[with, none], [none, with], [none, with, none]]:
			var mat := StandardMaterial3D.new()
			mat.emission_enabled = true
			var root := Node3D.new()
			for columns: Array[int] in order:
				root.add_child(_part(columns, mat))
			var mesh := GlbFlattener.flatten(root, PackedStringArray(), true)
			root.free()
			assert_eq(mesh.get_surface_count(), 1, "eine Fläche")
			if mesh.get_surface_count() == 1:
				assert_eq(mesh.surface_get_array_len(0), 3 * order.size(), "alle Teile drin")
