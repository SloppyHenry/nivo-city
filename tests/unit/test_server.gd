extends "res://tests/test_case.gd"
## Tests rund um server (zusammengelegt aus 3 Dateien).

# --- server_city ---------------------------------------------------
# Tests for ServerCity: the dedicated server builds Neontal without visuals, computes cars and
# people and sends them to a guest via TrafficFeed.

## Maximum number of build steps until everything stands.
const MAX_STEPS := 400


func test_dedicated_city_feeds_guest() -> void:
	var root := (Engine.get_main_loop() as SceneTree).root
	var city := ServerCity.new()
	root.add_child(city)
	city.build(MapSource.NEONTAL_DIR, func() -> float: return 12.0)
	for _i: int in MAX_STEPS:
		if city.life.pending_units() == 0:
			break
		city.life.finish_step()
	var counts := city.counts()
	assert_true(counts.x > 0, "Autos: %d" % counts.x)
	assert_true(counts.y > 0, "Leute: %d" % counts.y)
	var before := city.life.vehicles.vehicles[0].position
	city.life.vehicles.step(0.5)
	city.life.vehicles.step(0.5)
	assert_true(city.life.vehicles.vehicles.size() > 0)
	var guest := PlayerRecord.new()
	guest.id = "gast"
	guest.connected = true
	guest.has_position = true
	guest.position = Vector2(before.x, before.z)
	var feed := TrafficFeed.new(city.life)
	var out := feed.tick(1.0, [guest] as Array[PlayerRecord])
	assert_eq(out.size(), 1)
	var state := TrafficCodec.unpack(TrafficCodec.from_text(str(out[0]["daten"])))
	assert_eq((state["autos"] as Dictionary).size(), counts.x, "Ferntakt: alle Autos")
	assert_eq(city.life.vehicles.extra_origins.size(), 1, "Gast hält Figuren wach")
	MapSource.reset()
	city.free()


func test_server_builds_no_visual_props_and_rests_without_guests() -> void:
	var root := (Engine.get_main_loop() as SceneTree).root
	var city := ServerCity.new()
	root.add_child(city)
	city.build(MapSource.NEONTAL_DIR, func() -> float: return 12.0)
	for _i: int in MAX_STEPS:
		if city.life.pending_units() == 0:
			break
		city.life.finish_step()
	for kind: String in ["TrafficLights", "StreetFurniture"]:
		assert_true(city.life.find_children("*", kind, true, false).is_empty(), "%s fehlt" % kind)
	assert_true(city.life.lamps.layout != null, "Laternen-Positionen bleiben")
	city._process(0.1)
	assert_true(city.idle, "ohne Gäste ruht die Stadt")
	assert_eq(city.life.vehicles.process_mode, Node.PROCESS_MODE_DISABLED)
	city.life.vehicles.extra_origins = [Vector3.ZERO] as Array[Vector3]
	city._process(0.1)
	assert_false(city.idle, "ein Gast weckt die Stadt")
	MapSource.reset()
	city.free()


## The way the server takes: every berth of the Neontal map has water, room for the hull and
## land to step out on.
func test_neontal_boats_are_ready() -> void:
	var city := ServerCity.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(city)
	city.build(MapSource.NEONTAL_DIR, func() -> float: return 12.0)
	var map := MapStore.load_map(MapSource.NEONTAL_DIR)
	# The test runner has no running tree: the ground never gets its _ready with the water.
	WaterQuery.use_city(WorldGround.load_map(WorldGround.MAP), WorldGround.MIN_RIVER)
	var core := ServerCore.new()
	BoatDesk.share(core, map, city.life)
	var berths := MapPlaces.of_kind(map, MapPlaces.BERTH).size()
	assert_true(berths >= 6)
	assert_eq(core.boats.count(), berths, "kein Liegeplatz fällt weg")
	var probe := BoatPhysics.new()
	probe.use_world(city.life.solids.native())
	for nr: int in core.boats.count():
		var at := core.boats.pose(nr)
		probe.place(Vector2(at.x, at.y), at.z)
		assert_eq(probe.exit_spot(Vector2(0.35, 0.3)).z, 1.0, "Ausstieg an Land: Boot %d" % nr)
	MapSource.reset()
	WaterQuery.reset()
	city.free()


func test_native_pack_matches_gdscript_pack() -> void:
	if not LaneSim.active():
		print("    (übersprungen: native Bibliothek nicht gebaut)")
		return
	var root := (Engine.get_main_loop() as SceneTree).root
	var city := ServerCity.new()
	root.add_child(city)
	city.build(MapSource.NEONTAL_DIR, func() -> float: return 12.0)
	for _i: int in MAX_STEPS:
		if city.life.pending_units() == 0:
			break
		city.life.finish_step()
	for _k: int in 20:
		city.life.controller.tick(0.1)
		city.life.vehicles.step(0.1)
		city.life.citizens.step(0.1)
	var feed := TrafficFeed.new(city.life)
	var at := Vector2(
		city.life.citizens.citizens[0].position.x, city.life.citizens.citizens[0].position.z
	)
	for all: bool in [false, true]:
		var gd := TrafficCodec.unpack(
			TrafficCodec.pack(feed.cars_near(at, all), feed.people_near(at))
		)
		var rs := TrafficCodec.unpack(feed.pack_for(at, all))
		# Rust also sends greet, stumble, bark and the visit pose (shops, doorsteps);
		# GDScript only knows moving and crossing.
		var people: Dictionary = rs["leute"]
		for id: int in people:
			var v: Vector4 = people[id]
			v.w = float(int(v.w) & (TrafficCodec.MOVING | TrafficCodec.CROSSING))
			people[id] = v
		# Horn, lights and the marks of ambulance and police only come from Rust.
		for id: int in rs["autoflags"]:
			rs["autoflags"][id] = 0
		assert_true((gd["leute"] as Dictionary).size() > 0, "Leute in der Nähe")
		var heights: Dictionary = rs["hoehen"]
		assert_eq(heights.keys(), people.keys(), "zu jeder Person die Straßenhöhe")
		for id: int in heights:
			var y := city.life.citizens.citizens[id].position.y
			assert_true(absf(y - float(heights[id])) < 0.3, "Person %d: %.2f m" % [id, y])
		rs["hoehen"] = {}
		assert_eq(rs, gd, "Rust packt wie GDScript (alle=%s)" % all)
	MapSource.reset()
	city.free()


# --- server_directory ----------------------------------------------
# Reading the server list (only clean ws/wss entries, limits).


func test_parse_keeps_valid_entries() -> void:
	var body := (
		JSON
		. stringify(
			{
				"server":
				[
					{
						"name": "Nacht\u0007stadt",
						"adresse": "wss://spiel.example.org",
						"spieler": 3,
						"max": 16,
						"karte": "neontal",
						"passwort": true
					},
					{"name": "Böse", "adresse": "http://x"},
					"kaputt",
				]
			}
		)
	)
	var list := ServerDirectory.parse(body)
	assert_eq(list.size(), 1)
	assert_eq(list[0]["name"], "Nachtstadt")
	assert_eq(ServerDirectory.line(list[0], 42), "Nachtstadt  3/16 · Nivo · Passwort · 42 ms")


func test_server_with_a_newer_map_is_marked() -> void:
	var newer := {"version": MapData.VERSION + 1, "braucht": []}
	var unknown := {"version": 3, "braucht": ["zukunft"]}
	var fine := {"version": MapData.VERSION, "braucht": [MapFeatures.GAME_STATE]}
	var entries: Array = []
	for needs: Variant in [newer, unknown, fine, null]:
		entries.append({"name": "S", "adresse": "wss://x", "karte_format": needs})
	var list := ServerDirectory.parse(JSON.stringify({"server": entries}))
	assert_eq(list.map(func(e: Dictionary) -> bool: return e["zu_neu"]), [true, true, false, false])
	assert_true(ServerDirectory.line(list[0], 5).ends_with("Karte zu neu – Spiel aktualisieren"))
	assert_false(ServerDirectory.line(list[2], 5).contains("zu neu"))


func test_metrics_carry_what_the_map_needs() -> void:
	var needs := {"version": 3, "braucht": ["wasserbau"]}
	assert_eq(ServerStats.new().sample(0, 0, 0, "a", 1, needs)["karte_format"], needs)
	assert_false(ServerStats.new().sample(0, 0, 0, "a", 1).has("karte_format"))


func test_parse_rejects_garbage() -> void:
	assert_true(ServerDirectory.parse("nein").is_empty())
	assert_true(ServerDirectory.parse('{"server": 5}').is_empty())


func test_clean_url() -> void:
	assert_eq(
		ServerDirectory.clean_url(" https://liste.example.org/ "), "https://liste.example.org"
	)
	assert_eq(ServerDirectory.clean_url("ftp://x"), "")
	assert_eq(ServerDirectory.list_url("http://a:24570"), "http://a:24570/server")


# --- server_homes --------------------------------------------------
# ServerHomes: door points and the start at the own apartment.


func _homes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append(
		{
			"id": "haeuser/a@0,0",
			"x": 0.0,
			"z": 0.0,
			"plaetze": 1,
			"tuer_x": 0.0,
			"tuer_z": 6.5,
			"yaw": 0.0
		}
	)
	out.append(
		{
			"id": "haeuser/b@50,0",
			"x": 50.0,
			"z": 0.0,
			"plaetze": 1,
			"tuer_x": 50.0,
			"tuer_z": 6.5,
			"yaw": 0.0
		}
	)
	return out


func test_door_in_front_of_facade() -> void:
	var fp := PackedVector2Array([Vector2(-5, -5), Vector2(5, -5), Vector2(5, 5), Vector2(-5, 5)])
	var d := ServerHomes.door(fp, Vector2.ZERO, null)
	assert_almost_eq(float(d["tuer_z"]), 6.5, 0.01)


func test_two_players_two_houses() -> void:
	if not LifeRules.available():
		return
	var homes := _homes()
	var a := LifeRules.assign_home({}, homes, [], Vector2.ZERO)
	var first := ServerHomes.home_id(a)
	var b := LifeRules.assign_home({}, homes, [first], Vector2.ZERO)
	assert_eq(first, "haeuser/a@0,0")
	assert_eq(ServerHomes.home_id(b), "haeuser/b@50,0")
	var spot := ServerHomes.spot_of(b, homes)
	assert_almost_eq(float(spot["x"]), 50.0, 0.01)
	assert_eq(int(spot["modus"]), PlayerModeSwitch.Mode.FUSS)


func test_start_spot_is_inside_own_apartment() -> void:
	var life := {"immobilien": [{"id": "wohnung@haeuser/a@0,0", "typ": "wohnung"}]}
	var spot := ServerHomes.spot_of(life, _homes(), "p1")
	assert_true(ServerPlace.is_home(spot.get("ort", {})), "Start in der Wohnung")
	assert_eq(str(spot["ort"]["gebaeude"]), "wohnung:p1")


func test_spot_names_the_house() -> void:
	var homes: Array[Dictionary] = [
		{
			"id": "wolkenkratzer/a@1,2",
			"x": 1.0,
			"z": 2.0,
			"plaetze": 30,
			"tuer_x": 1.0,
			"tuer_z": 5.0,
			"yaw": 0.0
		}
	]
	var life := {"immobilien": [{"id": "wohnung@wolkenkratzer/a@1,2", "typ": "wohnung"}]}
	var spot := ServerHomes.spot_of(life, homes, "p1")
	assert_eq(str(spot["ort"]["haus"]), "wolkenkratzer/a@1,2")


func test_apartment_kind_by_group() -> void:
	var h := InteriorHome.new()
	h.start_key = "innen/wohnen/einzimmer"
	h.kinds = {"wolkenkratzer": "innen/wohnen/penthouse"}
	assert_eq(h.kind_for("wolkenkratzer/a@1,2"), "innen/wohnen/penthouse")
	assert_eq(h.kind_for("unbekannt/x@0,0"), "innen/wohnen/einzimmer")
	h.free()
