extends RefCounted
## Part of boote_test.gd: the second player, a guest on the same server over a [LocalLink],
## boards a boat and drives it; seen by the local player. Untyped (--script).

const BOOT := 4
const FUSS := 1
## Ben's speed, and the most a boat may move in the picture (m/s).
const SPEED := 9.0
const TOP := 18.0

var _guest: Object
var _guest_id := ""
var _msg: GDScript = load("res://src/game/net/game_message.gd")


func run(test: Object, boat: Node3D) -> void:
	var bank: Vector3 = boat.physics.exit_spot(Vector2(0.35, 0.3))
	await _join(test, boat, Vector2(bank.x, bank.y))
	test.call("check", "Ben am Steuer", str(boat.driver) == _guest_id, str(boat.driver))
	test.call("_stand", Vector2(bank.x, bank.y))
	var at := await _drive(test, boat)
	var near: bool = boat.physics.position.distance_to(at) < 6.0
	test.call("check", "Bens Boot fährt mit", near, "%s" % at)
	await test.call("_side", boat, "zweiter_spieler_nah", Vector3(-3.0, 1.9, 2.0), false)
	_send(at, boat.physics.yaw, FUSS)
	await test.call("_frames", 40)
	test.call("check", "Ben ist ausgestiegen", str(boat.driver).is_empty(), "")


func _join(test: Object, boat: Node3D, bank: Vector2) -> void:
	var ends: Array = load("res://src/game/net/local_link.gd").call("pair")
	_guest = ends[0]
	var host: Object = test.root.find_child("GameHost", true, false)
	host.call("server_hub").call("add_guest", ends[1])
	_guest_id = load("res://src/game/net/player_name.gd").call("id_of", "Ben")
	_guest.call("send_request", _msg.call("hello", 1, _guest_id, "Ben", ""))
	await test.call("_frames", 20)
	_send(bank, 0.0, FUSS)
	await test.call("_frames", 20)
	var board: GDScript = load("res://src/game/net/boat_message.gd")
	_guest.call("send_request", board.call("board", 3, _guest_id, boat.nr))
	await test.call("_frames", 20)


## 28 m by the real clock. The boat's way is held against the time it is shown for, not against
## the frame: after a hitch it rightly goes on by the whole time that passed.
func _drive(test: Object, boat: Node3D) -> Vector2:
	var at: Vector2 = boat.physics.position
	var yaw: float = boat.physics.yaw
	var way := Vector2(sin(yaw), cos(yaw))
	var to: Vector2 = test.call("_middle", boat)
	var worst := Vector3.ZERO  # beyond the way possible in that time, the way, the time
	var looked := 0
	var buffer: Object = boat.get_parent().others.figure(_guest_id).buffer
	var shown: float = buffer.shown_at
	var before := boat.position
	var gone := 0.0
	var sent := 1.0
	var clock := Time.get_ticks_usec()
	while gone < 28.0:
		await test.process_frame
		var dt := (Time.get_ticks_usec() - clock) / 1.0e6
		clock = Time.get_ticks_usec()
		var moved := boat.position.distance_to(before)
		before = boat.position
		var span: float = buffer.shown_at - shown
		shown = buffer.shown_at
		if gone > 4.0:
			looked += 1
			if moved - TOP * span > worst.x:
				worst = Vector3(moved - TOP * span, moved, span)
		dt = minf(dt, 1.0 / 30.0)  # a slow picture must not make him race
		var step := minf(1.0 + gone, SPEED) * dt
		at += way * step + (to - at).project(way.orthogonal()) * step * 0.07
		gone += step
		sent += dt
		if sent >= 0.1:
			_send(at, yaw, BOOT)
			sent = 0.0
		if gone >= 18.0 and gone - step < 18.0:
			await test.call("_side", boat, "zweiter_spieler", Vector3(7, 3.0, 6), false)
			clock = Time.get_ticks_usec()
	var info := "%d Bilder; Weg zu viel, Weg (m), Zeit (s): %s" % [looked, worst]
	test.call("check", "ohne Sprünge", worst.x < 0.3, info)
	return at


func _send(at: Vector2, yaw: float, mode: int) -> void:
	_guest.call("send_request", _msg.call("movement", 2, _guest_id, at, yaw, mode))
	_guest.call("poll")
