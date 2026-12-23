extends "res://tests/test_case.gd"
## Boats over the real server (ServerCore + ServerHub, LocalLinks) with two players: one driver
## per boat, water and speed are checked, leaving and losing the connection free the boat.

const BOOT := PlayerModeSwitch.Mode.BOOT
const FUSS := PlayerModeSwitch.Mode.FUSS

var _frame: int = 1
var _core: ServerCore
var _hub: ServerHub
var _links: Dictionary = {}
## Server side of each link.
var _ends: Dictionary[String, LocalLink] = {}
var _got: Dictionary = {}


func before_each() -> void:
	WaterQuery.use_city(
		{"rivers": [{"width": 40, "points": [[-500, 0, 0], [500, 0, 0]]}], "lakes": []}, 8.0
	)
	_frame = 1
	_core = ServerCore.new()
	_core.map_info = {"name": "Neontal", "pruefsumme": "abc"}
	_core.boats.moor(PackedVector3Array([Vector3(0, 10, PI / 2), Vector3(30, 10, PI / 2)]))
	_hub = ServerHub.new(_core)
	_links = {}
	_ends = {}
	_got = {}


func after_each() -> void:
	WaterQuery.reset()


func _step(delta: float = 0.0) -> void:
	_frame += 1
	_hub.tick(delta)
	for link: LocalLink in _links.values():
		link.poll()


func _join(name: String) -> String:
	var id := PlayerName.id_of(name)
	var ends := LocalLink.pair(func() -> int: return _frame)
	_links[id] = ends[0]
	_ends[id] = ends[1]
	_got[id] = []
	ends[0].message_received.connect(func(m: Dictionary) -> void: _got[id].append(m))
	_hub.add_guest(ends[1])
	_ask(id, GameMessage.hello(1, id, name, ""))
	return id


func _ask(id: String, msg: Dictionary) -> void:
	(_links[id] as LocalLink).send_request(msg)
	_step()
	_step(0.2)
	_step()


func _move(id: String, pos: Vector2, mode: int, yaw := PI / 2) -> void:
	_ask(id, GameMessage.movement(2, id, pos, yaw, mode))


## Last message of [param type] that [param id] got; {} = none.
func _last(id: String, type: String) -> Dictionary:
	var all: Array = (_got[id] as Array).filter(
		func(m: Dictionary) -> bool: return m["typ"] == type
	)
	return {} if all.is_empty() else all[-1]


## Boat [param nr] as [param id] knows it.
func _boat(id: String, nr: int) -> Dictionary:
	return BoatMessage.clean((_last(id, BoatMessage.LIST)["liste"] as Array)[nr])


func _aboard(name: String, nr: int) -> String:
	var id := _join(name)
	_move(id, Vector2(30.0 * nr, 13.0), FUSS)
	_ask(id, BoatMessage.board(3, id, nr))
	return id


func test_one_driver_per_boat() -> void:
	var a := _aboard("Anna", 0)
	assert_eq(str(_boat(a, 0)["driver"]), a, "Anna fährt")
	var b := _aboard("Ben", 0)
	assert_eq(str(_last(b, "fehler").get("code", "")), BoatDesk.ERR_BOAT, str(_last(b, "fehler")))
	_ask(b, BoatMessage.fetch(4, b))
	assert_eq(str(_boat(b, 0)["driver"]), a, "das Boot bleibt bei Anna")
	assert_eq(str(_boat(b, 1)["driver"]), "", "das andere ist frei")


func test_too_far_and_without_helm_refused() -> void:
	var a := _join("Anna")
	_move(a, Vector2(0, 60), FUSS)
	_ask(a, BoatMessage.board(3, a, 0))
	assert_eq(_core.boats.driven_by(a), -1, "zu weit weg")
	_move(a, Vector2(0, 58), BOOT)
	assert_true(_core.boats.pose(0).is_equal_approx(Vector3(0, 10, PI / 2)), "Boot liegt still")


func test_drive_is_seen_and_checked() -> void:
	var a := _aboard("Anna", 0)
	var b := _join("Ben")
	_move(b, Vector2(0, 25), FUSS)
	_ask(b, BoatMessage.fetch(4, b))
	_move(a, Vector2(1, 8), BOOT)
	_move(a, Vector2(4, 6), BOOT)
	assert_almost_eq(_core.boats.pose(0).x, 4.0, 0.01, "Boot fährt mit")
	var seen: Dictionary = (_last(b, "mitspieler")["liste"] as Array)[0]
	assert_eq(int(seen["modus"]), BOOT)
	assert_almost_eq(float(seen["x"]), 4.0, 0.01)
	_move(a, Vector2(8, 40), BOOT)
	assert_almost_eq(_core.boats.pose(0).x, 4.0, 0.01, "nicht an Land")
	_move(a, Vector2(200, 0), BOOT)
	assert_almost_eq(_core.boats.pose(0).x, 4.0, 0.01, "nicht so schnell")
	_move(a, Vector2(30, 10), BOOT)
	assert_almost_eq(_core.boats.pose(0).x, 4.0, 0.01, "nicht in das andere Boot")


func test_getting_out_frees_the_boat_where_it_is() -> void:
	var a := _aboard("Anna", 0)
	_move(a, Vector2(1, 8), BOOT)
	_move(a, Vector2(4, 6), BOOT)
	_move(a, Vector2(4, 3), FUSS)
	assert_eq(_core.boats.driven_by(a), -1)
	assert_eq(str(_boat(a, 0)["driver"]), "")
	assert_almost_eq((_boat(a, 0)["pose"] as Vector3).x, 4.0, 0.01, "bleibt liegen")
	var b := _join("Ben")
	_move(b, Vector2(4, 4), FUSS)
	_ask(b, BoatMessage.board(3, b, 0))
	assert_eq(str(_boat(b, 0)["driver"]), b, "Ben übernimmt")


func test_lost_connection_frees_the_boat() -> void:
	var a := _aboard("Anna", 0)
	_move(a, Vector2(1, 8), BOOT)
	_ends[a].closed.emit("weg")
	_step()
	_step(0.1)
	assert_eq(_core.boats.driven_by(a), -1)
	assert_almost_eq(_core.boats.pose(0).x, 1.0, 0.01, "Boot treibt nicht davon")


func test_joining_beside_a_moving_boat() -> void:
	var a := _aboard("Anna", 0)
	_move(a, Vector2(1, 8), BOOT)
	var b := _join("Ben")
	_move(b, Vector2(1, 12), FUSS)
	_ask(b, BoatMessage.fetch(4, b))
	assert_eq(str(_boat(b, 0)["driver"]), a, "sieht den Fahrer")
	assert_almost_eq((_boat(b, 0)["pose"] as Vector3).x, 1.0, 0.01)
	_move(a, Vector2(3, 8), BOOT)
	assert_almost_eq(_core.boats.pose(0).x, 3.0, 0.01, "Anna fährt weiter")


func test_abandoned_boat_returns() -> void:
	var a := _aboard("Anna", 0)
	_move(a, Vector2(1, 8), BOOT)
	_move(a, Vector2(4, 6), BOOT)
	_move(a, Vector2(4, 3), FUSS)
	for i: int in 170:
		_core.boats.tick(1.0, [])
	assert_almost_eq(_core.boats.pose(0).x, 4.0, 0.01, "noch nicht")
	for i: int in 20:
		_core.boats.tick(1.0, [])
	assert_almost_eq(_core.boats.pose(0).x, 0.0, 0.01, "wieder am Liegeplatz")


func test_server_without_boats() -> void:
	_core.boats.moor(PackedVector3Array())
	var a := _join("Anna")
	_ask(a, BoatMessage.board(3, a, 0))
	assert_eq(str(_last(a, "fehler").get("code", "")), BoatDesk.ERR_BOAT)
	assert_eq(_core.boats.count(), 0)
