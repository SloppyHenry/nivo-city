extends "res://tests/test_case.gd"
## Apartments of every building: doors, offer, plan, and buying / renting through the rules.

const ADDRESS := "hochhaeuser/mt_wohn@10,20#4.2"


func test_address_and_unit() -> void:
	assert_eq(FlatDoors.address("a/b@1,2", 7, 3), "a/b@1,2#7.3")
	assert_eq(FlatDoors.unit_of("a/b@1,2#7.3"), Vector2i(7, 3))


func test_npc_apartment_can_be_viewed_and_bought() -> void:
	if not ClassDB.class_exists(FlatInfo.NATIVE):
		return
	for nr: int in range(1, 30):
		var info := FlatInfo.of("hochhaeuser/mt_wohn@10,20#4.%d" % nr, {}, "me")
		assert_eq(info["wer"], FlatInfo.NPC)
		assert_true(int(info["preis"]) > 0, "Preis")
		assert_false(str(info["besitzer"]).is_empty(), "NPC-Eigentümer")
		assert_eq(FlatInfo.can_enter(info), bool(info["zu_verkaufen"]))
		assert_eq(FlatInfo.main_action(info).is_empty(), not bool(info["zu_verkaufen"]))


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
	var bought := {}
	for nr: int in range(1, 30):
		bought = LifeRules.flat_action(
			{}, "kaufen", "hochhaeuser/b@0,0#3.%d" % nr, 10_000_000, 1000
		)
		if str(bought["fehler"]).is_empty():
			break
	assert_eq(str(bought["fehler"]), "")
	assert_true(int(bought["kosten"]) > 0, "Kaufpreis")
	var life: Dictionary = bought["leben"]
	assert_eq((life["eigentum"] as Array).size(), 1)
	var address := str(bought["leben"]["eigentum"][0]["adresse"])
	var poor := LifeRules.flat_action({}, "kaufen", address, 1, 1000)
	assert_false(str(poor["fehler"]).is_empty(), "zu wenig Geld")
	var later := LifeRules.settle(life, 1000 + 3 * 3600)
	var own: Dictionary = (life["eigentum"] as Array)[0]
	if own["stand"] == "vermietet":
		assert_true(int(later["miete"]) > 0, "Miete")
	var sold := LifeRules.flat_action(life, "verkaufen", address, 0, 2000)
	assert_true(int(sold["erloes"]) > 0, "Erlös")
	assert_eq((sold["leben"]["eigentum"] as Array).size(), 0)


func test_market_lists_houses_and_their_flats() -> void:
	if not ClassDB.class_exists(FlatInfo.NATIVE):
		return
	var p := GlbPlacement.new()
	p.group = "hochhaeuser"
	p.model = "mt_wohn"
	p.transform = Transform3D(Basis(), Vector3(10, 0, 20))
	var placements: Array[GlbPlacement] = [p]
	var market := FlatMarket.of(placements)
	assert_eq(market.houses.size(), 1)
	var core := ServerCore.new()
	var rows := market.overview(core, "me")
	var row: Dictionary = rows[0]
	assert_eq(str(row["haus"]), "hochhaeuser/mt_wohn@10,20")
	var sum := int(row["frei"]) + int(row["vermietet"]) + int(row["selbst"])
	assert_eq(sum, int(row["wohnungen"]))
	var flats := market.flats(core, "hochhaeuser/mt_wohn@10,20", "me")
	assert_eq(flats.size(), int(row["wohnungen"]))
	assert_eq(str(flats[0]["wer"]), FlatInfo.NPC)


func test_hotels_offer_no_apartments() -> void:
	if not ClassDB.class_exists(FlatInfo.NATIVE):
		return
	var p := GlbPlacement.new()
	p.group = "hochhaeuser"
	p.model = "hotel_neon"
	assert_true(FlatMarket.of([p] as Array[GlbPlacement]).houses.is_empty())
	assert_false(FlatDoors.has_flats("oeffentlich/krankenhaus@1,2"))
	assert_true(FlatDoors.has_flats("hochhaeuser/mt_wohn@1,2"))
	var units: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FlatDoors.UNITS))
	for key: String in units:
		assert_true(FlatDoors.has_flats(key), key)
	for nr: int in range(1, 6):
		var address := "hochhaeuser/hotel_neon@0,0#3.%d" % nr
		var res := LifeRules.flat_action({}, "kaufen", address, 10_000_000, 1000)
		assert_false(str(res["fehler"]).is_empty(), address)


func test_whole_house_has_stairs_and_is_for_sale_whole() -> void:
	if not ClassDB.class_exists(FlatInfo.NATIVE):
		return
	var addr := "altstadt/haus_erker@4,8#0.3"
	var plan := InteriorFlatModel.plan_of(addr, Vector2(6.5, 11.5))
	assert_eq(int(plan["etagen"]), 3)
	assert_true((plan["size"] as Vector3).y > float(plan["ebene"]) * 2.5)
	var offer: Dictionary = ClassDB.class_call_static(FlatInfo.NATIVE, &"flat_offer", addr)
	assert_true(str(offer["name"]).ends_with("Stadthaus"))
	var offers: Array = ClassDB.class_call_static(
		FlatInfo.NATIVE, &"house_offers", "altstadt/haus_erker@4,8", PackedInt32Array([-3])
	)
	assert_eq(offers.size(), 1)
	assert_eq(str(offers[0]["adresse"]), addr)
	var hint := FlatInfo.hint(FlatInfo.of(addr, {}, "me"), "0.3", false, 0)
	assert_true(hint[0].begins_with("Haus · "))


func test_whole_houses_are_open_to_everybody() -> void:
	var house := "altstadt/haus_erker@1,2#0.3"
	assert_true(FlatDoors.is_whole(house))
	assert_false(FlatDoors.is_whole(ADDRESS))
	for stand: String in ["selbst", "leer", "vermietet"]:
		var sold := {house: {"besitzer_id": "me", "besitzer": "Ich", "stand": stand}}
		for who: String in ["me", "you"]:
			assert_true(FlatInfo.can_enter(FlatInfo.of(house, sold, who)), "%s %s" % [who, stand])
		assert_true(FlatInfo.main_action(FlatInfo.of(house, sold, "you")).is_empty())
	assert_true(FlatInfo.can_enter(FlatInfo.of(house, {}, "me")), "nobody bought it yet")
