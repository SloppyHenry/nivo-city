extends "res://tests/test_case.gd"
## G1e D1: Karten-Bündel `.npkarte` für den Upload in der Server-Verwaltung.


func test_pack_and_unpack_roundtrip() -> void:
	var dir := MapSource.NEONTAL_DIR
	var bundle := MapBundle.pack(dir, "neontal")
	assert_eq(bundle.get("format"), MapBundle.FORMAT)
	var files := MapBundle.unpack(bundle)
	var raw := FileAccess.get_file_as_bytes(dir.path_join(MapData.FILE))
	assert_eq(files.get(MapData.FILE), raw)


func test_unpack_rejects_foreign_files() -> void:
	var bundle := {
		"format": MapBundle.FORMAT, "version": 1, "dateien": {"karte.json": "", "boese.gd": ""}
	}
	assert_true(MapBundle.unpack(bundle).is_empty())
	assert_true(MapBundle.unpack({"format": "x"}).is_empty())


func test_export_writes_file() -> void:
	var path := MapBundle.export(MapSource.NEONTAL_DIR, "test_export")
	assert_true(FileAccess.file_exists(path))
	DirAccess.remove_absolute(path)


func test_pack_without_map_is_empty() -> void:
	assert_true(MapBundle.pack("user://gibt_es_nicht", "x").is_empty())


func test_unpack_accepts_old_format_name() -> void:
	var bundle := MapBundle.pack(MapSource.NEONTAL_DIR, "neontal")
	bundle["format"] = MapBundle.FORMAT_ALT
	assert_false(MapBundle.unpack(bundle).is_empty(), "Pakete von vor der Umbenennung laden weiter")
