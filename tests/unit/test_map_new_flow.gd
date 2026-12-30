extends "res://tests/test_case.gd"
## Creating, saving and deleting maps the way the map menu does it, plus the
## "Neue Karte" dialog and its preview picture.

const TMP := "user://karten_new_flow_test"
const KINDS: Array[StringName] = [
	MapTemplates.KIND_EMPTY,
	MapTemplates.KIND_CROSS,
	MapTemplates.KIND_NEONTAL,
	MapTemplates.KIND_GENERATED,
]


func before_each() -> void:
	MapLibrary.root = TMP
	MapSource.active_dir = ""
	MapSource.reset()
	_remove_dir(TMP)


func after_each() -> void:
	_remove_dir(TMP)
	MapLibrary.root = MapStore.USER_ROOT
	MapSource.active_dir = ""
	MapSource.reset()


func _remove_dir(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for sub: String in DirAccess.get_directories_at(dir):
		_remove_dir(dir.path_join(sub))
	DirAccess.remove_absolute(dir)


func _session() -> MapSession:
	return MapSession.new(MapTemplates.create(MapTemplates.KIND_EMPTY, 1, 0, "Alt"))


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func test_every_template_and_size_saves_and_lists() -> void:
	for kind: StringName in KINDS:
		for size_km: int in MapTemplates.SIZES:
			var s := _session()
			var label := "Teststadt %s %d" % [kind, size_km]
			var id := s.new_map(kind, size_km, 4, label, false)
			var what := "%s %d km: %s" % [kind, size_km, s.last_errors]
			assert_false(id.is_empty(), what)
			assert_eq(s.map_id, id, what)
			assert_false(s.dirty, what)
			var dir := MapLibrary.user_dir(id)
			assert_true(FileAccess.file_exists(dir.path_join(MapData.FILE)), what)
			assert_true(FileAccess.file_exists(dir.path_join(MapLibrary.PREVIEW)), what)
			var back := MapStore.load_map(dir)
			assert_true(back != null and back.map_name == label, what)
	var ok := MapLibrary.list().filter(func(e: Dictionary) -> bool: return bool(e["ok"]))
	assert_eq(ok.size(), KINDS.size() * MapTemplates.SIZES.size())


## Seeds from "Würfeln" (up to 999999) were taken for coordinates and refused.
func test_every_seed_of_the_dialog_saves() -> void:
	for sd: int in [0, 20001, 999999, 2147483647]:
		var s := _session()
		var id := s.new_map(MapTemplates.KIND_EMPTY, 1, sd, "Seed %d" % sd, false)
		assert_false(id.is_empty(), "%d: %s" % [sd, s.last_errors])
		var back := MapStore.load_map(MapLibrary.user_dir(id))
		assert_true(back != null and back.start_seed == sd, str(sd))


func test_deleting_the_open_map_leaves_no_folder_for_the_autosave() -> void:
	var s := _session()
	var id := s.new_map(MapTemplates.KIND_EMPTY, 1, 0, "Offen", false)
	assert_true(MapLibrary.delete_map(id))
	s.forget(id)
	assert_eq(s.map_id, "")
	assert_true(s.dirty)
	var auto := MapAutosave.new()
	auto.session = s
	assert_false(auto.target_dir().begins_with(MapLibrary.user_dir(id)))
	auto.free()


func test_failed_new_map_keeps_open_map_and_says_why() -> void:
	var s := _session()
	var before := s.map
	MapLibrary.root = "user://../outside"
	var id := s.new_map(MapTemplates.KIND_CROSS, 2, 1, "Kaputt", false)
	MapLibrary.root = TMP
	assert_eq(id, "")
	assert_true(s.map == before, "open map stays")
	assert_eq(s.map_id, "")
	assert_false(s.last_errors.is_empty())


func test_delete_removes_map_with_autosave_and_versions() -> void:
	var s := _session()
	var id := s.new_map(MapTemplates.KIND_CROSS, 1, 2, "Hafen", false)
	var dir := MapLibrary.user_dir(id)
	_write(dir.path_join(MapAutosave.BACKUP_DIR).path_join(MapData.FILE), "{}")
	_write(dir.path_join("versionen/1797865452_auto/karte.json"), "{}")
	_write(dir.path_join("versionen/1797865452_auto/vorschau.png"), "x")
	assert_true(MapLibrary.delete_map(id))
	assert_false(DirAccess.dir_exists_absolute(dir))
	assert_true(MapLibrary.list().is_empty())


func test_broken_entry_without_map_file_can_be_deleted() -> void:
	var dir := MapLibrary.user_dir("hafen")
	_write(dir.path_join("autosave/karte.json"), "{}")
	_write(dir.path_join("versionen/1/karte.json"), "{}")
	var list := MapLibrary.list()
	assert_eq(list.size(), 1)
	assert_false(bool(list[0]["ok"]))
	assert_true(str(list[0]["error"]).contains("fehlt"), str(list[0]["error"]))
	assert_true(MapLibrary.delete_map("hafen"))
	assert_true(MapLibrary.list().is_empty())


func test_delete_stays_inside_the_library() -> void:
	assert_false(MapLibrary.delete_map(""))
	assert_false(MapLibrary.delete_map(".."))
	assert_false(MapLibrary.delete_map("../karten"))
	assert_false(MapLibrary.delete_map("gibt_es_nicht"))


func test_backup_folder_with_only_versions_is_no_map() -> void:
	_write(TMP.path_join(MapAutosave.TEMP_PREFIX + "neontal_2/versionen/1/karte.json"), "{}")
	assert_true(MapLibrary.list().is_empty())
	var s := _session()
	s.mark_dirty()
	var temp := MapAutosave.TEMP_PREFIX + "mit_karte"
	assert_true(MapStore.save_map(s.map, TMP.path_join(temp)))
	assert_eq(MapLibrary.list().size(), 1)


func test_dialog_opens_with_empty_name_and_labels() -> void:
	var d := MapNewDialog.new()
	d._ready()
	d.open()
	var field := d.find_child("FeldName", true, false) as LineEdit
	assert_eq(field.text, "")
	assert_eq(field.placeholder_text, "Kartenname")
	var create := d.find_child("BtnErstellen", true, false) as Button
	assert_true(create.disabled, "no name, no map")
	for row: String in ["Name", "Größe", "Vorlage", "Seed"]:
		assert_true(d.find_child("Zeile_" + row, true, false) != null, row)
	assert_false((d.find_child("HilfeVorlage", true, false) as Label).text.is_empty())
	assert_false((d.find_child("HilfeSeed", true, false) as Label).text.is_empty())
	d.free()


func test_dialog_reports_its_choice() -> void:
	var d := MapNewDialog.new()
	d._ready()
	d.open()
	var got: Array = []
	d.created.connect(
		func(k: StringName, km: int, sd: int, n: String) -> void: got.append([k, km, sd, n])
	)
	(d.find_child("FeldName", true, false) as LineEdit).text = "  Teststadt "
	d.step("vorlage", 1)
	d.step("groesse", -1)
	(d.find_child("FeldSeed", true, false) as SpinBox).value = 42.0
	d._on_create()
	assert_eq(got.size(), 1)
	assert_eq(got[0], [MapTemplates.KIND_CROSS, 5, 42, "Teststadt"])
	d.show_error("Platte voll")
	assert_true((d.find_child("Fehler", true, false) as Label).visible)
	d.free()


func test_preview_follows_template_and_seed() -> void:
	var empty := MapNewPreview.build(MapTemplates.KIND_EMPTY, 1, 0)
	var img := empty["image"] as Image
	assert_eq(img.get_size(), Vector2i(208, 208), "square map, square picture")
	assert_true(str(empty["info"]).begins_with("1100 × 1100 m"), str(empty["info"]))
	var cross := MapNewPreview.build(MapTemplates.KIND_CROSS, 1, 0)
	assert_true(str(cross["info"]).contains("8 Straßen"), str(cross["info"]))
	assert_false(img.get_data() == (cross["image"] as Image).get_data())
	if not TerrainGenerator.available():
		return
	var a := MapNewPreview.build(MapTemplates.KIND_GENERATED, 1, 1)["image"] as Image
	var b := MapNewPreview.build(MapTemplates.KIND_GENERATED, 1, 2)["image"] as Image
	assert_false(a.get_data() == b.get_data(), "another seed, another landscape")
