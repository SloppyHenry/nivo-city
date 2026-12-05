extends "res://tests/test_case.gd"
## Tests für ServerCity: Der dedizierte Server baut Neontal ohne Bild, rechnet Autos und
## Leute und schickt sie über TrafficFeed an einen Gast.

## Höchstzahl der Aufbauschritte, bis alles steht.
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
