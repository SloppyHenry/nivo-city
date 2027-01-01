extends "res://tools/dev/kraftwerk/kraftwerk_fenster_lauf.gd"
## Sequence for [code]kraftwerk_stadt.gd[/code].

const CITY_PARTS: Array[String] = ["sitzen", "tor", "tueren", "geraete", "aufzug", "kanal", "wege"]
## Pieces of the resting places in the forest.
const SEATS: Array[String] = ["props/picknicktisch", "props/parkbank_klassisch"]
const FOREST := Rect2(-460, 850, 2000, 620)
## Middle of the inlet canal and dry ground beside it.
const CANAL := Vector2(-800, 1308)
const PATHS: Array[String] = ["FOREST", "GRAVEL"]


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	if not (await _boot() or await _boot()):
		print("KRAFTWERK ERGEBNIS FEHLER: Welt nicht bereit")
		return
	await _outdoors()
	_cam.fov = 62.0
	_cam.far = 3000.0
	_use.life.add_child(_cam)
	_hud(false)
	_host.server_core().clock.weather["manuell"] = {"lage": "klar", "ab": 0.0, "bis": -1.0}
	var args := Array(OS.get_cmdline_user_args())
	var only := args.filter(func(a: String) -> bool: return a in CITY_PARTS)
	for part: String in CITY_PARTS if only.is_empty() else only:
		print("== " + part)
		await call("_" + part)
	print("KRAFTWERK ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


## A new game begins in the own flat, where walls, ground and far stages are those of the flat.
func _outdoors() -> void:
	var game := get_tree().root.find_children("*", "InteriorGame", true, false)[0] as InteriorGame
	var home := game.home
	# The flat opens when its house is loaded, with cold caches a minute after the world is ready.
	for i: int in 600:
		if home.is_inside() and not home.busy:
			break
		await _wait(0.2)
	home.entered.connect(func(_who: String, _key: String) -> void: _leave_late(home))
	if home.is_inside():
		await home.leave(_modes.avatar, home.entrance_door(_modes.avatar.global_position))
	await _wait(1.0)
	_check(not game.home.is_inside(), "vor der Haustür bei %s" % _modes.avatar.position)


## Out again at once if the flat opens only after all that waiting.
func _leave_late(home: InteriorHome) -> void:
	print("  die Wohnung ging spät auf")
	while home.busy:
		await get_tree().process_frame
	await home.leave(_modes.avatar, home.entrance_door(_modes.avatar.global_position))


func _sites(model: String) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var city := get_tree().current_scene.get_node("PixelViewport/SubViewport/Scene3D/Buildings")
	for p: GlbPlacement in (city as CityBuildings).placements:
		if p.model == "kw_" + model:
			out.append(p.transform)
	return out


## Sits down on one place of every table and bench in the forest, with the key.
func _sitzen() -> void:
	await _clock(NIGHT)
	var seen := 0
	for v: NightVenues.Venue in _use.venues.list:
		if not v.model.trim_suffix("_neon") in SEATS or not FOREST.has_point(v.at):
			continue
		seen += 1
		var i := seen % v.stands.size()
		_put(v.spot(i) + v.xf.basis * Vector3(0.0, 0.1, 0.0), v)
		await _wait(1.5)
		_key()
		await _wait(1.5)
		_check(_use.is_seated(), "%s bei %s, Platz %d" % [v.model.get_file(), v.at, i])
		if seen <= 3:
			_modes.avatar.camera.make_current()
			await _save("sitzen_%d" % seen)
		_use.escape_close()
		await _wait(0.8)
		_check(not _use.is_seated(), "wieder aufgestanden")
	_check(seen >= 18, "Tische und Bänke im Wald: %d" % seen)


## Both gates of the works, in and out.
func _tor() -> void:
	var gates := get_tree().current_scene.find_child(WorksGates.NAME, true, false) as WorksGates
	_check(gates != null and gates.gates.size() == 2, "zwei Werktore mit Schranken")
	if gates == null:
		return
	for xf: Transform3D in _sites("werkstor"):
		for g: Dictionary in gates.gates:
			var ends: PackedVector3Array = g["ends"]
			if ends[0].distance_to(xf.origin) < 12.0:
				for lane: float in [5.05, -5.05]:
					await _through(xf, g["booms"], 1.0, lane)
					await _through(xf, g["booms"], -1.0, lane)
	if _modes.mode == PlayerModeSwitch.Mode.AUTO:
		_press(KEY_F)
		await _wait(2.0)


## Walks up to the own car and gets in with the key, so the server knows who drives.
func _get_in() -> bool:
	if _modes.mode == PlayerModeSwitch.Mode.AUTO:
		return true
	var w := get_tree().current_scene
	var drive := w.find_child("DriveController", true, false) as DriveController
	if drive.own == null:
		print("  kein eigener Wagen")
		return false
	var yaw := drive.own.physics.yaw
	var side := Vector3(cos(yaw), 0, -sin(yaw)) * 1.9
	_stand(Transform3D(Basis(), drive.own.position - side), Vector3.ZERO)
	await _wait(3.0)
	_press(KEY_F)
	await _wait(2.0)
	return _modes.mode == PlayerModeSwitch.Mode.AUTO and drive.car != null


## Drives through the lane at [param lane]; [param way] 1: along +z of the gate, -1: against it.
func _through(xf: Transform3D, booms: Array[ParkingBoom], way: float, lane: float) -> void:
	var at := Vector2(xf.origin.x, xf.origin.z)
	var name := "Tor %s Richtung %+d Spur %+d" % [at, way, lane]
	if not await _get_in():
		_check(false, name + ": im Auto")
		return
	var w := get_tree().current_scene
	var drive := w.find_child("DriveController", true, false) as DriveController
	var from := xf * Vector3(lane, 0, -24.0 * way)
	var yaw := xf.basis.get_euler().y + (0.0 if way > 0.0 else PI)
	_use.client.jump_next = true
	_modes.put(Vector2(from.x, from.z), yaw, PlayerModeSwitch.Mode.AUTO)
	await _wait(5.0)
	_check(booms.all(func(b: ParkingBoom) -> bool: return b.opening() < 0.01), name + ": zu")
	var most := 0.0
	var there := false
	var p := Vector3.ZERO
	for k: int in 3000:
		p = xf.affine_inverse() * drive.car.position
		most = maxf(most, booms.map(func(b: ParkingBoom) -> float: return b.opening()).max())
		if p.z * way > 12.0:
			there = true
			break
		if drive.car.physics.speed < 4.0:
			Input.action_press("car_forward")
		else:
			Input.action_release("car_forward")
		await get_tree().process_frame
	Input.action_release("car_forward")
	if not there:
		var me := _host.server_core().online()[0] as PlayerRecord
		print(
			(
				"  Server: Art %d, %s, Höhe %.2f, Tor %.2f"
				% [me.mode, me.position, me.drive_y, xf.origin.y]
			)
		)
	_check(there and most > 0.95, "%s: durch, Schranke %.2f, Auto bei %s" % [name, most, p])
	await _save("stadt_tor_%d_%d_%d" % [int(at.x), int(way), int(lane)])
	await _wait(3.0)


## Falls into the inlet canal, swims to the edge and gets out again.
func _kanal() -> void:
	_modes.avatar.camera.make_current()
	_stand(Transform3D(Basis(), Vector3(CANAL.x, -0.8, CANAL.y)), Vector3.ZERO)
	await _wait(3.0)
	print("  im Kanal: Höhe %.2f" % _modes.avatar.position.y)
	_check(_modes.avatar.position.y < -0.2, "Figur schwimmt")
	await _save("kanal_schwimmen")
	for side: float in [1.0, -1.0]:
		_stand(Transform3D(Basis(), Vector3(CANAL.x, -0.8, CANAL.y)), Vector3.ZERO)
		await _wait(1.0)
		for push: int in 4:  # keeps pushing against the edge, as somebody holding the key does
			await _walk_to(Vector3(CANAL.x, 0, CANAL.y + side * 12.0))
		await _wait(0.5)
		var at := _modes.avatar.position
		_check(at.y > -0.15, "ans Ufer Richtung %+d, jetzt %s" % [side, at])
	await _save("kanal_ufer")


## Walks every forest path and towpath from end to end; says where the figure gets stuck.
func _wege() -> void:
	await _clock(NOON)
	_modes.avatar.camera.make_current()
	var map := MapSource.map_for(MapSource.LEGACY_PLAN)
	var idx := MapGeometry.node_index(map)
	var metres := 0.0
	var stuck := 0
	for s: Dictionary in map.segments:
		if not str(s["class"]) in PATHS:
			continue
		var line := MapGeometry.polyline(s, idx)
		_drop(line[0])
		await _wait(2.0)
		for i: int in range(1, line.size()):
			metres += line[i - 1].distance_to(line[i])
			if await _run_to(line[i]):
				continue
			stuck += 1
			var at := _modes.avatar.position
			print("  hängt vor %s bei %s, Weg %s %s" % [line[i], at, s["id"], s["class"]])
			await _save("weg_haengt_%d" % stuck)
			_drop(line[i])
			await _wait(1.0)
		print("  Weg %s %s bis %s" % [s["id"], s["class"], line[-1]])
	_check(stuck == 0, "%.0f m Wege gegangen, %d Hindernisse" % [metres, stuck])


## Puts the figure on the ground at [param p], whatever the height there.
func _drop(p: Vector2) -> void:
	_use.client.jump_next = true
	_modes.put(p, 0.0, PlayerModeSwitch.Mode.FUSS)


## Runs straight to [param goal]; false if something is in the way.
func _run_to(goal: Vector2) -> bool:
	var av := _modes.avatar
	av.set_physics_process(false)
	# Two steps per picture are faster than real time; the server would put the figure back.
	(_host.server_core().online()[0] as PlayerRecord).budget = INF
	var still := 0
	var k := 0
	var way := goal - Vector2(av.position.x, av.position.z)
	var most := int(way.length() * 60.0) + 300  # somebody who circles never stands still
	while way.length() > 0.25 and still < 40 and k < most:
		var before := av.position
		av.step(1.0 / 60.0, way.normalized(), true)
		still = still + 1 if av.position.distance_to(before) < 0.005 else 0
		way = goal - Vector2(av.position.x, av.position.z)
		k += 1
		if k % 2 == 0:
			await get_tree().process_frame
	av.set_physics_process(true)
	return way.length() <= 0.25
