extends "res://tests/test_case.gd"
## B6: Kartenbibliothek, Vorlagen, Vorschaubild und sichere Namensvergabe.

const TMP := "user://karten_b6_test"


func before_each() -> void:
	MapLibrary.root = TMP
	_clear()


func after_each() -> void:
	_clear()
	MapLibrary.root = MapStore.USER_ROOT


func _clear() -> void:
	if DirAccess.dir_exists_absolute(TMP):
		var d := DirAccess.open(TMP)
		for f: String in d.get_files():
			d.remove(f)
		for sub: String in d.get_directories():
			_remove_dir(TMP.path_join(sub))
		DirAccess.remove_absolute(TMP)


func _remove_dir(dir: String) -> void:
	for f: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


func _map(name: String) -> MapData:
	return MapTemplates.create(&"hauptachsen", 2, 7, name)


func test_make_id_cleans_names() -> void:
	assert_eq(MapLibrary.make_id("Meine Stadt"), "meine_stadt")
	assert_eq(MapLibrary.make_id("ÄÖÜß Straße"), "aeoeuess_strasse")
	assert_eq(MapLibrary.make_id(".."), "karte")


func test_make_id_collision_gets_suffix() -> void:
	assert_true(MapStore.save_map(_map("Erste"), MapLibrary.user_dir("stadt")))
	assert_eq(MapLibrary.make_id("Stadt"), "stadt_2")
	assert_true(MapStore.save_map(_map("Zweite"), MapLibrary.user_dir("stadt_2")))
	assert_eq(MapLibrary.make_id("Stadt"), "stadt_3")


func test_list_finds_maps_and_preview() -> void:
	var dir := MapLibrary.user_dir("stadt")
	assert_true(MapStore.save_map(_map("Stadt"), dir))
	assert_true(MapPreview.save(_map("Stadt"), dir))
	var found := false
	for e: Dictionary in MapLibrary.list():
		if e.get("id") == "stadt":
			found = true
			assert_eq(e.get("name"), "Stadt")
			assert_true(bool(e.get("has_preview")))
			assert_true(int(e.get("modified")) > 0)
	assert_true(found)


func test_list_reports_broken_map_without_crash() -> void:
	var dir := MapLibrary.user_dir("kaputt")
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(dir.path_join(MapData.FILE), FileAccess.WRITE)
	f.store_string("{")
	f.close()
	for e: Dictionary in MapLibrary.list():
		if e.get("id") == "kaputt":
			assert_false(bool(e.get("ok")))
			assert_true(str(e.get("error")).length() > 0)
			return
	assert_true(false, "kaputte Karte fehlt in der Liste")


func test_rename_changes_only_name() -> void:
	var dir := MapLibrary.user_dir("stadt")
	assert_true(MapStore.save_map(_map("Stadt"), dir))
	assert_true(MapLibrary.rename("stadt", "Neuer Name"))
	var m := MapStore.load_map(dir)
	assert_eq(m.map_name, "Neuer Name")
	assert_eq(m.nodes.size(), 9)
	assert_false(MapLibrary.rename("../../stadt", "X"))


func test_delete_map_blocks_path_escape() -> void:
	var dir := MapLibrary.user_dir("stadt")
	assert_true(MapStore.save_map(_map("Stadt"), dir))
	assert_false(MapLibrary.delete_map("../x"))
	assert_false(MapLibrary.delete_map(""))
	assert_false(MapLibrary.delete_map("res://resources/karten/neontal"))
	assert_false(MapLibrary.delete_map("x/../../y"))
	assert_true(DirAccess.dir_exists_absolute(dir))
	assert_true(MapLibrary.delete_map("stadt"))
	assert_false(DirAccess.dir_exists_absolute(dir))


func test_duplicate_and_save_as() -> void:
	var dir := MapLibrary.user_dir("stadt")
	assert_true(MapStore.save_map(_map("Stadt"), dir))
	assert_true(MapPreview.save(_map("Stadt"), dir))
	var copy := MapLibrary.duplicate_map("stadt", "Kopie")
	assert_eq(copy, "kopie")
	assert_eq(MapStore.load_map(MapLibrary.user_dir(copy)).map_name, "Kopie")
	assert_true(FileAccess.file_exists(MapLibrary.user_dir(copy).path_join("vorschau.png")))
	var fresh := MapLibrary.save_as(_map("X"), "Ganz Neu")
	assert_eq(fresh, "ganz_neu")
	assert_true(DirAccess.dir_exists_absolute(MapLibrary.user_dir(fresh)))
	assert_true(FileAccess.file_exists(MapLibrary.user_dir(fresh).path_join(MapData.FILE)))


func test_templates_are_valid_and_cross_has_two_axes() -> void:
	for kind: StringName in [&"leer", &"hauptachsen", &"neontal", &"generiert"]:
		var m := MapTemplates.create(kind, 1, 5, "Test")
		assert_eq(MapValidator.validate(MapCodec.to_dict(m)).size(), 0, str(kind))
		assert_eq(m.start_seed, 5)
	var cross := MapTemplates.create(&"hauptachsen", 2, 5, "Kreuz")
	assert_eq(cross.nodes.size(), 9)
	assert_eq(cross.segments.size(), 8)
	assert_true(MapGeometry.nearest_street(cross, Vector2.ZERO) != {})


func test_preview_save_load_and_timing() -> void:
	var m := MapStore.load_map(MapSource.NEONTAL_DIR)
	var t0 := Time.get_ticks_usec()
	var img := MapPreview.render(m)
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("B6 PREVIEW ms=%.2f" % ms)
	assert_true(img.get_width() == 256 and img.get_height() == 160)
	assert_true(ms < 60.0, "Vorschau zu langsam: %.1f ms" % ms)
	var dir := MapLibrary.user_dir("vorschau")
	assert_true(MapPreview.save(m, dir))
	assert_true(MapPreview.load_image(dir) != null)
	assert_false(MapPreview.load_image(MapLibrary.user_dir("fehlt")) != null)
