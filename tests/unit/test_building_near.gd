extends "res://tests/test_case.gd"
## Near meshes of the building models on demand ([BuildingNear]).

const KEY := "altstadt/haus_bar"


func after_each() -> void:
	BuildingAssets.clear_cache()


func test_near_meshes_are_loaded_only_when_asked_for() -> void:
	BuildingAssets.near_mesh(KEY)  # writes the files if they are missing
	BuildingAssets.clear_cache()
	assert_true(BuildingAssets.far_mesh(KEY) != null)
	assert_false(BuildingNear._held.has(KEY), "the far mesh does not load the near one")
	var box := BuildingAssets.near_mesh(KEY).get_aabb()
	assert_true(box.has_volume())
	BuildingNear.let_go(KEY)
	assert_false(BuildingNear._held.has(KEY))
	assert_eq(BuildingAssets.near_mesh(KEY).get_aabb(), box, "comes back the same")


func test_loading_in_the_background() -> void:
	BuildingAssets.near_mesh(KEY)
	BuildingNear.let_go(KEY)
	for _i: int in 500:
		if BuildingNear.is_ready(KEY):
			break
		OS.delay_msec(2)
	assert_true(BuildingNear.is_ready(KEY))
	assert_true(BuildingNear.of(KEY).near.get_surface_count() > 0)


func test_a_broken_file_is_built_anew() -> void:
	BuildingAssets.near_mesh(KEY)
	BuildingNear.let_go(KEY)
	var file := FileAccess.open(BuildingNear._files[KEY], FileAccess.WRITE)
	file.store_string("broken")
	file.close()
	assert_true(BuildingAssets.near_mesh(KEY).get_surface_count() > 0)
