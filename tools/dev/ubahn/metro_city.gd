extends "res://tools/dev/ubahn/metro_ride.gd"
## A subway in the city itself, before it is part of the map: every stairs of every station on
## foot, then the whole line from the first to the last station.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/ubahn/metro_city.gd \
##       karte=res://.tmp/u1.json [bilder] [fahrt]
## `karte=` is a file with the value of the map key `ubahn`; `fahrt` skips the stairs.
## Output and pictures as in `metro_ride.gd`.

const DIR := "ubahn_stadtprobe"
## The city needs a moment around a new place (s).
const SETTLE := 3.0
## So long outside (s) and the flat is left for good.
const OUTSIDE := 8.0


func _use_map() -> String:
	var metro: Variant = JSON.parse_string(FileAccess.get_file_as_string(_file()))
	var map := MapStore.load_map(MapSource.NEONTAL_DIR)
	if map == null or not metro is Dictionary:
		push_error("karte= fehlt oder ist nicht lesbar: %s" % _file())
		return ""
	map.metro = metro
	var dir := MapStore.user_dir(DIR)
	if not MapStore.save_map(map, dir):
		push_error("; ".join(MapStore.last_errors))
		return ""
	MapSource.active_dir = dir
	MapSource.reset()
	return dir


func _file() -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("karte="):
			return a.trim_prefix("karte=")
	return ""


func _ride() -> void:
	await _leave_home()
	if not OS.get_cmdline_user_args().has("fahrt"):
		for hall: Object in _metro.layout.halls:
			await _station(hall)
	await _whole_line()


## A new game in this city begins in the player's flat; the game takes the figure there some
## time after the world is ready. Goes on once it has stayed outside for [constant OUTSIDE].
func _leave_home() -> void:
	var home: Object = current_scene.get_node("InteriorGame").get("home")
	var calm := 0.0
	for i: int in 60:
		if home.is_inside():
			home.leave(_modes.avatar, home.entrance_door(_modes.avatar.global_position))
			calm = 0.0
			await _seconds(SETTLE)
		if calm >= OUTSIDE:
			break
		await _seconds(1.0)
		calm += 1.0
	_check("vor dem Haus", not home.is_inside(), _at())


func _station(hall: Object) -> void:
	var name: String = hall.name.to_lower()
	var n := 0
	for s: Object in _metro.layout.shafts:
		if s.station != hall.id or not s.used:
			continue
		var top: Vector3 = s.xf * Vector3(0, 0, -7.5)
		_stand_at(top)
		await _seconds(SETTLE)
		var tag := "%s_%d" % [name, n]
		await _shot(tag + "_oben", s.xf * Vector3(0, 0, 0))
		if n == 0:
			var from: Vector3 = hall.xf * Vector3(30.0, 28.0, -52.0)
			await _view(name + "_luft", null, from, hall.xf * Vector3(0, 6, 0))
		await _down(s, tag)
		if n == 0 and _metro.walk.below():
			await _platform(hall, s, name)
		n += 1


## Up on the street at [param top], also straight from a station.
func _stand_at(top: Vector3) -> void:
	_metro.walk.reset()
	_modes.avatar.position.y = top.y
	_modes.put(Vector2(top.x, top.z), 0.0, PlayerModeSwitch.Mode.FUSS)


func _down(s: Object, tag: String) -> void:
	await _walk(s.xf * Vector3(0, 0, -5.2), 6.0)
	var foot: Vector3 = s.xf * Vector3(0, -5, 8.0)
	await _walk(foot, 14.0)
	var near := Vector2(_at().x - foot.x, _at().z - foot.z).length() < 0.4
	_check("Treppe %s" % tag, near and absf(_at().y + 5.0) < 0.1, _at())


func _platform(hall: Object, s: Object, name: String) -> void:
	var foot: Vector3 = s.xf * Vector3(0, -5, 8.0)
	var side := signf((hall.xf.affine_inverse() * foot).x)
	await _into_hall(hall, foot, side)
	await _shot(name + "_bahnsteig", hall.xf * Vector3(side * 5.0, 1.0, 0.0))


## Gets on at the first station and stays in until the last one.
func _whole_line() -> void:
	var line: Object = _metro.layout.lines[0]
	var hall: Object = _metro.layout.hall(line.stops[0])
	var stairs: Object = _stairs(hall)
	var top: Vector3 = stairs.xf * Vector3(0, 0, -7.5)
	_stand_at(top)
	await _seconds(SETTLE)
	await _down(stairs, "zur Fahrt")
	var foot: Vector3 = stairs.xf * Vector3(0, -5, 8.0)
	var side := signf((hall.xf.affine_inverse() * foot).x)
	await _into_hall(hall, foot, side)
	await _walk(hall.xf * Vector3(side * 5.0, 0.95, 4.0), 25.0)
	if not await _board(hall, side):
		return
	var train: Object = _metro.walk.train
	var last: int = line.stops[line.stops.size() - 1]
	var start := Time.get_ticks_msec()
	for i: int in line.stops.size() - 1:
		if not await _to_next(train, i):
			return
	print("UBAHN Fahrzeit %.0f s" % ((Time.get_ticks_msec() - start) / 1000.0))
	_check("Endstation", line.stops[train.stop] == last, train.stop)
	await _leave(train)


## One section; the place in the car must hold and the way must be free of jumps.
func _to_next(train: Object, section: int) -> bool:
	var from: int = train.stop
	var place: Vector3 = _metro.walk.local
	var old := _at()
	var worst := 0.0
	var step := 0.0
	var begun := Time.get_ticks_msec()
	var shot := false
	while Time.get_ticks_msec() - begun < PATIENCE * 1000.0:
		await physics_frame
		step = maxf(step, _at().distance_to(old))
		worst = maxf(worst, _metro.walk.local.distance_to(place))
		old = _at()
		if not shot and train.stop < 0 and Time.get_ticks_msec() - begun > 22000:
			shot = true
			await _shot("fahrt_%d" % section, train.cars[1] * Vector3(-0.2, 1.3, 6.0))
			await _view("tunnel_%d" % section, train, Vector3(0, 2, -24), Vector3(0, 1, -60))
			old = _at()
		if train.stop >= 0 and train.stop != from and train.door >= 1.0:
			break
	var there: bool = train.stop >= 0 and train.stop != from
	var secs := (Time.get_ticks_msec() - begun) / 1000.0
	_check("Abschnitt %d" % (section + 1), there, "Halt %d nach %.0f s" % [train.stop, secs])
	_check("Platz gehalten", worst < 0.02 and step < 0.6, "%.3f m, %.2f m" % [worst, step])
	return there
