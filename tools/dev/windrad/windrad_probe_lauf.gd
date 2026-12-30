extends "res://tools/dev/kraftwerk/kraftwerk_lauf.gd"
## Sequence for [code]windrad_probe.gd[/code].

const PARTS: Array[String] = ["weg", "geraete", "bilder", "zeit"]
const KEY := WindTurbine.KEY
const PICTURES := "res://.tmp/shots/windrad/"

var _xf := Transform3D()
var _mill: WindTurbine = null
var _ladder: WorksLadder = null


## A covered window with vsync would draw one frame per second.
func _process(_delta: float) -> void:
	(load("res://tools/dev/innenraum/innen_start.gd") as GDScript).call(&"free_run")


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PICTURES))
	if not (await _boot() or await _boot()):
		print("WINDRAD ERGEBNIS FEHLER: Welt nicht bereit")
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_cam.fov = 62.0
	_cam.far = 3000.0
	_use.life.add_child(_cam)
	_hud(false)
	_host.server_core().clock.weather["manuell"] = {"lage": "regen", "ab": 0.0, "bis": -1.0}
	await _clock(NOON)
	_xf = _site("windkraftanlage")
	for n: Node in get_tree().get_nodes_in_group(WindTurbine.GROUP):
		if (n as Node3D).global_position.distance_to(_xf.origin) < 1.0:
			_mill = n as WindTurbine
	_check(_mill != null, "Windrad hat Gondel und Rotor")
	_ladder = get_tree().current_scene.find_child("WorksLadder", true, false) as WorksLadder
	_check(_ladder != null, "Leitern sind da")
	var only := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a in PARTS)
	if _mill != null and _ladder != null:
		for part: String in PARTS:
			if only.is_empty() or part in only:
				print("== " + part)
				await call("_" + part)
	print("WINDRAD ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


func _picture(label: String) -> void:
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(PICTURES + label + ".png")


## Place in the turning nacelle (axes of the model) in the world.
func _top(at: Vector3) -> Vector3:
	return _xf * at.rotated(Vector3.UP, _mill.state[2])


## Where the figure is in the nacelle.
func _in_top() -> Vector3:
	return _here(_xf).rotated(Vector3.UP, -_mill.state[2])


## Walks inside the nacelle; the goal turns with it.
func _go_top(at: Vector3) -> void:
	await _walk_to(_top(at))


func _climb(up: bool, to: float) -> void:
	await _wait(0.4)  # ladders are looked for ten times a second
	_check(not _ladder.verb().is_empty(), "Leiter in Reichweite bei %s" % _here(_xf))
	if _ladder.verb().is_empty():
		return
	_ladder.take_hold()
	var key := "move_forward" if up else "move_back"
	Input.action_press(key)
	Input.action_press("avatar_run")
	var from := Time.get_ticks_msec()
	while absf(_here(_xf).y - to) > 0.15 and Time.get_ticks_msec() - from < 60000:
		await get_tree().process_frame
	Input.action_release(key)
	Input.action_release("avatar_run")
	_ladder.let_go()
	await _wait(0.6)
	var off := absf(_here(_xf).y - to)
	_check(off < 0.2, "Leiter bis %.1f m, jetzt %s" % [to, _here(_xf)])


func _weg() -> void:
	var room := await _arrive(_xf, KEY)
	if room == null or room.lifts.is_empty():
		_check(false, "Turm hat einen Innenraum mit Aufzug")
		return
	_stand(_xf, Vector3(0, 0.1, -3.4))
	await _wait(0.5)
	await _walk_to(_xf * Vector3(0, 0, -0.8))
	_check(_here(_xf).z > -1.4, "durch die Tür, jetzt %s" % _here(_xf))
	_modes.avatar.camera.make_current()
	await _wait(1.0)
	await _picture("weg_fuss")
	var hoist := room.lifts[0] as InteriorHoist
	for stop: int in [1, 2]:
		await _wait(3.0)
		await _walk_to(_xf * Vector3(0, 0, 0.78))
		_check(hoist.contains(_here(_xf)), "in der Kabine %s" % _here(_xf))
		hoist.call_to(stop)
		var goal := float(hoist.stops[stop])
		var from := Time.get_ticks_msec()
		while Time.get_ticks_msec() - from < 40000:
			await get_tree().process_frame
			if absf(_here(_xf).y - goal) < 0.1 and hoist.is_open:
				break
		await _wait(0.8)
		_check(absf(_here(_xf).y - goal) < 0.12, "Halt %d, Figur %s" % [stop, _here(_xf)])
		await _walk_to(_xf * Vector3(-0.35, 0, -0.45))
		var at := _here(_xf)
		_check(absf(at.y - goal) < 0.15 and at.z < 0.1, "ausgestiegen auf %s" % at)
	await _wait(1.0)
	await _picture("weg_turmkopf")
	await _climb(true, 78.25)
	_check(_mill.aboard(_modes.avatar.position), "in der Gondel %s" % _in_top())
	await _go_top(Vector3(0.95, 0, 1.6))
	await _picture("weg_gondel")
	var tour: Array[Vector3] = [
		Vector3(0.95, 0, 4.2),
		Vector3(-0.9, 0, 4.3),
		Vector3(-0.95, 0, -3.0),
		Vector3(-0.95, 0, 4.2),
		Vector3(0.95, 0, 3.8),
		Vector3(0.95, 0, -3.0)
	]
	for goal: Vector3 in tour:
		await _go_top(goal)
		var at := _in_top()
		var far := Vector2(at.x - goal.x, at.z - goal.z).length()
		_check(far < 0.4 and absf(at.y - 78.25) < 0.5, "Rundgang %s, jetzt %s" % [goal, at])
	await _go_top(Vector3(0.9, 0, -4.4))
	await _go_top(Vector3(0.7, 0, -5.6))
	_check(_in_top().z < -5.0, "in der Nabe %s" % _in_top())
	await _picture("weg_nabe")
	await _go_top(Vector3(0.9, 0, -4.2))
	await _go_top(Vector3(0.95, 0, -2.6))
	await _go_top(Vector3(0.9, 0, 3.75))
	await _climb(true, 81.8)
	await _go_top(Vector3(-0.8, 0, 5.8))
	_check(absf(_here(_xf).y - 81.8) < 0.15, "auf dem Dach %s" % _in_top())
	await _go_top(Vector3(-3.5, 0, 5.8))
	_check(absf(_in_top().x) < 1.8, "Geländer hält %s" % _in_top())
	await _picture("weg_dach")
	await _go_top(Vector3(-0.2, 0, 4.4))
	await _climb(false, 78.25)
	await _go_top(Vector3(0.95, 0, 0.0))
	await _climb(false, 74.6)
	await _walk_to(_xf * Vector3(0.1, 0, -0.55))
	await _climb(false, 0.25)


func _press_lever(label: String) -> void:
	for m: WorksMachines.Machine in _ladder.machines.machines:
		if m.key == KEY and m.label() == label and m.place.origin.distance_to(_xf.origin) < 1.0:
			WorksState.work(m.site, m.key, label)
	await _wait(1.6)


## Levers as the server sees them, and whether the figure rides along.
func _geraete() -> void:
	var core := _host.server_core()
	await _wait(20.0)
	_check(_mill.state[1] > 0.7, "dreht im Wind mit %.2f rad/s" % _mill.state[1])
	await _arrive(_xf, KEY)
	_stand(_xf, Vector3(-0.8, 0.3, -0.6))
	await _wait(1.0)
	await _press_lever("anlage")
	_check(int(WorksState.device(_mill.site, KEY, "anlage")[1]) == 0, "am Schaltschrank gestoppt")
	await _press_lever("anlage")
	for step: Array in [
		["bremse", Vector3(0.95, 78.3, 1.6)], ["gondel", Vector3(-0.95, 78.3, 4.1)]
	]:
		var at := _top(step[1])
		_use.client.jump_next = true
		_modes.avatar.position = at
		await _wait(1.0)
		var was := _in_top()
		var turn := _mill.state[2]
		var before := int(WorksState.device(_mill.site, KEY, step[0])[1])
		await _press_lever(step[0])
		var now := int(WorksState.device(_mill.site, KEY, step[0])[1])
		_check(now == before + 1, "%s: Stellung %d" % [step[0], now])
		await _wait(8.0)
		print("  Gondel %.2f nach %.2f rad, Rotor %.2f" % [turn, _mill.state[2], _mill.state[1]])
		_check(was.distance_to(_in_top()) < 0.1, "Figur fährt mit: %s, %s" % [was, _in_top()])
		_check(_mill.aboard(_modes.avatar.position), "noch in der Gondel")
	_check(_mill.state[1] == 0.0, "Bremse hält")
	var view: Array = JSON.parse_string(
		str((core.get_meta(WorksDesk.META) as RefCounted).call(&"view"))
	)
	for s: Dictionary in view:
		if s["id"] == _mill.site:
			var off := absf(wrapf(float(s["wind"][2]) - _mill.state[2], -PI, PI))
			_check(off < 0.03, "Server und Spieler gleich, %.3f rad" % off)
	for i: int in 4:
		await _press_lever("gondel")
	await _press_lever("bremse")


func _bilder() -> void:
	_modes.avatar.visible = false
	var views := {
		"ganz": [Vector3(70, 3, -110), Vector3(0, 62, 0)],
		"park": [Vector3(-330, 8, -160), Vector3(60, 50, 100)],
		"fuss": [Vector3(5, 2.2, -8), Vector3(0, 2.6, 0)],
		"oben": [Vector3(14, 88, -16), Vector3(0, 80, 0)],
	}
	for time: String in ["tag", "nacht"]:
		await _clock(NOON if time == "tag" else NIGHT)
		_host.server_core().clock.weather["manuell"]["lage"] = "leicht"
		for v: String in views:
			var eye := _xf * (views[v][0] as Vector3)
			_stand(Transform3D(Basis(), Vector3(eye.x, 0, eye.z)), Vector3.ZERO)
			_look(eye, _xf * (views[v][1] as Vector3))
			await _wait(4.0)
			await _picture("%s_%s" % [v, time])
	await _arrive(_xf, KEY)
	var inner := {
		"turm": [Vector3(-0.9, 1.9, -1.2), Vector3(0.4, 2.2, 0.6), false],
		"schrank": [Vector3(0.4, 1.8, -0.9), Vector3(-1.4, 1.5, -0.1), false],
		"pult": [Vector3(-0.6, 80.1, 4.6), Vector3(-1.5, 79.95, 4.6), true],
		"schraenke": [Vector3(-0.3, 79.9, 4.4), Vector3(-0.7, 79.6, 5.9), true],
		"plan": [Vector3(0.2, 80.0, 4.5), Vector3(1.6, 79.95, 4.6), true],
		"tafel": [Vector3(0.3, 1.9, -0.4), Vector3(-1.45, 1.65, 1.28), false],
		"gurt": [Vector3(0.0, 1.9, -0.7), Vector3(1.7, 1.7, 0.95), false],
		"helm": [Vector3(-1.6, 1.8, -4.4), Vector3(-0.8, 1.7, -1.8), false],
		"schacht": [Vector3(-0.3, 57.9, -0.7), Vector3(0.6, 59.0, 0.4), false],
		"gondel": [Vector3(1.2, 80.2, 5.6), Vector3(-0.4, 79.7, -1.0), true],
		"gondel_vorn": [Vector3(1.2, 80.1, -2.7), Vector3(0.1, 79.4, 3.0), true],
		"nabe": [Vector3(0.95, 80.3, -4.3), Vector3(-0.3, 80.2, -6.6), true],
		"dach": [Vector3(0.9, 83.5, 6.0), Vector3(-0.6, 82.2, -30.0), true],
		"aussicht": [Vector3(-1.0, 83.4, 5.5), Vector3(-60.0, 60.0, 60.0), true],
	}
	for v: String in inner:
		var eye: Vector3 = inner[v][0]
		var goal: Vector3 = inner[v][1]
		var on_top: bool = inner[v][2]
		_use.client.jump_next = true
		_modes.avatar.position = (
			_top(eye - Vector3(0, 1.55, 0)) if on_top else _xf * (eye - Vector3(0, 1.55, 0))
		)
		await _wait(2.5)
		_look(_top(eye) if on_top else _xf * eye, _top(goal) if on_top else _xf * goal)
		await _wait(0.6)
		await _picture("innen_" + v)
	_modes.avatar.visible = true


## Frame times with the moving tops and without them.
func _zeit() -> void:
	await _clock(NOON)
	var tops := get_tree().get_nodes_in_group(WindTurbine.GROUP)
	for far: Vector3 in [Vector3(40, 3, -60), Vector3(-330, 8, -160), Vector3(-900, 30, -700)]:
		var eye := _xf * far
		_stand(Transform3D(Basis(), Vector3(eye.x, 0, eye.z)), Vector3.ZERO)
		_look(eye, _xf * Vector3(50, 60, 120))
		await _wait(5.0)
		var sums := [0.0, 0.0]
		for turn: int in 6:
			for n: Node in tops:
				(n as Node3D).visible = turn % 2 == 0
				n.set_physics_process(turn % 2 == 0)
			await _wait(0.5)
			sums[turn % 2] += await _frame_ms() / 3.0
		for n: Node in tops:
			(n as Node3D).visible = true
			n.set_physics_process(true)
		print("  ZEIT %4.0f m: mit %.2f ms, ohne %.2f ms" % [far.length(), sums[0], sums[1]])
