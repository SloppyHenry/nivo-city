extends RefCounted
## Part of boote_test.gd: the second player, a guest on the same server over a [LocalLink],
## boards a boat and drives it; seen by the local player. Untyped (--script).

const BOOT := 4
const FUSS := 1
## Ben's speed, and the most his boat may be shown with (m/s): a gap of 0.3 s is made up for
## with up to SPEED * 1.4 * 1.25 + 3 ([PoseBuffer]), seen over at least OVER s.
const SPEED := 9.0
const TOP := 20.0
const OVER := 0.05
## He falls silent for this long (s) after these ways (m).
const SILENT := 0.3
const SILENT_AT: Array[float] = [9.0, 22.0]

var _guest: Object
var _guest_id := ""
var _silent := {}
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


## 28 m by the real clock, twice falling silent for a moment as on a bad line. The boat's speed
## is taken over the time it is shown for: after a hitch it rightly goes on by all of it.
func _drive(test: Object, boat: Node3D) -> Vector2:
	var at: Vector2 = boat.physics.position
	var yaw: float = boat.physics.yaw
	var way := Vector2(sin(yaw), cos(yaw))
	var to: Vector2 = test.call("_middle", boat)
	var watch := Watch.new(boat, boat.get_parent().others.figure(_guest_id).buffer)
	var gone := 0.0
	var sent := 1.0
	while gone < 28.0:
		await test.process_frame
		var dt := watch.look(gone > 4.0)
		dt = minf(dt, 1.0 / 30.0)  # a slow picture must not make him race
		var step := minf(1.0 + gone, SPEED) * dt
		var course := way + (to - at).project(way.orthogonal()) * 0.07
		at += course.normalized() * step  # never faster than SPEED, however far the middle is
		var before := gone
		gone += step
		sent += dt
		if sent >= 0.1:
			_send(at, yaw, BOOT)
			sent = 0.0
			for mark: float in SILENT_AT:
				if gone >= mark and not _silent.has(mark):
					_silent[mark] = true
					sent = 0.1 - SILENT
		if gone >= 18.0 and before < 18.0:
			await test.call("_side", boat, "zweiter_spieler", Vector3(7, 3.0, 6), false)
	watch.report(test)
	return at


func _send(at: Vector2, yaw: float, mode: int) -> void:
	_guest.call("send_request", _msg.call("movement", 2, _guest_id, at, yaw, mode))
	_guest.call("poll")


## Looks at the boat once per frame.
class Watch:
	extends RefCounted
	var _boat: Node3D
	## [PoseBuffer] of the driver; its shown_at is the time the boat is shown for.
	var _buffer: Object
	var _clock := Time.get_ticks_usec()
	## (time shown, x, z) of the last frames.
	var _seen: Array[Vector3] = []
	var _from := 0.0
	var _delay: float = load("res://src/game/client/remote_players.gd").get("DELAY")
	var _looked := 0
	var _fastest := 0.0
	## How far the time shown went back, and how far it lies from the clock beyond one frame.
	var _back := 0.0
	var _astray := 0.0

	func _init(boat: Node3D, buffer: Object) -> void:
		_boat = boat
		_buffer = buffer
		_from = float(buffer.shown_at)

	## Returns the seconds since the last look; [param count]: the boat is under way.
	func look(count: bool) -> float:
		var now := Time.get_ticks_usec()
		var dt := (now - _clock) / 1.0e6
		_clock = now
		var shown := float(_buffer.shown_at)
		if count:
			_looked += 1
			var late := now / 1.0e6 - _delay - shown
			_astray = maxf(_astray, maxf(-late, late - dt - 0.005))
			_back = maxf(_back, 0.0 if _seen.is_empty() else _seen[-1].x + _from - shown - 0.0001)
		_seen.append(Vector3(shown - _from, _boat.position.x, _boat.position.z))
		while _seen.size() > 2 and _seen[-1].x - _seen[1].x >= OVER:
			_seen.pop_front()
		var span := _seen[-1].x - _seen[0].x
		if count and span >= OVER:
			var a := Vector2(_seen[0].y, _seen[0].z)
			_fastest = maxf(_fastest, a.distance_to(Vector2(_seen[-1].y, _seen[-1].z)) / span)
		return dt

	func report(test: Object) -> void:
		var info := "%.1f m/s in %d Bildern" % [_fastest, _looked]
		test.call("check", "ohne Sprünge", _fastest < TOP, info)
		info = "zurück %.4f s, neben der Uhr %.4f s" % [_back, _astray]
		test.call("check", "gezeigte Zeit läuft mit der Uhr", _back <= 0.0 and _astray <= 0.0, info)
