extends "res://tools/dev/ubahn/metro_ride.gd"
## One of the two games of `metro_two.sh`: joins the server, goes down to the platform, waits
## for the other one, boards the same train and notes at full half seconds where the train is,
## where the own figure stands in it and where it sees the other one.
##   … --script tools/dev/start.gd -- res://tools/dev/ubahn/metro_guest.gd <port> <name> <spot>
## Result: `.tmp/ubahn_zwei/<name>.json`, pictures `<name>_<k>.png` at the same moments.

const DIR := "res://.tmp/ubahn_zwei/"
const EVERY := 8

var _name := ""
var _spot := 0
var _others: Node


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_name = args[2]
	_spot = int(args[3])
	if Maps.use().is_empty():
		quit(1)
		return
	await _join(int(args[1]))
	if await _boot():
		_others = _world.find_child("RemotePlayers", true, false)
		await _together()
	print("UBAHN ERGEBNIS %s %d/%d" % [_name, _ok, _total])
	quit(0 if _ok == _total and _total > 3 else 1)


func _join(port: int) -> void:
	var konto: GDScript = load("res://tools/dev/abnahme/e2e_konto_netz.gd")
	var account: Dictionary = await konto.call("account", root, "ws://127.0.0.1:%d" % port, _name)
	GameContext.net_mode = GameContext.Net.JOIN
	GameContext.net_name = _name
	GameContext.net_address = "127.0.0.1"
	GameContext.net_port = port
	GameContext.net_account = account
	GameContext.play_only = true
	change_scene_to_file("res://src/build/build_world.tscn")


func _together() -> void:
	var client: Node = _world.get_node("GameClient")
	var refused: Array[String] = []
	client.rejected.connect(func(_c: String, text: String) -> void: refused.append(text))
	for i: int in 1200:
		await physics_frame
		if client.state.welcomed and not client.holding:
			break
	if _modes.avatar == null:
		_modes.leave_car()
	await _seconds(2.0)
	var stairs: Object = _stairs(_metro.layout.halls[0])
	await _walk(stairs.xf * Vector3(0, 0, -7.5), 60.0)
	var foot: Vector3 = stairs.xf * Vector3(0, -5, 8.0)
	await _walk(foot, 20.0)
	var hall: Object = _metro.layout.halls[0]
	var side := signf((hall.xf.affine_inverse() * _at()).x)
	await _into_hall(hall, foot, side)
	await _walk(hall.xf * Vector3(side * (4.6 + _spot), 0.95, 1.0 + 2.0 * _spot), 30.0)
	_check("am Bahnsteig", _metro.walk.below(), _at())
	var until := Time.get_ticks_msec() + 180000
	while not _sees_other() and Time.get_ticks_msec() < until:
		await _seconds(0.2)
	_check("sieht den anderen am Bahnsteig", _sees_other())
	if await _board(hall, side):
		await _note(_metro.walk.train)
	_check("Server lehnt nichts ab", refused.is_empty(), refused)


func _sees_other() -> bool:
	return _others.count() == 1 and MetroPlace.is_metro(_other().place)


func _other() -> Node:
	return _others.get_child(0)


func _note(train: Object) -> void:
	var notes := []
	var shot := -1
	var from: int = train.stop
	var until := Time.get_ticks_msec() + 120000
	while Time.get_ticks_msec() < until:
		var now := Time.get_unix_time_from_system()
		var next := floorf(now * 2.0 + 1.0) / 2.0
		# Only the finished picture counts: trains move before the figures do.
		while Time.get_unix_time_from_system() < next:
			await RenderingServer.frame_post_draw
		var car: Transform3D = train.cars[1]
		var note := {"t": next, "train": train.index, "v": _speed(train)}
		note["zug"] = [car.origin.x, car.origin.y, car.origin.z]
		note["ich"] = _place(train, _at())
		if _sees_other():
			note["anderer"] = _place(train, _other().position)
		notes.append(note)
		if int(next) / EVERY != shot and _sees_other():
			shot = int(next) / EVERY
			if DisplayServer.get_name() != "headless":
				_look(_other().position + Vector3(0, 1.2, 0))
				await process_frame
				await process_frame
				root.get_texture().get_image().save_png("%s%s_%d.png" % [DIR, _name, shot])
		if train.stop >= 0 and train.stop != from:
			break
	var file := FileAccess.open("%s%s.json" % [DIR, _name], FileAccess.WRITE)
	file.store_string(JSON.stringify(notes))
	file.close()
	_check("mitgefahren", train.stop != from, notes.size())


func _speed(train: Object) -> float:
	return train.line.native.trains(_metro.now)[train.index * 9 + 2]


## [param at] in the whole train: beside its axis, height, along it.
func _place(train: Object, at: Vector3) -> Array:
	var best := []
	for n: int in train.cars.size():
		var l: Vector3 = (train.cars[n] as Transform3D).affine_inverse() * at
		if best.is_empty() or absf(l.z) < absf(best[2] + 15.0 * best[3]):
			best = [l.x, l.y, l.z - 15.0 * n, n]
	return best
