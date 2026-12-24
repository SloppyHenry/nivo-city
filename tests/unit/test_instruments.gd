extends "res://tests/test_case.gd"
## Organs and pianos of the houses: seats with `instrument`, the keys, what the server passes
## on, and that no tone hangs ([InstrumentPlay], [InstrumentBand], [InstrumentDesk]).

const KEY_OF_HOUSE := "oeffentlich/testhaus"

var _house: GDScript = load("res://tools/dev/innenraum/testhaus.gd")


func before_each() -> void:
	_house.call(&"put")


func after_each() -> void:
	BuildingPlaces.clear()
	HouseSeats.clear()


static func _core() -> ServerCore:
	var core := ServerCore.new()
	core.wall_clock = func() -> int: return 1_800_000_000
	for i: int in 3:
		var id: String = ["anna", "ben", "cora"][i]
		core.handle(GameMessage.hello(1 + i, id, id.capitalize()))
	var map := ShopMap.new()
	map.venues = NightVenues.new()
	map.venues.add(KEY_OF_HOUSE, Transform3D(Basis(Vector3.UP, 0.7), Vector3(40.0, 1.0, 60.0)))
	ShopDesk.share(core, map)
	return core


static func _venue(core: ServerCore) -> NightVenues.Venue:
	return ShopDesk.shops_of(core).venues.list[0]


static func _piano(v: NightVenues.Venue) -> int:
	for i: int in v.stands.size():
		if str(v.stands[i]["instrument"]) == "klavier":
			return i
	return -1


static func _go(core: ServerCore, who: String, at: Vector3) -> void:
	core.record(who).position = Vector2(at.x, at.z)
	core.record(who).has_position = true


func test_the_seat_knows_its_instrument_and_citizens_keep_off() -> void:
	var v := _venue(_core())
	var last := v.stands.size() - 1
	assert_eq(_piano(v), last - 1)
	assert_eq(str(v.stands[last]["instrument"]), "orgel")
	assert_eq(str(v.stands[0]["instrument"]), "")
	for t: int in range(0, 6000, 200):
		var there := v.guests(t, 11.0, 0.0, PackedInt32Array())
		for k: int in range(0, there.size(), 4):
			assert_true(int(there[k]) < last - 1, "nobody plays at random")


func test_keys_and_pad() -> void:
	assert_eq(InstrumentKeys.note_of(KEY_Q), 60)
	assert_eq(InstrumentKeys.note_of(KEY_2), 61)
	assert_eq(InstrumentKeys.note_of(KEY_Z), 48)
	assert_eq(InstrumentKeys.note_of(KEY_M), 59)
	assert_eq(InstrumentKeys.note_of(KEY_F), -1, "F stands up")
	for i: int in InstrumentKeys.UPPER.size() + InstrumentKeys.LOWER.size():
		var all := InstrumentKeys.UPPER + InstrumentKeys.LOWER
		assert_eq(all.count(all[i]), 1)
	assert_eq(InstrumentKeys.pad_notes(0, 0, false, false), PackedInt32Array([60]))
	assert_eq(InstrumentKeys.pad_notes(0, 0, true, true), PackedInt32Array([60, 64, 67, 36]))
	assert_eq(InstrumentKeys.pad_notes(9, 0, true, false), PackedInt32Array([69, 72, 76]))


func test_the_flow_crosses_the_wire_and_nonsense_does_not() -> void:
	var steps := [[1000, PackedInt32Array([60, 64])], [1090, PackedInt32Array()]]
	var msg := InstrumentMessage.play(3, "anna", 1, steps)
	assert_eq(str(msg["ablauf"]), "0:60,64;90:")
	assert_eq(GameMessage.decode(GameMessage.encode(msg)), msg)
	var back := InstrumentMessage.decode(str(msg["ablauf"]))
	assert_eq(back, [[0, PackedInt32Array([60, 64])], [90, PackedInt32Array()]])
	for bad: String in ["x", "0:999", "0:a", "0:1:2", "0:1;".repeat(200)]:
		assert_true(InstrumentMessage.decode(bad).is_empty(), bad.left(12))


func test_only_who_sits_there_is_heard_and_only_near() -> void:
	var core := _core()
	var v := _venue(core)
	var piano := _piano(v)
	var msg := InstrumentMessage.play(3, "anna", 0, [[5, PackedInt32Array([60])]])
	assert_true(core.handle(msg).is_empty(), "not at the piano")
	_go(core, "anna", v.spot(piano) + Vector3(0.4, 0.0, 0.0))
	_go(core, "ben", v.spot(piano) + Vector3(9.0, 0.0, 0.0))
	_go(core, "cora", v.spot(piano) + Vector3(900.0, 0.0, 0.0))
	core.handle(NightMessage.use(9, "anna", v.id, piano))
	var out := core.handle(msg)
	assert_eq(out.size(), 1)
	assert_eq([out[0]["spieler_id"], out[0]["wer"], out[0]["platz"]], ["ben", "anna", piano])
	assert_eq(GameMessage.decode(GameMessage.encode(out[0])), out[0])
	msg["register"] = 7
	assert_true(core.handle(msg).is_empty(), "no such stop")


func test_the_organ_sounds_from_its_nearest_case() -> void:
	var list := {"teile": ["orgelprospekt_gross", "stuhl_holz"], "orte": []}
	list["orte"] = [[0, 0, 0, 9, 1, 0], [0, 0, 0, -9, 1, 0], [1, 0, 0, 2, 0, 0]]
	var groups := HouseList.read({"einrichtung_json": JSON.stringify(list)})
	var at := HouseList.nearest(groups, "orgelprospekt_", Vector3(0.0, 0.0, -5.0))
	assert_eq(at, Vector3(0.0, 1.0, -9.0))
	assert_eq(HouseList.nearest(groups, "klavier", Vector3.ZERO), Vector3.INF)


func test_tones_of_every_kind_and_old_pieces() -> void:
	assert_true(InstrumentTones.available())
	for kind: String in InstrumentTones.BUSES:
		for stop: int in InstrumentTones.stops(kind):
			var tone := InstrumentTones.tone(kind, 60, stop)
			assert_true(tone.data.size() > 10000, "%s %d" % [kind, stop])
			var loops := tone.loop_mode == AudioStreamWAV.LOOP_FORWARD
			assert_eq(loops, kind == InstrumentTones.ORGAN, "pipes hold, strings fade")
		var list := InstrumentTones.pieces(kind)
		assert_true(list.size() >= 3, kind)
		for p: Dictionary in list:
			var score := InstrumentTones.score(str(p["id"]))
			assert_true(score.size() % 3 == 0 and score.size() > 60, str(p["titel"]))


func test_released_keys_fall_silent() -> void:
	var voice := InstrumentVoice.make(InstrumentTones.ORGAN)
	(Engine.get_main_loop() as SceneTree).root.add_child(voice)
	voice.set_held(PackedInt32Array([48, 60]))
	assert_eq(voice.held(), PackedInt32Array([48, 60]))
	voice.set_stop(2)
	assert_eq(voice.held(), PackedInt32Array([48, 60]), "held through a change of stops")
	voice.set_held(PackedInt32Array())
	assert_true(voice.held().is_empty())
	for i: int in 30:
		voice._process(0.02)
	assert_false(voice.is_sounding(), "nothing hangs")
	voice.free()
