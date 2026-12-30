extends "res://tests/test_case.gd"
## Zones, special places and several player starts in the map format: old maps load and write
## byte for byte as before, new maps round-trip without loss, the validator refuses broken
## entries, and the query API answers for the game.

const SQUARE := [[0.0, 0.0], [100.0, 0.0], [100.0, 100.0], [0.0, 100.0]]


static func _text(m: MapData) -> String:
	return JSON.stringify(MapCodec.to_dict(m), "\t", false)


## Neontal without its boat berths and its subway.
static func plain_map() -> MapData:
	var m := MapStore.load_map(MapSource.NEONTAL_DIR)
	m.places.clear()
	m.metro = {}
	m.terrain.erase(HarbourBasins.KEY)
	return m


static func with_areas() -> MapData:
	var m := plain_map()
	var z := MapZones.make("wohnen", PackedVector2Array(), "Nordviertel")
	z["punkte"] = SQUARE.duplicate(true)
	z["stil"] = "ALTSTADT"
	z["geschosse"] = [2.0, 4.0]
	z["dichte"] = 0.5
	m.zones.append(z)
	m.places.append(MapPlaces.point("mission", Vector2(10.0, 20.0), "Treffpunkt"))
	var blocked := {"art": "sperrzone", "name": "Baustelle", "punkte": SQUARE.duplicate(true)}
	m.places.append(blocked)
	m.places.append(
		{"art": "parkplatz", "name": "", "punkte": SQUARE.duplicate(true), "richtung": 90.0}
	)
	m.starts.append(MapStarts.entry(Vector2(5.0, 6.0), 45.0, "fuss", "Bahnhof"))
	return m


func test_neontal_writes_byte_for_byte_as_before() -> void:
	var raw := FileAccess.get_file_as_string(MapSource.NEONTAL_DIR.path_join(MapData.FILE))
	var now := JSON.parse_string(raw) as Dictionary
	assert_eq(
		now["braucht"], ["hafenbecken", "liegeplatz", "orte", "ubahn"], "Hafen, Boote, U-Bahn"
	)
	_writes_the_same(now, 3)
	# The same map before it had a harbour, berths and a subway: version 2 without the new keys.
	var old := now.duplicate(true)
	old.erase("orte")
	old.erase("ubahn")
	(old["gelaende"] as Dictionary).erase(HarbourBasins.KEY)
	old.erase("braucht")
	old["version"] = 2.0
	_writes_the_same(old, 2)


## The writer gives back map [param stored] unchanged, as format version [param version].
func _writes_the_same(stored: Dictionary, version: int) -> void:
	assert_true(MapValidator.validate(stored).is_empty(), str(MapValidator.validate(stored)))
	var d := MapCodec.to_dict(MapCodec.from_dict(stored))
	assert_false(d.has("zonen") or d.has("starts"), "keine neuen Schlüssel")
	assert_eq(d.has("orte"), stored.has("orte"))
	assert_eq(int(d["version"]), version)
	# The file predates stops; the writer has always added the empty list, nothing else.
	assert_eq(d["haltepunkte"], [])
	d.erase("haltepunkte")
	assert_eq(JSON.stringify(d, "\t", false), JSON.stringify(stored, "\t", false))


func test_new_keys_round_trip_without_loss() -> void:
	var m := with_areas()
	var d := MapCodec.to_dict(m)
	assert_eq(d["braucht"], ["orte", "starts", "zonen"])
	assert_true(MapValidator.validate(d).is_empty(), str(MapValidator.validate(d)))
	var text := JSON.stringify(d, "\t", false)
	var back := MapCodec.from_dict(JSON.parse_string(text))
	assert_eq(_text(back), text, "zweimal geschrieben = gleiche Bytes")
	assert_eq(back.zones.size(), 1)
	assert_eq(str(back.zones[0]["stil"]), "ALTSTADT")
	assert_eq(back.places.size(), 3)
	assert_eq(MapStarts.all(back).size(), 2)


func test_single_start_with_mode_needs_feature() -> void:
	var m := plain_map()
	MapStarts.set_at(m, 0, {"x": 1.0, "z": 2.0, "rot": 0.0, "modus": "auto"})
	assert_false(MapCodec.to_dict(m).has("braucht"), "Auto ohne Namen = altes Format")
	MapStarts.set_at(m, 0, {"x": 1.0, "z": 2.0, "rot": 0.0, "modus": "fuss"})
	assert_eq(MapCodec.to_dict(m)["braucht"], ["starts"])


func test_validator_refuses_broken_entries() -> void:
	var cases := [
		["zonen", {"art": "mond", "punkte": SQUARE}],
		["zonen", {"art": "park", "punkte": [[0.0, 0.0]]}],
		["zonen", {"art": "park", "punkte": SQUARE, "dichte": 2.0}],
		["zonen", {"art": "park", "punkte": SQUARE, "geschosse": [1.0]}],
		["orte", {"art": "mission"}],
		["orte", {"art": "sperrzone", "x": 1.0, "z": 1.0}],
		["starts", {"x": 1.0, "z": 1.0, "rot": 0.0, "modus": "flug"}],
	]
	for c: Array in cases:
		var d := MapCodec.to_dict(plain_map())
		d[c[0]] = [c[1]]
		d["braucht"] = ["orte", "starts", "zonen"]
		d["version"] = 3.0
		assert_false(MapValidator.validate(d).is_empty(), "abgelehnt: %s" % str(c))


func test_queries_for_the_game() -> void:
	var m := with_areas()
	assert_eq(MapZones.district_at(m, Vector2(50.0, 50.0)), "Nordviertel")
	assert_eq(MapZones.district_at(m, Vector2(500.0, 50.0)), "")
	assert_eq(MapZones.districts(m)[0]["name"], "Nordviertel")
	assert_eq(MapPlaces.of_kind(m, "mission").size(), 1)
	assert_eq(MapPlaces.of_kind(m, "tankstelle").size(), 0)
	assert_true(MapPlaces.blocked_at(m, Vector2(50.0, 50.0)))
	assert_false(MapPlaces.blocked_at(m, Vector2(150.0, 50.0)))


func test_zone_fill_rules() -> void:
	var r := MapZones.fill_rules({"art": "industrie", "geschosse": [1.0, 3.0], "dichte": 0.4})
	assert_eq(r["style"], "INDUSTRIE", "Standardstil der Art")
	assert_eq([r["min"], r["max"]], [1, 3])
	assert_true(bool(MapZones.fill_rules({"art": "park"})["empty"]))
	var keys: Array[String] = ["a", "b", "c"]
	var heights := {"a": 3.0, "b": 12.0, "c": 40.0}
	assert_eq(MapZones.keys_in_floors(keys, heights, 1, 4), ["a", "b"] as Array[String])
	assert_true(MapZones.keys_in_floors(keys, heights, 20, 30).is_empty())


func test_starts_main_swap_and_remove() -> void:
	var m := MapStore.load_map(MapSource.NEONTAL_DIR)
	MapStarts.set_at(m, 0, {"x": 1.0, "z": 1.0, "rot": 0.0})
	MapStarts.add(m, MapStarts.entry(Vector2(9.0, 9.0), 90.0, "fuss", "Zwei"))
	MapStarts.make_main(m, 1)
	var all := MapStarts.all(m)
	assert_eq(str(all[0]["name"]), "Zwei")
	assert_true(bool(all[0]["haupt"]))
	assert_true(bool(m.player_start.get("gesetzt", false)))
	assert_false(m.starts[0].has("gesetzt"))
	MapStarts.remove(m, 0)
	assert_eq(MapStarts.all(m).size(), 1)
	assert_eq(float(m.player_start["x"]), 1.0, "der nächste wird Hauptstart")


func test_map_check_reports_area_findings() -> void:
	if not MapCheck.native():
		return  # area rules run natively only
	var m := MapStore.load_map(MapSource.NEONTAL_DIR)
	var far := [[5000.0, 5000.0], [5100.0, 5000.0], [5100.0, 5100.0], [5000.0, 5100.0]]
	var near := [[5050.0, 5050.0], [5150.0, 5050.0], [5150.0, 5150.0], [5050.0, 5150.0]]
	for pts: Array in [far, near]:
		var z := MapZones.make("wohnen", PackedVector2Array())
		z["punkte"] = pts
		m.zones.append(z)
	m.starts.append(MapStarts.entry(Vector2(3000.0, 3000.0), 0.0, "fuss"))
	var box := [[2990.0, 2990.0], [3010.0, 2990.0], [3010.0, 3010.0], [2990.0, 3010.0]]
	m.places.append({"art": "sperrzone", "name": "", "punkte": box})
	var ids: Array = []
	for f: Dictionary in MapCheck.run(m):
		ids.append(f["id"])
	for id: StringName in [&"start_in_sperrzone", &"zone_ohne_strasse", &"zonen_ueberlappen"]:
		assert_true(id in ids, "%s in %s" % [id, ids])
