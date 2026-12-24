extends SceneTree
## Rides the subway in the real game with real input: down the stairs, the platform edge holds,
## into the train, along to the next station, out and up to the street again.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/ubahn/metro_ride.gd [bilder]
## Output "UBAHN ok|FEHLER <what>", last line "UBAHN ERGEBNIS n/m"; pictures with `bilder` in
## .tmp/shots/ubahn_*.png. Untyped (--script).

const Maps := preload("res://tools/dev/ubahn/metro_map.gd")
const SHOTS := "res://.tmp/shots/ubahn_%s.png"
const PATIENCE := 100.0

var _ok := 0
var _total := 0
var _pictures := false
var _world: Node
var _metro: Node3D
var _modes: Node


func _initialize() -> void:
	_pictures = OS.get_cmdline_user_args().has("bilder")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.tmp/shots"))
	Engine.set_meta(&"weather_forced", "klar")
	_run()


func _run() -> void:
	if _use_map().is_empty():
		quit(1)
		return
	GameContext.play_only = true
	change_scene_to_file("res://src/build/build_world.tscn")
	if await _boot():
		await _ride()
	print("UBAHN ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total and _total > 5 else 1)


## Saves the map of this run and makes it the active one; returns its folder.
func _use_map() -> String:
	return Maps.use()


func _boot() -> bool:
	for i: int in 3000:
		await process_frame
		var game: Node = current_scene.get_node_or_null("GameSession") if current_scene else null
		if game != null and game.is_playing() and not WorldLoadScreen.is_active():
			break
	# Without a screen the picture sync would hold the game at one frame per second.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 60
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	_world = current_scene
	_modes = _world.get_node("PlayerModeSwitch")
	_metro = _world.get_node_or_null("PixelViewport/SubViewport/Scene3D/UBahn")
	_check("U-Bahn ist in der Welt", _metro != null)
	return _metro != null


func _ride() -> void:
	var stairs: Object = _stairs(_metro.layout.halls[0])
	var top: Vector3 = stairs.xf * Vector3(0, 0, -7.5)
	_modes.put(Vector2(top.x, top.z), 0.0, PlayerModeSwitch.Mode.FUSS)
	await _seconds(1.5)
	await _shot("1_eingang", stairs.xf * Vector3(0, 0, 0))
	var foot: Vector3 = stairs.xf * Vector3(0, -5, 8.0)
	await _walk(stairs.xf * Vector3(0, 0, -5.2), 6.0)
	_check("oben noch auf der Straße", not _metro.walk.below(), _at())
	_look(foot)
	await _walk(stairs.xf * Vector3(0, -2, 0), 6.0)
	await _shot("2_treppe", foot)
	await _walk(foot, 12.0)
	_check("unten am Bahnsteig", absf(_at().y + 5.0) < 0.1, _at())
	var hall: Object = _metro.layout.halls[0]
	var side := signf((hall.xf.affine_inverse() * foot).x)
	await _into_hall(hall, foot, side)
	await _walk(hall.xf * Vector3(side * 5.5, 0.95, 4.0), 25.0)
	await _shot("3_bahnsteig", hall.xf * Vector3(side * 5.0, 1.0, -24.0))
	var board: Vector3 = hall.xf * Vector3(side * 7.0, 2.4, 8.0)
	await _view("3b_name", null, hall.xf * Vector3(side * 4.0, 2.2, 5.0), board)
	await _walk(hall.xf * Vector3(0.0, 0.95, 4.0), 2.5)
	var x: float = absf((hall.xf.affine_inverse() * _at()).x)
	_check("Kante hält", x > 3.6 and x < 4.2, x)
	await _walk(hall.xf * Vector3(side * 5.0, 0.95, 4.0), 4.0)
	if await _board(hall, side):
		await _travel()


func _board(hall: Object, side: float) -> bool:
	var train: Object = null
	var until := Time.get_ticks_msec() + PATIENCE * 1000.0
	while train == null and Time.get_ticks_msec() < until:
		await physics_frame
		for t: Object in _metro.trains:
			var here: bool = t.stop >= 0 and t.line.stops[t.stop] == hall.id
			var on_side := signf((hall.xf.affine_inverse() * t.cars[1].origin).x) == side
			if here and on_side and t.door >= 1.0 and _left(t) > 12.0:
				train = t
	_check("Zug steht mit offenen Türen", train != null)
	if train == null:
		return false
	var car: Transform3D = train.cars[1]
	var local := car.affine_inverse() * _at()
	var door: float = [-5.0, 0.0, 5.0].reduce(
		func(a: float, b: float) -> float: return a if absf(a - local.z) < absf(b - local.z) else b
	)
	await _shot("4_zug", car.origin)
	await _walk(car * Vector3(signf(local.x) * 2.6, 0.95, door), 5.0)
	await _walk(car * Vector3(0.0, 0.95, door), 4.0)
	_check("eingestiegen", _metro.walk.train == train, _metro.walk.local)
	return _metro.walk.train == train


func _travel() -> void:
	var train: Object = _metro.walk.train
	var from: int = train.stop
	var start: Vector3 = _metro.walk.local
	var fastest := 0.0
	var worst := 0.0
	var old := _at()
	var shot := false
	var until := Time.get_ticks_msec() + PATIENCE * 1000.0
	while Time.get_ticks_msec() < until:
		await physics_frame
		var way := _at().distance_to(old)
		old = _at()
		fastest = maxf(fastest, way * Engine.physics_ticks_per_second)
		worst = maxf(worst, _metro.walk.local.distance_to(start))
		if fastest > 13.0 and not shot:
			shot = true
			await _shot("5_fahrt", train.cars[1] * Vector3(0, 1.5, -6.0))
			await _view("6_fenster", train, Vector3(0.9, 1.9, 3.4), Vector3(-6.0, 1.7, 1.0))
			await _view("6b_vorn", train, Vector3(0.0, 2.0, -24.0), Vector3(0.0, 1.0, -60.0))
			old = _at()
		if train.stop >= 0 and train.stop != from and train.door >= 1.0:
			break
	_check("mitgefahren", fastest > 13.0, "%.1f m/s" % fastest)
	_check("Platz im Wagen gehalten", worst < 0.02, "%.3f m" % worst)
	_check("am nächsten Bahnhof", train.stop != from and train.stop >= 0, train.stop)
	await _leave(train)


func _leave(train: Object) -> void:
	var car: Transform3D = train.cars[_metro.walk.car]
	var z: float = _metro.walk.local.z
	# A pole stands in the middle of the doorway: past it on one side, as a player would.
	await _walk(car * Vector3(_metro.walk.local.x, 0.95, z + 0.4), 3.0)
	await _walk(car * Vector3(train.side * 0.8, 0.95, z + 0.4), 3.0)
	await _walk(car * Vector3(train.side * 3.2, 0.95, z), 5.0)
	_check("ausgestiegen", _metro.walk.where == MetroWalk.Where.STATION, _metro.walk.where)
	await _shot("7_ausgestiegen", car.origin)
	var hall: Object = _metro.layout.hall(train.line.stops[train.stop])
	var side := signf((hall.xf.affine_inverse() * _at()).x)
	await _stand_in_door(train, hall, car * Vector3(train.side * 1.35, 0.95, z))
	var stairs: Object = null
	for s: Object in _metro.layout.shafts:
		if s.station == hall.id and s.used:
			if signf((hall.xf.affine_inverse() * s.xf.origin).x) == side:
				stairs = s
	var foot: Vector3 = hall.xf.affine_inverse() * (stairs.xf * Vector3(0, -5, 8.0))
	await _walk(hall.xf * Vector3(side * 5.5, 0.95, foot.z), 30.0)
	await _walk(hall.xf * foot, 6.0)
	await _walk(stairs.xf * Vector3(0, 0, -5.5), 15.0)
	_check("wieder oben auf der Straße", not _metro.walk.below() and _at().y > -0.1, _at())
	await _shot("8_oben", stairs.xf * Vector3(0, 0, -20))
	await _load_saved()


## From the foot of the stairs straight through the opening onto the platform.
func _into_hall(hall: Object, foot: Vector3, side: float) -> void:
	var at: Vector3 = hall.xf.affine_inverse() * foot
	await _walk(hall.xf * Vector3(side * 5.5, 0.95, at.z), 6.0)


## The closing door pushes a figure in the doorway gently to the nearer side.
func _stand_in_door(train: Object, hall: Object, door: Vector3) -> void:
	await _walk(door, 5.0)
	var fastest := 0.0
	var before: float = absf((hall.xf.affine_inverse() * _at()).x)
	var until := Time.get_ticks_msec() + 180000  # at the end of the line the doors stay open long
	while train.door > 0.0 and Time.get_ticks_msec() < until:
		var old := _at()
		await physics_frame
		fastest = maxf(fastest, _at().distance_to(old))
	var after: float = absf((hall.xf.affine_inverse() * _at()).x)
	_check("stand in der Tür", before < 3.7, before)
	_check("Tür schiebt auf den Bahnsteig", after >= 3.7 and _metro.walk.below(), after)
	_check("ohne Sprung", fastest < 0.15, "%.2f m je Schritt" % fastest)


## A game saved in the train goes on at a platform.
func _load_saved() -> void:
	var game: Node = _world.get_node("InteriorGame")
	game.enter_saved(MetroPlace.in_train(1, 0, 1, Vector3(0.3, 0.95, 2.0)))
	await _seconds(1.0)
	var hall: Object = _metro.layout.nearest(Vector2(_at().x, _at().z))
	var at: Vector3 = hall.xf.affine_inverse() * _at()
	var fits := absf(at.y - 0.95) < 0.05 and absf(at.x) > 3.6 and absf(at.x) < 7.7
	_check("Spielstand aus dem Zug beginnt am Bahnsteig", fits, at)


func _left(t: Object) -> float:
	var v: PackedFloat64Array = t.line.native.trains(_metro.now)
	return v[t.index * 9 + 7]


## Used stairs of station [param hall] whose platform has trains.
func _stairs(hall: Object) -> Object:
	for s: Object in _metro.layout.shafts:
		var side := signf((hall.xf.affine_inverse() * s.xf.origin).x)
		if s.station == hall.id and s.used and "→" in _metro.layout.signs(hall.id, side)[0]:
			return s
	return null


func _at() -> Vector3:
	return _modes.avatar.position


## Presses "forward" towards [param goal] until there or for [param most] seconds.
func _walk(goal: Vector3, most: float) -> void:
	var until := Time.get_ticks_msec() + most * 1000.0
	Input.action_press("move_forward")
	while Time.get_ticks_msec() < until:
		var d := goal - _at()
		if Vector2(d.x, d.z).length() < 0.15:
			break
		_modes.avatar.camera.yaw = atan2(d.x, d.z)
		await physics_frame
	Input.action_release("move_forward")
	await physics_frame


func _look(goal: Vector3) -> void:
	var d := goal - _at() - Vector3(0, 1.4, 0)
	_modes.avatar.camera.yaw = atan2(d.x, d.z)
	_modes.avatar.camera.pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.9, 0.3)


func _shot(name: String, goal: Vector3) -> void:
	if not _pictures:
		return
	_look(goal)
	for i: int in 25:
		await process_frame
	root.get_texture().get_image().save_png(SHOTS % name)
	print("UBAHN Bild %s, %d Bilder/s" % [name, Engine.get_frames_per_second()])


## Picture of a free camera: places in the middle car of [param train] or in the world.
func _view(name: String, train: Object, from: Vector3, to: Vector3) -> void:
	if not _pictures:
		return
	var cam := Camera3D.new()
	_metro.add_child(cam)
	cam.fov = 75.0
	cam.make_current()
	for i: int in 12:
		await process_frame
		var xf: Transform3D = train.cars[1] if train != null else Transform3D.IDENTITY
		cam.environment = _modes.avatar.camera.environment
		cam.look_at_from_position(xf * from, xf * to)
	root.get_texture().get_image().save_png(SHOTS % name)
	cam.queue_free()
	_modes.avatar.camera.make_current()


func _seconds(s: float) -> void:
	await create_timer(s).timeout


func _check(what: String, good: bool, info: Variant = "") -> void:
	_total += 1
	_ok += int(good)
	print("UBAHN %s %s %s" % ["ok" if good else "FEHLER", what, info])
