extends "res://tests/test_case.gd"
## The way of a film from the phone to the screen: game client, server and hall together.

const LINK := "https://youtu.be/aqz-KE-bpKQ"

var _frame: Array[int] = [0]
var _core: ServerCore
var _hub: ServerHub
var _client: GameClient
var _visit: CinemaVisit


func before_each() -> void:
	_core = ServerCore.new()
	_hub = ServerHub.new(_core)
	var ends := LocalLink.pair(func() -> int: return _frame[0])
	_hub.add_local(ends[1])
	_client = GameClient.new()
	_client.setup(ends[0], GameMessage.LOCAL_PLAYER, "Mira")
	_client.join()
	_step()
	_core.record(GameMessage.LOCAL_PLAYER).has_position = true
	_visit = CinemaVisit.new()
	_visit.setup(_client, null, null)


func after_each() -> void:
	_visit._note.free()
	_visit.film.free()
	_visit.free()
	_client.free()


func _step() -> void:
	for i: int in 2:
		_frame[0] += 1
		_hub.tick(0.01)
		_frame[0] += 1
		_client._process(0.01)


func _hall() -> CinemaPlaces.Hall:
	var p := GlbPlacement.new()
	p.group = "freizeit"
	p.model = "xxl_kino"
	_visit.places.scan([p])
	return _visit.places.halls[0]


func test_sitting_down_sharing_and_leaving() -> void:
	if not ClassDB.class_exists(CinemaDesk.NATIVE):
		return
	var me := GameMessage.LOCAL_PLAYER
	_visit.go_to(_hall())
	_step()
	assert_eq(_client.state.cinema["saal"], "saal_1_max")
	_hub.deliver(
		_core.handle(CinemaMessage.change(1, me, {"aktion": "teilen", "link": LINK, "titel": "A"}))
	)
	_step()
	assert_eq(_client.state.cinema["film"]["video"], "aqz-KE-bpKQ")
	assert_true(bool(_client.state.cinema["laeuft"]))
	# Without the browser program the still picture stays, and the player reads why.
	if CinemaBrowser.path().is_empty():
		assert_false(_visit.film.is_running())
		assert_false(_visit.film.canvas.visible)
	_visit.go_to(null)
	_step()
	assert_false(_client.state.cinema.has("saal"))
