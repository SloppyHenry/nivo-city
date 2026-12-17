extends "res://tests/test_case.gd"
## Apartments of every building: doors, offer, plan, and buying / renting through the rules.

const ADDRESS := "hochhaeuser/mt_wohn@10,20#4.2"


func test_address_and_unit() -> void:
	assert_eq(FlatDoors.address("a/b@1,2", 7, 3), "a/b@1,2#7.3")
	assert_eq(FlatDoors.unit_of("a/b@1,2#7.3"), Vector2i(7, 3))


func test_npc_apartment_can_be_viewed_and_bought() -> void:
	if not ClassDB.class_exists(FlatInfo.NATIVE):
		return
	var info := FlatInfo.of(ADDRESS, {}, "me")
	assert_eq(info["wer"], FlatInfo.NPC)
	assert_true(int(info["preis"]) > 0, "Preis")
	assert_false(str(info["besitzer"]).is_empty(), "NPC wohnt dort")
	assert_true(FlatInfo.can_enter(info), "Besichtigen")
	assert_eq(FlatInfo.main_action(info)["aktion"], "kaufen")


func test_own_rented_apartment_offers_own_use() -> void:
	var sold := {ADDRESS: {"besitzer_id": "me", "besitzer": "Ich", "stand": "vermietet"}}
	var info := FlatInfo.of(ADDRESS, sold, "me")
	assert_eq(info["wer"], FlatInfo.MINE)
	assert_false(FlatInfo.can_enter(info), "Mieter wohnt dort")
	assert_eq(FlatInfo.main_action(info)["aktion"], "eigenbedarf")
	var other := FlatInfo.of(ADDRESS, sold, "you")
	assert_eq(other["wer"], FlatInfo.OTHER)
	assert_true(FlatInfo.main_action(other).is_empty(), "fremde Wohnung")


func test_plan_has_rooms_windows_and_its_door() -> void:
	if not ClassDB.class_exists(FlatInfo.NATIVE):
		return
	var entry := InteriorFlatModel.entry_for(ADDRESS, Vector2(9, 9))
	var m := InteriorFlatModel.for_flat("wohnung:" + ADDRESS, entry)
	assert_true(
		m.bounds.size.x >= 9.0 and m.bounds.size.z >= 9.0, "mindestens so groß wie die Einheit"
	)
	assert_true((m.plan["rooms"] as Array).size() >= 2, "Räume")
	assert_true((m.plan["roles"] as PackedInt32Array).has(InteriorGeneratedModel.GLASS), "Fenster")
	var data := m.floor_data(0, false)
	assert_eq((data["formen"] as Array).size(), 1)


func test_buy_rent_and_sell_through_life_rules() -> void:
	if not LifeRules.available():
		return
	var bought := LifeRules.flat_action({}, "kaufen", ADDRESS, 10_000_000, 1000)
	assert_eq(str(bought["fehler"]), "")
	assert_true(int(bought["kosten"]) > 0, "Kaufpreis")
	var life: Dictionary = bought["leben"]
	assert_eq((life["eigentum"] as Array).size(), 1)
	var poor := LifeRules.flat_action({}, "kaufen", ADDRESS, 1, 1000)
	assert_false(str(poor["fehler"]).is_empty(), "zu wenig Geld")
	var later := LifeRules.settle(life, 1000 + 3 * 3600)
	var own: Dictionary = (life["eigentum"] as Array)[0]
	if own["stand"] == "vermietet":
		assert_true(int(later["miete"]) > 0, "Miete")
	var sold := LifeRules.flat_action(life, "verkaufen", ADDRESS, 0, 2000)
	assert_true(int(sold["erloes"]) > 0, "Erlös")
	assert_eq((sold["leben"]["eigentum"] as Array).size(), 0)
