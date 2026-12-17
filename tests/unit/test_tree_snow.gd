extends "res://tests/test_case.gd"
## Snow stages of the soft-voxel trees ([TreeSnow]).


func test_stage_follows_snow_cover() -> void:
	assert_eq(TreeSnow.stage_for(0.0), 0)
	assert_eq(TreeSnow.stage_for(0.2), 1)
	assert_eq(TreeSnow.stage_for(0.5), 2)
	assert_eq(TreeSnow.stage_for(0.95), 3)


func test_street_trees_have_all_stages() -> void:
	for key: String in StreetTreePlanner.TREES:
		var base := key.left(key.length() - 1)
		for s: int in 4:
			assert_true(
				ResourceLoader.exists("res://assets/models/%s.glb" % (base + str(s))), base + str(s)
			)
