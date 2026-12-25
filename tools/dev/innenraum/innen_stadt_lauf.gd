extends Node
## Sequence for [code]innen_stadt.gd[/code]: real figure, real walk action.

const FLOOD := preload("res://tools/dev/innenraum/innen_flut.gd")

var _frames := PackedFloat32Array()
## Frame times (ms) per phase name, for the mean and the 95th percentile.
var _by_phase := {}
var _frame_t := 0
var _modes: PlayerModeSwitch = null
var _game: InteriorGame = null
var _pictures := false
var _phase := ""
var _catalog: InteriorCatalog = null


func start(args: PackedStringArray) -> void:
	_pictures = args.has("--bilder")
	var only: PackedStringArray = []
	for a: String in args:
		if a.begins_with("--nur="):
			only = a.trim_prefix("--nur=").split(",")
	if not await _boot():
		print("INNEN STADT ERGEBNIS FEHLER: Welt nicht bereit")
		return
	_catalog = _game.streamer.loader.catalog
	if args.has("--ohne-innen"):
		_game.streamer.loader.catalog = InteriorCatalog.new()  # baseline: nothing is loaded
	var first := {}
	for i: int in _game.site_count():
		var key := _game.streamer.site_key(i)
		var list: Array = first.get_or_add(key, [])
		list.append(i)
	print("Gebäude in der Stadt: %d, Modelle: %d" % [_game.site_count(), first.size()])
	var keys := first.keys()
	keys.sort()
	await _wait(15.0)  # the world settles (streaming, shaders)
	var worst := 0.0
	var ok := 0
	var total := 0
	for key: String in keys:
		if not only.is_empty() and not only.has(key.get_file()):
			continue
		total += 1
		# A single copy can be blocked from outside (neighbour, furniture): try three.
		var r := {}
		for n: int in mini((first[key] as Array).size(), 3):
			r = await _visit(key, first[key][n])
			if r["ok"]:
				break
			print("Versuch %d bei %s ging nicht" % [n + 1, key])
		ok += int(r["ok"])
		worst = maxf(worst, r["ms"])
		print("STADT | %s | %s" % [key, r["text"]])
	print("INNEN STADT ERGEBNIS %d/%d betreten und verlassen, max %.1f ms" % [ok, total, worst])


func _boot() -> bool:
	for i: int in 6000:
		await get_tree().process_frame
		var w := get_tree().current_scene
		if w == null or not w.has_node("InteriorGame") or WorldLoadScreen.is_active() or i < 300:
			continue
		_modes = w.get_node("PlayerModeSwitch") as PlayerModeSwitch
		_game = w.get_node("InteriorGame") as InteriorGame
		if _modes.avatar != null and _game.site_count() > 0:
			return true
		if i % 200 == 0:
			_modes.put(Vector2(0, 0), 0.0, 1)
	return false


func _visit(key: String, site: int) -> Dictionary:
	var s := _game.streamer
	var door := s.door_world(site)
	var out := s.door_outward(site)
	# Behind the front of the building, so recessed doors are approached from outside.
	var entry := _catalog.entry(key)
	var box := BuildingAssets.rect(key)
	var deep := maxf((entry["tueren"][0]["pos"] as Vector3).z - box.position.y, 0.0)
	var from := door + out * (deep + 5.0)
	_modes.put(Vector2(from.x, from.z), atan2(-out.x, -out.z), 1)
	s.loader.drop_model(key)
	await _wait(1.2)
	_frames = PackedFloat32Array()
	_phase = key.get_file() + " annähern"
	await _go(door + out * 2.5)
	await _until(func() -> bool: return s.room_of(site) != null)
	await _shot(key, "aussen")
	_phase = key.get_file() + " eintreten"
	await _go(door - out * 1.4)
	await _wait(0.4)
	var inside := str(_game.place.get("gebaeude", "")) == InteriorGame.site_id(key, _xf(site))
	# Really through the door, not only within the outline of the building.
	var past := INF
	if s.room_of(site) != null:
		var local := s.room_of(site).to_local(_modes.avatar.position)
		for d: Dictionary in entry["tueren"]:
			past = (local - (d["pos"] as Vector3)).dot(d["richtung"])
			break
	if past > -0.5:
		print("DAVOR %s %.2f m vor der Tür" % [key, past])
	inside = inside and past <= -0.5
	await _shot(key, "innen")
	var room := s.room_of(site)
	if not inside and room != null:
		var local := room.to_local(_modes.avatar.position)
		var doors: Array = _catalog.entry(key)["tueren"]
		print(
			(
				"HÄNGT %s lokal %s Tür %s Kasten %s"
				% [key, local.snapped(Vector3.ONE * 0.01), doors[0]["pos"], room.model.bounds]
			)
		)
	var info := "kein Raum"
	var floors := ""
	if room != null:
		var av := _modes.avatar
		var flood := FLOOD.new()
		var starts: Array[Vector3] = [av.position]
		flood.fill(av.get_world_3d().direct_space_state, starts, room.contains)
		_frame_t = 0  # the flood fill is the tool's own cost
		info = "%d Zellen, %.1f m hoch" % [flood.cells.size(), flood.top(av.position.y)]
		floors = "%d Etagen, %d Aufzug" % [room.floors(), room.lift_count()]
		if room.lift_count() > 0 and room.floors() > 1:
			floors += await _ride(key, site, room)
	_phase = key.get_file() + " verlassen"
	await _go(door - out * 1.2)
	await _go(door + out * (deep + 3.0))
	await _wait(0.3)
	var left := _game.place.is_empty()
	if inside and not left:
		var at := s.room_of(site).to_local(_modes.avatar.position)
		print("BLEIBT %s lokal %s Ort %s" % [key, at.snapped(Vector3.ONE * 0.01), _game.place])
	var ms := 0.0
	var slow := 0
	for f: float in _frames:
		ms = maxf(ms, f)
		slow += int(f > 33.0)
	_print_phases(key)
	var good := inside and left
	var text := (
		"%s | rein %s raus %s | %s | %s | max %.1f ms, %d > 33"
		% ["ok" if good else "FEHLER", inside, left, info, floors, ms, slow]
	)
	return {"ok": good, "ms": ms, "text": text}


## One line per phase of [param key]: frames, mean, 95th percentile and max (ms).
func _print_phases(key: String) -> void:
	for phase: String in _by_phase:
		var f: Array = _by_phase[phase]
		if not phase.begins_with(key.get_file()) or f.is_empty():
			continue
		f.sort()
		var sum := 0.0
		for v: float in f:
			sum += v
		print(
			(
				"PHASE %s | %d Bilder | Mittel %.1f ms | p95 %.1f ms | max %.1f ms"
				% [phase, f.size(), sum / f.size(), f[int(f.size() * 0.95)], f[-1]]
			)
		)
	_by_phase.clear()


## Rides to the top floor and back (from the cabin).
func _ride(key: String, site: int, room: InteriorRoom) -> String:
	_phase = key.get_file() + " Aufzug"
	var av := _modes.avatar
	var back := av.position
	av.position = room.to_global(room.lift_point(0))
	await _wait(0.2)
	var target := room.floors() - 1
	_game.streamer.ride_lift(site, 0, target, av)
	await _until(func() -> bool: return not _game.streamer.is_riding())
	await _wait(0.8)
	await _shot(key, "oben")
	var there := room.current_floor == target
	var stock := int(_game.place.get("stock", -1))
	_game.streamer.ride_lift(site, 0, 0, av)
	await _until(func() -> bool: return not _game.streamer.is_riding())
	await _wait(0.6)
	av.position = back
	return ", Fahrt %s (Stock %d)" % ["ok" if there else "FEHLER", stock]


func _xf(site: int) -> Transform3D:
	return _game.streamer.site_transform(site)


func _go(goal: Vector3) -> void:
	var t_end := Time.get_ticks_msec() + 8000
	var av := _modes.avatar
	var best := INF
	var since := Time.get_ticks_msec()
	while Time.get_ticks_msec() < t_end:
		var d := goal - av.position
		var left := Vector2(d.x, d.z).length()
		if left < 0.35 or Time.get_ticks_msec() - since > 1200:
			break
		if left < best - 0.05:
			best = left
			since = Time.get_ticks_msec()
		av.camera.yaw = atan2(d.x, d.z)
		Input.action_press("move_forward")
		await get_tree().physics_frame
	Input.action_release("move_forward")


func _until(done: Callable) -> void:
	var t_end := Time.get_ticks_msec() + 12000
	while not done.call() and Time.get_ticks_msec() < t_end:
		await get_tree().process_frame


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _frame_t > 0:
		_frames.append((now - _frame_t) / 1000.0)
		(_by_phase.get_or_add(_phase, []) as Array).append((now - _frame_t) / 1000.0)
		if now - _frame_t > 33000 and _game != null:
			var s := _game.streamer
			print(
				(
					"LANGSAM %.1f ms %s lädt %s Räume %d Fahrt %s Ort %s"
					% [
						(now - _frame_t) / 1000.0,
						_phase,
						s.loader.is_busy(),
						s.loaded().size(),
						s.is_riding(),
						_game.place
					]
				)
			)
	_frame_t = now


func _shot(key: String, label: String) -> void:
	if not _pictures:
		return
	await get_tree().process_frame
	await get_tree().process_frame
	var image := get_tree().root.get_texture().get_image()
	image.save_png("user://innen_stadt/%s_%s.png" % [key.get_file(), label])
	_frame_t = 0


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
