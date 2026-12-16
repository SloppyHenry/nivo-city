extends "res://tests/test_case.gd"
## Opened umbrellas: shared meshes per color, canopy above the head.


func test_mesh_is_shared_per_color() -> void:
	assert_eq(UmbrellaProp.build(2), UmbrellaProp.build(2))
	assert_true(UmbrellaProp.build(2) != UmbrellaProp.build(3))


func test_canopy_is_above_the_hand() -> void:
	var box := UmbrellaProp.build(0).get_aabb()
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
	assert_eq(UmbrellaProp.build(0).get_surface_count(), 3)
