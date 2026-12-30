extends "res://tests/test_case.gd"
## An old world with three flats per storey in "Schlank", which has two now: flats move, or are
## paid back if none is free ([HomeMove], Rust `umzug.rs` and `abloesung.rs`).

const SLIM := "hochhaeuser/schlank"

var _root_before: String = ""
var _locale_before: String = ""


func before_each() -> void:
	_root_before = WorldStore.root
	_locale_before = TranslationServer.get_locale()
	TranslationServer.set_locale("de")
	WorldStore.root = "user://server_abloesung_test"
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


func _reload(core: ServerCore) -> ServerCore:
	assert_true(WorldStore.write("welt", WorldStore.capture(core)))
	var out := ServerCore.new()
	WorldStore.apply(out, WorldStore.read("welt"))
	return out


## Anna's third flat as an old world has it; others own all flats on the storeys [param taken].
func _old_tower(city: Array[GlbPlacement], taken: Array[int]) -> ServerCore:
	var core := ServerCore.new()
	core.homes = ServerHomes.of(city, null)
	core.handle(GameMessage.hello(1, "anna", "Anna"))
	var at := SLIM + "@200,100#%d.%d"
	var anna := core.record("anna")
	anna.leben["eigentum"] = [
		{"adresse": at % [2, 3], "stand": "selbst", "preis": 5_000_000, "seit": 5}
	]
	anna.leben = LifeRules.sanitize(anna.leben)
	var key := "anna|" + at % [2, 3]
	var homes: Dictionary = HomeRules.ensure({}, "anna")["wohnungen"]
	homes = HomeRules.ensure(homes, key, "wohnung:" + at % [2, 3])["wohnungen"]
	var entries: Dictionary = homes["eintraege"]
	entries[key]["moebel"] = (entries["anna"]["moebel"] as Array).duplicate(true)
	core.homes_state = homes
	for storey: int in taken:  # nobody may own more than 16 flats
		var id := "mieter%d" % storey
		core.handle(GameMessage.hello(2 + storey, id, id))
		core.record(id).leben["eigentum"] = [1, 2].map(
			func(nr: int) -> Dictionary:
				return {"adresse": at % [storey, nr], "stand": "selbst", "preis": 1, "seit": 5}
		)
		core.record(id).leben = LifeRules.sanitize(core.record(id).leben)
	return _reload(core)


func _slim_storeys() -> Array[int]:
	var out: Array[int] = []
	var counts: Array = HomeMove.buildings([_house(SLIM, Vector2.ZERO)])[0]["zaehlung"]
	for storey: int in counts.size():
		if int(counts[storey]) > 0:
			out.append(storey)
			assert_eq(int(counts[storey]), 2, "zwei Wohnungen je Stock")
	return out


func test_the_third_flat_of_a_slim_tower_moves_with_its_furniture() -> void:
	if not HomeMove.available():
		return
	var city := _city({Vector2(100, 100): "altstadt/haus_hoch", Vector2(200, 100): SLIM})
	var core := _old_tower(city, [])
	var anna := core.record("anna")
	var cash := anna.wallet.cash
	var old := "anna|" + SLIM + "@200,100#2.3"
	var pieces: Array = core.homes_state["eintraege"][old]["moebel"]
	assert_false(pieces.is_empty(), "eingerichtet")
	assert_true(HomeMove.run(core, city, null)["geaendert"])
	var flat: Dictionary = anna.leben["eigentum"][0]
	assert_true(str(flat["adresse"]).begins_with(SLIM + "@200,100#2."), str(flat["adresse"]))
	assert_eq(int(flat["preis"]), 5_000_000)
	assert_eq(core.homes_state["eintraege"]["anna|" + str(flat["adresse"])]["moebel"], pieces)
	assert_eq(anna.wallet.cash, cash)
	assert_true(anna.notice.contains("neue Adresse") and anna.notice.contains("new address"))
	assert_false(HomeMove.run(_reload(core), city, null)["geaendert"], "zweites Laden")


func test_without_a_free_flat_the_full_price_and_all_furniture_come_back_once() -> void:
	if not HomeMove.available():
		return
	var city := _city({Vector2(200, 100): SLIM})
	var core := _old_tower(city, _slim_storeys())
	var anna := core.record("anna")
	var before := anna.wallet.cash + anna.wallet.bank
	var old := "anna|" + SLIM + "@200,100#2.3"
	var pieces: int = (core.homes_state["eintraege"][old]["moebel"] as Array).size()
	assert_true(HomeMove.run(core, city, null)["geaendert"])
	assert_true((anna.leben["eigentum"] as Array).is_empty())
	assert_true(anna.wallet.cash + anna.wallet.bank >= before + 5_000_000, "voller Kaufpreis")
	assert_false((core.homes_state["eintraege"] as Dictionary).has(old))
	var stored := 0
	for post: Dictionary in core.homes_state["lager"]["anna"]:
		stored += int(post["anzahl"])
	assert_eq(stored, pieces)
	for part: String in ["vollen Kaufpreis", "full price", "Möbellager", "storage"]:
		assert_true(anna.notice.contains(part), part)
	var after := anna.wallet.cash + anna.wallet.bank
	var again := _reload(core)
	assert_eq(again.record("anna").notice, anna.notice)
	assert_false(HomeMove.run(again, city, null)["geaendert"], "zweites Laden")
	var wallet := again.record("anna").wallet
	assert_eq(wallet.cash + wallet.bank, after, "nur einmal bezahlt")


func test_single_player_hears_one_language_and_fits_the_phone() -> void:
	var change := {
		"heim": "",
		"verschoben": false,
		"gekauft": 0,
		"abgeloest": 16,
		"eingelagert": 999,
		"erstattung": 999_999_999,
	}
	for lang: String in HomeMoveText.BOTH:
		assert_true(HomeMoveText.gone(change, lang).length() <= 300, lang)
	TranslationServer.set_locale("en_US")
	assert_eq(HomeMoveText.own(), ["en"] as Array[String])
	TranslationServer.set_locale("de_DE")
	assert_eq(HomeMoveText.own(), ["de"] as Array[String])
