extends "res://tests/test_case.gd"
## B6: MapStore gegen kaputte Dateien, Riesendateien, Pfadausbruch und Rundreise.

const TMP := "user://karten_robust_b6"


func before_each() -> void:
	DirAccess.make_dir_recursive_absolute(TMP)


func after_each() -> void:
	for f: String in DirAccess.get_files_at(TMP):
		DirAccess.remove_absolute(TMP.path_join(f))
	DirAccess.remove_absolute(TMP)


func _write(name: String, text: String) -> void:
	var f := FileAccess.open(TMP.path_join(name), FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _valid_doc() -> Dictionary:
	return MapCodec.to_dict(MapTemplates.create(&"neontal", 3, 99, "Rundreise"))


func test_broken_json_and_wrong_types_are_rejected() -> void:
	_write(MapData.FILE, "{")
	assert_true(MapStore.load_map(TMP) == null)
	assert_false(MapStore.last_errors.is_empty())
	_write(MapData.FILE, "[1,2,3]")
	assert_true(MapStore.load_map(TMP) == null)
	_write(MapData.FILE, "42")
	assert_true(MapStore.load_map(TMP) == null)


func test_oversize_and_depth_bomb_are_rejected() -> void:
	var f := FileAccess.open(TMP.path_join(MapData.FILE), FileAccess.WRITE)
	f.store_string("{")
	for _i: int in 300:
		f.store_string("[")
	f.close()
	assert_true(MapStore.load_map(TMP) == null)
	assert_true(MapStore.last_errors.size() > 0)
	var big := FileAccess.open(TMP.path_join(MapData.FILE), FileAccess.WRITE)
	big.store_string('{"x":"')
	var chunk := "a".repeat(1024)
	for _i: int in 17000:
		big.store_string(chunk)
	big.close()
	assert_true(MapStore.load_map(TMP) == null)


func test_wrong_version_is_rejected() -> void:
	var d := _valid_doc()
	d["version"] = float(MapData.VERSION + 1)
	_write(MapData.FILE, JSON.stringify(d))
	assert_true(MapStore.load_map(TMP) == null)


func test_unsafe_names_have_no_directory() -> void:
	for name: String in ["..", "../x", "a/b", "a\\b", "mit leere", "", "res://x"]:
		assert_eq(MapStore.user_dir(name), "", name)


func test_atomic_save_and_neontal_roundtrip() -> void:
	var m := MapStore.load_map(MapSource.NEONTAL_DIR)
	assert_true(m != null)
	var t0 := Time.get_ticks_usec()
	var text := MapStore.to_text(m)
	var save_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	assert_false(text.is_empty())
	assert_true(MapStore.save_text(text, TMP))
	assert_false(FileAccess.file_exists(TMP.path_join(MapData.FILE + ".tmp")))
	t0 = Time.get_ticks_usec()
	var loaded := MapStore.load_map(TMP)
	var load_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("B6 NEONTAL load_ms=%.2f save_ms=%.2f" % [load_ms, save_ms])
	assert_true(loaded != null)
	assert_eq(JSON.stringify(MapCodec.to_dict(loaded)), JSON.stringify(MapCodec.to_dict(m)))


func test_save_text_does_not_use_static_last_errors() -> void:
	MapStore.last_errors = ["alter Fehler"]
	assert_true(MapStore.save_text('{"ok":true}', TMP))
	assert_eq(MapStore.last_errors.size(), 1)
	assert_false(MapStore.save_text("", TMP))
	assert_false(MapStore.save_text("{}", ""))
