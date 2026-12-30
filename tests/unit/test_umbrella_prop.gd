extends "res://tests/test_case.gd"
## Opened umbrellas: shared shapes, a look per color and pattern, canopy above the head.


func test_looks_share_the_shape_and_differ_in_color() -> void:
	var seen := {}
	var shapes := {}
	for i: int in UmbrellaProp.variants():
		var prop := UmbrellaProp.new(i)
		shapes[prop.mesh] = true
		var cloth := prop.get_surface_override_material(0) as StandardMaterial3D
		var neon := prop.get_surface_override_material(1) as StandardMaterial3D
		assert_true(neon.emission_enabled, "rim and pattern glow")
		seen[[prop.mesh, cloth.albedo_color, neon.albedo_color]] = true
		prop.free()
	assert_eq(shapes.size(), UmbrellaProp.Pattern.size())
	assert_eq(seen.size(), UmbrellaProp.variants())


func test_canopy_is_above_the_hand() -> void:
	var box := UmbrellaProp.shape(0).get_aabb()
	assert_true(box.end.y > 1.0, "canopy top above head height")
	assert_true(box.size.x > 0.9, "wide enough to cover a person")


func test_any_index_gives_a_color() -> void:
	var prop := UmbrellaProp.new(-7)
	assert_true(prop.mesh != null)
	prop.free()


func test_rim_always_glows_and_patterns_differ() -> void:
	assert_true(UmbrellaProp.is_neon(UmbrellaProp.RADIUS, 0, UmbrellaProp.RADIUS, 0))
	assert_false(UmbrellaProp.is_neon(2, 1, 2.2, UmbrellaProp.Pattern.RIM))
	assert_true(UmbrellaProp.is_neon(3, 0, 3.0, UmbrellaProp.Pattern.SPOKES))
	assert_true(UmbrellaProp.is_neon(4, 0, 4.0, UmbrellaProp.Pattern.RING))
	assert_eq(UmbrellaProp.shape(0).get_surface_count(), 3)
