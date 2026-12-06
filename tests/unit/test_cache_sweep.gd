extends "res://tests/test_case.gd"
## Cleaning up user://cache: foreign places, leftovers, old folders, old model states.

const ROOT := "user://test_cache_sweep"


func after_each() -> void:
	CacheSweep.remove_tree(ROOT)


func _touch(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("x")
	f.close()


func test_stale_file_rules() -> void:
	var keep := {"d41d8cd9": true}
	assert_false(CacheSweep.stale_file("city_neontal_d41d8cd9.cache", keep), "bekannter Ort bleibt")
	assert_true(CacheSweep.stale_file("streets_bonn_0c199e9a.cache", keep), "fremder Ort geht")
	assert_true(CacheSweep.stale_file("streets_neontal.cache", keep), "ohne Ortskennung geht")
	assert_true(CacheSweep.stale_file("city_x_d41d8cd9.cache.tmp", keep), "Schreibrest geht")
	assert_false(CacheSweep.stale_file("notiz.txt", keep), "Unbekanntes bleibt")


func test_known_places_has_neontal() -> void:
	var keep := CacheSweep.known_places()
	assert_true(keep.has("".md5_text().left(8)), "Neontal (leerer Ordner)")
	assert_true(keep.has(MapSource.NEONTAL_DIR.md5_text().left(8)), "mitgelieferte Karte")


func test_sweep_removes_only_stale() -> void:
	_touch(ROOT.path_join("city_neontal_d41d8cd9.cache"))
	_touch(ROOT.path_join("streets_bonn_0c199e9a.cache"))
	_touch(ROOT.path_join("meshes/ahorn_123.res"))
	var removed := CacheSweep.sweep(ROOT, {"d41d8cd9": true})
	assert_true(removed >= 2, "fremder Ort und alter Mesh-Ordner gelöscht")
	assert_true(FileAccess.file_exists(ROOT.path_join("city_neontal_d41d8cd9.cache")))
	assert_false(FileAccess.file_exists(ROOT.path_join("streets_bonn_0c199e9a.cache")))
	assert_false(DirAccess.dir_exists_absolute(ROOT.path_join("meshes")))
