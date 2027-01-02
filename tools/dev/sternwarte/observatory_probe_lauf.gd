extends "res://tools/dev/kraftwerk/kraftwerk_lauf.gd"
## Sequence for [code]observatory_probe.gd[/code].

const PARTS: Array[String] = ["weg", "sitzen", "geraete", "spieler", "bilder", "zeit"]
const KEY := Observatory.KEY
const PICTURES := "res://.tmp/shots/sternwarte/"
## Way through the house: goal, and the height to be at when there (m).
const WAY: Array[Array] = [
	[Vector3(0, 0, -7.2), 0.25],
	[Vector3(0, 0, -4.5), 0.25],
	[Vector3(-3.9, 0, -0.4), 0.25],
	[Vector3(-7.4, 0, 0), 0.25],
	[Vector3(-5.0, 0, 0), 0.25],
	[Vector3(0, 0, -1.0), 0.25],
	[Vector3(5.0, 0, 0), 0.25],
	[Vector3(9.0, 0, 0), 0.25],
	[Vector3(11.0, 0, 0), 0.25],
	[Vector3(5.0, 0, 0), 0.25],
	[Vector3(0, 0, -1.0), 0.25],
	[Vector3(-3.0, 0, -1.0), 0.25],
]
const STAIRS := Vector2(200.0, 286.0)
const UPSTAIRS: Array[Array] = [
	[Vector3(4.4, 0, 3.2), 4.75],
	[Vector3(5.2, 0, 0), 4.75],
	[Vector3(8.0, 0, 0), 4.75],
	[Vector3(12.6, 0, 1.5), 4.75],
	[Vector3(8.0, 0, 0), 4.75],
	[Vector3(4.6, 0, 0), 4.75],
]
## Where one stands at the desks: start of the button's name -> place.
const DESKS: Dictionary[String, Vector3] = {
	"taste_warte": Vector3(11.95, 0.25, 0),
	"taste_saal": Vector3(-3.026, 4.75, -2.539),
	"taste_plan": Vector3(-9.0, 0.25, 0),
}
## Name -> eye, target, second of the clock; the show runs in the last one.
const VIEWS: Array[Array] = [
	["aussen_vorn", Vector3(9, 5, -27), Vector3(0, 5, 0)],
	["aussen_seite", Vector3(27, 9, -21), Vector3(2, 5, 0)],
	["aussen_hinten", Vector3(-24, 10, 24), Vector3(0, 5, 0)],
	["aussen_weit", Vector3(-70, 14, -95), Vector3(0, 5, 0)],
	["aussen_fern", Vector3(-170, 30, -260), Vector3(0, 5, 0)],
	["halle", Vector3(3.6, 1.95, -3.6), Vector3(-3, 1.4, 2.5)],
	["warte", Vector3(7.4, 2.1, -2.9), Vector3(13.5, 1.5, 1.0)],
	["planetarium", Vector3(-7.0, 1.9, 2.4), Vector3(-12.0, 2.6, -1.5)],
	["kuppelsaal", Vector3(4.2, 6.5, 3.4), Vector3(-1.5, 7.2, -2.0)],
	["terrasse", Vector3(7.6, 6.4, -3.4), Vector3(14.0, 5.4, 2.5)],
]

var _xf := Transform3D()
var _works: WorksUse = null
var _site_id := ""


## A covered window with vsync would draw one frame per second.
func _process(_delta: float) -> void:
	(load("res://tools/dev/innenraum/innen_start.gd") as GDScript).call(&"free_run")


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PICTURES))
	if not (await _boot() or await _boot()):
		print("STERNWARTE ERGEBNIS FEHLER: Welt nicht bereit")
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_cam.fov = 66.0
	_cam.far = 3000.0
	_use.life.add_child(_cam)
	_hud(false)
	_host.server_core().clock.weather["manuell"] = {"lage": "klar", "ab": 0.0, "bis": -1.0}
	_xf = _site("sternwarte")
	_site_id = WorksState.id_of(KEY, _xf.origin)
	if DisplayServer.get_name() == "headless":  # no stacks to read there
		var game := get_tree().current_scene.find_child("InteriorGame", true, false) as InteriorGame
		game.add_building(KEY, _xf)
	_works = get_tree().current_scene.find_child("WorksUse", true, false) as WorksUse
	_check(_works != null, "Bediengeräte sind da")
	var only := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a in PARTS)
	for part: String in PARTS:
		if only.is_empty() or part in only:
			print("== " + part)
			await call("_" + part)
	print("STERNWARTE ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


func _picture(label: String) -> void:
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(PICTURES + label + ".png")


func _go(goal: Vector3, high: float) -> void:
	await _walk_to(_xf * goal)
	await _wait(0.15)
	var at := _here(_xf)
	var off := Vector2(at.x - goal.x, at.z - goal.z).length()
	_check(off < 0.45 and absf(at.y - high) < 0.35, "Weg %s, jetzt %s" % [goal, at])


func _weg() -> void:
	await _clock(NOON)
	var room := await _arrive(_xf, KEY)
	_check(room != null, "Innenraum ist da")
	_stand(_xf, Vector3(0, 0.1, -10.5))
	await _wait(1.0)
	for step: Array in WAY:
		await _go(step[0], step[1])
	for i: int in 13:
		var angle := deg_to_rad(lerpf(STAIRS.x, STAIRS.y, i / 12.0))
		await _walk_to(_xf * Vector3(5.2 * cos(angle), 0, -5.2 * sin(angle)))
	_check(absf(_here(_xf).y - 4.75) < 0.3, "oben an der Treppe: %s" % _here(_xf))
	for step: Array in UPSTAIRS:
		await _go(step[0], step[1])
	await _walk_to(_xf * Vector3(17.0, 0, 0))
	_check(_here(_xf).x < 15.3 and _here(_xf).y > 4.4, "Geländer hält: %s" % _here(_xf))


## Only the mountain of the bundled city has benches.
func _sitzen() -> void:
	pass


func _goal(device: String) -> int:
	return int(WorksState.device(_site_id, KEY, device)[1])


func _place_for(device: String, at: Vector3) -> Vector3:
	for desk: String in DESKS:
		if device.begins_with(desk):
			return DESKS[desk]
	return at


## Works every machine with the use key from where one stands in front of it.
func _geraete() -> void:
	await _arrive(_xf, KEY)
	for plan: Dictionary in WorksState.plans(KEY):
		var device := str(plan["name"])
		if str(plan["texte"][0]).is_empty():
			continue
		var at := WorksState.vec(plan["ort"] if plan.has("mit") else plan["at"])
		if plan.has("mit"):
			var turn := WorksState.named_pose(_site_id, KEY, "kuppel")[2]
			at = at.rotated(Vector3.UP, deg_to_rad(turn))
		var foot := _place_for(device, at)
		_stand(_xf, foot + Vector3(0, 0.05, 0))
		var seen := WorksState.vec(plan["auge"]) if plan.has("auge") else at
		if Vector2(seen.x - foot.x, seen.z - foot.z).length() < 0.1:
			seen = foot + Vector3(0, 1.4, -1)
		_look(_xf * (foot + Vector3(0, 1.6, 0)), _xf * seen)
		await _wait(0.5)
		var before := _goal(device)
		var says := _works.verb()
		_check(says == str(plan["texte"][before]), "%s sagt „%s“" % [device, says])
		if says.is_empty():
			continue
		_works.press()
		await _wait(0.4)
		if plan.has(EyepieceView.FIELD):
			var eye := _works.get("_eye") as EyepieceView
			var shut := device == "okular" and Observatory.picture(_site_id).is_empty()
			_check(eye.visible != shut, "%s: Blick %s" % [device, eye.visible])
			eye.close()
		else:
			_check(_goal(device) != before, "%s: Stellung %d" % [device, _goal(device)])
			if device.begins_with("schalter_"):  # on again
				await _wait(1.0)
				WorksState.work(_site_id, KEY, device)
		if device.begins_with("taste_"):
			await _wait(16.0 if device.contains("ziel") else 3.5)
	print("  Kuppel %d, Spalt %d, Ziel %d" % [_goal("kuppel"), _goal("spalt"), _goal("ziel")])


## Which buttons one can mean with the player's own camera, behind the figure and through its eyes.
func _spieler() -> void:
	await _arrive(_xf, KEY)
	var view := _modes.avatar.camera
	for desk: String in DESKS:
		_stand(_xf, DESKS[desk] + Vector3(0, 0.05, 0))
		await _wait(1.0)
		view.make_current()
		for eyes: bool in [false, true]:
			_modes.avatar.set_first_person(eyes)
			await _wait(0.6)
			var seen := await _sweep(view, desk)
			for plan: Dictionary in WorksState.plans(KEY):
				var device := str(plan["name"])
				if device.begins_with(desk):
					var way := "Augen" if eyes else "Rücken"
					_check(
						seen.has(device), "%s (%s): %d Blicke" % [device, way, seen.get(device, 0)]
					)
		_modes.avatar.set_first_person(false)
	_cam.make_current()


## Turns the view over the desk; button -> number of views that mean it and win the use key.
func _sweep(view: OrbitCamera, desk: String) -> Dictionary[String, int]:
	var out: Dictionary[String, int] = {}
	var middle := Vector3.ZERO
	var count := 0
	for plan: Dictionary in WorksState.plans(KEY):
		if str(plan["name"]).begins_with(desk):
			middle += _xf * WorksState.vec(plan["at"])
			count += 1
	var way := middle / count - _modes.avatar.global_position
	var ahead := atan2(way.x, way.z)
	for i: int in 31:
		for k: int in 11:
			view.yaw = ahead + deg_to_rad(-60.0 + 4.0 * i)
			view.pitch = deg_to_rad(-55.0 + 5.0 * k)
			await _wait(0.13)
			var m := _works.get("_at") as WorksMachines.Machine
			if m != null and not _works.verb().is_empty():
				out[m.label()] = out.get(m.label(), 0) + 1
	return out


func _work_all(names: Array[String]) -> void:
	for device: String in names:
		for plan: Dictionary in WorksState.plans(KEY):
			if str(plan["name"]) == device:
				_stand(_xf, WorksState.vec(plan["at"]))
				await _wait(0.4)
				WorksState.work(_site_id, KEY, device)
				await _wait(1.0)


func _bilder() -> void:
	await _arrive(_xf, KEY)
	if _goal("spalt") == 0:
		await _work_all(["taste_warte_ziel_saturn"])
		await _wait(8.0)
	for time: String in ["nacht", "tag"]:
		await _clock(NIGHT if time == "nacht" else NOON)
		for v: Array in VIEWS:
			await _view(v, time)
	await _clock(NIGHT)
	if _goal("vorfuehrung") == 0:
		await _work_all(["taste_planetarium_projektor"])
	await _view(["schau", Vector3(-7.4, 1.9, 1.8), Vector3(-12.5, 4.2, -1.5)], "nacht")
	_hud(true)
	_look_through()
	await _wait(1.0)
	await _picture("okular")
	_hud(false)
	await _work_all(["taste_planetarium_projektor"])
	await _figure()


## The player in front of the house, at the desk and at the telescope, as the game shows it.
func _figure() -> void:
	_modes.avatar.visible = true
	for v: Array in [
		["figur_vorn", Vector3(1.5, 0.1, -11.5), Vector3(5.5, 2.6, -21.0), Vector3(-0.5, 5.2, 0)],
		["figur_warte", Vector3(11.9, 0.3, 0), Vector3(8.0, 2.3, 1.6), Vector3(13.5, 1.6, -0.3)],
		["figur_saal", Vector3(-3.0, 4.8, 1.2), Vector3(-4.8, 6.6, 3.3), Vector3(0.6, 6.4, -0.6)],
	]:
		_stand(_xf, v[1])
		_look(_xf * (v[2] as Vector3), _xf * (v[3] as Vector3))
		await _wait(4.0)
		_look(_xf * (v[2] as Vector3), _xf * (v[3] as Vector3))
		await _picture(v[0])


func _look_through() -> void:
	for m: WorksMachines.Machine in _works.machines.machines:
		if m.label() == "okular":
			(_works.get("_eye") as EyepieceView).open(m, _modes.avatar)


func _view(v: Array, time: String) -> void:
	var eye: Vector3 = v[1]
	var inside := not str(v[0]).begins_with("aussen")
	_modes.avatar.visible = false
	if inside:
		_stand(_xf, eye - Vector3(0, 1.6, 0))
	else:
		_stand(Transform3D(Basis(), _xf * Vector3(eye.x, 0, eye.z)), Vector3.ZERO)
	_look(_xf * eye, _xf * (v[2] as Vector3))
	await _wait(2.5 if inside else 4.0)
	_look(_xf * eye, _xf * (v[2] as Vector3))
	await _picture("%s_%s" % [v[0], time])
	_modes.avatar.visible = true


func _zeit() -> void:
	await _arrive(_xf, KEY)
	for v: Array in VIEWS:
		if str(v[0]) in ["aussen_vorn", "halle", "warte", "kuppelsaal"]:
			await _view(v, "zeit")
			print("  ZEIT %s %.2f ms" % [v[0], await _frame_ms()])
