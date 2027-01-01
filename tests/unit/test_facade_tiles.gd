extends "res://tests/test_case.gd"
## [FacadeTiles]: the table names real models and tiles; the tiles reach the merged near mesh.

const HOUSE := "haeuser/stadthaus_wohnen"


func _box(color: Color, title: String) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.resource_name = title
	var arrays := BoxMesh.new().get_mesh_arrays()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat)
	var out := MeshInstance3D.new()
	out.mesh = mesh
	return out


func test_table_names_real_models_and_tiles() -> void:
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FacadeTiles.TABLE))
	assert_true(table.size() > 300)
	for key: String in table:
		assert_true(BuildingAssets.exists(key), key)
		for pair: Array in (table[key] as Dictionary).values():
			for tile: String in pair:
				assert_true(tile.is_empty() or tile in FacadeTiles.names(), "%s: %s" % [key, tile])


## Stones and joints of a wall are single blocks: one tone without a tile shows as a grid.
func test_joints_wear_the_tile_of_their_stones() -> void:
	var gate := FacadeTiles.of("bonn_wahrzeichen_p2/sterntor")
	assert_eq(gate["vx_2e2c32"], gate["vx_5a544a"], "Fugen am Stadttor")
	var tower := FacadeTiles.of("koeln_wahrzeichen/hahnentorburg")
	for tone: String in ["vx_dacdb0", "vx_b2a284", "vx_aa9c80", "vx_b6a888", "vx_bcac8c"]:
		assert_eq(tower[tone].x, tower["vx_cfc2a4"].x, tone)
	for tone: String in ["vx_8a8478", "vx_5a5650", "vx_5e5246"]:
		assert_eq(tower[tone].x, tower["vx_46423e"].x, tone)


func test_layers_match_the_shader() -> void:
	var code := (load(SurfaceMerger.SHADER_PATH) as Shader).code
	assert_true(code.contains("tile_depth[%d]" % FacadeTiles.names().size()))
	assert_true(code.contains("tile_size[%d]" % FacadeTiles.names().size()))
	assert_true(Array(FacadeTiles.sizes()).all(func(m: float) -> bool: return m > 0.5))
	var small := load(FacadeTiles.DIR + "tiles_2m.png") as TextureLayered
	var big := load(FacadeTiles.DIR + "tiles_8m.png") as TextureLayered
	assert_eq(small.get_layers() + big.get_layers(), FacadeTiles.names().size())


func test_tiles_reach_the_merged_mesh() -> void:
	var root := Node3D.new()
	root.add_child(_box(NeonPalette.NEON_PINK, "vx_wall"))
	root.add_child(_box(NeonPalette.NEON_CYAN, "vx_other"))
	var lamp := _box(NeonPalette.NEON_YELLOW, "vx_lamp")
	(lamp.mesh.surface_get_material(0) as StandardMaterial3D).emission_enabled = true
	root.add_child(lamp)
	var flat := GlbFlattener.flatten(root, [], true, "", {"vx_wall": Vector2(3, 5)})
	var mesh := SurfaceMerger.merge(flat, true)
	root.free()
	assert_eq(mesh.get_surface_count(), 1)
	var uvs: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	assert_eq(uvs.size(), 72)
	assert_eq(uvs.count(Vector2(3, 5)), 24)
	assert_eq(uvs.count(Vector2.ZERO), 48)


func test_stored_meshes_share_one_material() -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, BoxMesh.new().get_mesh_arrays())
	mesh.surface_set_material(0, SurfaceMerger.material().duplicate())
	SurfaceMerger.share_material(mesh)
	assert_true(mesh.surface_get_material(0) == SurfaceMerger.material())
	SurfaceMerger.share_material(null)


func test_a_real_house_wears_tiles() -> void:
	var a := BuildingAssets.near_mesh(HOUSE).surface_get_arrays(0)
	var seen := {}
	for uv: Vector2 in a[Mesh.ARRAY_TEX_UV] as PackedVector2Array:
		seen[uv] = true
	assert_true(seen.size() > 2, str(seen.keys()))
