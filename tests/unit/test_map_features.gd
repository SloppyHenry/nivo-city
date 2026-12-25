extends "res://tests/test_case.gd"
## Map format v3: the feature list `braucht`, refusing what this game can't show, and a map with
## street heights, bridge, tunnel, river and lake travelling through bundle and [MapShare]
## byte for byte.

const ROOT := "user://test_kartenformat"
const DIR := ROOT + "/voll"


func after_each() -> void:
	MapLibrary.root = ROOT
	for entry: Dictionary in MapLibrary.list():
		MapLibrary.delete_map(str(entry["id"]))
	for f: String in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(f))
	DirAccess.remove_absolute(DIR)
	DirAccess.remove_absolute(ROOT)
	MapLibrary.root = MapStore.USER_ROOT


## Neontal plus one street with a profile, a bridge, a tunnel, a river and a lake.
static func full_map() -> MapData:
	var m := MapStore.load_map(MapSource.NEONTAL_DIR)
	m.places.clear()
	m.metro = {}
	m.terrain.erase(HarbourBasins.KEY)
	m.segments[0]["profil"] = [[0.0, 1.0], [5.0, 1.5]]
	m.segments[0]["profil_hand"] = true
	m.segments[1][StreetKind.KEY] = "bruecke"
	m.segments[2][StreetKind.KEY] = "tunnel"
	m.terrain["gewaesser"] = [
		{"art": "fluss", "punkte": [[0.0, 0.0, 12.0, 2.0, 3.0], [60.0, 6.0, 12.0, 2.0, 2.5]]},
		{"art": "see", "punkt": [100.0, 100.0], "pegel": 1.0},
	]
	return m


func test_writer_lists_features_and_keeps_old_versions() -> void:
	var d := MapCodec.to_dict(full_map())
	assert_eq(int(d["version"]), MapFeatures.FEATURE_VERSION)
	assert_eq(d["braucht"], ["bauart", "gewaesser", "profil"])
	var town := MapStore.load_map(MapSource.NEONTAL_DIR)
	var needs: Array = MapCodec.to_dict(town)["braucht"]
	assert_eq(needs, ["hafenbecken", "liegeplatz", "orte", "ubahn"], "Neontal")
	# A version that knows places but no berths refuses the map and names what it lacks.
	var before: Array[String] = MapFeatures.KNOWN.duplicate()
	before.erase(MapFeatures.BERTHS)
	assert_eq(MapFeatures.missing(needs, before), ["liegeplatz"])
	assert_eq(MapFeatures.missing(needs, MapFeatures.KNOWN), [])
	town.places.clear()
	town.metro = {}
	town.terrain.erase(HarbourBasins.KEY)
	var plain := MapCodec.to_dict(town)
	assert_eq(int(plain["version"]), 2, "Gelände ohne neue Merkmale bleibt Version 2")
	assert_false(plain.has("braucht"))
	assert_eq(plain.keys()[0], "version", "version bleibt der erste Schlüssel")
	assert_true(plain["version"] is float, "2.0 wie bisher, gleiche Bytes")


func test_unknown_feature_and_newer_version_are_refused() -> void:
	var d := MapCodec.to_dict(full_map())
	assert_true(MapValidator.validate(d).is_empty(), "volle Karte gültig")
	d["braucht"] = ["profil", "seilbahn"]
	var err := MapValidator.validate(d)
	assert_eq(err.size(), 1)
	assert_true(err[0].contains("braucht seilbahn"), err[0])
	d["braucht"] = []
	d["version"] = float(MapData.VERSION + 1)
	assert_true(MapValidator.validate(d)[0].contains("Bitte das Spiel aktualisieren"))
	d["version"] = 2.0
	d.erase("braucht")
	assert_true(MapValidator.validate(d).is_empty(), "Version 2 mit Profil (Zwischenstand) lädt")


func test_guest_refuses_server_map_it_cannot_show() -> void:
	var ok := {"format": {"version": 3, "braucht": ["profil"]}}
	assert_eq(MapFeatures.refusal(ok), "")
	assert_eq(MapFeatures.refusal({"pruefsumme": "x"}), "", "alter Server sagt nichts")
	var newer := {"format": {"version": 3, "braucht": ["seilbahn"]}}
	assert_true(MapFeatures.refusal(newer).begins_with("Der Server spielt eine neuere Karte."))
	assert_false(MapFeatures.refusal({"format": {"version": 9}}).is_empty())
	assert_eq(MapFeatures.capability()["merkmale"], MapFeatures.KNOWN)


func test_full_map_travels_byte_for_byte() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	assert_true(MapStore.save_map(full_map(), DIR), "; ".join(MapStore.last_errors))
	var raw := FileAccess.get_file_as_bytes(DIR.path_join(MapData.FILE))
	var files := MapBundle.unpack(JSON.parse_string(JSON.stringify(MapBundle.pack(DIR, "voll"))))
	assert_eq(files.get(MapData.FILE), raw, "Bündel byte-gleich")
	var share := MapShare.load_dir(DIR)
	MapLibrary.root = ROOT
	var download := MapDownload.new(share.checksum, "test")
	var guard := 0
	while not download.done() and guard < 1000:
		var request := MapMessage.request(guard + 1, "gast", download.next)
		download.accept(GameMessage.decode(GameMessage.encode(share.reply(request))))
		guard += 1
	assert_eq(download.error, "")
	assert_eq(FileAccess.get_file_as_bytes(download.dir.path_join(MapData.FILE)), raw)
	var back := MapStore.load_map(download.dir)
	assert_eq(back.needs, ["bauart", "gewaesser", "profil"])
	assert_eq(str(back.segments[2][StreetKind.KEY]), "tunnel")
	assert_eq((back.terrain["gewaesser"] as Array).size(), 2)


func test_server_asks_guests_for_its_game_state() -> void:
	var info := {"name": "Neontal", "format": {"version": 3, "braucht": ["profil"]}}
	var told := MapFeatures.for_guests(info)
	assert_eq(told["format"]["braucht"], ["profil", MapFeatures.GAME_STATE])
	assert_eq(info["format"]["braucht"], ["profil"], "Original bleibt")
	assert_eq(MapFeatures.refusal(told), "", "dieses Spiel passt")
	var older: Array[String] = ["profil"]
	assert_eq(MapFeatures.missing(told["format"]["braucht"], older), [MapFeatures.GAME_STATE])
	assert_eq(MapFeatures.refusal(MapFeatures.for_guests({"name": "X"})), "", "ohne format")
	assert_eq(MapFeatures.for_guests({}), {})


func test_core_tells_game_state_on_query_and_welcome() -> void:
	var core := ServerCore.new()
	core.map_info = {"name": "Neontal", "format": {"version": 2, "braucht": []}}
	var reply := core.handle(GameMessage.query(1, "anna"))[0]
	assert_eq(reply["karte"]["format"]["braucht"], [MapFeatures.GAME_STATE])
	var welcome := core.handle(GameMessage.hello(2, "anna", "Anna"))[0]
	assert_eq(welcome["karte"]["format"]["braucht"], [MapFeatures.GAME_STATE])
	assert_eq(core.map_info["format"]["braucht"], [], "Weltstand ohne Spielstand")


func test_big_seed_is_a_feature() -> void:
	assert_eq(MapFeatures.used({"startwert": 20000.0, "gebaeude": {"startwert": 7}}), [])
	assert_eq(MapFeatures.used({"startwert": 999999.0}), [MapFeatures.SEED])
	assert_eq(MapFeatures.used({"gebaeude": {"startwert": 20001}}), [MapFeatures.SEED])
