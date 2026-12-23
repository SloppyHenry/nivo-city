extends "res://tests/test_case.gd"
## Editor logic of zones, special places and several starts: drawing, brush, editing and undo;
## "Viertel füllen" following the zone and keeping out of no-go areas; the server spreading
## joining players over the starts in turn.

const RECT := Rect2(-5, -4, 10, 8)


static func _map() -> MapData:
	var m := MapData.new()
	m.bounds = Rect2(-500, -500, 1000, 1000)
	return m


static func _box(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array(
		[r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	)


func test_zone_polygon_draw_edit_and_undo() -> void:
	var t := ZoneTool.new()
	t.map = _map()
	t.history = BuildHistory.new()
	for p: Vector2 in [Vector2(0, 0), Vector2(50, 0), Vector2(50, 50)]:
		t.press(p)
	assert_eq(t.map.zones.size(), 0, "noch offen")
	t.press(Vector2(1, 1))  # click on the first point closes
	assert_eq(t.map.zones.size(), 1)
	assert_eq(MapZones.polygon(t.map.zones[0]).size(), 3)
	t.mode = ZoneTool.Mode.BEARBEITEN
	t.press(Vector2(50, 50))
	assert_eq(t.corner, 2, "Ecke gegriffen")
	t.motion(Vector2(60, 70), true)
	t.release()
	assert_eq(MapZones.polygon(t.map.zones[0])[2], Vector2(60, 70))
	assert_true(t.delete(), "drei Ecken bleiben: löscht stattdessen die Zone")
	assert_eq(t.map.zones.size(), 0)
	MapState.restore(t.map, t.history.undo())
	assert_eq(t.map.zones.size(), 1, "Rückgängig holt die Zone zurück")


func test_zone_brush_merges_strokes() -> void:
	var t := ZoneTool.new()
	t.map = _map()
	t.mode = ZoneTool.Mode.PINSEL
	t.brush = 10.0
	t.press(Vector2(0, 0))
	t.motion(Vector2(12, 0), true)
	t.release()
	assert_eq(t.map.zones.size(), 1, "ein Strich = eine Zone")
	var poly := MapZones.polygon(t.map.zones[0])
	assert_true(Geometry2D.is_point_in_polygon(Vector2(18, 0), poly))
	assert_true(Geometry2D.is_point_in_polygon(Vector2(-8, 0), poly))


func test_places_points_and_areas() -> void:
	var t := PlaceTool.new()
	t.map = _map()
	t.kind = "tankstelle"
	t.press(Vector2(100, 100))
	assert_eq(MapPlaces.of_kind(t.map, "tankstelle").size(), 1)
	t.press(Vector2(101, 100))
	assert_eq(t.sel, 0, "Klick auf Marke wählt sie")
	assert_eq(t.map.places.size(), 1)
	t.kind = "sperrzone"
	for p: Vector2 in [Vector2(0, 0), Vector2(40, 0), Vector2(40, 40), Vector2(0, 40)]:
		t.press(p)
	assert_true(t.finish())
	assert_true(MapPlaces.blocked_at(t.map, Vector2(20, 20)))
	t.set_field("name", "Baustelle")
	assert_eq(str(t.selected()["name"]), "Baustelle")


func test_starts_add_on_foot_and_choose_main() -> void:
	var t := StartsTool.new()
	t.map = _map()
	t.add_mode = true
	t.mode = "fuss"
	assert_true(t.press(Vector2(30, 40)), "ohne Straße zu Fuß erlaubt")
	assert_eq(MapStarts.all(t.map).size(), 2)
	assert_eq(t.sel, 1)
	t.turn()
	assert_eq(float(MapStarts.all(t.map)[1]["rot"]), 45.0)
	assert_true(t.make_main())
	assert_eq(str(MapStarts.all(t.map)[0]["modus"]), "fuss")
	t.mode = "auto"
	assert_true(t.press(Vector2(300, 300)), "Auto braucht eine Straße")
	assert_eq(MapStarts.all(t.map).size(), 2, "nichts gesetzt")


func test_fill_follows_zone_style_floors_and_density() -> void:
	var m := _map()
	var block := _box(Rect2(0, 0, 200, 120))
	var keys: Array[String] = ["x/a", "x/b"]
	assert_eq(ZoneFill.keys_for(m, block, keys), keys, "ohne Zone wie bisher")
	var z := MapZones.make("park", _box(Rect2(-10, -10, 300, 200)))
	m.zones.append(z)
	assert_true(ZoneFill.keys_for(m, block, keys).is_empty(), "Park: keine Häuser")
	z["art"] = "frei"
	z["geschosse"] = [40.0, 60.0]
	assert_true(ZoneFill.keys_for(m, block, keys).is_empty(), "kein Modell so hoch")
	z["geschosse"] = [0.0, 60.0]
	z["stil"] = "ALTSTADT"
	var drawn := ZoneFill.keys_for(m, block, keys)
	assert_eq(drawn, HouseCatalog.fill_keys("ALTSTADT"))
	assert_true(HouseCatalog.keys_of("ALTSTADT").has("nachtleben/kneipe_ecke"), "von Hand setzbar")
	for k: String in NightlifeModels.all():
		assert_false(drawn.has(k), "%s nur von Hand" % k)
	var made := _filled(block)
	assert_true(made.size() > 6, "genug Häuser für den Dichtetest")
	z["dichte"] = 0.3
	var thin := ZoneFill.trim(m, block, made, 4)
	assert_true(thin.size() < made.size() * 0.6, "%d von %d" % [thin.size(), made.size()])
	z["dichte"] = 1.0
	assert_eq(ZoneFill.trim(m, block, made, 4).size(), made.size())


func test_fill_keeps_out_of_no_go_area() -> void:
	var m := _map()
	var block := _box(Rect2(0, 0, 200, 120))
	m.places.append(MapPlaces.area("sperrzone", _box(Rect2(0, 0, 100, 120))))
	var made := _filled(block)
	var kept := ZoneFill.trim(m, block, made, 1)
	assert_true(kept.size() < made.size())
	for e: Dictionary in kept:
		assert_false(MapPlaces.blocked_at(m, Vector2(float(e["x"]), float(e["z"]))))


func _filled(block: PackedVector2Array) -> Array[Dictionary]:
	var keys: Array[String] = ["x/a", "x/b"]
	var rects := {"x/a": RECT, "x/b": RECT}
	var bands: Array[BuildingSnap.Band] = [
		BuildingSnap.Band.new(Vector2(0, 0), Vector2(200, 0), 5.0),
		BuildingSnap.Band.new(Vector2(0, 120), Vector2(200, 120), 5.0),
	]
	var taken: Array[PackedVector2Array] = []
	return BuildingFiller.fill(block, keys, rects, bands, taken, {"seed": 2})


func test_server_spreads_players_over_starts() -> void:
	var m := _map()
	m.player_start = {"x": 0.0, "z": 0.0, "rot": 0.0, "gesetzt": true}
	assert_false(ServerSpawn.of_all(m).has("reihum"), "ein Start: wie bisher")
	m.starts.append(MapStarts.entry(Vector2(100, 0), 90.0, "fuss", "Zwei"))
	m.starts.append(MapStarts.entry(Vector2(200, 0), 0.0, "fuss"))
	var spawn := ServerSpawn.of_all(m)
	var xs: Array[float] = []
	for i: int in 4:
		xs.append(float(ServerSpawn.choose({}, spawn)["x"]))
	assert_eq(xs.slice(1, 4), [100.0, 200.0, 0.0] as Array[float])
	var homes: Array[Dictionary] = []
	var spot := ServerHomes.start_spot([], PlayerRecord.new("p"), homes, spawn)
	assert_eq(float(spot["x"]), 100.0, "ohne Wohnungen reihum")
	assert_eq(int(spot["modus"]), PlayerModeSwitch.Mode.FUSS)
