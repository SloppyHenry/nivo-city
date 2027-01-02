extends "res://tests/test_case.gd"
## The look of the houses at night ([CityLook]): who wears it, near and far alike.


func test_only_the_broadway_has_a_look_of_its_own() -> void:
	assert_true(CityLook.has_own("broadway/insel_flach"), "Broadway")
	assert_true(not CityLook.has_own("stadtbauten/gruenderzeit"), "town house")
	assert_true(not CityLook.has_own("hochhaeuser/artdeco"), "tower")


func test_the_near_stage_swaps_the_shared_material() -> void:
	var mesh := _mesh(SurfaceMerger.material())
	CityLook.worn("stadtbauten/gruenderzeit", mesh)
	assert_true(mesh.surface_get_material(0) == SurfaceMerger.material(), "town house keeps it")
	CityLook.worn("broadway/insel_flach", mesh)
	var own := mesh.surface_get_material(0) as ShaderMaterial
	assert_true(own != SurfaceMerger.material(), "Broadway has another one")
	assert_eq(own.get_shader_parameter(CityLook.PARAMETER), 0.0, "without the look")
	assert_true(own.shader == SurfaceMerger.material().shader, "same shader")
	var second := _mesh(SurfaceMerger.material())
	CityLook.worn("broadway/insel_flach", second)
	assert_true(second.surface_get_material(0) == own, "shared by all of them")


func test_the_far_stage_goes_without_as_well() -> void:
	var mesh := _mesh(FarMerger.material(null))
	CityLook.worn("broadway/insel_flach", mesh)
	var mat := mesh.surface_get_material(0) as ShaderMaterial
	assert_eq(mat.get_shader_parameter(CityLook.PARAMETER), 0.0, "without the look")


func test_both_stages_share_the_rules() -> void:
	var rules := "res://assets/shaders/city_look.gdshaderinc"
	for path: String in [SurfaceMerger.SHADER_PATH, FarMerger.SHADER_PATH]:
		var code := (load(path) as Shader).code
		for word: String in [
			rules, "ck_window(", "ck_storey(", "ck_below(", "ck_wall(", "ck_shade("
		]:
			assert_true(word in code, "%s in %s" % [word, path.get_file()])


func _mesh(mat: Material) -> ArrayMesh:
	var box := BoxMesh.new()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box.get_mesh_arrays())
	mesh.surface_set_material(0, mat)
	return mesh
