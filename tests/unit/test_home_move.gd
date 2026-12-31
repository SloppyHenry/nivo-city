extends "res://tests/test_case.gd"
## Homes after a map change ([HomeMove]): shifted, removed and rebuilt houses, on the server
## and in a single-player save. The rules themselves are tested in Rust (`umzug_tests.rs`).

const TOWER := "hochhaeuser/mt_wohn"
const BLOCK := "hochhaeuser/mt_loft"
const HOTEL := "hochhaeuser/hotel_neon"

var _root_before: String = ""
var _locale_before: String = ""


func before_each() -> void:
	_root_before = WorldStore.root
	_locale_before = TranslationServer.get_locale()
	TranslationServer.set_locale("de")
	WorldStore.root = "user://server_umzug_test"
	_wipe()


func after_each() -> void:
	_wipe()
	WorldStore.root = _root_before
	TranslationServer.set_locale(_locale_before)


func _wipe() -> void:
	var dir := WorldStore.root.path_join("welt")
	if DirAccess.dir_exists_absolute(dir):
		for file: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(file))
		DirAccess.remove_absolute(dir)


func _house(key: String, at: Vector2) -> GlbPlacement:
	var p := GlbPlacement.new()
	p.group = key.get_slice("/", 0)
	p.model = key.get_slice("/", 1)
	p.transform = Transform3D(Basis.IDENTITY, Vector3(at.x, 0, at.y))
	p.footprint = PackedVector2Array(
		[at + Vector2(-8, -8), at + Vector2(8, -8), at + Vector2(8, 8), at + Vector2(-8, 8)]
	)
	return p


func _city(list: Dictionary) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	for at: Vector2 in list:
		out.append(_house(list[at], at))
	return out


## Anna lives in the tower at (100, 100), owns a flat there and logged off at home; Ben
## visits her.
func _core(city: Array[GlbPlacement]) -> ServerCore:
	var core := ServerCore.new()
	core.homes = ServerHomes.of(city, null)
	core.handle(GameMessage.hello(1, "anna", "Anna"))
	core.handle(GameMessage.hello(2, "ben", "Ben"))
	var anna := core.record("anna")
	anna.leben["eigentum"] = [
		{"adresse": TOWER + "@100,100#3.2", "stand": "selbst", "preis": 5000, "seit": 5}
	]
	anna.leben = LifeRules.sanitize(anna.leben)
	core.homes_state = HomeRules.ensure({}, "anna")["wohnungen"]
	core.record("ben").place = ServerPlace.home_of("anna")
	return core


func _reload(core: ServerCore) -> ServerCore:
	assert_true(WorldStore.write("welt", WorldStore.capture(core)))
	var out := ServerCore.new()
	WorldStore.apply(out, WorldStore.read("welt"))
	return out


func test_a_shifted_house_keeps_home_flat_and_guests() -> void:
	if not HomeMove.available():
		return
	var core := _reload(_core(_city({Vector2(100, 100): TOWER})))
	var anna := core.record("anna")
	assert_eq(ServerHomes.home_id(anna.leben), TOWER + "@100,100")
	var furniture: Dictionary = core.homes_state["eintraege"]["anna"]
	var city := _city({Vector2(103, 98): TOWER, Vector2(300, 0): BLOCK})
	assert_true(HomeMove.run(core, city, null)["geaendert"])
	assert_eq(ServerHomes.home_id(anna.leben), TOWER + "@103,98")
	var flat: Dictionary = anna.leben["eigentum"][0]
	assert_eq(flat["adresse"], TOWER + "@103,98#3.2")
	assert_eq(flat["wert"], TOWER + "@100,100#3.2")
	assert_eq(core.homes_state["eintraege"]["anna"], furniture)
	var door := ServerHomes.spot_of(anna.leben, ServerHomes.of(city, null), "anna")
	for id: String in ["anna", "ben"]:
		var rec := core.record(id)
		assert_eq(rec.position, Vector2(door["x"], door["z"]), id)
		assert_eq(rec.place, ServerPlace.home_of("anna"), id)
	assert_true(anna.notice.begins_with("Dein Haus wurde umgebaut, du wohnst weiter"), anna.notice)
	assert_true(core.record("ben").notice.begins_with("Dein Haus"), "Ben wohnt auch dort")
	var again := _reload(core)
	assert_false(HomeMove.run(again, city, null)["geaendert"], "zweites Laden")
	assert_eq(again.record("anna").notice, anna.notice, "Hinweis wartet auf die Anmeldung")


func test_the_notice_comes_once_with_the_login() -> void:
	if not HomeMove.available():
		return
	var core := _reload(_core(_city({Vector2(100, 100): TOWER})))
	HomeMove.run(core, _city({Vector2(300, 0): BLOCK}), null)
	assert_true(core.record("anna").notice.contains("du wohnst jetzt im Haus „Mt Loft“"))
	var lines := func(replies: Array[Dictionary]) -> int:
		return (
			replies.filter(func(m: Dictionary) -> bool: return m["typ"] == ChatMessage.CHAT).size()
		)
	assert_eq(lines.call(core.handle(GameMessage.hello(1, "anna", "Anna"))), 1)
	core.leave("anna")
	assert_eq(lines.call(core.handle(GameMessage.hello(2, "anna", "Anna"))), 0)


func test_without_any_free_house_nothing_is_lost() -> void:
	if not HomeMove.available():
		return
	var core := _reload(_core(_city({Vector2(100, 100): TOWER})))
	var anna := core.record("anna")
	var life := anna.leben.duplicate(true)
	# Only a shop is left: no assigned homes, no flats.
	var city := _city({Vector2(140, 100): "oeffentlich/kiosk"})
	HomeMove.run(core, city, null)
	assert_eq(anna.leben["immobilien"], life["immobilien"])
	assert_eq(anna.leben["eigentum"], life["eigentum"])


func test_hotel_guests_move_to_a_real_apartment() -> void:
	if not HomeMove.available():
		return
	var core := _core(_city({Vector2(100, 100): TOWER}))
	var anna := core.record("anna")
	# An old world: home and flat are still in the hotel.
	anna.leben["immobilien"][0]["id"] = "wohnung@" + HOTEL + "@0,0"
	anna.leben["eigentum"][0]["adresse"] = HOTEL + "@0,0#3.2"
	anna.leben = LifeRules.sanitize(anna.leben)
	var before: Dictionary = anna.leben["eigentum"][0].duplicate()
	var furniture: Dictionary = core.homes_state["eintraege"]["anna"]
	var city := _city({Vector2(0, 0): HOTEL, Vector2(100, 100): TOWER})
	assert_eq(ServerHomes.of(city, null).size(), 1, "Hotel ist kein Wohnhaus")
	assert_true(HomeMove.run(core, city, null)["geaendert"])
	assert_eq(ServerHomes.home_id(anna.leben), TOWER + "@100,100")
	var flat: Dictionary = anna.leben["eigentum"][0]
	assert_eq(flat["adresse"], TOWER + "@100,100#3.2")
	for key: String in ["preis", "miete", "mieter", "stand"]:
		assert_eq(flat[key], before[key], key)
	assert_eq(core.homes_state["eintraege"]["anna"], furniture)
	assert_false(HomeMove.run(core, city, null)["geaendert"], "zweites Laden")


func test_another_map_is_no_rebuild() -> void:
	var here := {"art": "neontal", "id": "", "name": "Nivo", "pruefsumme": "b"}
	assert_true(HomeMove.same_map(null, here), "alter Stand ohne Karte")
	assert_true(HomeMove.same_map({"art": "neontal", "id": "", "pruefsumme": "a"}, here))
	assert_false(HomeMove.same_map({"art": "nutzer", "id": "dorf"}, here))


func test_a_single_player_save_starts_at_the_new_door() -> void:
	if not HomeMove.available():
		return
	var host := GameHost.new()
	host.setup(null)
	var old := ServerHomes.of(_city({Vector2(100, 100): TOWER}), null)
	var life := LifeRules.assign_home({}, old, [], Vector2.ZERO)
	host.restore({"leben": life})
	var spot := {
		"x": 100.0, "z": 109.5, "yaw": 0.0, "modus": 1, "ort": {"gebaeude": "wohnung:", "stock": 0}
	}
	SaveGame.root = "user://umzug_spielstaende_test"
	assert_true(SaveGame.write("platz1", {"karte": SaveGame.map_ref("", "N"), "spieler": spot}))
	var dir := SaveGame.slot_dir("platz1")
	var before := FileAccess.get_file_as_bytes(dir.path_join(SaveGame.FILE))
	var copy := dir.path_join(SaveGame.BEFORE_MOVE % Time.get_date_string_from_system())
	var here := _city({Vector2(100, 100): TOWER})
	var same := HomeMove.run_solo(host, here, null, spot, "platz1")
	assert_eq(same, spot, "ohne Umbau unverändert")
	assert_false(FileAccess.file_exists(copy), "ohne Umzug keine Sicherung")
	GameContext.notice = "Karte geändert"
	var out := HomeMove.run_solo(host, _city({Vector2(100, 200): BLOCK}), null, spot, "platz1")
	assert_eq(FileAccess.get_file_as_bytes(copy), before)
	SaveGame.delete("platz1")
	SaveGame.root = SaveGame.ROOT
	assert_eq(out["ort"]["haus"], BLOCK + "@100,200")
	assert_almost_eq(float(out["z"]), 209.5)
	assert_true(GameContext.notice.begins_with("Karte geändert\nDein Haus wurde umgebaut"))
	GameContext.notice = ""
	host.free()


func test_a_rebuilt_flat_pays_and_tells_its_owner() -> void:
	var core := ServerCore.new()
	core.handle(GameMessage.hello(1, "anna", "Anna"))
	var anna := core.record("anna")
	var cash := anna.wallet.cash
	assert_true(HomeMove.settle_rebuild(core, anna, {}).is_empty())
	var out := HomeMove.settle_rebuild(core, anna, {"eingelagert": 2, "erstattung": 50})
	assert_eq(anna.wallet.cash, cash + 50)
	assert_eq(out[0]["typ"], GameMessage.GELD_GEAENDERT)
	assert_true(str(out[1]["text"]).contains("2 Möbelstücke"))
