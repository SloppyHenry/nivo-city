extends "res://tools/dev/npc/pult_lauf.gd"
## Sequence for [code]nacht_abnahme.gd[/code].

const SHOTS_DIR := "res://.tmp/shots/abnahme/"

var _seen: Dictionary[String, bool] = {}


func start() -> void:
	for dir: String in [SHOTS_DIR, SHOTS]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	AudioServer.set_bus_mute(0, true)
	if not await _boot():
		print("ABNAHME ERGEBNIS FEHLER: Welt nicht bereit")
		return
	_use.life.add_child(_cam)
	_host.server_core().clock.weather["manuell"] = {"lage": "klar", "ab": 0.0, "bis": -1.0}
	for v: NightVenues.Venue in _use.venues.list:
		if v is HouseSeats or v.model == PartyShip.MODEL or _seen.has(v.model):
			continue
		_seen[v.model] = true
		await _inside(v)
	_check(_seen.size() == NightlifeModels.all().size(), "%d Häuser auf der Karte" % _seen.size())
	_hud(true)
	_modes.avatar.camera.make_current()
	await _rest_upstairs()
	print("ABNAHME ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


func _inside(v: NightVenues.Venue) -> void:
	_host.server_core().clock.seconds = LATE
	_hud(false)
	_cam.fov = 70.0
	await _enter(v)
	_step_in(v)
	if v.model.get_file() in ["techno_club", "grossraumdisco", "livemusik"]:
		_view(v)
	else:
		_from_door(v)
	await _wait(4.0)
	var label := v.model.get_file()
	await _keep(label)
	_check(_use.life.figure_count() > 0, label + ": Leute da")
	match label:
		"techno_club", "grossraumdisco":
			await _show_and_desk(v, label)
			await _near(v, label + "_flaschen", "theke")
		"livemusik":
			await _near(v, label + "_buehne", "gitarre", 5.0)
		"rooftop_bar":
			await _bath(v, 2)
			await _bath(v, 3)
		"kneipe_ecke":
			await _near(v, label + "_flaschen", "theke")
			var sign_at := v.xf * Vector3(2.2, 1.95, 3.7)
			_look(v.xf * Vector3(2.0, 2.3, 2.3), sign_at)
			await _wait(1.0)
			await _keep(label + "_neon")


## The figure just behind the door: only then the house shows clear panes instead of lit ones.
func _step_in(v: NightVenues.Venue) -> void:
	var door: Dictionary = InteriorCatalog.load_file().entry(v.model)["tueren"][0]
	_put(v.xf * ((door["pos"] as Vector3) - (door["richtung"] as Vector3) * 0.9), v)


## From the front door into the room, below the lamps.
func _from_door(v: NightVenues.Venue) -> void:
	var door: Dictionary = InteriorCatalog.load_file().entry(v.model)["tueren"][0]
	var inward := -(door["richtung"] as Vector3)
	var eye := (door["pos"] as Vector3) + inward * 1.4
	eye.y = 1.95
	_look(v.xf * eye, v.xf * Vector3(eye.x * 0.5, 1.45, eye.z + inward.z * 6.0))


## Looks at the first stand of [param art] from in front of it.
func _near(v: NightVenues.Venue, label: String, art: String, away := 2.6) -> void:
	for i: int in v.stands.size():
		if v.stands[i]["art"] != art or not v.stands[i]["innen"]:
			continue
		var front := Vector3(sin(v.yaw(i)), 0.0, cos(v.yaw(i)))
		_look(v.spot(i) + front * away + Vector3.UP * 1.9, v.spot(i) + Vector3.UP * 1.3)
		await _wait(2.0)
		await _keep(label)
		return
	_check(false, "%s: kein Platz %s" % [v.model, art])


func _bath(v: NightVenues.Venue, level: int) -> void:
	for r: Dictionary in _use.life.model_of(v)._rooms:
		if int(r["etage"]) != level or str(r["typ"]) != "bad":
			continue
		var y := float(r["boden_z"])
		_look(
			v.xf * Vector3(r["x"][0] + 0.2, y + 2.1, -float(r["y"][0]) - 0.2),
			v.xf * Vector3(r["x"][1] - 0.4, y + 0.7, -float(r["y"][1]) + 0.4)
		)
		await _wait(2.0)
		await _keep("rooftop_bar_bad_%d" % level)


## The show of the hall, then a player at the desk.
func _show_and_desk(v: NightVenues.Venue, label: String) -> void:
	var show := _use.life.get_parent().get_node("Lichtshow") as LightShow
	var play := _use.get_parent().get_node("Pult") as StagePlay
	_check(show._venue == v and not show.scene.is_empty(), label + ": Show läuft")
	for ball: DiscoBall in show._rig._balls:
		_look(ball.global_position + v.xf.basis * Vector3(1.8, -2.6, -3.0), ball.global_position)
		await _wait(0.5)
		await _keep(label + "_kugel")
	_hud(true)
	_modes.avatar.camera.make_current()
	for i: int in v.stands.size():
		if v.stands[i]["art"] == "dj":
			_put(v.spot(i) + Vector3(0.2, 0.0, 0.1), v)
	await _wait(3.0)
	_key()
	await _wait(1.5)
	_check(play.is_open() and play.card.visible, label + ": Pultkarte offen")
	await _press(KEY_5)
	_check(show.scene == "Drop", label + ": Taste 5: " + show.scene)
	await _keep(label + "_pult")
	_hud(false)
	_view(v)
	await _wait(1.0)
	await _keep(label + "_drop")
	_check(_use.escape_close(), label + ": Esc verlässt das Pult")
	await _wait(1.0)


func _keep(label: String) -> void:
	await get_tree().process_frame
	var image := get_tree().root.get_texture().get_image()
	image.save_jpg(SHOTS_DIR + label + ".jpg", 0.88)
