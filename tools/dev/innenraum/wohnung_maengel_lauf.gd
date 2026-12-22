extends Node
## Sequence for [code]wohnung_maengel.gd[/code].

## The revolving door nearest to this spot is used (hotel of the feedback pictures).
const DOOR_AT := Vector2(169.0, 434.0)
## One house of each kind: tower with hallways, detached house, old town block.
const HOUSES: Array[String] = ["hochhaeuser/", "haeuser/", "altstadt/"]
const SHOTS := "res://.gyro_tmp/shots/wohnung_maengel/%s.png"

var _modes: PlayerModeSwitch = null
var _game: InteriorGame = null
var _cam := Camera3D.new()


func start() -> void:
	if not await _boot():
		print("WOHNUNG MAENGEL ERGEBNIS FEHLER: Welt nicht bereit")
		return
	_cam.fov = 70.0
	_game.streamer.get_parent().add_child(_cam)
	for group: String in HOUSES:
		await _home(group)
	await _hotel()
	print("WOHNUNG MAENGEL ERGEBNIS fertig")


## Game start at home in a house of [param group], a look around, and out of the door.
func _home(group: String) -> void:
	var site := _nearest(func(key: String) -> bool: return key.begins_with(group))
	if site < 0:
		print("Wohnung: kein Haus ", group)
		return
	var label := "w_" + group.trim_suffix("/")
	var home := _game.home
	var s := _game.streamer
	var at := s.door_world(site) + s.door_outward(site) * 1.5
	_modes.put(Vector2(at.x, at.z), 0.0, 1)
	await _wait(0.3)
	_game.enter_saved({"gebaeude": "wohnung:", "stock": 0, "haus": _game._ids[site]})
	if not await _until(func() -> bool: return home.is_inside() and not home.busy):
		print("Wohnung ", _game._ids[site], ": nicht geöffnet")
		return
	await _wait(1.5)
	var r := home.room()
	var y := snappedf(r.global_position.y, 0.1)
	print("Wohnung ", _game._ids[site], ": ", home.model_key, " y ", y)
	var door := r.door_point()
	var rein := -r.door_outward()
	var depth := absf(door.z) * 2.0
	var eye := door + rein * 0.5 + Vector3.UP * 1.9
	await _view(r, eye, door + rein * depth + Vector3(0.0 - door.x, 1.2, 0.0), label + "_1_fenster")
	var back := Vector3(-door.x * 0.6, 2.0, -door.z - 0.5)
	await _view(r, back, Vector3(door.x * 0.5, 0.9, door.z), label + "_2_zur_tuer")
	await _view(r, Vector3(0, 1.7, 0.4), Vector3(-signf(door.x) * 2.0, 1.3, 2.4), label + "_3_bad")
	await _view(
		r, Vector3(0, 1.6, -door.z - 1.0), Vector3(0, 1.6, -door.z + 9.0), label + "_4_blick"
	)
	_modes.avatar.global_position = r.to_global(door + rein * 0.8 + Vector3.UP * 0.1)
	home.leave(_modes.avatar, home.entrance_door(_modes.avatar.global_position))
	await _until(func() -> bool: return not home.is_inside() and not home.busy)
	await _wait(1.0)
	var here := _modes.avatar.global_position
	var again := home.at_flat_door(site, _game._ids[site], here)
	print("  verlassen: Ort ", _game.place, " y ", snappedf(here.y, 0.1), " eigene Tür ", again)
	_modes.avatar.camera.make_current()
	await _shot(label + "_5_draussen")


func _hotel() -> void:
	var site := _nearest(func(key: String) -> bool: return RevolvingDoors.parts(key) != null)
	if site < 0:
		print("Hotel: keins mit Drehtür")
		return
	var s := _game.streamer
	var door := s.door_world(site)
	var out := s.door_outward(site)
	print("Hotel: ", _game._ids[site], " Tür ", door.snapped(Vector3.ONE * 0.1))
	var from := door + out * 4.0
	_modes.put(Vector2(from.x, from.z), atan2(-out.x, -out.z), 1)
	await _until(func() -> bool: return s.room_of(site) != null)
	await _wait(1.0)
	_place_cam(door + out * 6.0 + Vector3.UP * 2.2, door + Vector3.UP * 1.3)
	await _shot("h1_drehtuer")
	await _walk(door, out, -out, "h2_in_der_tuer")
	await _shot("h3_drinnen")
	var r := s.room_of(site)
	if r != null and r.lift_count() > 0:
		await _lifts(r)
	from = door - out * 3.0
	_modes.avatar.global_position = Vector3(from.x, _modes.avatar.global_position.y, from.z)
	await _wait(0.5)
	await _walk(door, out, out, "")


## Holds "forward" along [param dir] until 3 m past the door (at most 20 s): prints the time,
## the biggest step of one frame and how close a wing came to the figure's middle.
func _walk(door: Vector3, out: Vector3, dir: Vector3, label: String) -> void:
	var av := _modes.avatar
	var goal := door + dir * 3.0
	var t0 := Time.get_ticks_msec()
	var last := av.global_position
	var jump := 0.0
	var gap := INF
	var shot := label.is_empty()
	while Time.get_ticks_msec() - t0 < 20000 and (goal - av.global_position).dot(dir) > 0.0:
		av.camera.yaw = atan2(dir.x, dir.z)
		Input.action_press("move_forward")
		await get_tree().physics_frame
		jump = maxf(jump, last.distance_to(av.global_position))
		last = av.global_position
		gap = minf(gap, _wing_gap(last))
		if not shot and absf((last - door).dot(out)) < 0.6:
			shot = true
			await _shot(label)
	Input.action_release("move_forward")
	var way := snappedf((av.global_position - door).dot(dir), 0.1)
	var sec := (Time.get_ticks_msec() - t0) / 1000.0
	print("Hotel: %.1f s, %.1f m hinter der Tür, Schritt max %.2f m" % [sec, way, jump])
	print("Hotel: Flügelabstand min %.2f m" % gap)


## Distance of [param p] to the nearest wing of all revolving doors (m).
func _wing_gap(p: Vector3) -> float:
	var best := INF
	for doors: Node in get_tree().current_scene.find_children("*", "RevolvingDoors", true, false):
		for d: Dictionary in (doors as RevolvingDoors)._doors:
			var mi := d["node"] as Node3D
			if mi.global_position.distance_to(p) > 4.0:
				continue
			var q := mi.to_local(p)
			var flat := Vector2(q.x, q.z)
			for w: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
				var on := Geometry2D.get_closest_point_to_segment(flat, Vector2.ZERO, w * 1.65)
				best = minf(best, on.distance_to(flat))
	return best


## Elevators from afar (doors shut) and with the figure in front (doors open).
func _lifts(r: InteriorRoom) -> void:
	var lift := r.to_global(r.lift_point(0))
	var front := (r.global_basis * r.model.lift_facing[0]).normalized()
	var side := front.cross(Vector3.UP)
	_place_cam(lift + front * 4.0 + side * 0.6 + Vector3.UP * 1.9, lift + side + Vector3.UP * 1.2)
	await _wait(0.6)
	await _shot("h4_aufzug_fern")
	var spot := lift + front * 1.6
	_modes.avatar.global_position = Vector3(spot.x, _modes.avatar.global_position.y, spot.z)
	await _wait(1.0)
	await _shot("h5_aufzug_nah")


## Nearest site to [const DOOR_AT] whose model key passes [param fits].
func _nearest(fits: Callable) -> int:
	var best := -1
	var best_d := INF
	for i: int in _game.site_count():
		if _game._ids[i].is_empty() or not fits.call(_game.streamer.site_key(i)):
			continue
		var p := _game.streamer.door_world(i)
		var d := Vector2(p.x, p.z).distance_to(DOOR_AT)
		if d < best_d:
			best = i
			best_d = d
	return best


func _view(r: Node3D, eye: Vector3, target: Vector3, label: String) -> void:
	_place_cam(r.to_global(eye), r.to_global(target))
	await _wait(0.3)
	await _shot(label)


func _place_cam(eye: Vector3, target: Vector3) -> void:
	_cam.look_at_from_position(eye, target)
	_cam.make_current()


func _boot() -> bool:
	for i: int in 3000:
		await get_tree().process_frame
		var w := get_tree().current_scene
		if w == null or not w.has_node("InteriorGame") or WorldLoadScreen.is_active() or i < 200:
			continue
		_modes = w.get_node("PlayerModeSwitch") as PlayerModeSwitch
		_game = w.get_node("InteriorGame") as InteriorGame
		if _game.site_count() > 0:
			return true
	return false


func _until(cond: Callable) -> bool:
	var t_end := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < t_end:
		if cond.call():
			return true
		await get_tree().process_frame
	return false


func _shot(label: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(SHOTS % label)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout
