extends "res://tools/dev/kraftwerk/kraftwerk_geraete_lauf.gd"
## Sequence for [code]ruine_probe.gd[/code].

const ALL: Array[String] = ["tueren", "wege", "geraete", "sitze", "raeume", "bilder", "zeit"]
const RUIN: Array[String] = [
	"reaktor", "kontrolle", "halle", "einlauf", "wachturm", "werkstor", "kuehlturm_1", "kuehlturm_2"
]
const SHOTS_DIR := "res://.tmp/shots/ruine/"
## Ways over the scaffolds, written by the model's own source: house -> list of ways.
const WAYS := "res://tools/dev/kraftwerk/ruine_wege.json"
## [name, model, eye, target].
const LOOKS: Array[Array] = [
	["leitwarte", "kontrolle", Vector3(3.2, 6.6, -1.6), Vector3(-10, 4.6, -5.5)],
	["halle_quer", "halle", Vector3(28.0, 6.0, 10.5), Vector3(-10, 2.5, -4.0)],
	["halle_dach", "halle", Vector3(-2.0, 2.0, 6.0), Vector3(-5.0, 14.0, -8.0)],
	["reaktor_saal", "reaktor", Vector3(-3.5, 10.2, 3.6), Vector3(4, 12.0, -14.0)],
	["reaktor_loch", "reaktor", Vector3(-4.0, 9.8, -4.0), Vector3(6, 30.0, -14.0)],
	["einlauf", "einlauf", Vector3(-10.0, 2.0, 5.0), Vector3(6, 1.0, 1.0)],
	["turm1_innen", "kuehlturm_1", Vector3(3.0, 2.8, -20.0), Vector3(0, 30, 12)],
	["turm2_innen", "kuehlturm_2", Vector3(3.0, 2.8, -20.0), Vector3(0, 14, 12)],
]


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOTS_DIR))
	if not (await _boot() or await _boot()):
		print("RUINE ERGEBNIS FEHLER: Welt nicht bereit")
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_cam.fov = 62.0
	_cam.far = 3000.0
	_use.life.add_child(_cam)
	_hud(false)
	_host.server_core().clock.weather["manuell"] = {"lage": "klar", "ab": 0.0, "bis": -1.0}
	var only := Array(OS.get_cmdline_user_args()).filter(ALL.has)
	for part: String in ALL:
		if only.is_empty() or part in only:
			print("== " + part)
			await call("_" + part)
	print("RUINE ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


func _site(model: String) -> Transform3D:
	return super._site("ruine_" + model)


func _houses() -> Array:
	var chosen := Array(OS.get_cmdline_user_args()).filter(RUIN.has)
	return RUIN if chosen.is_empty() else chosen


func _save(label: String) -> void:
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(SHOTS_DIR + label + ".png")


## In at every door on foot, and how far one gets from there.
func _tueren() -> void:
	await _clock(NOON)
	var catalog := InteriorCatalog.load_file()
	for n: String in _houses():
		var xf := _site(n)
		var key := "ruine/ruine_" + n
		for d: Dictionary in catalog.entry(key).get("tueren", []):
			var out: Vector3 = d["richtung"]
			var door: Vector3 = d["pos"]
			_stand(xf, door + out * 2.5)
			if await _load_room(xf) == null:
				_check(false, "%s: Innenraum lädt" % n)
				continue
			_stand(xf, door + out * 1.5)
			await _wait(0.5)
			await _walk_to(xf * (door - out * 1.6))
			var deep := (door - _here(xf)).dot(out)
			_check(deep > 1.2, "%s: durch die Tür %s, %s" % [n, d.get("name", ""), _here(xf)])
			_modes.avatar.camera.make_current()
			await _wait(0.6)
			await _save("tuer_%s_%s" % [n, d.get("name", "")])
			_flood(xf, n)


## Flood on foot from here: levels, and whether the feet of all scaffold ways are reached.
func _flood(xf: Transform3D, n: String) -> void:
	var flood: RefCounted = (load("res://tools/dev/innenraum/innen_flut.gd") as GDScript).new(0.25)
	flood.set(&"limit", 600000)
	var home := xf.affine_inverse()
	var box := BuildingAssets.rect("ruine/ruine_" + n)
	var inside := func(q: Vector3) -> bool:
		var p := home * q
		return box.has_point(Vector2(p.x, p.z))
	var from: Array[Vector3] = [_modes.avatar.position]
	flood.call(&"fill", _modes.avatar.get_world_3d().direct_space_state, from, inside)
	var levels := {}
	var cells: Array = (flood.get(&"cells") as Dictionary).values().map(
		func(c: Vector3) -> Vector3: return home * c
	)
	for c: Vector3 in cells:
		levels[roundi(c.y)] = int(levels.get(roundi(c.y), 0)) + 1
	var keys := levels.keys()
	keys.sort()
	var text := keys.map(func(y: int) -> String: return "%d m: %d" % [y, levels[y]])
	print("  %s erreichbar (Felder zu 25 cm) %s" % [n, ", ".join(text)])
	for way: Array in _ways("ruine_" + n):
		var foot := WorksState.vec(way[0])
		var near := INF
		for c: Vector3 in cells:
			near = minf(near, c.distance_to(foot))
		_check(near < 0.6, "%s: Fuß des Gerüsts %s zu Fuß erreicht (%.2f m)" % [n, foot, near])


func _ways(key: String) -> Array:
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(WAYS))
	return all.get(key, [])


## Up every scaffold step by step and out at the top, then down again.
func _wege() -> void:
	await _clock(NOON)
	var chosen := Array(OS.get_cmdline_user_args()).filter(RUIN.has)
	for n: String in ["schutzbau"] + RUIN if chosen.is_empty() else chosen:
		var ways := _ways("ruine_" + n)
		if ways.is_empty():
			continue
		var xf := _site(n)
		if n != "schutzbau":
			await _go_in(xf, "ruine/ruine_" + n)
		for w: int in ways.size():
			var way: Array = (ways[w] as Array).map(WorksState.vec)
			_stand(xf, (way[0] as Vector3) + Vector3.UP * 0.1)
			await _wait(1.5)
			await _follow(xf, way, "%s Weg %d hinauf" % [n, w + 1])
			_modes.avatar.camera.make_current()
			await _wait(1.0)
			await _save("oben_%s_%d" % [n, w + 1])
			way.reverse()
			await _follow(xf, way, "%s Weg %d hinab" % [n, w + 1])


## Through the first door on foot: only then the outline of the house gives way.
func _go_in(xf: Transform3D, key: String) -> void:
	var door: Dictionary = InteriorCatalog.load_file().entry(key)["tueren"][0]
	await _arrive(xf, key)
	_stand(xf, (door["pos"] as Vector3) + (door["richtung"] as Vector3) * 1.5)
	await _wait(0.5)
	await _walk_to(xf * ((door["pos"] as Vector3) - (door["richtung"] as Vector3) * 1.6))
	await _wait(1.0)


## At the speed of a player, so that the server accepts every step.
func _walk_to(goal: Vector3) -> void:
	var av := _modes.avatar
	av.set_physics_process(false)
	var still := 0
	while still < 40:
		var way := Vector2(goal.x - av.position.x, goal.z - av.position.z)
		if way.length() < 0.08:
			break
		var before := av.position
		av.step(1.0 / Engine.physics_ticks_per_second, way.normalized(), way.length() > 1.0)
		still = still + 1 if av.position.distance_to(before) < 0.005 else 0
		await get_tree().physics_frame
	av.set_physics_process(true)


func _follow(xf: Transform3D, way: Array, label: String) -> void:
	var lost := 0
	for p: Vector3 in way:
		await _walk_to(xf * p)
		var off := _here(xf).distance_to(p)
		if off > 0.6:
			lost += 1
			print("  %s: %.2f m neben %s, Figur %s" % [label, off, p, _here(xf)])
			break
	_check(lost == 0, "%s, Ende %s" % [label, _here(xf)])


func _geraete() -> void:
	await _clock(NOON)
	var use := get_tree().current_scene.get_node("WorksUse") as WorksUse
	_check(use.machines != null and not use.machines.machines.is_empty(), "Geräte auf der Karte")
	for n: String in _houses():
		var xf := _site(n)
		var key := "ruine/ruine_" + n
		if WorksState.plans(key).is_empty():
			continue
		await _go_in(xf, key)
		for m: WorksMachines.Machine in use.machines.machines:
			if m.key == key and m.place.origin.distance_to(xf.origin) < 1.0:
				await _work(use, xf, m)


## Sits down on the first free seat of each house that has some and gets up again.
func _sitze() -> void:
	await _clock(NOON)
	for v: NightVenues.Venue in _use.venues.list:
		if not v.model.begins_with("ruine/") or v.stands.is_empty():
			continue
		await _go_in(v.xf, v.model)
		var done := false
		for i: int in mini(v.stands.size(), 8):
			_stand(v.xf, (v.stands[i]["pos"] as Vector3) + Vector3.UP * 0.1)
			await _wait(1.0)
			_press(KEY_F)
			await _wait(1.5)
			if _use.is_seated():
				done = true
				await _save("sitz_" + v.model.get_file())
				_use.escape_close()
				await _wait(0.8)
				break
		_check(done, "%s: hingesetzt (%d Plätze)" % [v.model, v.stands.size()])


func _raeume() -> void:
	await _clock(NOON)
	for r: Array in LOOKS:
		var xf := _site(r[1])
		if _here(xf).length() > 60.0 or _room(xf) == null:
			await _go_in(xf, "ruine/ruine_" + str(r[1]))
		_stand(xf, r[2] - Vector3.UP * 1.6)
		_modes.avatar.visible = false
		_look(xf * (r[2] as Vector3), xf * (r[3] as Vector3))
		await _wait(3.0)
		await _save("raum_" + str(r[0]))
	_modes.avatar.visible = true


func _bilder() -> void:
	var one := _site("kuehlturm_1")
	var gate := _site("werkstor")
	var hall := _site("halle")
	var dome := _site("reaktor")
	var views := {
		"tor": [gate * Vector3(16, 2.2, -24), gate * Vector3(0, 5, 10)],
		"werk": [gate * Vector3(-30, 30, -60), gate * Vector3(60, 15, 190)],
		"tuerme": [one * Vector3(50, 4, -110), one * Vector3(55, 35, 0)],
		"reaktor": [dome * Vector3(-46, 14, -48), dome * Vector3(0, 16, 0)],
		"schutzbau": [dome * Vector3(-52, 24, -118), dome * Vector3(0, 20, 0)],
		"schutzbau_mitte": [dome * Vector3(-90, 40, -190), dome * Vector3(0, 20, 0)],
		"schutzbau_innen": [dome * Vector3(40, 4, -30), dome * Vector3(-20, 28, 10)],
		"schutzbau_steg": [dome * Vector3(25.4, 14.2, -21), dome * Vector3(-30, 24, 24)],
		"halle": [hall * Vector3(-30, 26, -44), hall * Vector3(0, 8, 0)],
		"kontrolle": [gate * Vector3(28, 3, 70), _site("kontrolle") * Vector3(4, 6, 0)],
		"einlauf": [_site("einlauf") * Vector3(20, 6, -22), _site("einlauf") * Vector3(0, 1, 0)],
		"fern": [Vector3(-600, 6, -400), one * Vector3(0, 30, 0)],
	}
	for time: String in ["tag", "nacht", "schnee"]:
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


## Frame times with the ruin and without it.
func _zeit() -> void:
	await _clock(NOON)
	var one := _site("kuehlturm_1")
	var city := (
		get_tree().current_scene.get_node("PixelViewport/SubViewport/Scene3D/Buildings") as Node3D
	)
	for far: int in [62, 170, 900]:
		var eye := one * Vector3(50, 3, -far)
		_stand(Transform3D(Basis(), Vector3(eye.x, 0, eye.z)), Vector3.ZERO)
		_look(eye, one * Vector3(50, 25, 0))
		await _wait(5.0)
		for part: String in ["ruine", "schutzbau"]:
			var hidden := city.find_children("*%s*" % part, "Node3D", true, false)
			var sums := [0.0, 0.0]
			for turn: int in 6:
				for n: Node3D in hidden:
					n.visible = turn % 2 == 0
				await _wait(0.5)
				sums[turn % 2] += await _frame_ms() / 3.0
			for n: Node3D in hidden:
				n.visible = true
			var line := "  ZEIT %d m mit %.2f ms, ohne %s %.2f ms, %d Knoten"
			print(line % [far, sums[0], part, sums[1], hidden.size()])
