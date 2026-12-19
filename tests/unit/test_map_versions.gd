extends "res://tests/test_case.gd"
## Older map states: writing, dropping old ones, restoring, crash marker; versions never
## reach the map bundle or the checksum.

const BASE := "user://test_versionen/karte"
const MARKER := "user://test_versionen/offen.json"


func _clean() -> void:
	_remove_tree("user://test_versionen")


func _remove_tree(dir: String) -> void:
	for sub: String in DirAccess.get_directories_at(dir):
		_remove_tree(dir.path_join(sub))
	for f: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


func test_keep_newest_twenty_and_one_per_hour() -> void:
	var now := 1_000_000
	var times: Array[int] = []
	for i: int in 100:
		times.append(now - i * 900)  # every 15 minutes, newest first
	var kept := MapVersions.keep(times, now)
	for i: int in 20:
		assert_true(kept.has(times[i]))
	# 100 × 15 min = 25 h: 20 newest (5 h) + one for each further hour up to 24 h.
	assert_eq(kept.size(), 20 + 19)
	assert_false(kept.has(times[99]), "älter als 24 h")


func test_write_list_prune_and_restore_text() -> void:
	_clean()
	MapStore.save_text('{"name": "haupt"}', BASE)
	var now := 2_000_000
	for i: int in 25:
		var dir := MapVersions.write('{"stand": %d}' % i, BASE, "auto", now + i * 60)
		assert_false(dir.is_empty())
	var list := MapVersions.list(BASE)
	assert_eq(list.size(), MapVersions.KEEP, "älteste verworfen")
	assert_eq(int(list[0]["time"]), now + 24 * 60)
	var back := FileAccess.get_file_as_string(str(list[0]["dir"]).path_join(MapData.FILE))
	assert_eq(back, '{"stand": 24}')
	assert_true(MapVersions.label(list[0]).contains("Autosave"))
	_clean()


func test_versions_stay_out_of_bundle_and_checksum() -> void:
	_clean()
	var m := MapTemplates.create(&"hauptachsen", 1, 3, "Bündel")
	assert_true(MapStore.save_map(m, BASE))
	var sum := SaveGame.map_checksum(BASE)
	var text := MapStore.to_text(m)
	MapVersions.write(text, BASE, "vor_laden", 3_000_000)
	assert_eq(SaveGame.map_checksum(BASE), sum)
	DirAccess.make_dir_recursive_absolute(BASE)
	var bundle := MapBundle.pack(BASE, "buendel")
	assert_eq((bundle["dateien"] as Dictionary).keys(), [MapData.FILE])
	_clean()


func test_autosave_backup_writes_a_version_even_without_changes() -> void:
	var m := MapTemplates.create(&"hauptachsen", 1, 3, "Sicherung")
	var a := MapAutosave.new()
	a.session = MapSession.new(m)
	a.session.map_id = ""
	var base := a.base_dir()
	var before := MapVersions.list(base).size()
	assert_true(a.backup("vor_gelaende"))
	a.shutdown()
	var list := MapVersions.list(base)
	assert_eq(list.size(), before + 1)
	assert_eq(str(list[0]["reason"]), "vor_gelaende")
	# Same state again: no duplicate.
	a.backup("vor_laden")
	a.shutdown()
	assert_eq(MapVersions.list(base).size(), before + 1)
	_remove_tree(base)
	a.free()


func test_crash_marker_offers_newer_autosave() -> void:
	_clean()
	MapCrashGuard.open(BASE, MARKER)
	assert_eq(MapCrashGuard.pending(MARKER), "", "noch kein Autosave")
	MapStore.save_text("{}", BASE)
	assert_eq(MapCrashGuard.pending(MARKER), BASE)
	MapCrashGuard.close(MARKER)
	assert_eq(MapCrashGuard.pending(MARKER), "", "sauber beendet")
	_clean()
