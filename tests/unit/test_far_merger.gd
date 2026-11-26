extends "res://tests/test_case.gd"
## [FarMerger]: Fern-Flächen werden eine Surface, Farben, Leuchtstärke und Art bleiben je Vertex.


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
