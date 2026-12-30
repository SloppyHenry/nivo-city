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


func test_mesh_versions_per_model() -> void:
	var now := 1_000_000
	var times := {
		"a+haus~1.res": now - 40,
		"a+haus~2.res": now - 10,
		"a+haus~3.res": now - 30,
		"a+haus~4.res": now - 20,
		"b~1.res": now - 10 * BuildingMeshCache.KEEP_SECONDS,
		"c~1.res": now - 2 * BuildingMeshCache.KEEP_SECONDS,
		"c~2.res": now - 5,
		"d~1.tmp.res": now - 5,
		"e~1.tmp.res": now - 2 * BuildingMeshCache.TMP_SECONDS,
		"alt.res": now,
	}
	var gone := Array(BuildingMeshCache.outdated(times, now))
	gone.sort()
	assert_eq(gone, ["a+haus~1.res", "alt.res", "c~1.res", "e~1.tmp.res"])


func test_near_meshes_without_model() -> void:
	var name := "test_cache_sweep~1.res"
	var near := BuildingNear.DIR.path_join(name)
	var model := BuildingMeshCache.DIR.path_join(name)
	_touch(near)
	_touch(model)
	BuildingNear.sweep(0)
	assert_true(FileAccess.file_exists(near), "mit Modell bleibt")
	DirAccess.remove_absolute(model)
	BuildingNear.sweep()
	assert_true(FileAccess.file_exists(near), "frisch geschrieben bleibt")
	BuildingNear.sweep(0)
	assert_false(FileAccess.file_exists(near), "ohne Modell geht")


func test_first_write_starts_sweep() -> void:
	var old := BuildingMeshCache.DIR.path_join("ohne_trenner_test.res")
	var caps := SnowCapFiles.DIR.path_join("test_cache_sweep~1" + SnowCapFiles.END)
	_touch(old)
	_touch(caps)
	BuildingMeshCache._swept = false
	var glb := "res://test_cache_sweep.glb"
	var entry := BuildingMeshCache.new()
	entry.meshes = BuildingNearMeshes.new()
	assert_true(BuildingMeshCache.write(glb, entry), "Eintrag geschrieben")
	for i: int in 500:
		if not FileAccess.file_exists(old) and not FileAccess.file_exists(caps):
			break
		OS.delay_msec(10)
	assert_false(FileAccess.file_exists(old), "Schreiben räumt auf")
	assert_false(FileAccess.file_exists(caps), "Schneekappen ohne Modell gehen mit")
	assert_true(FileAccess.file_exists(BuildingMeshCache._path(glb)), "neuer Eintrag bleibt")
	assert_true(FileAccess.file_exists(entry.near_file), "seine Nah-Meshes auch")
	DirAccess.remove_absolute(BuildingMeshCache._path(glb))
	DirAccess.remove_absolute(entry.near_file)
