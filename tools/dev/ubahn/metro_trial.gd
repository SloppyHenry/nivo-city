extends "res://tools/dev/ubahn/metro_ride.gd"
## A subway to try out by hand: starts on the platform of the middle station, and the trains
## take turns: city railway, modern, night line. Start it with metro_trial.sh.
##   [test]   Waits until all three kinds have stopped, prints like metro_ride.gd and quits.

## Three trains on the line, so every platform sees all kinds in turn.
const HEADWAY := 100.0
const HALL := 1
const ORDER: Array[String] = ["stadtbahn", "modern", "nachtlinie"]


func _use_map() -> String:
	return Maps.use(HEADWAY)


func _run() -> void:
	if _use_map().is_empty():
		quit(1)
		return
	GameContext.play_only = true
	change_scene_to_file("res://src/build/build_world.tscn")
	if not await _boot():
		quit(1)
		return
	_mix()
	await _to_platform()
	if OS.get_cmdline_user_args().has("test"):
		await _watch()
		print("UBAHN ERGEBNIS %d/%d" % [_ok, _total])
		quit(0 if _ok == _total else 1)
		return
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), false)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	Engine.max_fps = 0


## In the game a line has one kind of train; here every train gets its own.
func _mix() -> void:
	for i: int in _metro.trains.size():
		var old: MetroTrain = _metro.trains[i]
		var line := MetroLayout.Line.new()
		for p: Dictionary in line.get_property_list():
			if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
				line.set(p["name"], old.line.get(p["name"]))
		line.kind = ORDER[i % ORDER.size()]
		var train := MetroTrain.create(line, i)
		_metro.trains[i] = train
		_metro.add_child(train)
		old.queue_free()
	_metro.walk.trains = _metro.trains


func _to_platform() -> void:
	var hall: Object = _metro.layout.halls[HALL]
	var at: Vector3 = hall.xf * MetroRules.platform_spot()
	_modes.put(Vector2(at.x, at.z), 0.0, PlayerModeSwitch.Mode.FUSS)
	await _seconds(1.0)
	_world.get_node("InteriorGame").enter_saved(MetroPlace.in_station(hall.xf.origin, at))
	await _seconds(0.5)
	_look(hall.xf * Vector3(0.0, 1.5, -20.0))
	_check("am Bahnsteig", _metro.walk.where == MetroWalk.Where.STATION, _at())
	_check("drei Züge", _metro.trains.size() == ORDER.size(), _metro.trains.size())


func _watch() -> void:
	var hall: Object = _metro.layout.halls[HALL]
	var begun := Time.get_ticks_msec()
	var seen := {}
	while seen.size() < ORDER.size() and Time.get_ticks_msec() - begun < 400000:
		await physics_frame
		for t: MetroTrain in _metro.trains:
			var here: bool = t.stop >= 0 and t.line.stops[t.stop] == hall.id and t.door >= 1.0
			var x: float = (hall.xf.affine_inverse() * t.cars[1].origin).x
			if here and x > 0.0 and not seen.has(t.line.kind):
				seen[t.line.kind] = true
				var after := (Time.get_ticks_msec() - begun) / 1000
				print("UBAHN %s nach %d s" % [t.line.kind, after])
				await _shot("probe_" + t.line.kind, t.cars[1].origin + Vector3.UP * 1.5)
	_check("alle drei halten hier", seen.size() == ORDER.size(), seen.keys())
