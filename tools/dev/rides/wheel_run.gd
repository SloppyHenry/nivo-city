extends "res://tools/dev/kraftwerk/kraftwerk_lauf.gd"
## Sequence for [code]wheel_probe.gd[/code].

const PARTS: Array[String] = ["weg", "fahrt", "pult", "raeume", "bilder", "zeit"]
const PICTURES := "res://.tmp/shots/riesenrad/"
const AT := Vector3(330.0, 0.0, 250.0)
const DESK := Vector3(9.3, 5.16, 8.2)
const COUNTED := 240
const WAY: Array[Vector3] = [
	Vector3(1.5, 0.0, 26.0),
	Vector3(1.5, 5.0, 16.0),
	Vector3(1.4, 5.0, 12.0),
	Vector3(0.2, 5.0, 5.0)
]

var _bare := false


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PICTURES))
	var free := load("res://tools/dev/innenraum/innen_start.gd") as GDScript
	get_tree().process_frame.connect(func() -> void: free.call(&"free_run"))
	if not (await _boot() or await _boot()):
		print("RIESENRAD ERGEBNIS FEHLER: Welt nicht bereit")
		return
	await _go_out()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_cam.far = 3000.0
	_use.life.add_child(_cam)
	_hud(false)
	_host.server_core().clock.weather["manuell"] = {"lage": "klar", "ab": 0.0, "bis": -1.0}
	var args := Array(OS.get_cmdline_user_args())
	_bare = args.has("leer")
	var parts := _parts()
	var only := args.filter(func(a: String) -> bool: return a in parts)
	await _clock(NIGHT)
	for part: String in parts:
		if (only.is_empty() or part in only) and (not _bare or part in _bare_parts()):
			print("== " + part)
			await call("_" + part)
	print("RIESENRAD ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


## A new game starts in the apartment of the player; put outside from there, the figure would
## still count as indoors: no ground, no walls, the houses around only as seen from afar.
func _go_out() -> void:
	var game := get_tree().current_scene.get_node("InteriorGame") as InteriorGame
	if game.home.is_inside():
		await game.home.leave(_modes.avatar, _modes.avatar.position)
	if game.flats.is_inside():
		await game.flats.leave(_modes.avatar)
	await _wait(2.0)
	_check(not game.home.is_inside() and not game.flats.is_inside(), "draußen")


func _parts() -> Array[String]:
	return PARTS


## What also works on the map without a wheel.
func _bare_parts() -> Array[String]:
	return ["zeit"]


func _shot(label: String) -> void:
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(PICTURES + label + ".png")


func _wheel() -> BigWheel:
	return Rides.all()[0]


## From the street in front up the main stairs to the edge of the platform.
func _weg() -> void:
	var xf := _site("mondrad")
	_check(Rides.all().size() == 2, "zwei Räder auf der Karte")
	_stand(xf, Vector3(0.0, 0.0, 30.0))
	await _wait(3.0)
	for goal: Vector3 in WAY:
		await _walk_to(xf * goal)
		print("  Ziel %s, jetzt %s" % [goal, _here(xf)])
	_check(absf(_here(xf).y - 5.0) < 0.1, "auf dem Steig, %s" % _here(xf))


## On when the doors open, a whole turn at full speed, off on the other side.
func _fahrt() -> void:
	var xf := _site("mondrad")
	var wheel := _wheel()
	_stand(xf, Vector3(0.2, 5.0, 5.0))
	_check(await _doors(wheel, true, 60.0), "Türen gehen auf")
	_look(xf * Vector3(7.0, 8.0, 13.0), xf * Vector3(0.0, 6.0, 0.0))
	await _shot("einstieg")
	await _walk_to(xf * Vector3(0.0, 5.0, 0.0))
	var cabin := RideState.cabin_at(wheel.site, _modes.avatar.global_position)
	_check(cabin >= 0, "in Kabine %d, %s" % [cabin, _here(xf)])
	_check(await _doors(wheel, false, 30.0), "Türen gehen zu")
	var top := 0.0
	var off := 0.0
	var from := Time.get_ticks_msec()
	var shots := {40.0: "gondel_40", 100.0: "gondel_100", 130.4: "gondel_oben"}
	Engine.time_scale = 8.0
	while Time.get_ticks_msec() - from < 200000:
		await get_tree().physics_frame
		var pose := RideState.pose(wheel.site)
		var seat := wheel.cabin_at(cabin, pose[0]) + Vector3(0.0, float(wheel.plan["floor_y"]), 0.0)
		off = maxf(off, seat.distance_to(_here(xf)))
		top = maxf(top, _here(xf).y)
		for high: float in shots.keys():
			if _here(xf).y > high - 0.6:
				var name: String = shots[high]
				shots.erase(high)
				Engine.time_scale = 1.0
				await _cabin_shot(name)
				Engine.time_scale = 8.0
		if top > 100.0 and pose[2] > 0.95:
			break
	Engine.time_scale = 1.0
	_check(top > 130.0, "höchster Punkt %.1f m" % top)
	_check(off < 0.8, "höchstens %.2f m von der Kabinenmitte" % off)
	var seen := _host.server_core().record(GameMessage.LOCAL_PLAYER)
	print("  Server %s %.2f, Figur %s" % [seen.position, seen.height, _modes.avatar.position])
	await _walk_to(xf * Vector3(0.0, 5.0, -4.6))
	_check(_here(xf).z < -4.0 and absf(_here(xf).y - 5.0) < 0.1, "ausgestiegen, %s" % _here(xf))


func _cabin_shot(label: String) -> void:
	var cam := _modes.avatar.camera
	cam.make_current()
	await _wait(1.0)
	await _shot(label)
	_modes.avatar.set_first_person(true)
	for yaw: float in [0.0, 90.0]:
		cam.yaw = deg_to_rad(yaw)
		await _wait(0.8)
		await _shot("%s_blick_%d" % [label, yaw])
	_modes.avatar.set_first_person(false)


func _doors(wheel: BigWheel, open: bool, seconds: float) -> bool:
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < seconds * 1000.0:
		var doors := RideState.pose(wheel.site)[2]
		if doors == (1.0 if open else 0.0):
			return true
		await get_tree().process_frame
	return false


## Every switch of the desk does what its text says.
func _pult() -> void:
	var xf := _site("mondrad")
	var use := get_tree().current_scene.get_node("RidesUse") as RidesUse
	var wheel := _wheel()
	_stand(xf, DESK)
	await _wait(2.0)
	_modes.avatar.camera.make_current()
	_check(_here(xf).distance_to(DESK) < 0.6, "am Pult, %s" % _here(xf))
	var found := {}
	for place: Vector3 in [DESK, DESK + Vector3(-0.5, 0.0, 0.1), DESK + Vector3(-0.2, 0.0, -0.4)]:
		_stand(xf, place)
		for turn: int in 72:
			_modes.avatar.yaw = turn * TAU / 72.0
			await _wait(0.12)
			if not use._switch.is_empty() and use._wheel != null:
				found[use._switch] = use.verb()
	_stand(xf, DESK)
	await _wait(1.0)
	print("  Schalter %s" % found)
	_check(found.size() == WheelDesk.TEXTS.size(), "alle Schalter erreichbar")
	for key: String in ["tempo", "licht", "durchsage", "schranke", "nothalt"]:
		var was := str(RideState.of(wheel.site))
		RideState.work(wheel.site, key, _modes.avatar.global_position)
		await _wait(1.0)
		_check(str(RideState.of(wheel.site)) != was, "Schalter " + key)
	await _wait(3.0)
	_check(RideState.pose(wheel.site)[1] == 0.0, "Not-Halt hält das Rad an")
	_modes.avatar.visible = false
	_look(xf * Vector3(9.5, 7.0, 8.6), xf * Vector3(8.0, 6.1, 7.2))
	await _wait(1.0)
	await _shot("pult")
	_look(xf * Vector3(14.5, 8.0, 13.0), xf * Vector3(6.0, 6.0, 5.0))
	await _wait(1.0)
	_modes.avatar.visible = true
	await _shot("kanzel")
	for key: String in ["nothalt", "start", "schranke"]:
		RideState.work(wheel.site, key, _modes.avatar.global_position)
		await _wait(0.6)
	await _wait(6.0)
	_check(RideState.pose(wheel.site)[1] > 0.3, "fährt wieder an")


func _raeume() -> void:
	var xf := _site("mondrad")
	var entry := InteriorCatalog.load_file().entry("fahrgeschaefte/mondrad")
	for d: Dictionary in entry.get("tueren", []):
		var out: Vector3 = d["richtung"]
		var door: Vector3 = d["pos"]
		_stand(xf, door + out * 2.0)
		if await _load_room(xf) == null:
			_check(false, "Innenraum lädt")
			return
		await _wait(0.8)
		await _walk_to(xf * (door - out * 1.6))
		var deep := (door - _here(xf)).dot(out)
		_check(deep > 1.2, "durch die Tür %s, jetzt %s" % [door, _here(xf)])
		_modes.avatar.camera.make_current()
		await _wait(0.8)
		await _shot("raum_%d_%d" % [door.x, door.z])


func _bilder() -> void:
	var xf := _site("mondrad")
	_stand(xf, Vector3(0.0, 0.0, 45.0))
	await _wait(4.0)
	var plaza := _wheel_two()
	var views := {
		"aussen": [xf * Vector3(70, 12, 120), xf * Vector3(0, 60, 0)],
		"vorn": [xf * Vector3(6, 2, 42), xf * Vector3(0, 14, 0)],
		"weit": [xf * Vector3(150, 30, 420), xf * Vector3(0, 60, 0)],
		"steig": [xf * Vector3(-14, 9, 16), xf * Vector3(2, 6, 0)],
		"platz": [plaza * Vector3(-20, 3.5, 33), plaza * Vector3(4, 1.5, 22)],
		"ufer": [plaza * Vector3(-45, 22, 60), plaza * Vector3(0, 10, 0)],
	}
	for v: String in views:
		_look(views[v][0], views[v][1])
		await _wait(2.5)
		await _shot(v)
	await _clock(NOON)
	_look(views["aussen"][0], views["aussen"][1])
	await _wait(3.0)
	await _shot("aussen_tag")
	await _clock(NIGHT)


func _wheel_two() -> Transform3D:
	return _site("mondrad_uferplatz")


## Frame times at three places; run it with `leer` for the map without the wheels.
func _zeit() -> void:
	var xf := Transform3D(Basis(), AT)
	for v: Array in [
		["davor", Vector3(6, 2, 42), Vector3(0, 14, 0)],
		["nah", Vector3(-14, 9, 16), Vector3(2, 6, 0)],
		["mitte", Vector3(70, 12, 160), Vector3(0, 60, 0)],
		["fern", Vector3(150, 30, 480), Vector3(0, 60, 0)],
	]:
		_look(xf * (v[1] as Vector3), xf * (v[2] as Vector3))
		await _wait(4.0)
		var rid := get_tree().root.get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(rid, true)
		var from := Time.get_ticks_usec()
		for i: int in COUNTED:
			await get_tree().process_frame
		var ms := (Time.get_ticks_usec() - from) / 1000.0 / COUNTED
		var calls := RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
		)
		print("ZEIT %s %s %.2f ms, %d Aufrufe" % ["leer" if _bare else "rad", v[0], ms, calls])
