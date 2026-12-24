extends "res://tests/test_case.gd"
## Cinema desk: two players in one hall, control from game and phone, leaving, the switch.

const CINEMA := "freizeit/xxl_kino@0,0"
const LINK := "https://youtu.be/aqz-KE-bpKQ?t=10"

var _now: int = 1000


func _core() -> ServerCore:
	CinemaDesk.now_ms = func() -> int: return _now
	var core := ServerCore.new()
	for id: String in ["anna", "ben"]:
		core.ensure(id).name = id
		core.record(id).connected = true
		core.record(id).has_position = true
	return core


func _act(core: ServerCore, id: String, wish: Dictionary) -> Array[Dictionary]:
	return core.handle(CinemaMessage.change(1, id, wish))


func _enter(core: ServerCore, id: String) -> Array[Dictionary]:
	return _act(core, id, {"aktion": "betreten", "gebaeude": CINEMA, "saal": "saal_1_max"})


func _hall(core: ServerCore, id: String) -> Dictionary:
	return core.handle(CinemaMessage.fetch(2, id))[0]["kino"]


func _ready_to_test() -> bool:
	return ClassDB.class_exists(CinemaDesk.NATIVE)


func after_each() -> void:
	CinemaDesk.now_ms = Time.get_ticks_msec


func test_both_see_the_same_film() -> void:
	if not _ready_to_test():
		return
	var core := _core()
	_enter(core, "anna")
	assert_eq(_enter(core, "ben").size(), 2, "both hear who came")
	var out := _act(core, "ben", {"aktion": "teilen", "link": LINK})
	assert_eq(out.size(), 2)
	for msg: Dictionary in out:
		assert_eq(GameMessage.problem(msg), "")
	_now += 5000
	for id: String in ["anna", "ben"]:
		assert_eq(int(_hall(core, id)["position_ms"]), 15000)
		assert_eq(_hall(core, id)["film"]["video"], "aqz-KE-bpKQ")


func test_only_inside_the_cinema() -> void:
	if not _ready_to_test():
		return
	var core := _core()
	var out := _act(core, "anna", {"aktion": "teilen", "link": LINK})
	assert_eq(out[0]["typ"], GameMessage.FEHLER)
	core.record("anna").position = Vector2(500, 0)
	assert_eq(_enter(core, "anna")[0]["typ"], GameMessage.FEHLER)
	assert_eq(_hall(core, "anna"), {})


func test_whoever_goes_is_dropped() -> void:
	if not _ready_to_test():
		return
	var core := _core()
	_enter(core, "anna")
	_enter(core, "ben")
	assert_eq(CinemaDesk.tick(core, 1.0), [] as Array[Dictionary])
	core.record("anna").connected = false
	assert_eq(CinemaDesk.tick(core, 1.0).size(), 2)
	assert_eq(_hall(core, "ben")["gastgeber"], "ben")
	core.record("ben").position = Vector2(500, 0)
	CinemaDesk.tick(core, 1.0)
	assert_eq(_hall(core, "ben"), {})


func test_next_film_comes_by_itself() -> void:
	if not _ready_to_test():
		return
	var core := _core()
	_enter(core, "anna")
	_act(core, "anna", {"aktion": "teilen", "link": "aaaaaaaaaaa"})
	_act(core, "anna", {"aktion": "teilen", "link": "bbbbbbbbbbb"})
	_act(core, "anna", {"aktion": "gemeldet", "video": "aaaaaaaaaaa", "dauer_ms": 3000})
	_now += 5000
	var out := CinemaDesk.tick(core, 1.0)
	assert_eq(out.size(), 1)
	assert_eq(out[0]["kino"]["film"]["video"], "bbbbbbbbbbb")


func test_admin_switches_the_cinemas_off() -> void:
	if not _ready_to_test():
		return
	var core := _core()
	_enter(core, "anna")
	CinemaDesk.apply_admin(core, {"kino": false})
	assert_eq(CinemaDesk.tick(core, 1.0)[0]["kino"], {})
	assert_eq(_enter(core, "anna")[0]["text"], CinemaDesk.UNAVAILABLE_TEXT)


func test_phone_controls_but_never_enters() -> void:
	if not _ready_to_test():
		return
	var core := _core()
	var hub := ServerHub.new(core)
	var sent: Array[Dictionary] = []
	var desk := CompanionDesk.new(hub, func(m: Dictionary) -> void: sent.append(m["nachricht"]))
	desk.take({"typ": "companion_an", "konto": "anna", "nick": "anna", "verbindung": 1})
	_enter(core, "anna")
	sent.clear()
	for wish: Dictionary in [
		{"aktion": "betreten", "gebaeude": CINEMA, "saal": "saal_2_normal"},
		{"aktion": "teilen", "link": LINK},
	]:
		var msg := CinemaMessage.change(3, "anna", wish)
		desk.take({"typ": "companion_anfrage", "konto": "anna", "verbindung": 1, "nachricht": msg})
	assert_eq(sent[0]["typ"], GameMessage.FEHLER)
	assert_eq(sent[1]["typ"], CinemaMessage.KINO_STAND)
	assert_eq(sent[1]["kino"]["film"]["video"], "aqz-KE-bpKQ")
	assert_eq(sent[1]["kino"]["saal"], "saal_1_max")
