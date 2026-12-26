extends "res://tools/dev/npc/nacht_haeuser_lauf.gd"
## Sequence for [code]kraftwerk_probe.gd[/code].

const OUT := "res://.tmp/shots/kraftwerk/"
const PARTS: Array[String] = ["fenster", "tueren", "aufzug", "tor", "bilder", "zeit"]
const HOUSES: Array[String] = [
	"reaktor", "kontrolle", "halle", "einlauf", "wachturm", "werkstor", "kuehlturm"
]
## Seconds of the clock (a day starts at 21:00, 1 h = 60 s).
const NIGHT := 150.0
const NOON := 930.0
const FLOOR_CELLS := 120

var _only: Array = []


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	if not (await _boot() or await _boot()):
		print("KRAFTWERK ERGEBNIS FEHLER: Welt nicht bereit")
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_cam.fov = 62.0
	_cam.far = 3000.0
	_use.life.add_child(_cam)
	_hud(false)
	_host.server_core().clock.weather["manuell"] = {"lage": "klar", "ab": 0.0, "bis": -1.0}
	_only = Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a in PARTS)
	for part: String in PARTS:
		if _only.is_empty() or part in _only:
			print("== " + part)
			await call("_" + part)
	print("KRAFTWERK ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


func _site(model: String) -> Transform3D:
	var world := get_tree().current_scene
	var city := world.get_node("PixelViewport/SubViewport/Scene3D/Buildings") as CityBuildings
	for p: GlbPlacement in city.placements:
		if p.model in ["kw_" + model, model]:
			return p.transform
	_check(false, model + " steht auf der Karte")
	return Transform3D.IDENTITY


func _clock(seconds: float) -> void:
	_host.server_core().clock.seconds = seconds
	await _wait(8.0)


func _stand(xf: Transform3D, at: Vector3) -> void:
	var p := xf * at
	_use.client.jump_next = true
	_modes.avatar.position.y = p.y
	_modes.avatar.place(Vector2(p.x, p.z), xf.basis.get_euler().y)
	_modes.avatar.position.y = p.y


func _here(xf: Transform3D) -> Vector3:
	return xf.affine_inverse() * _modes.avatar.position


func _room(xf: Transform3D) -> InteriorRoom:
	var s := _use.life.streamer
	for i: int in s.site_count():
		if s.site_transform(i).origin.distance_to(xf.origin) < 1.0:
			return s.room_of(i)
	return null


## In front of the first door until the room is there (rooms are only loaded near a door).
func _arrive(xf: Transform3D, key: String) -> InteriorRoom:
	var door: Dictionary = InteriorCatalog.load_file().entry(key)["tueren"][0]
	_stand(xf, (door["pos"] as Vector3) + (door["richtung"] as Vector3) * 2.0)
	return await _load_room(xf)


func _load_room(xf: Transform3D) -> InteriorRoom:
	var from := Time.get_ticks_msec()
	while _room(xf) == null and Time.get_ticks_msec() - from < 60000:
		await get_tree().process_frame
	await _wait(5.0)
	return _room(xf)


## In at every door, then how much of the floor one can reach from there.
func _tueren() -> void:
	await _clock(NIGHT)
	var catalog := InteriorCatalog.load_file()
	var chosen := Array(OS.get_cmdline_user_args()).filter(HOUSES.has)
	for n: String in HOUSES if chosen.is_empty() else chosen:
		var xf := _site(n)
		var entry := catalog.entry("kraftwerk/kw_" + n)
		for d: Dictionary in entry.get("tueren", []):
			var out: Vector3 = d["richtung"]
			var door: Vector3 = d["pos"]
			_stand(xf, door + out * 2.5)
			var room := await _load_room(xf)
			if room == null:
				_check(false, "%s: Innenraum lädt" % n)
				continue
			# Before the room was there the outline of the house pushed the figure aside.
			_stand(xf, door + out * 1.5)
			await _wait(0.5)
			await _walk_to(xf * (door - out * 1.6))
			var at := _here(xf)
			var deep := (door - at).dot(out)
			_check(deep > 1.2, "%s: durch die Tür %s, jetzt %s" % [n, d.get("name", ""), at])
			if n != "kuehlturm":
				_reach(xf, n)
			_modes.avatar.camera.make_current()
			await _wait(0.6)
			await _save("innen_" + n)


func _reach(xf: Transform3D, n: String) -> void:
	var flood: RefCounted = (load("res://tools/dev/innenraum/innen_flut.gd") as GDScript).new(0.125)
	flood.set(&"limit", 400000)
	var home := xf.affine_inverse()
	var box := BuildingAssets.rect("kraftwerk/kw_" + n)
	var inside := func(q: Vector3) -> bool:
		var p := home * q
		return box.has_point(Vector2(p.x, p.z))
	var from: Array[Vector3] = [_modes.avatar.position]
	flood.call(&"fill", _modes.avatar.get_world_3d().direct_space_state, from, inside)
	var levels := {}
	for c: Vector3 in (flood.get(&"cells") as Dictionary).values():
		var y := snappedf((home * c).y, 1.0)
		levels[y] = int(levels.get(y, 0)) + 1
	var top: Vector3 = Vector3.DOWN
	for c: Vector3 in (flood.get(&"cells") as Dictionary).values():
		top = home * c if (home * c).y > top.y else top
	print("  %s höchster Punkt %s" % [n, top])
	_what_stops(xf, top)
	var keys := levels.keys()
	keys.sort()
	var text := keys.map(func(y: float) -> String: return "%d m: %d" % [y, levels[y]])
	print("  %s erreichbar (Höhe: Felder zu 12 cm) %s" % [n, ", ".join(text)])


## What the figure touches a little further on and higher than at [param top].
func _what_stops(xf: Transform3D, top: Vector3) -> void:
	var space := _modes.avatar.get_world_3d().direct_space_state
	var up := PhysicsRayQueryParameters3D.create(
		xf * (top + Vector3.UP * 0.3), xf * (top + Vector3.UP * 4.0)
	)
	up.hit_back_faces = true
	var roof := space.intersect_ray(up)
	if not roof.is_empty():
		var body := roof["collider"] as CollisionObject3D
		var owner_id := body.shape_find_owner(int(roof["shape"]))
		var shape := body.shape_owner_get_owner(owner_id) as Node
		var y: float = (xf.affine_inverse() * roof["position"]).y
		var faces := ((shape as CollisionShape3D).shape as ConcavePolygonShape3D).get_faces()
		var f := int(roof["face_index"]) * 3
		print("    darüber bei %.2f: %s" % [y, faces.slice(f, f + 3)])
	var ball := SphereShape3D.new()
	ball.radius = 0.29
	for d: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = ball
		q.transform = Transform3D(Basis(), xf * (top + d * 0.3 + Vector3.UP * 0.8))
		var hits := []
		for h: Dictionary in space.intersect_shape(q, 6):
			var node := h["collider"] as Node
			hits.append("%s/%s" % [node.get_parent().name, node.name])
		var home := xf.affine_inverse()
		var at := Array(space.collide_shape(q, 6)).map(
			func(p: Vector3) -> String: return str((home * p).snappedf(0.01))
		)
		var ray := PhysicsRayQueryParameters3D.create(
			q.transform.origin, q.transform.origin + Vector3.DOWN * 3.0
		)
		var ground := space.intersect_ray(ray)
		var y: Variant = null if ground.is_empty() else (home * ground["position"]).y
		print("    %s Boden %s trifft %s %s" % [d, y, hits, at.slice(0, 6)])


## Up to the rim and down again, standing in the cabin all the way.
func _aufzug() -> void:
	await _clock(NOON)
	var xf := _site("kuehlturm")
	var room := await _arrive(xf, "kraftwerk/kw_kuehlturm")
	if room == null or room.lifts.is_empty():
		_check(false, "Kühlturm hat einen Aufzug")
		return
	var hoist := room.lifts[0] as InteriorHoist
	_check(hoist != null, "Kabine fährt wirklich")
	var core := _host.server_core()
	print("  Server kennt %s, Anlage %s" % [core.get_meta(WorksDesk.COUNT, "nichts"), hoist.site])
	await _walk_to(xf * Vector3(0, 0, -36.0))
	await _wait(0.5)
	print("  drin %s, Innenraum %s" % [room.contains(_modes.avatar.position), room.model.inside])
	_stand(xf, Vector3(0, 1.05, 10.0))
	await _wait(1.0)
	print("  drin %s, Figur %s" % [room.contains(_modes.avatar.position), _here(xf)])
	await _walk_to(xf * Vector3(0, 0, 15.2))
	await _wait(1.5)
	for stop: int in [2, 1, 0]:
		await _walk_to(xf * Vector3(0, 0, 17.25))
		print("  Figur %s, Raum noch da %s" % [_here(xf), is_instance_valid(hoist)])
		if not is_instance_valid(hoist):
			_check(false, "Raum neu geladen, während die Figur darin steht")
			return
		_check(hoist.contains(_here(xf)), "in der Kabine %s" % _here(xf))
		var seen := _host.server_core().record(GameMessage.LOCAL_PLAYER)
		print(
			(
				"  Server sieht %s %.2f, Figur %s"
				% [seen.position, seen.height, _modes.avatar.position]
			)
		)
		hoist.call_to(stop)
		var jump := 0.0
		var last := _modes.avatar.position.y
		var from := Time.get_ticks_msec()
		var goal := xf.origin.y + float(hoist.stops[stop])
		while Time.get_ticks_msec() - from < 40000:
			await get_tree().process_frame
			jump = maxf(jump, absf(_modes.avatar.position.y - last))
			last = _modes.avatar.position.y
			if absf(last - goal) < 0.1 and hoist.is_open:
				break
		await _wait(0.8)
		var off := absf(_modes.avatar.position.y - goal)
		var secs := (Time.get_ticks_msec() - from) / 1000.0
		_check(off < 0.12, "Halt %d nach %.1f s, %.2f m daneben" % [stop, secs, off])
		var side := -1.0 if stop == 0 else 1.0
		await _walk_to(xf * Vector3(0, 0, 17.25 + side * 3.2))
		var at := _here(xf)
		var steady := absf(at.y - float(hoist.stops[stop])) < 0.15
		_check(steady and absf(at.z - 17.25) > 2.0, "ausgestiegen auf %s" % at)
		if stop > 0:
			await _walk_to(xf * Vector3(8.0, 0, 21.2 if stop == 2 else at.z))
			at = _here(xf)
			_check(absf(at.y - float(hoist.stops[stop])) < 0.15, "Rundgang trägt bei %s" % at)
			_modes.avatar.camera.make_current()
			await _wait(1.0)
			await _save("aufzug_halt_%d" % stop)
			await _walk_to(xf * Vector3(0, 0, 17.25 + side * 2.4))
			await _wait(1.0)


## A car rolls through both lanes; the boom must be up when it gets there and down behind it.
func _tor() -> void:
	var xf := _site("werkstor")
	var drive := get_tree().current_scene.get_node("DriveController") as DriveController
	var gates := _use.life.get_parent().find_child(WorksGates.NAME, true, false) as WorksGates
	if gates == null:
		gates = get_tree().current_scene.find_child(WorksGates.NAME, true, false) as WorksGates
	_check(gates != null and gates.gates.size() == 1, "Werktor hat Schranken")
	if gates == null or gates.gates.is_empty():
		return
	var booms: Array[ParkingBoom] = gates.gates[0]["booms"]
	_look(xf * Vector3(14, 6, -20), xf * Vector3(0, 1, 0))
	await _wait(3.0)
	_check(booms.all(func(b: ParkingBoom) -> bool: return b.opening() < 0.01), "Schranken unten")
	await _save("tor_zu")
	var from := xf * Vector3(5.05, 0, -24)
	var yaw := xf.basis.get_euler().y
	var own := drive.own.position
	var side := Vector3(cos(drive.own.physics.yaw), 0, -sin(drive.own.physics.yaw)) * 1.9
	_stand(Transform3D(Basis(), own - side), Vector3.ZERO)
	await _wait(3.0)
	print("  Auto %s, einsteigen %s" % [own, _modes.can_enter()])
	_press(KEY_E)
	await _wait(2.0)
	if drive.car != null:
		_use.client.jump_next = true
		_modes.put(Vector2(from.x, from.z), yaw, PlayerModeSwitch.Mode.AUTO)
		await _wait(2.0)
	var car := drive.car
	if car == null or _modes.mode != PlayerModeSwitch.Mode.AUTO:
		_check(false, "im Auto")
		return
	var most := 0.0
	var there := false
	for k: int in 1200:
		var p := xf.affine_inverse() * car.position
		most = maxf(most, booms.map(func(b: ParkingBoom) -> float: return b.opening()).max())
		if p.z > 12.0:
			there = true
			break
		if car.physics.speed < 4.0:
			Input.action_press("car_forward")
		else:
			Input.action_release("car_forward")
		if absf(p.z + 3.5) < 0.3 and k % 5 == 0:
			await _save("tor_auf")
		await get_tree().process_frame
	Input.action_release("car_forward")
	_check(there, "Auto durch das Tor, bei %s" % (xf.affine_inverse() * car.position))
	_check(most > 0.95, "Schranke ging auf (%.2f)" % most)
	await _wait(4.0)
	_check(booms.all(func(b: ParkingBoom) -> bool: return b.opening() < 0.01), "wieder unten")


func _bilder() -> void:
	var tower := _site("kuehlturm")
	var gate := _site("werkstor")
	_stand(gate, Vector3(0, 0, -30))
	var views := {
		"tor": [gate * Vector3(16, 2.2, -24), gate * Vector3(0, 5, 10)],
		"werk": [gate * Vector3(-30, 30, -60), gate * Vector3(60, 15, 190)],
		"strasse": [Vector3(60, 2.2, 8), gate * Vector3(70, 30, 180)],
		"fern": [Vector3(-600, 6, -400), tower * Vector3(0, 30, 0)],
	}
	for time: String in ["nacht", "schnee"]:
		await _clock(NIGHT if time == "nacht" else NOON)
		WeatherView.forced = "schnee" if time == "schnee" else ""
		await _wait(14.0 if time == "schnee" else 6.0)
		for v: String in views:
			var eye: Vector3 = views[v][0]
			_modes.avatar.visible = false
			_stand(Transform3D(Basis(), Vector3(eye.x, 0, eye.z)), Vector3.ZERO)
			_look(eye, views[v][1])
			await _wait(4.0)
			await _save("%s_%s" % [v, time])
	WeatherView.forced = ""
	_modes.avatar.visible = true


## Frame times near and far, with both towers and without them.
func _zeit() -> void:
	await _clock(NOON)
	var tower := _site("kuehlturm")
	var world := get_tree().current_scene
	var city := world.get_node("PixelViewport/SubViewport/Scene3D/Buildings") as Node3D
	var views := {
		"nah": [tower * Vector3(50, 3, -62), tower * Vector3(50, 40, 0)],
		"mitte": [tower * Vector3(50, 3, -170), tower * Vector3(50, 40, 0)],
		"fern": [tower * Vector3(-600, 6, -700), tower * Vector3(50, 40, 0)],
	}
	for v: String in views:
		var eye: Vector3 = views[v][0]
		_stand(Transform3D(Basis(), Vector3(eye.x, 0, eye.z)), Vector3.ZERO)
		_look(eye, views[v][1])
		await _wait(5.0)
		var full := await _frame_ms()
		var tris := RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
		)
		var hidden := city.find_children("*kuehlturm*", "", true, false)
		for n: Node in hidden:
			if n is Node3D:
				(n as Node3D).visible = false
		await _wait(0.5)
		var without := await _frame_ms()
		for n: Node in hidden:
			if n is Node3D:
				(n as Node3D).visible = true
		full = minf(full, await _frame_ms())
		var line := "  ZEIT %-6s mit %.2f ms, ohne Türme %.2f ms, %d Dreiecke, %d Knoten"
		print(line % [v, full, without, tris, hidden.size()])


func _press(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		Input.parse_input_event(event)


func _save(label: String) -> void:
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(OUT + label + ".png")
