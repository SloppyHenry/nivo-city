extends "res://tests/test_case.gd"
## The phone in the hand: app status with timeout, distribution, devices and the prop.

var _core: ServerCore
var _ms: int = 0


func before_each() -> void:
	_ms = 0
	_core = ServerCore.new()
	_core.phones.clock_ms = func() -> int: return _ms
	for id: String in ["k1", "k2"]:
		_core.handle(GameMessage.hello(1, id, id))
	_core.tick(0.1)


func _shown(messages: Array[Dictionary]) -> Array[Dictionary]:
	return messages.filter(func(m: Dictionary) -> bool: return m["typ"] == LifeMessage.HANDY_ZEIGEN)


func test_everyone_learns_open_and_closed() -> void:
	if not LifeRules.available():
		return
	_core.phones.report("k1", 5, true)
	var out := _shown(_core.tick(0.1))
	assert_eq(out.map(func(m: Dictionary) -> String: return m["spieler_id"]), ["k1", "k2"])
	assert_eq(int(out[0]["offen"]), 1)
	assert_eq(str(out[0]["handy"]["modell"]), "tasten")
	assert_true(GameMessage.problem(out[0]).is_empty())
	assert_true(_shown(_core.tick(0.1)).is_empty())
	_core.phones.report("k1", 5, false)
	out = _shown(_core.tick(0.1))
	assert_eq(out.size(), 2)
	assert_eq(int(out[0]["offen"]), 0)


func test_a_quiet_app_counts_as_closed() -> void:
	if not LifeRules.available():
		return
	_core.phones.report("k1", 5, true)
	_core.tick(0.1)
	_ms = 30_000
	assert_true(_shown(_core.tick(0.1)).is_empty())
	_ms = 30_001
	var out := _shown(_core.tick(0.1))
	assert_eq(int(out[0]["offen"]), 0)
	assert_false(_core.record("k1").to_dict().has("handy_offen"))


func test_a_newcomer_learns_who_has_the_phone_out() -> void:
	if not LifeRules.available():
		return
	_core.phones.report("k1", 5, true)
	_core.tick(0.1)
	_core.handle(GameMessage.hello(1, "k3", "k3"))
	var out := _shown(_core.tick(0.1))
	assert_eq(out.map(func(m: Dictionary) -> String: return m["spieler_id"]), ["k3"])
	assert_eq(str(out[0]["id"]), "k1")


func test_only_owned_phones_and_cases() -> void:
	if not LifeRules.available():
		return
	var refused := _core.handle(LifeMessage.device(2, "k1", "waehlen", "falt"))
	assert_eq(str(refused[-1]["typ"]), GameMessage.FEHLER)
	var player := _core.record("k1")
	player.leben["huellen"] = [{"id": "h1", "farbe": "#ff0000", "muster": "karo"}]
	var done := _core.handle(LifeMessage.device(3, "k1", "huelle", "start", "h1"))
	assert_eq(str(done[0]["typ"]), LifeMessage.LEBEN_GEAENDERT)
	assert_eq(str(PhonePresence.look(player)["huelle"]["muster"]), "karo")
	_core.handle(LifeMessage.device(4, "k1", "huelle", "start"))
	assert_false(PhonePresence.look(player).has("huelle"))


func test_the_arm_goes_up_glances_and_holds() -> void:
	assert_eq(AvatarPhone.weights(true, 0.0), Vector2.ZERO)
	assert_eq(AvatarPhone.weights(true, 1.0), Vector2(1.0, 1.0))
	assert_eq(AvatarPhone.weights(true, 5.0), Vector2(1.0, 0.0))
	assert_eq(AvatarPhone.weights(false, 1.0), Vector2.ZERO)


func test_every_model_builds_and_the_car_has_a_holder() -> void:
	var case := {"farbe": "#00ff00", "muster": "punkte"}
	for model: String in ["tasten", "smartphone", "falt"]:
		var look := {"modell": model, "farbe": "#223344", "huelle": case}
		assert_true(PhoneProp.build(look, true).get_surface_count() > 0)
	var car := Node3D.new()
	PhoneProp.mount(car, {"modell": "falt", "farbe": "#223344"})
	assert_eq((car.get_node("Handy") as Node3D).position, VehicleParts.PHONE_MOUNT)
	PhoneProp.mount(car, {})
	assert_true(car.get_node_or_null("Handy") == null)
	car.free()
