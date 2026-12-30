extends "res://tools/dev/ubahn/metro_ride.gd"
## Uses the running train with real input: through all cars and back, on a seat, a window, the
## screens at every stop, then out.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/ubahn/metro_through.gd [bilder]
##   [art=modern]   Output like metro_ride.gd.


func _use_map() -> String:
	var kind := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("art="):
			kind = a.trim_prefix("art=")
	# Closer together the trains would meet on the points of this short line.
	return Maps.use(90.0, "alt" if kind.is_empty() else kind)


func _travel() -> void:
	var train: Object = _metro.walk.train
	var from: int = train.stop
	while train.stop == from:
		await physics_frame
	await _seconds(2.0)
	await _through(train, train.cars.size() - 1, "9a_durchgang")
	await _through(train, 0, "9b_zurueck")
	await _sit(train)
	var until := Time.get_ticks_msec() + PATIENCE * 1000.0
	while Time.get_ticks_msec() < until:
		await physics_frame
		if train.stop >= 0 and train.stop != from and train.door >= 1.0 and _left(train) > 14.0:
			break
	_check("am nächsten Bahnhof", train.stop != from and train.stop >= 0, train.stop)
	await _shot("9g_tuer", train.cars[_metro.walk.car] * Vector3(train.side * 3.0, 1.0, 0.0))
	await _out(train)


## Walks to car [param goal] and measures jumps and whether the floor holds.
func _through(train: Object, goal: int, shot: String) -> void:
	var worst := 0.0
	var height := 0.0
	var taken := {}
	var first: int = _metro.walk.car
	var pictured := false
	var until := Time.get_ticks_msec() + 60000
	Input.action_press("move_forward")
	while Time.get_ticks_msec() < until:
		var walk: Object = _metro.walk
		if walk.train != train:
			break
		taken[walk.car] = true
		var ahead: float = signf(goal - walk.car)
		if ahead == 0.0:
			break
		var l: Vector3 = walk.local
		var aim: Vector3 = train.cars[walk.car] * Vector3(0.0, 0.95, l.z - ahead * 2.0) - _at()
		_modes.avatar.camera.yaw = atan2(aim.x, aim.z)
		if not pictured and absf(l.z) > 6.0:
			pictured = true
			Input.action_release("move_forward")
			await _shot(shot, train.cars[walk.car] * Vector3(0.0, 1.6, -ahead * 12.0))
			Input.action_press("move_forward")
		var before: Vector3 = train.cars[walk.car].affine_inverse() * _at()
		var car: int = walk.car
		await physics_frame
		if walk.car == car:
			worst = maxf(worst, walk.local.distance_to(before))
		height = maxf(height, absf(walk.local.y - 0.95))
	Input.action_release("move_forward")
	var all: bool = _metro.walk.car == goal and taken.size() == absi(goal - first) + 1
	_check("durch den Zug bis Wagen %d" % goal, all, taken.keys())
	_check("kein Ruck", worst < 0.2, "%.3f m" % worst)
	_check("Boden hält", height < 0.06, "%.3f m" % height)


func _sit(train: Object) -> void:
	var use: Node = _world.get_node("UBahnNutzen")
	var walk: Object = _metro.walk
	var car: int = walk.car
	await _walk_in(train, Vector3(0.0, 0.95, 2.4), 12.0)
	await _press(train, Vector3(0.45, 0.95, 2.4))
	_check("Angebot Hinsetzen", _verb == "Hinsetzen", _verb)
	await _seconds(1.0)
	_check("sitzt", use.seated() and _modes.avatar.body.motion.is_sitting(), walk.seat)
	await _seconds(1.5)
	if _pictures:
		root.get_texture().get_image().save_png(SHOTS % "9c_sitzt")
	_verb = use.verb()
	_check("Angebot Fenster", _verb == "Fenster kippen", _verb)
	await _key()
	await _seconds(1.5)
	var mask := MetroCabin.mask(train.line.id, train.index, car)
	_check("Fenster gekippt", mask != 0, mask)
	var side := signf(walk.local.x)
	var z: float = walk.local.z
	await _view_in(
		train, car, "9d_fenster", Vector3(-side * 0.6, 2.4, z + 1.6), Vector3(side, 2.3, z)
	)
	await _view_in(
		train, car, "9e_sitz", Vector3(-side * 0.7, 2.3, z - 1.7), Vector3(side * 0.8, 1.7, z)
	)
	await _view_in(train, car, "9f_schirm", Vector3(0.0, 2.5, 3.4), Vector3(0.3, 2.85, -2.0))
	await _ceilings(train, car)
	Input.action_press("move_forward")
	await _seconds(0.4)
	Input.action_release("move_forward")
	await _seconds(0.5)
	_check("aufgestanden", not use.seated() and not _modes.avatar.body.motion.is_sitting())


func _out(train: Object) -> void:
	await _walk_in(train, Vector3(0.0, 0.95, 0.0), 6.0)
	var car: Transform3D = train.cars[_metro.walk.car]
	await _walk(car * Vector3(train.side * 3.2, 0.95, 0.0), 5.0)
	_check("ausgestiegen", _metro.walk.where == MetroWalk.Where.STATION, _metro.walk.where)


var _verb := ""


func _press(train: Object, towards: Vector3) -> void:
	await _walk_in(train, towards, 2.0)
	await physics_frame
	_verb = _world.get_node("UBahnNutzen").verb()
	await _key()


func _key() -> void:
	for down: bool in [true, false]:
		var e := InputEventAction.new()
		e.action = &"interact"
		e.pressed = down
		Input.parse_input_event(e)
		await physics_frame
		await physics_frame


## Free camera in car [param car] of the running train.
func _view_in(train: Object, car: int, name: String, from: Vector3, to: Vector3) -> void:
	if not _pictures:
		return
	var cam := Camera3D.new()
	_metro.add_child(cam)
	cam.fov = 75.0
	cam.make_current()
	for i: int in 30:
		await process_frame
		var xf: Transform3D = train.cars[car]
		cam.environment = _modes.avatar.camera.environment
		cam.look_at_from_position(xf * from, xf * to)
	root.get_texture().get_image().save_png(SHOTS % name)
	cam.queue_free()
	_modes.avatar.camera.make_current()


## Like [method _walk] to the place [param goal] in the moving car.
func _walk_in(train: Object, goal: Vector3, most: float) -> void:
	var until := Time.get_ticks_msec() + most * 1000.0
	Input.action_press("move_forward")
	while Time.get_ticks_msec() < until and _metro.walk.train == train:
		var d: Vector3 = train.cars[_metro.walk.car] * goal - _at()
		if Vector2(d.x, d.z).length() < 0.15:
			break
		_modes.avatar.camera.yaw = atan2(d.x, d.z)
		await physics_frame
	Input.action_release("move_forward")
	await physics_frame


func _shot(name: String, goal: Vector3) -> void:
	await super(name, goal)
	_look(goal)
	for i: int in 25:
		await process_frame
	var walk: Object = _metro.walk
	if walk.train == null:
		return
	var car: Transform3D = walk.train.cars[walk.car].affine_inverse()
	var cam: Vector3 = car * _modes.avatar.camera.global_position
	var inside := absf(cam.x) < 1.12 and cam.y > 1.0 and cam.y < 3.1
	_check("Kamera im Wagen " + name, inside, [walk.car, walk.local, cam])


## The pictures of the LED ceiling one after the other, the last one half way through a change.
func _ceilings(train: Object, car: int) -> void:
	if not _pictures or train.line.kind != "modern":
		return
	for k: int in 4:
		for node: MetroCar in train._nodes:
			node.set_mood(k, 0, 1.0 if k < 3 else 0.5)
		await _view_in(
			train, car, "9h_decke_%d" % k, Vector3(0.0, 2.3, 3.4), Vector3(0.0, 2.75, -2.0)
		)
	train._show_mood()
