extends "res://tools/dev/npc/nacht_haeuser_lauf.gd"
## Sequence for [code]kino_probe.gd[/code].

const OUT := "res://.tmp/shots/kino/"
const PARTS: Array[String] = ["lumo", "film", "hof"]
## Second of the clock that is 20:30 (a day starts at 21:00, 1 h = 60 s).
const EVENING := 1410.0
## A film that may be embedded anywhere (Big Buck Bunny, CC-BY).
const FILM := "https://www.youtube.com/watch?v=aqz-KE-bpKQ"
## The next one in the list (Sintel, CC-BY).
const SECOND := "https://www.youtube.com/watch?v=eRsGyueVLvQ"
## Pictures: name, eye and goal in the model's space.
const LUMO_VIEWS := {
	"vorplatz": [Vector3(11, 3, -15), Vector3(0, 8, 0)],
	"eingang": [Vector3(3, 1.7, -6), Vector3(1.5, 1.8, 6)],
	"seite": [Vector3(-60, 16, -34), Vector3(0, 6, 25)],
	"foyer": [Vector3(-10, 2.2, 2.2), Vector3(12, 2.5, 12)],
	"galerie": [Vector3(-24, 8, 13), Vector3(6, 3, 5)],
	"gang": [Vector3(0.2, 1.8, 16.5), Vector3(0.4, 1.6, 48)],
	"saal_1": [Vector3(-13.6, 9.5, 18.2), Vector3(-14.75, 6, 48)],
	"saal_1_vorn": [Vector3(-25, 3, 46), Vector3(-12, 4, 20)],
	"saal_2": [Vector3(6, 5.1, 23.6), Vector3(27, 2.4, 24.4)],
	"saal_3": [Vector3(6, 5.2, 40.8), Vector3(27, 2.4, 41.6)],
	"saal_4": [Vector3(6, 10.8, 23.6), Vector3(27, 8.2, 24.4)],
	"saal_5": [Vector3(6, 10.6, 40.8), Vector3(27, 8.2, 41.6)],
	"wc": [Vector3(-14, 1.8, 16.2), Vector3(-20, 1, 24)],
	"treppenhaus": [Vector3(2.4, 1.8, 50.8), Vector3(-1.5, 2.6, 55)],
}
const YARD_VIEWS := {
	"einfahrt": [Vector3(-34, 5, -50), Vector3(-8, 4, 0)],
	"hof_oben": [Vector3(34, 26, -44), Vector3(0, 0, 4)],
	"leinwand": [Vector3(0, 3, -12), Vector3(0, 9, 31)],
	"terrasse": [Vector3(16, 2.4, -19), Vector3(-4, 1.8, -26)],
	"snackbar": [Vector3(-3, 2, -20.5), Vector3(1, 1.6, -27)],
}
## Way of a guest from the forecourt into the first hall (x, z).
const WAY: Array[Vector2] = [
	Vector2(2.25, -9), Vector2(2.25, 5), Vector2(0.2, 12), Vector2(0.2, 16.5)
]
## Way of a car (x, z): the street, the gate, down the lane, into a bay of the front row.
const DRIVE: Array[Vector2] = [
	Vector2(-25.8, -44),
	Vector2(-25.8, -30),
	Vector2(-25.8, -12),
	Vector2(-25.6, 6),
	Vector2(-23.6, 12.6),
	Vector2(-20.6, 16.9),
	Vector2(-17.2, 21.0),
]

var _site: Transform3D


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	if not (await _boot() or await _boot()):
		print("KINO ERGEBNIS FEHLER: Welt nicht bereit")
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_cam.fov = 68.0
	_cam.far = 1500.0
	_use.life.add_child(_cam)
	_hud(false)
	_host.server_core().clock.weather["manuell"] = {"lage": "klar", "ab": 0.0, "bis": -1.0}
	var only := Array(OS.get_cmdline_user_args())
	var all := not PARTS.any(func(p: String) -> bool: return p in only)
	if (all or "lumo" in only) and _find("xxl_kino"):
		await _look_around(LUMO_VIEWS, "lumo_")
	if (all or "film" in only) and _find("xxl_kino"):
		await _film()
	if (all or "hof" in only) and _find("autokino"):
		await _look_around(YARD_VIEWS, "hof_")
		await _drive_in()
	print("KINO ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


func _find(model: String) -> bool:
	for p: GlbPlacement in _city().placements:
		if p.model == model:
			_site = p.transform
			print("KINO %s bei %s" % [model, _site.origin])
			return true
	_check(false, model + " steht in der Stadt")
	return false


func _city() -> CityBuildings:
	var world := get_tree().current_scene
	return world.get_node("PixelViewport/SubViewport/Scene3D/Buildings") as CityBuildings


func _clock(seconds: float) -> void:
	_host.server_core().clock.seconds = seconds


func _look_around(views: Dictionary, prefix: String) -> void:
	_clock(EVENING)
	_set_down(Vector3(0.0, 0.0, -9.0))
	_look(_site * Vector3(0, 3, -12), _site * Vector3(0, 3, 0))
	await _wait(8.0)
	for label: String in views:
		await _picture(prefix + label, views[label])
		print("  %-22s %.1f ms je Bild" % [prefix + label, await _frame_ms()])


## The figure stands below the camera, so rooms load and show as for a player there.
func _picture(label: String, view: Array) -> void:
	_set_down(view[0] as Vector3 - Vector3.UP * 1.6)
	_modes.avatar.visible = false
	_look(_site * (view[0] as Vector3), _site * (view[1] as Vector3))
	if label.begins_with("lumo_") and (view[0] as Vector3).z > 0.0:
		await _room_there()
	await _wait(3.5)
	await _save(label)


## Waits for the rooms of the building, as they load while one walks up to the door.
func _room_there() -> void:
	var from := Time.get_ticks_msec()
	while _use.life.streamer.loaded().is_empty() and Time.get_ticks_msec() - from < 60000:
		await get_tree().process_frame
	var ms := Time.get_ticks_msec() - from
	if ms > 100:
		_check(ms < 60000, "Innenraum geladen nach %d ms" % ms)


func _set_down(at: Vector3) -> void:
	var p := _site * at
	_use.client.jump_next = true
	_modes.avatar.position.y = p.y
	_modes.avatar.place(Vector2(p.x, p.z), _site.basis.get_euler().y)
	_modes.avatar.position.y = p.y


## Walks in, sits down in the largest hall, shares a film and looks at it.
func _film() -> void:
	_clock(EVENING)
	_modes.avatar.visible = true
	_modes.avatar.camera.make_current()
	_set_down(Vector3(WAY[0].x, 0.0, WAY[0].y))
	await _wait(6.0)
	for p: Vector2 in WAY.slice(1):
		await _walk_to(_site * Vector3(p.x, 0.0, p.y))
	var at := _site.affine_inverse() * _modes.avatar.position
	_check(Vector2(at.x, at.z).distance_to(WAY[-1]) < 0.6, "zu Fuß bis zum Gang, bei %s" % at)
	_reach()
	var seat := _seat_in(1)
	_check(seat.size() == 2, "freier Platz in Saal 1")
	if seat.is_empty():
		return
	var v: NightVenues.Venue = seat[0]
	_set_down(v.stands[seat[1]]["pos"] + Vector3(0, 0, 0.6))
	await _wait(1.0)
	_use._ask(v.id, seat[1])
	await _wait(1.5)
	_check(_use.is_seated(), "sitzt")
	var client := _use.client
	_check(str(client.state.cinema.get("saal", "")) == "saal_1_max", "Server sieht den Saal")
	await _save("film_vorher")
	_wish({"aktion": "teilen", "link": FILM})
	await _wait(20.0)
	var visit := get_tree().current_scene.get_node("Kinobesuch") as CinemaVisit
	_check(visit.film.is_running(), "Film läuft: %s" % client.state.cinema.get("film", {}))
	_check(HallLights.level(1) < 0.01, "Saallicht aus (%.2f)" % HallLights.level(1))
	await _save("film_sitz")
	var hall: Array = LUMO_VIEWS["saal_1"]
	_look(_site * (hall[0] as Vector3), _site * (hall[1] as Vector3))
	await _wait(1.0)
	await _save("film_saal")
	print("  Film im Saal %.1f ms je Bild" % await _frame_ms())
	_wish({"aktion": "pause"})
	await _wait(4.0)
	_check(absf(HallLights.level(1) - CinemaLight.PAUSED) < 0.01, "Pause: Licht halb an")
	await _save("film_pause")
	await _playlist()
	_use._leave()
	await _wait(1.0)


## A second film waits in the list; skipping brings it to the screen.
func _playlist() -> void:
	_wish({"aktion": "teilen", "link": SECOND})
	await _wait(2.0)
	var cinema := _use.client.state.cinema
	_check((cinema.get("liste", []) as Array).size() == 1, "zweiter Film wartet in der Liste")
	_wish({"aktion": "weiter"})
	await _wait(12.0)
	cinema = _use.client.state.cinema
	var now := str((cinema.get("film", {}) as Dictionary).get("video", ""))
	_check(SECOND.ends_with(now) and not now.is_empty(), "nächster Film: %s" % now)
	_check((cinema.get("liste", []) as Array).is_empty(), "Liste ist leer")
	await _save("film_zweiter")


## The same film on the big screen of the drive-in, seen from the bay.
func _open_air() -> void:
	await _wait(2.0)
	var client := _use.client
	_check(str(client.state.cinema.get("saal", "")) == "autokino", "Server sieht das Autokino")
	_wish({"aktion": "teilen", "link": FILM})
	await _wait(15.0)
	var visit := get_tree().current_scene.get_node("Kinobesuch") as CinemaVisit
	_check(visit.film.is_running(), "Film läuft im Autokino")
	await _save("hof_film_blick")
	_look(_site * Vector3(0, 3, -12), _site * Vector3(0, 9, 31))
	await _wait(1.0)
	await _save("hof_film")
	print("  Film im Autokino %.1f ms je Bild" % await _frame_ms())


## On foot one gets from the entrance into every hall, also up the stairs.
func _reach() -> void:
	var flood: RefCounted = (load("res://tools/dev/innenraum/innen_flut.gd") as GDScript).new(0.3)
	var home := _site.affine_inverse()
	var inside := func(q: Vector3) -> bool: return (home * q).z > 0.8
	var from: Array[Vector3] = [_modes.avatar.position]
	flood.call(&"fill", _modes.avatar.get_world_3d().direct_space_state, from, inside)
	var places := CinemaPlaces.new()
	places.scan(_city().placements)
	for hall: CinemaPlaces.Hall in places.halls:
		if hall.building.contains("xxl_kino"):
			var cells: Array = flood.get(&"cells").values()
			var there := cells.filter(hall.contains).size()
			_check(there > 200, "%s zu Fuß erreichbar (%d Felder)" % [hall.id, there])
	print("  Felder gesamt %d, voll %s" % [flood.get(&"cells").size(), flood.get(&"full")])


func _wish(wish: Dictionary) -> void:
	_use.client.request(
		func(id: int, who: String) -> Dictionary: return CinemaMessage.change(id, who, wish)
	)


## A free seat in the middle of hall [param hall]: [venue, stand].
func _seat_in(hall: int) -> Array:
	var goal := {1: Vector3(-14.75, 4.0, 30.0)}[hall] as Vector3
	var best := []
	var far := INF
	for v: NightVenues.Venue in _use.venues.near(Vector2(_site.origin.x, _site.origin.z), 90.0):
		if not v.model.ends_with("xxl_kino"):
			continue
		var busy := {}
		var guests := _use.life.people(v)
		print("  %d Plätze, %d Gäste" % [v.stands.size(), guests.size() / 4])
		for k: int in range(0, guests.size(), 4):
			busy[int(guests[k])] = true
		for i: int in v.stands.size():
			var d := (v.stands[i]["pos"] as Vector3).distance_to(goal)
			if not busy.has(i) and d < far:
				far = d
				best = [v, i]
	return best


## A car drives from the street through the gate into a bay, on its own wheels.
func _drive_in() -> void:
	var drive := get_tree().current_scene.get_node("DriveController") as DriveController
	var from := _site * Vector3(DRIVE[0].x, 0.0, DRIVE[0].y)
	var car := drive.build_car(
		NeonPalette.NEON_CYAN,
		&"car_convertible",
		Vector2(from.x, from.z),
		_site.basis.get_euler().y
	)
	car.set_physics_process(false)
	for p: Vector2 in DRIVE.slice(1):
		var goal := _site * Vector3(p.x, 0.0, p.y)
		var there := await _steer_to(car, Vector2(goal.x, goal.z))
		_check(there, "Auto bei %s, Höhe %.2f" % [p, car.position.y])
	for i: int in 60:
		car.drive(1.0 / 60.0, 0.0, 0.0, true)
	_look(_site * Vector3(-27, 4, 8), _site * Vector3(-14, 2, 24))
	_set_down(Vector3(-22, 0.0, 10))
	_modes.avatar.visible = true
	await _wait(3.0)
	await _save("hof_auto_im_platz")
	_look(_site * Vector3(-20, 2.2, 17.4), _site * Vector3(-5, 7, 31))
	await _wait(1.0)
	await _save("hof_auto_blick")
	await _open_air()


func _steer_to(car: PlayerCar, goal: Vector2) -> bool:
	for k: int in 1500:
		var way := goal - Vector2(car.position.x, car.position.z)
		if way.length() < 1.2:
			return true
		var off := wrapf(atan2(way.x, way.y) - car.physics.yaw, -PI, PI)
		var slow := car.physics.speed > (3.0 if way.length() < 8.0 else 6.0)
		car.drive(1.0 / 60.0, 0.0 if slow else 0.5, clampf(-off * 2.5, -1.0, 1.0), false)
		if k % 3 == 0:
			_look(_site * Vector3(-34, 8, -50), car.position)
			await get_tree().process_frame
	return false


func _save(label: String) -> void:
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(OUT + label + ".png")
