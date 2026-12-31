extends "res://tools/dev/ubahn/metro_ride.gd"
## One of the two games of `metro_two.sh`: joins the server, goes down to the platform, waits
## for the other one, boards the same train and notes at full half seconds where the train is,
## where the own figure stands in it and where it sees the other one.
##   … --script tools/dev/start.gd -- res://tools/dev/ubahn/metro_guest.gd <port> <name> <spot>
## Result: `.tmp/ubahn_zwei/<name>.json`, pictures `<name>_<k>.png` at the same moments.

const DIR := "res://.tmp/ubahn_zwei/"
const EVERY := 8
## With the variable HITCH (ms) the first game stands still once for so long, at this speed
## of the train (m/s): in a standing one nobody sees a wrong clock.
const HITCH_AT := 10.0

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
		await _share(_metro.walk.train)
	_check("Server lehnt nichts ab", refused.is_empty(), refused)


func _sees_other() -> bool:
	return _others.count() == 1 and MetroPlace.is_metro(_other().place)


func _other() -> Node:
	return _others.get_child(0)


func _note(train: Object) -> void:
	var notes := []
	var shot := -1
	var hitch := int(OS.get_environment("HITCH"))
	var from: int = train.stop
	var until := Time.get_ticks_msec() + 120000
	while Time.get_ticks_msec() < until:
		var now := Time.get_unix_time_from_system()
		var next := floorf(now * 2.0 + 1.0) / 2.0
		# Only the finished picture counts: trains move before the figures do.
		while Time.get_unix_time_from_system() < next:
			if DisplayServer.get_name() == "headless":
				await process_frame
			else:
				await RenderingServer.frame_post_draw
		# Without a window there is no finished picture: `process_frame` comes before the nodes
		# have run, a timer after them. Read in between, the figures are one step behind the train.
		if DisplayServer.get_name() == "headless":
			await create_timer(0.0).timeout
		var car: Transform3D = train.cars[1]
		var note := {"t": next, "train": train.index, "v": _speed(train)}
		note["zug"] = [car.origin.x, car.origin.y, car.origin.z]
		note["ich"] = _place(train, _at())
		if _sees_other():
			note["anderer"] = _place(train, _other().position)
		notes.append(note)
		if _spot == 0 and hitch > 0 and note["v"] > HITCH_AT:
			OS.delay_msec(hitch)
			hitch = 0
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


## The first one sits down and tilts a window, the second one walks into another car; both have
## to see the same.
func _share(train: Object) -> void:
	var use: Node = _world.get_node("UBahnNutzen")
	var walk: Object = _metro.walk
	while train.stop >= 0:
		await physics_frame
	var worst := 0.0
	if _spot == 0:
		for goal: Vector3 in [Vector3(0.0, 0.95, 2.4), Vector3(0.45, 0.95, 2.4)]:
			await _walk_in(train, goal, 6.0)
		use.press()
		await _seconds(1.5)
		use.press()
		_check("sitzt", use.seated(), walk.seat)
	else:
		_goal = 0 if walk.car > 0 else 1
		var before := _place(train, _at())
		await _walk_in(train, Vector3(0.0, 0.95, 0.0), 14.0)
		_check("im anderen Wagen", walk.car == _goal, [before, _place(train, _at())])
	var last: Array = []
	for i: int in 120:
		await process_frame
		if _sees_other():
			var at := _place(train, _other().position)
			worst = maxf(worst, 0.0 if last.is_empty() else absf(at[2] - last[2]))
			last = at
	_check("der andere springt nicht", worst < 0.4, worst)
	await _seconds(3.0)
	var open := {}
	for n: int in train.cars.size():
		open[n] = MetroCabin.mask(train.line.id, train.index, n)
	_check("Fenster offen", open.values().any(func(m: int) -> bool: return m != 0), open)
	var sitting: bool = _other().body.motion.is_sitting()
	_check("Haltung des anderen", sitting == (_spot == 1), _place(train, _other().position))
	if _spot == 0:
		await _seconds(10.0)  # the other one still looks


var _goal := -1


func _walk_in(train: Object, goal: Vector3, most: float) -> void:
	var walk: Object = _metro.walk
	var until := Time.get_ticks_msec() + most * 1000.0
	Input.action_press("move_forward")
	while Time.get_ticks_msec() < until and walk.train == train:
		var aim := goal
		if _goal >= 0 and walk.car != _goal:
			aim.z = walk.local.z - 2.0 * signf(_goal - walk.car)
			aim.x = 0.0
		var d: Vector3 = train.cars[walk.car] * aim - _at()
		if Vector2(d.x, d.z).length() < 0.15:
			break
		_modes.avatar.camera.yaw = atan2(d.x, d.z)
		await physics_frame
	Input.action_release("move_forward")
	await physics_frame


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
