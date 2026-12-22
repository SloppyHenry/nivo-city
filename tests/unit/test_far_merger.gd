extends "res://tests/test_case.gd"
## [FarMerger]: far surfaces become one surface; colors, glow and kind stay per vertex.


func _tri(mesh: ArrayMesh, mat: StandardMaterial3D) -> void:
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)


func _flat(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if energy > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = energy
	return mat


func test_flat_surfaces_become_one() -> void:
	var mesh := ArrayMesh.new()
	_tri(mesh, _flat(NeonPalette.NEON_PINK, 0.0))
	_tri(mesh, _flat(NeonPalette.NEON_CYAN, 2.0))
	var out := FarMerger.merge(mesh)
	assert_eq(out.get_surface_count(), 1)
	var a := out.surface_get_arrays(0)
	assert_eq((a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), 6)
	assert_eq((a[Mesh.ARRAY_INDEX] as PackedInt32Array)[3], 3)
	var cols: PackedColorArray = a[Mesh.ARRAY_COLOR]
	assert_almost_eq(cols[0].a, 0.0, 0.01)
	assert_almost_eq(cols[3].a, 2.0 / SurfaceMerger.ENERGY_SCALE, 0.01)
	var kinds: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
	assert_almost_eq(kinds[0].x, FarMerger.KIND_SRGB, 0.01)


func test_single_surface_unchanged() -> void:
	var mesh := ArrayMesh.new()
	_tri(mesh, _flat(NeonPalette.NEON_PINK, 0.0))
	assert_true(FarMerger.merge(mesh) == mesh)


func test_foreign_emission_stays_separate() -> void:
	var mesh := ArrayMesh.new()
	_tri(mesh, _flat(NeonPalette.NEON_PINK, 0.0))
	_tri(mesh, _flat(NeonPalette.NEON_CYAN, 1.0))
	var odd := _flat(NeonPalette.NEON_VIOLET, 1.0)
	odd.emission = NeonPalette.NEON_YELLOW
	_tri(mesh, odd)
	assert_eq(FarMerger.merge(mesh).get_surface_count(), 2)


func _part(mat: Material, painted: bool) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.BACK)
	if painted:
		st.set_color(NeonPalette.NEON_YELLOW)
	for at: Vector3 in [Vector3.ZERO, Vector3.RIGHT, Vector3.UP]:
		st.add_vertex(at)
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	var out := MeshInstance3D.new()
	out.mesh = mesh
	return out


## Panes share a material across parts with and without vertex colors: wall and panes both
## survive flattening, and after the merge only the panes glow.
func test_near_merge_keeps_wall_dark_and_panes_lit() -> void:
	var wall := _flat(NeonPalette.NEON_PINK, 0.0)
	var pane := _flat(NeonPalette.NEON_YELLOW, 2.0)
	pane.vertex_color_use_as_albedo = true
	for first: bool in [true, false]:
		var root := Node3D.new()
		root.add_child(_part(wall, true))
		root.add_child(_part(pane, first))
		root.add_child(_part(pane, not first))
		var flat := GlbFlattener.flatten(root, PackedStringArray(), true)
		root.free()
		assert_eq(flat.get_surface_count(), 2, "Wand und Scheiben")
		var out := SurfaceMerger.merge(flat)
		assert_eq(out.get_surface_count(), 1)
		var cols: PackedColorArray = out.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		assert_eq(cols.size(), 9)
		assert_almost_eq(cols[0].a, 0.0, 0.01, "Wand leuchtet nicht")
		for i: int in range(3, 9):
			assert_almost_eq(cols[i].a, 2.0 / SurfaceMerger.ENERGY_SCALE, 0.01, "Scheibe")
