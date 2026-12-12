extends "res://tests/test_case.gd"
## Location indoors: check, other players only at the same location, save game.

const TOWER := {"gebaeude": "hochhaeuser/mt_wohn@-254,193", "stock": 5}


func test_valid_places() -> void:
	assert_eq(ServerPlace.of(TOWER), TOWER)
	assert_eq(ServerPlace.of(ServerPlace.home_of("abc")), {"gebaeude": "wohnung:abc", "stock": 0})
	assert_eq(ServerPlace.of({"gebaeude": "x/y@1,2", "stock": 999})["stock"], ServerPlace.MAX_FLOOR)


func test_bad_places_mean_outside() -> void:
	for bad: Variant in [
		null,
		"text",
		{},
		{"gebaeude": "", "stock": 0},
		{"gebaeude": "mt_wohn", "stock": 0},
		{"gebaeude": "a/b@1", "stock": 0},
		{"gebaeude": "a/b@x,2", "stock": 0},
		{"gebaeude": "a/b@1,2", "stock": "3"},
		{"gebaeude": "a/b@1,2".repeat(20), "stock": 0},
	]:
		assert_eq(ServerPlace.of(bad), {}, str(bad))


func test_same_place() -> void:
	assert_true(ServerPlace.same({}, {}))
	assert_true(ServerPlace.same(TOWER, TOWER.duplicate()))
	assert_false(ServerPlace.same(TOWER, {}))
	assert_false(ServerPlace.same(TOWER, {"gebaeude": TOWER["gebaeude"], "stock": 4}))


func test_broadcast_only_same_place() -> void:
	var a := _player("a", Vector2(0, 0), TOWER)
	var b := _player("b", Vector2(1, 0), TOWER)
	var c := _player("c", Vector2(2, 0), {})
	var d := _player("d", Vector2(3, 0), {"gebaeude": TOWER["gebaeude"], "stock": 0})
	var out := PositionBroadcast.new().tick(1.0, [a, b, c, d] as Array[PlayerRecord])
	var seen := {}
	for msg: Dictionary in out:
		var ids: Array = []
		for e: Dictionary in msg["liste"]:
			ids.append(e["id"])
		seen[msg["spieler_id"]] = ids
	assert_eq(seen.get("a"), ["b"], "a sieht nur b (gleiche Etage)")
	assert_eq(seen.get("b"), ["a"])
	assert_false(seen.has("c"), "c draußen ist allein")
	assert_false(seen.has("d"), "d im Erdgeschoss ist allein")


func test_movement_carries_place() -> void:
	var msg := GameMessage.movement(1, "a", Vector2(1, 2), 0.5, 1)
	msg["ort"] = TOWER
	assert_eq(GameMessage.problem(msg), "")
	var back := GameMessage.decode(GameMessage.encode(msg))
	assert_eq(ServerPlace.of(back.get("ort")), TOWER)


func test_spot_and_save_keep_place() -> void:
	var p := _player("a", Vector2(1, 2), TOWER)
	var spot := ServerSections.spot(p.spot_dict())
	assert_eq(spot.get("ort"), TOWER)
	var q := PlayerRecord.new("q")
	q.restore_spot(spot)
	assert_eq(q.place, TOWER)
	var raw := {
		"version": SaveGame.VERSION,
		"karte": {"art": SaveGame.KIND_NEONTAL, "id": "n", "name": "n", "pruefsumme": ""},
		"spieler": {"modus": 1, "x": 1.0, "z": 2.0, "yaw": 0.0, "ort": TOWER},
	}
	assert_eq(SaveGame.sanitize(raw)["spieler"].get("ort"), TOWER)
	raw["spieler"]["ort"] = {"gebaeude": "kaputt", "stock": 1}
	assert_false((SaveGame.sanitize(raw)["spieler"] as Dictionary).has("ort"))


func _player(id: String, pos: Vector2, place: Dictionary) -> PlayerRecord:
	var p := PlayerRecord.new(id)
	p.connected = true
	p.move_to(pos, 0.0, PlayerModeSwitch.Mode.FUSS, 0.0)
	p.place = place.duplicate()
	return p


func test_only_own_apartment() -> void:
	var raw := {"gebaeude": "wohnung:fremd", "stock": 0}
	assert_eq(ServerPlace.of_player(raw, "anna"), ServerPlace.home_of("fremd"))
	assert_eq(ServerPlace.of_player(InteriorHome.PLACE, "ben"), ServerPlace.home_of("ben"))
	assert_eq(ServerPlace.of_player(TOWER, "anna"), TOWER)
	var a := _player("a", Vector2.ZERO, ServerPlace.home_of("a"))
	var b := _player("b", Vector2(1, 0), ServerPlace.home_of("b"))
	var out := PositionBroadcast.new().tick(1.0, [a, b] as Array[PlayerRecord])
	assert_true(out.is_empty(), "zwei Wohnungen: niemand sieht den anderen")


func test_home_data_and_panel_key() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(InteriorHome.DATA))
	assert_true(
		InteriorCatalog.load_file().has(str(data["start_wohnung"])), "Startwohnung im Katalog"
	)
	var panel := InteriorLiftPanel.new()
	panel.build(3, true)
	var homes := [0]
	var floors_chosen: Array[int] = []
	panel.home_chosen.connect(func() -> void: homes[0] += 1)
	panel.floor_chosen.connect(func(f: int) -> void: floors_chosen.append(f))
	assert_true(panel.has_home())
	panel.move(10, 0)
	panel.press()
	assert_eq(homes[0], 1, "W ist die letzte Taste")
	panel.selected = 2
	panel.press()
	assert_eq(floors_chosen, [2] as Array[int])
	panel.free()
