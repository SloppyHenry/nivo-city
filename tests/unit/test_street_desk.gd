extends "res://tests/test_case.gd"
## Jobs from the street on the server: outcomes are booked and told, breakdowns and emergency
## calls travel between crowd and traffic, runaway dogs reach the guests.

const ID := GameMessage.LOCAL_PLAYER
const KEY := "bew:7"


class FakeCrowd:
	extends RefCounted
	var car := Vector2.ZERO
	var units := PackedFloat32Array()

	func take_street_events() -> PackedFloat32Array:
		return PackedFloat32Array([5.0, 10.0, 20.0, 60.0])

	func street_car(_id: int, at: Vector2) -> void:
		car = at

	func emergency_calls() -> PackedFloat32Array:
		return PackedFloat32Array([1.0, 3.0, 4.0])

	func set_units(list: PackedFloat32Array) -> void:
		units = list


class FakeTraffic:
	extends RefCounted

	func street_event(at: Vector2, _left: float) -> Vector2:
		return at + Vector2(4.0, 0.0)

	func emergency(calls: PackedFloat32Array) -> PackedFloat32Array:
		return PackedFloat32Array([calls[0], 50.0, 60.0, 0.0])


func _core() -> ServerCore:
	var core := ServerCore.new()
	core.wall_clock = func() -> int: return 1_800_000_000
	core.handle(GameMessage.hello(1, ID))
	return core


func _outcome(money: int, more := {}) -> Dictionary:
	var out := {
		"spieler": ID,
		"bewohner": KEY,
		"art": "panne",
		"stand": "erledigt",
		"geld": money,
		"beziehung": 20,
		"ansehen": 1,
		"strassenruf": 0,
		"text": "Danke!",
		"ziel": null,
	}
	out.merge(more, true)
	return out


func test_a_finished_job_pays_and_is_remembered() -> void:
	var core := _core()
	var player := core.record(ID)
	var cash := player.wallet.cash
	var out := StreetDesk.settle(core, _outcome(30))
	assert_eq(player.wallet.cash, cash + 30)
	for m: Dictionary in out:
		assert_eq(GameMessage.problem(m), "")
	assert_eq(out[-1]["typ"], ResidentMessage.BEWOHNER_AUFTRAG)
	assert_eq(int(out[-1]["geld"]), 30)
	if RelationRules.available():
		assert_eq(int(RelationRules.values(player.beziehungen)[KEY]) >= 20, true)
		assert_eq(int(player.leben["ruf"]["ansehen"]), 21)


func test_a_fine_takes_at_most_the_cash() -> void:
	var core := _core()
	var player := core.record(ID)
	var fine := _outcome(-player.wallet.cash - 500, {"bewohner": "", "art": "polizei"})
	var out := StreetDesk.settle(core, fine)
	assert_eq(player.wallet.cash, 0)
	assert_true(int(out[-1]["geld"]) < 0 and not out[-1].has("bewohner"))


func test_a_taken_job_shows_the_way() -> void:
	var out := StreetDesk.settle(_core(), _outcome(0, {"beziehung": 0, "ziel": [3.5, -8.0]}))
	assert_eq(GameMessage.problem(out[-1]), "")
	assert_eq(Vector2(out[-1]["x"], out[-1]["z"]), Vector2(3.5, -8.0))
	assert_true(ResidentTalk.job_text(out[-1]) == "Danke!")


func test_events_and_calls_travel_between_crowd_and_traffic() -> void:
	var crowd := FakeCrowd.new()
	StreetDesk.link(crowd, FakeTraffic.new())
	assert_eq(crowd.car, Vector2(14.0, 20.0))
	assert_eq(crowd.units, PackedFloat32Array([1.0, 50.0, 60.0, 0.0]))


func test_native_sims_know_every_call() -> void:
	if not ClassDB.class_exists(&"CrowdSimNative"):
		return
	for m: StringName in [
		&"set_players",
		&"set_rain",
		&"set_umbrella",
		&"ask_wish",
		&"take_outcomes",
		&"take_street_events",
		&"street_car",
		&"emergency_calls",
		&"set_units",
		&"pack_dogs",
	]:
		assert_true(ClassDB.class_has_method(&"CrowdSimNative", m), m)
	for m: StringName in [&"street_event", &"emergency"]:
		assert_true(ClassDB.class_has_method(&"TrafficSimNative", m), m)
	assert_eq(ClassDB.class_call_static(&"TrafficSimNative", &"unit_of", 7), 1)
	assert_eq(VehicleModels.ai_type_for(7), &"emg_ambulance")
	assert_eq(ClassDB.class_call_static(&"TrafficSimNative", &"unit_of", 11), 2)
	assert_eq(VehicleModels.ai_type_for(11), &"emg_police_patrol")


func test_runaway_dogs_reach_the_guests() -> void:
	var data := TrafficCodec.pack([], [[4, Vector2(1, 2), 0.0, 0]])
	assert_eq(TrafficCodec.unpack(data)["hunde"], {})
	var buf := StreamPeerBuffer.new()
	buf.put_u8(1)
	buf.put_u16(4)
	buf.put_16(125)
	buf.put_16(-40)
	data.append_array(buf.data_array)
	var dogs: Dictionary = TrafficCodec.unpack(data)["hunde"]
	assert_true((dogs[4] as Vector2).is_equal_approx(Vector2(12.5, -4.0)))


func test_client_script_parses() -> void:
	assert_true((load("res://src/game/client/game_client.gd") as GDScript).can_instantiate())
