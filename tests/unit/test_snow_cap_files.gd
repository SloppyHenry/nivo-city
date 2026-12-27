extends "res://tests/test_case.gd"
## Snow caps stored on disk ([SnowCapFiles]).


func test_stored_caps_come_back_unchanged() -> void:
	var near := BuildingAssets.near_mesh("altstadt/haus_bar")
	var surfaces: Array = []
	for s: int in near.get_surface_count():
		surfaces.append(near.surface_get_arrays(s))
	var arrays := SnowCaps.build_arrays(surfaces)
	var path := SnowCapFiles.DIR.path_join("test~1" + SnowCapFiles.END)
	SnowCapFiles.write(path, arrays)
	assert_eq(SnowCapFiles.read(path), arrays)
	assert_eq(SnowCapFiles.read(path + "x"), null)
	assert_true(SnowCapFiles.sweep() >= 1, "caps without a model go")
	assert_false(FileAccess.file_exists(path))


func test_near_mesh_knows_its_file() -> void:
	var near := BuildingAssets.near_mesh("altstadt/haus_bar")
	assert_true(SnowCapFiles.path_of(near).begins_with(SnowCapFiles.DIR + "/altstadt+haus_bar~"))
