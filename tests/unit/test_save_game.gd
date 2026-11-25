extends "res://tests/test_case.gd"
## Spielstände: Rundreise, beschädigte Dateien, Kartenänderung.

const TMP := "user://test_spielstaende"
const MAPS := "user://test_spielstaende_karten"


func before_each() -> void:
	SaveGame.root = TMP
	MapLibrary.root = MAPS
	_wipe(TMP)
	_wipe(MAPS)


func after_each() -> void:
	_wipe(TMP)
	_wipe(MAPS)
	SaveGame.root = SaveGame.ROOT
	MapLibrary.root = MapStore.USER_ROOT


func _wipe(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub: String in DirAccess.get_directories_at(dir):
		_wipe(dir.path_join(sub))
	for f: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


func _sample() -> Dictionary:
	return {
		"karte": SaveGame.map_ref("", "Neontal"),
		"spieler": {"modus": 2, "x": 12.5, "z": -40.25, "yaw": 1.5},
		"tageszeit": 22.5,
		"spielzeit": 125.0,
		"datum": "2026-11-25T10:00:00",
	}


func test_roundtrip() -> void:
	var img := Image.create(16, 9, false, Image.FORMAT_RGBA8)
	assert_true(SaveGame.write("platz1", _sample(), img))
	var back := SaveGame.read("platz1")
	assert_false(back.is_empty())
	assert_almost_eq(float(back["spieler"]["x"]), 12.5)
	assert_almost_eq(float(back["spieler"]["z"]), -40.25)
	assert_eq(int(back["spieler"]["modus"]), 2)
	assert_almost_eq(float(back["tageszeit"]), 22.5)
	assert_almost_eq(float(back["spielzeit"]), 125.0)
	assert_eq(str(back["karte"]["art"]), "neontal")
	assert_eq(str(back["datum"]), "2026-11-25T10:00:00")
	assert_true(FileAccess.file_exists(TMP + "/platz1/" + SaveGame.PREVIEW))
	assert_eq(SaveGame.map_state(back), SaveGame.MapCheck.SAME)


func test_invalid_slot_is_refused() -> void:
	assert_false(SaveGame.write("../boese", _sample()))
	assert_true(SaveGame.read("../boese").is_empty())


func test_broken_files_never_crash() -> void:
	var garbage: Array[String] = [
		"",
		"{",
		"[]",
		"null",
		'{"version":1}',
		'{"version":1,"karte":5,"spieler":{}}',
		(
			'{"version":1,"karte":{"art":"user","id":1,"name":"","pruefsumme":""},'
			+ '"spieler":{"x":1,"z":2,"yaw":0}}'
		),
		(
			'{"version":1,"karte":{"art":"neontal","id":"","name":"","pruefsumme":""},'
			+ '"spieler":{"x":"a","z":2,"yaw":0}}'
		),
	]
	DirAccess.make_dir_recursive_absolute(TMP + "/platz2")
	for text: String in garbage:
		var f := FileAccess.open(TMP + "/platz2/" + SaveGame.FILE, FileAccess.WRITE)
		f.store_string(text)
		f.close()
		assert_true(SaveGame.read("platz2").is_empty(), "Müll: %s" % text)
	var entry := SaveGame.list()[3]
	assert_false(entry["leer"])
	assert_false(entry["ok"])


func test_changed_and_missing_map() -> void:
	var dir := MAPS + "/meine"
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(dir + "/" + MapData.FILE, FileAccess.WRITE)
	f.store_string("eins")
	f.close()
	var data := _sample()
	data["karte"] = SaveGame.map_ref(dir, "Meine")
	assert_eq(str(data["karte"]["id"]), "meine")
	assert_true(SaveGame.write("platz3", data))
	var back := SaveGame.read("platz3")
	assert_eq(SaveGame.map_state(back), SaveGame.MapCheck.SAME)
	f = FileAccess.open(dir + "/" + MapData.FILE, FileAccess.WRITE)
	f.store_string("zwei")
	f.close()
	assert_eq(SaveGame.map_state(back), SaveGame.MapCheck.CHANGED)
	DirAccess.remove_absolute(dir + "/" + MapData.FILE)
	assert_eq(SaveGame.map_state(back), SaveGame.MapCheck.MISSING)


func test_list_and_delete() -> void:
	assert_eq(SaveGame.list().size(), SaveGame.SLOT_COUNT + 2)
	assert_true(SaveGame.write(SaveGame.QUICK, _sample()))
	assert_false(SaveGame.list()[0]["leer"])
	assert_true(SaveGame.delete(SaveGame.QUICK))
	assert_true(SaveGame.list()[0]["leer"])


func test_clock_text() -> void:
	assert_eq(SaveGame.clock_text(21.5), "21:30")
	assert_almost_eq(SaveGame.clock_hours(60.0), 22.0)
	assert_eq(SaveGame.duration_text(3900.0), "1 h 05 min")
