extends "res://tests/test_case.gd"
## Tests for ServerCity: the dedicated server builds Neontal without visuals, computes cars and
## people and sends them to a guest via TrafficFeed.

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
	for kind: String in ["TrafficLights", "NeonSigns", "StreetFurniture"]:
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
		assert_true((gd["leute"] as Dictionary).size() > 0, "Leute in der Nähe")
		assert_eq(rs, gd, "Rust packt wie GDScript (alle=%s)" % all)
	MapSource.reset()
	city.free()
