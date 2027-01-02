extends "res://tests/test_case.gd"
## Relief of the sidewalk slabs ([PavingRelief]).


func test_every_slab_material_shares_one_texture() -> void:
	var a := RoadTextures.wet_slabs()
	var b := RoadTextures.wet_slabs()
	var tex := a.get_shader_parameter("relief_tex") as Texture2D
	assert_true(tex != null and tex == b.get_shader_parameter("relief_tex"))
	assert_eq(tex.get_width(), ClassDB.class_get_integer_constant(PavingRelief.NATIVE, &"SIZE"))
	assert_true(tex.get_image().has_mipmaps(), "calm in the distance")


func test_deep_joints_only_from_high_light_quality_on() -> void:
	var before := PavingRelief.wanted
	PavingRelief.use(PavingRelief.RELIEF)
	assert_eq(PavingRelief.relief_at(SettingsOptions.Quality.HIGH), PavingRelief.RELIEF)
	var flat := PavingRelief.relief_at(SettingsOptions.Quality.MEDIUM)
	assert_eq(flat.x, 0.0)
	assert_eq(flat.y, PavingRelief.RELIEF.y, "the slopes stay")
	assert_eq(PavingRelief.relief_at(SettingsOptions.Quality.LOW), Vector2.ZERO, "off")
	PavingRelief.use(before)
