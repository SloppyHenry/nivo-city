extends "res://tests/test_case.gd"
## The own car from the phone (`auto_orten`, `auto_holen` through [CompanionDesk]) and the
## server's parked-car setting (`parken`, `parken_dichte`, [ParkingSetting]).

const TestMobil := preload("res://tests/unit/test_mobil.gd")

var _core: ServerCore
var _desk: CompanionDesk
var _out: Array[Dictionary] = []


func before_each() -> void:
	_out.clear()
	_core = ServerCore.new()
	_core.mobil = MobilNet.of(TestMobil._graph())
	_desk = CompanionDesk.new(ServerHub.new(_core), func(m: Dictionary) -> void: _out.append(m))
	_desk.take({"typ": "companion_an", "konto": "anna", "nick": "Anna", "verbindung": 1.0})


func after_each() -> void:
	ParkingSetting.server = ParkingSetting.new()


## As it arrives from the coupling: numbers are floats.
func _ask(request: Dictionary) -> void:
	var raw := {"typ": "companion_anfrage", "konto": "anna", "verbindung": 1, "nachricht": request}
	_desk.take(JSON.parse_string(JSON.stringify(raw)))


func _types() -> Array:
	return _out.map(func(m: Dictionary) -> String: return m["nachricht"]["typ"])


## The car parked at (100, 4.6) as the server would have it after the first steps.
func _park() -> void:
	var anna := _core.record("anna")
	var result := OwnCarRules.settle_parked(anna.leben, Vector3(100.0, 4.6, 0.5), 0)
	anna.leben = result["leben"]


func test_locating_answers_the_app_with_the_place() -> void:
	if not OwnCarRules.available():
		return
	_park()
	_out.clear()
	_ask({"typ": MobilMessage.AUTO_ORTEN, "anfrage_id": 2})
	assert_eq(_types(), [MobilMessage.AUTO_ORT])
	var ort: Dictionary = _out[0]["nachricht"]["ort"]
	assert_almost_eq(float(ort["x"]), 100.0, 0.01)
	assert_eq(int(ort["geparkt"]), 1)
	assert_eq(str(ort["modell"]), str(VehicleModels.PLAYER_TYPE), "the game's model")
	assert_eq(GameMessage.problem(_out[0]["nachricht"]), "", "valid answer")


func test_the_phone_tows_by_the_same_rules() -> void:
	if not OwnCarRules.available() or not MobilNet.available():
		return
	_park()
	var anna := _core.record("anna")
	anna.position = Vector2(400, 300)
	anna.has_position = true
	var cash := anna.wallet.cash
	_out.clear()
	_ask({"typ": MobilMessage.AUTO_HOLEN, "anfrage_id": 3})
	assert_true(_types().has(LifeMessage.LEBEN_GEAENDERT), str(_types()))
	assert_eq(anna.wallet.cash, cash - OwnCarRules.tow_price(), "same fee")
	var spot := OwnCarRules.parked_spot(anna.leben)
	assert_true(Vector2(float(spot["x"]), float(spot["z"])).distance_to(anna.position) < 300.0)
	_out.clear()
	_ask({"typ": MobilMessage.AUTO_HOLEN, "anfrage_id": 4})
	assert_eq(_types(), [GameMessage.FEHLER], "already there")


func test_parking_setting_from_the_admin() -> void:
	var p := ParkingSetting.new()
	assert_eq(p.to_dict(), {"an": 1, "dichte": ParkingSetting.DEFAULT_DENSITY})
	p.apply({"parken": false, "parken_dichte": 25})
	assert_eq(p.to_dict(), {"an": 0, "dichte": 25.0})
	p.apply({"parken": "ja", "parken_dichte": 300})
	assert_eq(p.to_dict(), {"an": 0, "dichte": 25.0}, "wrong values stay")
	assert_eq(ParkingSetting.of(null)["dichte"], ParkingSetting.DEFAULT_DENSITY, "old servers")
	assert_eq(ParkingSetting.of({"an": 0, "dichte": 80})["an"], 0)
	if MobilNet.available():
		var standard: float = ClassDB.class_call_static(&"MobilNative", &"parking_density")
		assert_eq(ParkingSetting.DEFAULT_DENSITY, standard, "same default as Rust")


func test_the_state_carries_the_setting() -> void:
	ParkingSetting.server.apply({"parken_dichte": 40})
	var state := _core.state_of("anna")
	assert_eq(ParkingSetting.of(state.get("parken"))["dichte"], 40.0)
