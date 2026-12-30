extends "res://tools/dev/kino/kino_probe_lauf.gd"
## Part "leinwand" of [code]kino_probe.gd[/code]: the running film on each screen, once level
## and straight ahead, once as the player sees it from the seat. [code]saal_N[/code] on the
## command line: only that hall (6 = drive-in). [code]testbild[/code]: a grid instead of the
## film, needs neither the browser program nor a network.

## How much of the width of the picture the screen fills straight ahead.
const FILL := 0.8
## Bay 3R1 of the drive-in: place and heading in the model's space.
const BAY := Vector3(-5.81, 0.05, -3.74)
const BAY_YAW := 0.349


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	if not (await _boot() or await _boot()):
		print("KINO ERGEBNIS FEHLER: Welt nicht bereit")
		return
	_cam.fov = 68.0
	_cam.far = 1500.0
	_use.life.add_child(_cam)
	_hud(false)
	_clock(EVENING)
	var places := CinemaPlaces.new()
	places.scan(_city().placements)
	var only := Array(OS.get_cmdline_user_args()).filter(
		func(a: String) -> bool: return a.begins_with("saal_")
	)
	for i: int in places.halls.size():
		if not only.is_empty() and not "saal_%d" % (i + 1) in only:
			continue
		var hall := places.halls[i]
		if not _find("autokino" if hall.id == "autokino" else "xxl_kino"):
			continue
		if hall.id == "autokino":
			await _park()
		else:
			await _sit(i + 1)
		await _show(hall)
	print("KINO ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


func _sit(number: int) -> void:
	await _get_up()
	_modes.avatar.visible = true
	_modes.avatar.camera.make_current()
	_set_down(Vector3(Views.WAY[-1].x, 0.0, Views.WAY[-1].y))
	await _room_there()
	await _wait(3.0)
	var seat := _seat_in(number)
	var v: NightVenues.Venue = seat[0]
	_set_down(v.stands[seat[1]]["pos"] as Vector3)
	await _wait(1.5)
	_use._ask(v.id, seat[1])
	await _wait(2.5)
	_check(_use.is_seated(), "sitzt in Saal %d" % number)
	# Sitting down turns only the figure; the player turns the view.
	_modes.avatar.camera.reset_behind(_modes.avatar.yaw)
	await _wait(0.5)


func _get_up() -> void:
	if _use.is_seated():
		_use._leave()
		await _wait(1.0)


## In the own car, looking at the screen.
func _park() -> void:
	await _get_up()
	var at := _site * BAY
	_set_down(BAY)
	await _wait(1.0)
	var drive := get_tree().current_scene.get_node("DriveController") as DriveController
	drive.parked = drive.build_car(
		NeonPalette.NEON_CYAN,
		&"car_convertible",
		Vector2(at.x, at.z),
		_site.basis.get_euler().y + BAY_YAW
	)
	_check(drive.resume(), "sitzt im Auto")
	await _wait(8.0)


func _show(hall: CinemaPlaces.Hall) -> void:
	var client := _use.client
	_check(str(client.state.cinema.get("saal", "")) == hall.id, "Server sieht " + hall.id)
	var visit := get_tree().current_scene.get_node("Kinobesuch") as CinemaVisit
	var canvas := visit.film.canvas
	if "testbild" in OS.get_cmdline_user_args():
		canvas = CinemaCanvas.new()
		_use.life.add_child(canvas)
		canvas.hang(hall)
		canvas.show_film(_grid())
	else:
		_wish({"aktion": "teilen", "link": FILM})
		await _film_there()
		await _wait(12.0)
	_check(canvas.visible, "Film auf der Leinwand: " + hall.id)
	await _wait(1.0)
	await _save("leinwand_%s_spiel" % hall.id)
	var before := get_viewport().get_camera_3d()
	var wide := 2.0 * tan(deg_to_rad(_cam.fov) / 2.0) * 16.0 / 9.0
	var eye := hall.center + hall.facing * hall.size.x / FILL / wide
	_look(hall.transform * eye, hall.transform * hall.center)
	await _wait(1.0)
	await _save("leinwand_%s_mitte" % hall.id)
	_corners(hall)
	if before != null:
		before.make_current()


## Prints where the corners of the film lie in the picture, in percent of its height.
func _corners(hall: CinemaPlaces.Hall) -> void:
	var points: PackedVector3Array = CinemaCanvas.build(hall).surface_get_arrays(0)[
		Mesh.ARRAY_VERTEX
	]
	var last := points.size() - 1
	var out: Array[String] = []
	for i: int in [0, last - 1, last, 1] as Array[int]:
		var at := _cam.unproject_position(hall.transform * points[i])
		out.append("%.1f/%.1f" % [at.x, at.y])
	print("  Ecken %s: %s" % [hall.id, ", ".join(out)])


## Squares with a border and a cross in the middle, 16 to 9.
func _grid() -> ImageTexture:
	var image := Image.create(1280, 720, false, Image.FORMAT_RGB8)
	for x: int in 16:
		for y: int in 9:
			var tone := 0.75 if (x + y) % 2 == 0 else 0.3
			image.fill_rect(Rect2i(x * 80, y * 80, 80, 80), Color(tone, tone, tone))
	image.fill_rect(Rect2i(0, 352, 1280, 16), NeonPalette.NEON_CYAN)
	image.fill_rect(Rect2i(632, 0, 16, 720), NeonPalette.NEON_CYAN)
	for edge: Rect2i in [
		Rect2i(0, 0, 1280, 12),
		Rect2i(0, 708, 1280, 12),
		Rect2i(0, 0, 12, 720),
		Rect2i(1268, 0, 12, 720)
	]:
		image.fill_rect(edge, NeonPalette.NEON_PINK)
	return ImageTexture.create_from_image(image)
