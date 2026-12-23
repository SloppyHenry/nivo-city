extends Node
## Sequence for [code]bewegung_spiel.gd[/code].

const FLOOD := preload("res://tools/dev/innenraum/innen_flut.gd")
const TOWER := "hochhaeuser/mt_wohn"
const SHOP := "innen/gastro/pommesbude"
const OLD_TOWN := "altstadt/"

var _modes: PlayerModeSwitch = null
var _game: InteriorGame = null
var _bad := 0


func start(parts: PackedStringArray) -> bool:
	if not await _boot():
		print("BEWEGUNG SPIEL ERGEBNIS FEHLER: Welt nicht bereit")
		return false
	if parts.has("lift"):
		await _lift()
	if parts.has("treppe"):
		await _explore(_site_of(OLD_TOWN, 3), "treppe")
	if parts.has("wohnung"):
		await _apartment()
	if parts.has("bude"):
		await _explore(_site_of(SHOP, 0), "bude")
	print("BEWEGUNG SPIEL ERGEBNIS ", "ok" if _bad == 0 else "%d Fehler" % _bad)
	return _bad == 0


func _boot() -> bool:
	for i: int in 6000:
		await get_tree().process_frame
		var w := get_tree().current_scene
		if w == null or not w.has_node("InteriorGame"):
			continue
		_modes = w.get_node("PlayerModeSwitch") as PlayerModeSwitch
		_game = w.get_node("InteriorGame") as InteriorGame
		if not WorldLoadScreen.is_active() and i > 200 and _site_of(TOWER, 0) >= 0:
			return true
	return false


## First building whose key starts with [param prefix] and that has [param levels] by stairs.
func _site_of(prefix: String, levels: int) -> int:
	var cat := InteriorCatalog.load_file()
	for i: int in _game.site_count():
		var key := _game.streamer.site_key(i)
		if not key.begins_with(prefix) or not cat.has(key):
			continue
		if levels == 0 or bool(cat.entry(key).get("ganz", false)):
			return i
	return -1


## Puts the figure in front of the door of [param site] and walks in.
func _enter(site: int, label: String) -> InteriorRoom:
	var s := _game.streamer
	var door := s.door_world(site)
	var out := s.door_outward(site)
	_modes.put(Vector2(door.x + out.x * 3.0, door.z + out.z * 3.0), atan2(-out.x, -out.z), 1)
	await _until(func() -> bool: return s.room_of(site) != null)
	await _wait(1.0)
	await _go(door + out * 1.6)
	var arrived := await _go(door - out * 1.5)
	if not arrived:
		_where(label, door, out)
	print("%s: %s, hinein %s" % [label, s.site_key(site), arrived])
	_bad += int(not arrived)
	await _shot(label + "_1_innen")
	return s.room_of(site)


func _where(label: String, door: Vector3, out: Vector3) -> void:
	var p := _modes.avatar.global_position
	var space := _modes.avatar.get_world_3d().direct_space_state
	var rel := p - door
	print(
		(
			"%s: steht bei %s, vor der Tür %.2f seitlich %.2f, innen %s, frei %.3f"
			% [
				label,
				p.snapped(Vector3.ONE * 0.01),
				rel.dot(out),
				rel.dot(out.cross(Vector3.UP)),
				_modes.avatar.blocker.call(p, p) != null,
				InteriorWalk.fit(space, p)
			]
		)
	)


## Holds one direction from beside the elevator door: only gliding gets the figure in.
func _lift() -> void:
	var site := _site_of(TOWER, 0)
	var room := await _enter(site, "lift")
	if room == null or room.lifts.is_empty():
		_bad += 1
		return
	var lift := room.lifts[0]
	var av := _modes.avatar
	for side: float in [-0.35, 0.35]:
		for lean: float in [0.0, 0.25]:
			for run: bool in [false, true]:
				av.position = _before(lift, side)
				await _wait(0.9)
				var way := lift.global_basis * Vector3(-signf(side) * lean, 0, 1).normalized()
				var inside := await _hold(
					way, run, 2.5, func() -> bool: return lift.contains(room.to_local(av.position))
				)
				print(
					"lift: seitlich %.2f schräg %.2f rennen %s drin %s" % [side, lean, run, inside]
				)
				_bad += int(not inside)
				if not inside:
					var p := lift.to_local(av.global_position).snapped(Vector3.ONE * 0.01)
					var space := av.get_world_3d().direct_space_state
					print(
						"  in der Kabine gemessen ",
						p,
						" frei ",
						InteriorWalk.fit(space, av.position),
						" offen ",
						lift.is_open,
						" Kabinen ",
						room.lifts.size()
					)
				if side > 0.0 and lean > 0.0 and run:
					await _shot("lift_2_kabine")


## Free spot in the hallway in front of the elevator door, [param side] m beside its middle.
func _before(lift: InteriorLift, side: float) -> Vector3:
	var space := lift.get_world_3d().direct_space_state
	var out := lift.to_global(Vector3(side, 0.0, -InteriorLift.FRONT - 1.0))
	for away: float in [1.3, 1.0, 0.8, 0.6]:
		var p := lift.to_global(Vector3(side, 0.0, -InteriorLift.FRONT - away))
		var y: Variant = InteriorBody.floor_at(space, p, p.y)
		if y != null and InteriorWalk.fit(space, Vector3(p.x, y, p.z)) >= InteriorBody.RADIUS:
			return Vector3(p.x, y, p.z)
	print("lift: kein freier Platz vor der Kabine bei ", side)
	return out


func _explore(site: int, label: String) -> void:
	if site < 0:
		print(label, ": building not in the city")
		_bad += 1
		return
	var room := await _enter(site, label)
	if room != null:
		var bounds := room.model.bounds.grow(-0.3)
		await _tour(
			label,
			func(p: Vector3) -> bool: return bounds.has_point(room.to_local(p) + Vector3.UP * 0.6)
		)
	var out := _game.streamer.door_outward(site)
	_bad += int(not await _go(_game.streamer.door_world(site) - out * 1.0))
	var outside := await _go(_game.streamer.door_world(site) + out * 3.0)
	print("%s: hinaus %s" % [label, outside])
	_bad += int(not outside)


## The player's own apartment: rooms, furniture, back to the door.
func _apartment() -> void:
	var site := _site_of(TOWER, 0)
	var door := _game.streamer.door_world(site)
	_modes.put(Vector2(door.x, door.z), 0.0, 1)
	await _wait(1.5)
	_game.home.start_in(_modes.avatar, site, _game._ids[site])
	var home := _game.home
	await _until(func() -> bool: return home.is_inside() and not home.busy)
	await _wait(1.5)
	if not home.is_inside():
		print("wohnung: nicht hineingekommen")
		_bad += 1
		return
	await _shot("wohnung_1_innen")
	var room := home.room()
	var bounds := room.model.bounds.grow(-0.2)
	await _tour(
		"wohnung",
		func(p: Vector3) -> bool: return bounds.has_point(room.to_local(p) + Vector3.UP * 0.6)
	)


## Walks from here to the highest or farthest spot and back, walking and running.
func _tour(label: String, box: Callable) -> void:
	var av := _modes.avatar
	var from := av.global_position
	var flood := FLOOD.new(0.125)
	flood.fill(av.get_world_3d().direct_space_state, [from] as Array[Vector3], box)
	var goal := Vector3i.ZERO
	var best := -INF
	for k: Vector3i in flood.cells:
		var p: Vector3 = flood.cells[k]
		var worth := (p.y - from.y) * 100.0 + Vector2(p.x - from.x, p.z - from.z).length()
		if worth > best:
			best = worth
			goal = k
	var way := flood.path(goal)
	var back := way.duplicate()
	back.reverse()
	for run: bool in [false, true]:
		for up: bool in [true, false]:
			var r := await _follow(way if up else back as Array[Vector3], run)
			print(
				"%s: %s %s %s" % [label, "rennen" if run else "gehen", "hin" if up else "zurück", r]
			)
			_bad += int(not r["da"] or r["ruck_kamera"] > (0.15 if run else 0.12))
			if up:
				await _shot("%s_2_%s" % [label, "rennen" if run else "gehen"])


## {da, sekunden, steht (frames), ruck_figur, ruck_kamera (largest height change per frame)}.
func _follow(way: Array[Vector3], run: bool) -> Dictionary:
	var av := _modes.avatar
	var out := {"da": false, "steht": 0, "ruck_figur": 0.0, "ruck_kamera": 0.0, "hoehe": 0.0}
	var i := 0
	var t0 := Time.get_ticks_msec()
	var limit := t0 + 20000 + way.size() * 300
	var eye := av.position.y + av.stairs.offset
	while Time.get_ticks_msec() < limit:
		while i < way.size() - 1 and _flat(way[i] - av.global_position) < 0.25:
			i += 1
		var to := way[i] - av.global_position
		if i == way.size() - 1 and _flat(to) < 0.35:
			out["da"] = absf(to.y) < 0.6
			break
		var before := av.position
		_press(to, run)
		await get_tree().physics_frame
		var now := av.position.y + av.stairs.offset
		out["steht"] += int(_flat(av.position - before) < 0.002)
		out["ruck_figur"] = maxf(out["ruck_figur"], absf(av.position.y - before.y))
		out["ruck_kamera"] = maxf(out["ruck_kamera"], absf(now - eye))
		eye = now
	_release()
	out["hoehe"] = snappedf(av.global_position.y - way[0].y, 0.01)
	out["sekunden"] = (Time.get_ticks_msec() - t0) / 1000.0
	if not out["da"]:
		out["bei"] = av.global_position.snapped(Vector3.ONE * 0.01)
	return out


func _hold(way: Vector3, run: bool, seconds: float, done: Callable) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end and not done.call():
		_press(way, run)
		await get_tree().physics_frame
	_release()
	return done.call()


func _go(goal: Vector3) -> bool:
	return await _hold_to(goal, 15.0)


func _hold_to(goal: Vector3, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		var to := goal - _modes.avatar.global_position
		if _flat(to) < 0.35:
			break
		_press(to, false)
		await get_tree().physics_frame
	_release()
	return _flat(goal - _modes.avatar.global_position) < 0.4


func _press(way: Vector3, run: bool) -> void:
	_modes.avatar.camera.yaw = atan2(way.x, way.z)
	Input.action_press("move_forward")
	if run:
		Input.action_press("avatar_run")


func _release() -> void:
	Input.action_release("move_forward")
	Input.action_release("avatar_run")


func _until(done: Callable) -> void:
	var end := Time.get_ticks_msec() + 20000
	while not done.call() and Time.get_ticks_msec() < end:
		await get_tree().process_frame


func _shot(label: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png("user://bewegung_spiel/%s.png" % label)


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()
