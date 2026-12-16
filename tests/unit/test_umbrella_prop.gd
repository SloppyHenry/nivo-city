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
