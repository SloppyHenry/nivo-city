extends "res://tests/test_case.gd"
## B6-B: Sitzung der offenen Karte und Autosave ohne Szene.

const TMP := "user://karten_b6_session_test"


func before_each() -> void:
	MapLibrary.root = TMP
	MapSource.active_dir = ""
	MapSource.reset()
	_clear()
	_clear_temp()


func after_each() -> void:
	_clear()
	_clear_temp()
	MapLibrary.root = MapStore.USER_ROOT
	MapSource.active_dir = ""
	MapSource.reset()


func _clear() -> void:
	if DirAccess.dir_exists_absolute(TMP):
		for f: String in DirAccess.get_files_at(TMP):
			DirAccess.remove_absolute(TMP.path_join(f))
		for sub: String in DirAccess.get_directories_at(TMP):
			_remove_dir(TMP.path_join(sub))
		DirAccess.remove_absolute(TMP)


func _remove_dir(dir: String) -> void:
	for f: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for sub: String in DirAccess.get_directories_at(dir):
		_remove_dir(dir.path_join(sub))
	DirAccess.remove_absolute(dir)


## Nur die vom Autosave-Test angelegten Sicherungen aufräumen.
func _clear_temp() -> void:
	if not DirAccess.dir_exists_absolute(MapStore.USER_ROOT):
		return
	for sub: String in DirAccess.get_directories_at(MapStore.USER_ROOT):
		if sub.begins_with(MapAutosave.TEMP_PREFIX + "testkarte"):
			_remove_dir(MapStore.USER_ROOT.path_join(sub))


func _session() -> MapSession:
	return MapSession.new(MapTemplates.create(&"hauptachsen", 2, 7, "Testkarte"))


func test_new_session_starts_clean_without_id() -> void:
	var s := _session()
	assert_eq(s.map_id, "")
	assert_false(s.dirty)
	assert_eq(s.display_name(), "Testkarte")
	assert_false(s.save())


func test_mark_dirty_sets_flag_once() -> void:
	var s := _session()
	var calls := [0]
	s.changed.connect(func() -> void: calls[0] += 1)
	s.mark_dirty()
	s.mark_dirty()
	assert_true(s.dirty)
	assert_eq(calls[0], 1)


func test_save_as_writes_map_and_preview() -> void:
	var s := _session()
	s.mark_dirty()
	var id := s.save_as("Meine Karte")
	assert_eq(id, "meine_karte")
	assert_false(s.dirty)
	var dir := MapLibrary.user_dir(id)
	assert_true(FileAccess.file_exists(dir.path_join(MapData.FILE)))
	assert_true(FileAccess.file_exists(dir.path_join(MapLibrary.PREVIEW)))


func test_save_uses_existing_id() -> void:
	var s := _session()
	var id := s.save_as("Erste Karte")
	assert_false(id.is_empty())
	s.mark_dirty()
	assert_true(s.save())
	assert_false(s.dirty)
	assert_eq(MapStore.load_map(MapLibrary.user_dir(id)).map_name, "Erste Karte")


func test_new_map_creates_file_without_reload() -> void:
	var s := _session()
	var id := s.new_map(&"leer", 1, 42, "Leere Stadt", false)
	assert_eq(id, "leere_stadt")
	assert_eq(s.display_name(), "Leere Stadt")
	assert_false(s.dirty)
	assert_true(FileAccess.file_exists(MapLibrary.user_dir(id).path_join(MapData.FILE)))


func test_load_into_game_sets_active_dir() -> void:
	var s := _session()
	var id := s.save_as("Wechselziel")
	s.load_into_game(id)
	assert_eq(MapSource.active_dir, MapLibrary.user_dir(id))
	s.load_into_game("")
	assert_eq(MapSource.active_dir, "")


func test_adopts_id_after_scene_change() -> void:
	var s := _session()
	var id := s.save_as("Aktive Karte")
	MapSource.active_dir = MapLibrary.user_dir(id)
	var fresh := MapSession.new(MapStore.load_map(MapLibrary.user_dir(id)))
	assert_eq(fresh.map_id, id)


func test_autosave_writes_backup_not_main_map() -> void:
	var s := _session()
	s.mark_dirty()
	var a := MapAutosave.new()
	a.session = s
	a.tick(MapAutosave.INTERVAL)
	assert_true(int(a.get("_task")) >= 0, "Zeitgeber startete keine Aufgabe")
	assert_false(a.save(), "zweite Aufgabe nicht abgelehnt")
	assert_true(a.last_snapshot_ms >= 0.0, "Schnappschuss nicht gemessen")
	a.shutdown()
	var backup := a.target_dir()
	assert_true(
		FileAccess.file_exists(backup.path_join(MapData.FILE)), "Sicherung fehlt: " + backup
	)
	assert_true(a.last_snapshot_ms >= 0.0, "Schnappschuss nicht gemessen")


func test_autosave_backup_under_named_map() -> void:
	var s := _session()
	var id := s.save_as("Sicherungsziel")
	s.mark_dirty()
	var a := MapAutosave.new()
	a.session = s
	a.save()
	a.shutdown()
	var backup := MapLibrary.user_dir(id).path_join(MapAutosave.BACKUP_DIR).path_join(MapData.FILE)
	assert_true(FileAccess.file_exists(backup))
	assert_true(a.last_write_ms >= 0.0)
