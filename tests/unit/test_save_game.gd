extends "res://tests/test_case.gd"
## Save games: round trip, damaged files, map change.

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
		"profil": {"name": "Ada Neu", "avatar": AvatarProfile.generate(7).to_dict()},
		"geld": {"bar": 340, "konto": 25},
		"uhr": {"sekunden": 90.0},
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
	assert_eq(int(back["version"]), 2)
	assert_eq(str(back["profil"]["name"]), "Ada Neu")
	assert_eq(int(back["profil"]["avatar"]["seed"]), 7)
	assert_eq(back["profil"]["avatar"], AvatarProfile.generate(7).to_dict())
	assert_eq(int(back["geld"]["bar"]), 340)
	assert_eq(int(back["geld"]["konto"]), 25)
	assert_almost_eq(float(back["uhr"]["sekunden"]), 90.0)
	assert_false(back.has("spielzeit") or back.has("tageszeit"))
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


func test_version_1_is_converted() -> void:
	var old := {
		"version": 1,
		"karte": SaveGame.map_ref("", "Neontal"),
		"spieler": {"modus": 1, "x": 3.0, "z": 4.0, "yaw": 0.5},
		"tageszeit": 23.0,
		"spielzeit": 120.0,
		"datum": "2026-11-01T08:00:00",
	}
	DirAccess.make_dir_recursive_absolute(TMP + "/platz4")
	var f := FileAccess.open(TMP + "/platz4/" + SaveGame.FILE, FileAccess.WRITE)
	f.store_string(JSON.stringify(old))
	f.close()
	var back := SaveGame.read("platz4")
	assert_eq(int(back["version"]), 2)
	assert_eq(str(back["profil"]["name"]), "Gast")
	assert_eq(int(back["profil"]["avatar"]["seed"]), ServerSections.DEFAULT_AVATAR_SEED)
	assert_eq(int(back["geld"]["bar"]), 200)
	assert_eq(int(back["geld"]["konto"]), 0)
	assert_almost_eq(float(back["uhr"]["sekunden"]), 120.0)
	assert_almost_eq(float(back["spieler"]["x"]), 3.0)
	assert_true(SaveGame.write("platz4", back))
	assert_eq(SaveGame.read("platz4"), back, "nochmals gespeichert gleich")


func test_broken_server_sections_give_defaults() -> void:
	var variants: Array[Dictionary] = [
		{},
		{"profil": 5, "geld": "x", "uhr": []},
		{"profil": {"name": ""}, "geld": {"bar": null}, "uhr": {"sekunden": "spät"}},
	]
	for broken: Dictionary in variants:
		var data := _sample()
		for key: String in ["profil", "geld", "uhr"]:
			data.erase(key)
		data.merge(broken)
		assert_true(SaveGame.write("platz5", data))
		var back := SaveGame.read("platz5")
		assert_false(back.is_empty(), str(broken))
		assert_eq(str(back["profil"]["name"]), "Gast", str(broken))
		assert_eq(int(back["geld"]["bar"]), 200, str(broken))
		assert_almost_eq(float(back["uhr"]["sekunden"]), 0.0)


func test_unknown_versions_are_refused() -> void:
	for version: Variant in [0, 3, "2", null]:
		var data := _sample()
		data["version"] = version
		assert_true(SaveGame.sanitize(data).is_empty(), str(version))


## Furnished homes and the storage survive writing and reading, also many of them.
func test_furnished_homes_survive_the_save() -> void:
	if not HomeRules.available():
		return
	var homes := HomeRules.ensure({}, GameMessage.LOCAL_PLAYER)["wohnungen"] as Dictionary
	var own: Dictionary = homes["eintraege"][GameMessage.LOCAL_PLAYER]
	for i: int in 17:
		homes["eintraege"]["%s|hochhaeuser/mt_wohn@1,%d#1.1" % [GameMessage.LOCAL_PLAYER, i]] = own
	homes["lager"] = {
		GameMessage.LOCAL_PLAYER: [{"teil": "bett_schrott", "farbe": "standard", "anzahl": 2}]
	}
	homes = HomeRules.sanitize(homes)
	var host := GameHost.new()
	host.restore({"wohnungen": homes})
	var data := _sample()
	data.merge(host.snapshot(), true)
	assert_true(SaveGame.write("platz1", data))
	var other := GameHost.new()
	other.restore(SaveGame.read("platz1"))
	assert_eq(other.server_core().homes_state, homes)
	host.free()
	other.free()


## Both hosts share one standing clock: the radio plays on with the wall clock, so a second
## passing between the two snapshots would tell them apart.
func test_host_snapshot_roundtrip() -> void:
	var clock := func() -> int: return 1_800_000_000
	var host := GameHost.new()
	host.server_core().wall_clock = clock
	host.restore({"geld": {"bar": 512, "konto": 4}, "uhr": {"sekunden": 321.0}})
	var data := _sample()
	data.merge(host.snapshot(), true)
	assert_true(SaveGame.write(SaveGame.QUICK, data))
	var other := GameHost.new()
	other.server_core().wall_clock = clock
	other.restore(SaveGame.read(SaveGame.QUICK))
	assert_eq(other.snapshot(), host.snapshot())
	host.free()
	other.free()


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


## A save with small rooms (no `masse`), as older games wrote it.
func _old_home_save() -> Dictionary:
	var data := _sample()
	var bed := {"uid": 1, "teil": "bett", "x": 0.0, "z": 0.0, "rot": 0, "farbe": "standard"}
	var home := {"typ": "innen/wohnen/loft", "rev": 3, "moebel": [bed]}
	data["wohnungen"] = {"eintraege": {GameMessage.LOCAL_PLAYER: home}}
	return data


func test_save_is_kept_before_homes_are_converted() -> void:
	var data := _old_home_save()
	var size := HomeRules.rebuild_to(data["wohnungen"])
	if size == 0:
		return
	assert_true(SaveGame.write("platz1", data))
	var file := TMP + "/platz1/" + SaveGame.FILE
	var copy := TMP + "/platz1/" + SaveGame.BEFORE_REBUILD % size
	var before := FileAccess.get_file_as_bytes(file)
	SaveGame.list()
	assert_false(FileAccess.file_exists(copy), "nur Ansehen sichert nicht")
	var loaded := SaveGame.open("platz1")
	assert_eq(str(loaded["platz"]), "platz1")
	assert_eq(FileAccess.get_file_as_bytes(copy), before)
	# Playing on overwrites the save with converted homes; the copy stays.
	# The host converts them on taking over the save ([method GameHost.restore]).
	var played := loaded.duplicate(true)
	played["wohnungen"] = HomeRules.sanitize(played["wohnungen"])
	assert_true(SaveGame.write("platz1", played))
	assert_true(FileAccess.get_file_as_bytes(file) != before)
	SaveGame.open("platz1")
	assert_eq(FileAccess.get_file_as_bytes(copy), before)
	assert_false(FileAccess.file_exists(copy + "_2"), "umgerechnet: keine zweite Sicherung")
	# Going back: the copy under the old name loads exactly like the first time.
	assert_eq(DirAccess.copy_absolute(copy, file), OK)
	assert_eq(FileAccess.get_file_as_bytes(file), before)
	assert_eq(SaveGame.open("platz1"), loaded)
	# Another old save in the same slot does not replace the first copy.
	data["datum"] = "2026-01-01T00:00:00"
	assert_true(SaveGame.write("platz1", data))
	SaveGame.open("platz1")
	assert_eq(FileAccess.get_file_as_bytes(copy), before)
	assert_true(FileAccess.file_exists(copy + "_2"))


func test_opening_a_current_save_keeps_nothing() -> void:
	assert_true(SaveGame.write("platz1", _sample()))
	SaveGame.open("platz1")
	assert_eq(DirAccess.get_files_at(TMP + "/platz1").size(), 1)
	assert_true(SaveGame.open("platz3").is_empty())
