extends "res://tests/test_case.gd"
## GameHost and GameClient over a LocalLink: greeting, frames, snapshot.

var _frame: int = 0
var _host: GameHost
var _client: GameClient
var _changes: int = 0


func before_each() -> void:
	_frame = 1
	_changes = 0
	var ends := LocalLink.pair(func() -> int: return _frame)
	_host = GameHost.new()
	_host.setup(ends[1])
	_client = GameClient.new()
	_client.setup(ends[0])
	_client.state_changed.connect(func(_s: ClientState) -> void: _changes += 1)
	_client._ready()


func after_each() -> void:
	_host.free()
	_client.free()


## One frame: server first, then client, as in the scene tree.
func _step(delta: float = 0.0) -> void:
	_frame += 1
	_host._process(delta)
	_client._process(delta)


func test_welcome_arrives_after_two_frames() -> void:
	assert_false(_client.state.welcomed)
	_step()
	assert_false(_client.state.welcomed, "Anfrage beim Server, Antwort noch unterwegs")
	_step()
	assert_true(_client.state.welcomed)
	assert_eq(_client.state.cash, 200)
	assert_eq(_client.state.name, "Gast")
	assert_eq(_changes, 1)


func test_clock_reaches_client_and_can_be_stopped() -> void:
	_step()
	_step()
	for i: int in 5:
		_step(0.6)
	assert_true(_client.state.clock_seconds >= 2.0, str(_client.state.clock_seconds))
	_host.set_clock_running(false)
	var before: float = float(_host.snapshot()["uhr"]["sekunden"])
	_step(10.0)
	assert_almost_eq(float(_host.snapshot()["uhr"]["sekunden"]), before)


func test_restore_reaches_client() -> void:
	_step()
	_step()
	_host.restore({"geld": {"bar": 42, "konto": 7}, "uhr": {"sekunden": 600.0}})
	assert_eq(_client.state.cash, 200, "nicht sofort")
	_step()
	assert_eq(_client.state.cash, 42)
	assert_eq(_client.state.bank, 7)
	assert_almost_eq(_client.state.clock_seconds, 600.0)


func test_state_ignores_other_players() -> void:
	var state := ClientState.new()
	state.player_id = "lokal"
	assert_false(state.apply(GameMessage.state("fremd", {"geld": {"bar": 1}})))
	assert_eq(state.cash, 0)
