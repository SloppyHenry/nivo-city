extends "res://tests/test_case.gd"
## Tests für VoxelModel und VoxelMeshBuilder.


## Modell mit einer Farbe und vorgegebener Zellgröße.
func _model(grid: Vector3i) -> VoxelModel:
	var model: VoxelModel = VoxelModel.create(grid, 0.1)
	model.add_color(Color.WHITE)
	return model


## Ein einzelnes Voxel zeigt alle sechs Seiten.
func test_single_voxel_has_six_faces() -> void:
	var model: VoxelModel = _model(Vector3i.ONE)
	model.set_voxel(Vector3i.ZERO, 1)
	assert_eq(model.count_solid(), 1)
	assert_eq(VoxelMeshBuilder.count_visible_faces(model), 6, "Alle sechs Seiten sichtbar.")
	var mesh: ArrayMesh = VoxelMeshBuilder.build(model)
	assert_eq(mesh.get_surface_count(), 1)
	assert_eq(mesh.surface_get_array_len(0), 24)
	assert_eq(mesh.surface_get_array_index_len(0), 36)


## Benachbarte Voxel teilen sich verdeckte Flächen.
func test_two_adjacent_voxels_share_hidden_faces() -> void:
	var model: VoxelModel = _model(Vector3i(2, 1, 1))
	model.fill_box(Vector3i.ZERO, Vector3i(1, 0, 0), 1)
	assert_eq(VoxelMeshBuilder.count_visible_faces(model), 10, "10 statt 12 Flächen.")


## Von außen sieht man nur die 24 Seitenflächen des Würfels.
func test_solid_cube_only_outer_faces() -> void:
	var model: VoxelModel = _model(Vector3i(2, 2, 2))
	model.fill_box(Vector3i.ZERO, Vector3i.ONE, 1)
	assert_eq(model.count_solid(), 8)
	assert_eq(VoxelMeshBuilder.count_visible_faces(model), 24)


## Ohne Voxel entsteht kein Mesh.
func test_empty_model_builds_empty_mesh() -> void:
	var model: VoxelModel = _model(Vector3i(3, 3, 3))
	assert_eq(VoxelMeshBuilder.count_visible_faces(model), 0)
	var mesh: ArrayMesh = VoxelMeshBuilder.build(model)
	assert_eq(mesh.get_surface_count(), 0)


## Leuchtende Voxel bekommen eine eigene Fläche mit Shader-Material.
func test_emissive_voxel_gets_own_surface() -> void:
	var model: VoxelModel = _model(Vector3i(2, 1, 1))
	var glow: int = model.add_color(Color.RED, 3.0)
	model.set_voxel(Vector3i.ZERO, 1)
	model.set_voxel(Vector3i(1, 0, 0), glow)
	var mesh: ArrayMesh = VoxelMeshBuilder.build(model)
	assert_eq(mesh.get_surface_count(), 2, "Matte und leuchtende Fläche getrennt.")


## Außerhalb des Gitters ist ein Voxel leer.
func test_get_voxel_outside_is_empty() -> void:
	var model: VoxelModel = _model(Vector3i(2, 2, 2))
	model.fill_box(Vector3i.ZERO, Vector3i.ONE, 1)
	assert_eq(model.get_voxel(Vector3i(-1, 0, 0)), 0)
	assert_eq(model.get_voxel(Vector3i(5, 0, 0)), 0)


## Der Quader füllt 1 × 3 × 4 = 12 Voxel.
func test_fill_box_counts() -> void:
	var model: VoxelModel = _model(Vector3i(4, 4, 4))
	model.fill_box(Vector3i(1, 1, 1), Vector3i(2, 3, 2), 1)
	assert_eq(model.count_solid(), 12)


## Das Pivot liegt unten mittig: y = 0, Mitte in x und z.
func test_pivot_is_bottom_center() -> void:
	var model: VoxelModel = VoxelModel.create(Vector3i(2, 1, 2), 0.5)
	model.add_color(Color.WHITE)
	model.fill_box(Vector3i.ZERO, Vector3i(1, 0, 1), 1)
	var box: AABB = VoxelMeshBuilder.build(model).get_aabb()
	assert_almost_eq(box.position.x, -0.5)
	assert_almost_eq(box.position.y, 0.0)
	assert_almost_eq(box.end.x, 0.5)


## Die Normalen zeigen nach außen; die vordere Fläche ist im Uhrzeigersinn.
func test_face_normals_point_outward() -> void:
	var model: VoxelModel = _model(Vector3i.ONE)
	model.set_voxel(Vector3i.ZERO, 1)
	var mesh: ArrayMesh = VoxelMeshBuilder.build(model)
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	assert_eq(verts.size(), 24)
	for face: int in range(6):
		var v0: Vector3 = verts[face * 4]
		var v1: Vector3 = verts[face * 4 + 1]
		var v2: Vector3 = verts[face * 4 + 2]
		var normal: Vector3 = normals[face * 4]
		var winding: Vector3 = (v1 - v0).cross(v2 - v0)
		assert_true(winding.dot(normal) < 0.0, "Fläche %d falsche Wicklung." % face)
