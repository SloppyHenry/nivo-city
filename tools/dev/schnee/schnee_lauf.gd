extends "res://tools/dev/schnee/schnee_buehne.gd"
## Sequence for [code]schnee_bilder.gd[/code].

const LOBBY := Vector2(163.9, 436.1)
## Classes without AI traffic, so only the test drives leave ruts.
const QUIET: Array[int] = [StreetGraph.Class.RESIDENTIAL, StreetGraph.Class.LANE]
const MEASURE_FRAMES := 240


func start() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("tag="):
			_tag = arg.trim_prefix("tag=")
		elif arg.begins_with("nur="):
			_only = arg.trim_prefix("nur=").split(",")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	if not await _boot():
		print("SCHNEE FEHLER: Welt nicht bereit")
		return
	print("SCHNEE GPU ", RenderingServer.get_video_adapter_name(), " Decke ", _cover())
	for part: String in ["ort", "spuren", "bus", "lobby", "bruecke", "messen"]:
		if _only.is_empty() or _only.has(part):
			await call(StringName("_" + part))
	print("SCHNEE fertig")


## Longest straight piece of a quiet street: [middle, direction].
func _strip() -> Array:
	var graph := (_scene.get_node("Streets") as StreetBuilder).graph
	var best := 0.0
	var out: Array = []
	for e: StreetGraph.Edge in graph.edges:
		if not QUIET.has(e.cls):
			continue
		for i: int in e.points.size() - 1:
			var d := e.points[i].distance_to(e.points[i + 1])
			var mid := (e.points[i] + e.points[i + 1]) * 0.5
			if d > best and absf(mid.x) < 800.0 and absf(mid.z) < 800.0:
				best = d
				out = [mid, e.points[i].direction_to(e.points[i + 1])]
	print("SCHNEE Teststrecke %.0f m %s" % [best, out])
	return out


## Two test drives next to each other: once on the left, eight times on the right.
func _spuren() -> void:
	var s := _strip()
	var mid: Vector3 = s[0]
	var dir: Vector3 = s[1]
	var side := dir.cross(Vector3.UP).normalized()
	mid.y = _life.road.height_at(mid.x, mid.z, mid.y)
	_modes.put(Vector2(mid.x, mid.z) - Vector2(dir.x, dir.z) * 30.0, 0.0, 1)
	var eye := mid - dir * 9.0 + Vector3.UP * 2.6
	_aim(eye, mid + dir * 4.0)
	await _wait(5.0)
	await _shot("1_frisch")
	await _drive(mid - side * 1.7, dir, 1)
	await _wait(0.5)
	await _shot("2_einmal_links")
	await _drive(mid + side * 1.7, dir, 7)
	await _walk(mid, dir)
	await _wait(0.5)
	await _shot("3_oft_rechts")
	_aim(mid + Vector3.UP * 16.0 - dir * 3.0, mid)
	await _wait(0.5)
	await _shot("4_oben")
	_aim(mid - dir * 2.5 + side * 1.7 + Vector3.UP * 0.9, mid + side * 1.7 + dir * 1.5)
	await _wait(0.5)
	await _shot("5_nah")
	_aim(mid + dir * 300.0 + Vector3.UP * 20.0, mid + dir * 310.0)
	await _wait(1.5)
	_aim(eye, mid + dir * 4.0)
	await _wait(2.0)
	await _shot("6_zurueckgekehrt")
	for minutes: int in [2, 6]:
		_fill(120.0 if minutes == 2 else 240.0)
		await _wait(1.0)
		await _shot("7_nach_%d_min" % minutes)


## Lets it snow [param seconds] at once on the track map.
func _fill(seconds: float) -> void:
	var trails: SnowTrails = _weather.get(&"_trails")
	if trails.has_method(&"refill"):
		trails.call(&"refill", seconds)
	else:
		trails.set(&"_veil", trails.snowfall * seconds / SnowTrails.REFILL_S)


func _drive(at: Vector3, dir: Vector3, times: int) -> void:
	var car := Node3D.new()
	_scene.add_child(car)
	car.add_to_group(SnowTrails.CARS)
	for k: int in times:
		var d := -30.0
		while d < 30.0:
			car.global_position = at + dir * d
			car.look_at(car.global_position + dir, Vector3.UP, true)
			d += 14.0 * get_process_delta_time()
			await get_tree().process_frame
		car.global_position = Vector3(0.0, 0.0, 9000.0)
		await _wait(0.2)
	car.queue_free()


func _walk(at: Vector3, dir: Vector3) -> void:
	var feet := Node3D.new()
	_scene.add_child(feet)
	feet.add_to_group(SnowTrails.FEET)
	var d := -8.0
	while d < 12.0:
		feet.global_position = at + dir * d
		d += 4.0 * get_process_delta_time()
		await get_tree().process_frame
	feet.queue_free()


## The spot a bus has just left; the map of roofs is taken while it stands there.
func _bus() -> void:
	var bus: Vehicle = null
	for v: Vehicle in _life.vehicles.vehicles:
		if BusModels.is_bus(v.typ) and v.model.hoehe_m > 2.4 and v.driver.speed > 3.0:
			bus = v
			break
	if bus == null:
		print("SCHNEE kein Bus unterwegs")
		return
	var from := bus.global_transform
	_modes.put(Vector2(from.origin.x, from.origin.z) + Vector2(40.0, 0.0), 0.0, 1)
	_aim(from.origin - from.basis.z * 16.0 + Vector3.UP * 4.0, from.origin)
	await _wait(0.15)
	_weather.get(&"_shelter").set(&"_centre", Vector2(INF, INF))
	await _wait(0.1)
	await _shot("bus_1_steht")
	var t_end := Time.get_ticks_msec() + 25000
	while bus.global_position.distance_to(from.origin) < 14.0 and Time.get_ticks_msec() < t_end:
		await get_tree().process_frame
	await _shot("bus_2_weg")
	_aim(from.origin + Vector3(6.0, 22.0, 6.0), from.origin)
	await _wait(0.3)
	await _shot("bus_3_oben")


func _lobby() -> void:
	var game := get_tree().current_scene.get_node("InteriorGame") as InteriorGame
	var site := -1
	var near := INF
	for i: int in game.site_count():
		if game.streamer.site_key(i).is_empty() or game.streamer._sites[i].get("haus", false):
			continue
		var d := Vector2(game.streamer.door_world(i).x, game.streamer.door_world(i).z)
		if d.distance_to(LOBBY) < near:
			near = d.distance_to(LOBBY)
			site = i
	var door := game.streamer.door_world(site)
	var out := game.streamer.door_outward(site)
	print("SCHNEE Lobby %s Tür %s" % [game.streamer.site_key(site), door])
	var front := door + out * 7.0
	_modes.put(Vector2(front.x, front.z), atan2(-out.x, -out.z), 1)
	_aim(front + Vector3.UP * 2.0, door + Vector3.UP * 1.6)
	await _wait(4.0)
	await _shot("lobby_1_davor")
	var inside := door - out * 3.0
	_modes.put(Vector2(inside.x, inside.z), atan2(-out.x, -out.z), 1)
	await _wait(1.0)
	var at := _modes.avatar.global_position
	for k: int in 2:
		var side := out if k == 0 else -out
		_aim(at + side * 1.5 + Vector3.UP * 1.8, at - side * 4.0 + Vector3.UP * 1.0)
		await _wait(0.8)
		await _shot("lobby_2_innen_%d" % k)
	print("SCHNEE Ort ", game.place)
	WeatherView.forced = "regen"
	await _wait(9.0)
	await _shot("lobby_3_regen")
	WeatherView.forced = "schnee"
	_modes.put(Vector2(front.x, front.z), 0.0, 1)
	await _wait(9.0)


## The place of the user's picture 33: street, from above, and what the map of roofs says there.
func _ort() -> void:
	var at := Vector3(99.6, 0.0, 717.7)
	at.y = _life.road.height_at(at.x, at.z, 0.0)
	_modes.put(Vector2(at.x, at.z), 0.0, 1)
	for k: int in 2:
		var ahead := Vector3(-0.25, 0.0, -1.0).normalized() * (1.0 if k == 0 else -1.0)
		await _look("ort_%d" % (k + 1), at - ahead * 6.0 + Vector3.UP * 5.0, at + ahead * 12.0)
	_aim(at + Vector3(0.0, 45.0, 1.0), at)
	await _wait(1.0)
	await _shot("ort_3_oben")
	var shelter: SnowShelter = _weather.get(&"_shelter")
	var img: Image = (shelter.get(&"_vp") as SubViewport).get_texture().get_image()
	var centre: Vector2 = shelter.get(&"_centre")
	var cam: Camera3D = shelter.get(&"_cam")
	for dz: int in [-16, -8, 0, 8]:
		var row := PackedStringArray()
		for dx: int in range(-24, 25, 2):
			var p := (Vector2(at.x + dx, at.z + dz) - centre) / cam.size + Vector2(0.5, 0.5)
			var px := Vector2i((p * img.get_width()).floor())
			row.append("%.0f" % (cam.global_position.y - img.get_pixelv(px).r * 600.0))
		print("SCHNEE Dachhöhe z%+d: %s" % [dz, " ".join(row)])


## A bridge deck and behind it a tunnel tube over the test street (the city has neither).
func _bruecke() -> void:
	var s := _strip()
	var dir: Vector3 = s[1]
	var mid: Vector3 = s[0]
	mid.y = _life.road.height_at(mid.x, mid.z, mid.y)
	var hold := Node3D.new()
	_scene.add_child(hold)
	hold.look_at_from_position(mid, mid + dir)
	_slab(hold, Vector3(30.0, 0.8, 8.0), Vector3(0.0, 5.0, 0.0))
	_slab(hold, Vector3(7.0, 0.5, 24.0), Vector3(0.0, 4.0, -26.0))
	for x: float in [-3.5, 3.5]:
		_slab(hold, Vector3(0.4, 4.0, 24.0), Vector3(x, 2.0, -26.0))
	_modes.put(Vector2(mid.x, mid.z), 0.0, 1)
	_weather.get(&"_shelter").set(&"_centre", Vector2(INF, INF))
	await _look("bruecke_1", mid - dir * 16.0 + Vector3.UP * 2.4, mid + Vector3.UP * 1.0)
	await _look("bruecke_2", mid + Vector3.UP * 1.8, mid - dir * 9.0 + Vector3.UP * 0.5)
	await _look("tunnel", mid + dir * 26.0 + Vector3.UP * 1.8, mid + dir * 8.0 + Vector3.UP)
	hold.queue_free()


func _slab(hold: Node3D, size: Vector3, at: Vector3) -> void:
	var body := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	body.mesh = box
	hold.add_child(body)
	body.position = at


## Cost of rebuilding the color curve and glow tint once (µs).
func _grade_cost() -> void:
	var env := Environment.new()
	var t0 := Time.get_ticks_usec()
	for i: int in 200:
		env.adjustment_color_correction = WarmGrade.correction_curve(i / 200.0)
		env.glow_map = WarmGrade.glow_tint(i / 200.0)
	print("SCHNEE Farbkurve %.1f µs je Neubau" % ((Time.get_ticks_usec() - t0) / 200.0))


func _messen() -> void:
	_grade_cost()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var rid := _view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	_modes.put(Vector2(188.0, 439.6), 0.0, 1)
	_aim(Vector3(188.0, 4.0, 439.6), Vector3(188.0, 2.0, 400.0))
	for lage: String in ["schnee", "regen", "klar"]:
		WeatherView.forced = lage
		var worst := await _frames(rid, "Wechsel zu " + lage, 600)
		await _wait(4.0)
		await _frames(rid, lage, MEASURE_FRAMES)
		print("SCHNEE schlimmstes Bild beim Wechsel %.1f ms" % worst)
	WeatherView.forced = "schnee"


func _frames(rid: RID, label: String, count: int) -> float:
	var gpu: Array[float] = []
	var cpu := 0.0
	var t0 := Time.get_ticks_usec()
	var last := t0
	var worst := 0.0
	for i: int in count:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
	gpu.sort()
	print(
		(
			"SCHNEE Messung %s: Bild %.2f ms, GPU Median %.2f ms, CPU %.2f ms, schlimmstes %.1f ms"
			% [label, (last - t0) / 1000.0 / count, gpu[count / 2], cpu / count, worst]
		)
	)
	return worst
