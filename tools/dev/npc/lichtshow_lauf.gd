extends "res://tools/dev/npc/nacht_haeuser_lauf.gd"
## Sequence for [code]lichtshow.gd[/code].

const FILM := "res://.tmp/shots/lichtshow/"
const FILM_FPS := 20
const FILM_S := 16.0
const ROUNDS := 6
## Tracks with a clear drop.
const FILM_TITLES := {
	"grossraumdisco": "kevin_macleod_in_space_1990",
	"techno_club": "kevin_macleod_in_ether_vox",
}


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FILM))
	AudioServer.set_bus_mute(0, true)
	if not await _boot():
		print("LICHTSHOW ERGEBNIS FEHLER: Welt nicht bereit")
		return
	_cam.fov = 70.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_use.life.add_child(_cam)
	_hud(false)
	var show := _use.life.get_parent().get_node("Lichtshow") as LightShow
	for v: NightVenues.Venue in _use.venues.list:
		if not _has_lamps(v.model):
			continue
		_host.server_core().clock.seconds = LATE
		await _enter(v)
		_view(v)
		await _wait(4.0)
		_check(show._venue == v and not show.scene.is_empty(), v.model + ": Show läuft")
		await _hear(show, v)
		await _compare(show, v.model.get_file(), [show])
		await _film(show, v.model.get_file())
		if not show._rig._walls.is_empty():
			await _close(show, v)
			await _compare(show, "LED-Wand nah " + v.model.get_file(), show._rig._walls)
	print("LICHTSHOW ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


## Steps inside and compares what is heard with the position the show follows.
func _hear(show: LightShow, v: NightVenues.Venue) -> void:
	for i: int in v.stands.size():
		if v.stands[i]["art"] == "tanzflaeche":
			_put(v.spot(i), v)
	var radio := get_tree().current_scene.get_node("Hud/RadioPlayer") as RadioPlayer
	var end := Time.get_ticks_msec() + 25000
	while not radio._player.playing and Time.get_ticks_msec() < end:
		await _wait(0.5)
	await _wait(3.0)
	AudioServer.set_bus_mute(0, true)
	if not radio._player.playing:
		print("  TON %s: keine Musik geladen" % v.model)
		return
	var track := str((radio._playing.get("laeuft", {}) as Dictionary).get("id", ""))
	_check(track == show._title, "gleicher Titel: " + track)
	var off := PackedInt32Array()
	for k: int in 12:
		await _wait(0.33)
		off.append(Time.get_ticks_msec() + show._offset - radio.heard_ms(show._title))
	print("  TON %s: Show neben der Musik (ms) %s" % [v.model, off])


func _has_lamps(model: String) -> bool:
	return (
		model in ["nachtleben/livemusik"]
		or FileAccess.file_exists(LightRig.LIST % model.get_file())
	)


## From the street side over the dance floor to the stage.
func _view(v: NightVenues.Venue) -> void:
	var ex := GlbMeta.extras((load(BuildingAssets.path(v.model)) as PackedScene).instantiate())
	var hall := VenueLights.hall_box(ex, JSON.parse_string(ex["raeume"]))
	var eye := Vector3(hall.position.x + hall.size.x * 0.24, 2.6, hall.position.z + 1.5)
	var goal := Vector3(hall.get_center().x + 0.5, 2.4, hall.end.z - 4.0)
	_look(v.xf * eye, v.xf * goal)


## Frame time with and without [param parts] of the show in turns, at the same place.
func _compare(show: LightShow, label: String, parts: Array) -> void:
	var on: Array[float] = []
	var off: Array[float] = []
	for k: int in ROUNDS * 2:
		var active := k % 2 == 0
		for part: Node3D in parts:
			part.visible = active
		show.set_process(active or not show in parts)
		await _frame_ms()
		(on if active else off).append(await _frame_ms())
	for part: Node3D in parts:
		part.visible = true
	show.set_process(true)
	on.sort()
	off.sort()
	print(
		(
			"  BILDZEIT %-30s mit %.1f ms, ohne %.1f ms (Median), beste %.1f / %.1f"
			% [label, on[ROUNDS / 2], off[ROUNDS / 2], on[0], off[0]]
		)
	)


## Films from the build-up into the drop, frame by frame on the clock of the film.
func _film(show: LightShow, label: String) -> void:
	show.set_process(false)
	var title: String = FILM_TITLES.get(label, show._title)
	var from := 0
	for ms: int in range(20_000, 400_000, 200):
		if show._rig.show_moment(title, ms, false, 3) == "Strobo":
			from = ms - 6000
			break
	for k: int in int(FILM_S * FILM_FPS):
		show._rig.show_moment(title, from + k * 1000 / FILM_FPS, false, 3)
		await get_tree().process_frame
		var image := get_tree().root.get_texture().get_image()
		image.save_jpg(FILM + "%s_%04d.jpg" % [label, k], 0.9)
	print("  FILM %s: %s ab %d ms" % [label, title, from])
	show.set_process(true)


## Stills of the LED walls from the dance floor, one per picture.
func _close(show: LightShow, v: NightVenues.Venue) -> void:
	var wall := show._rig._walls[0].global_position
	var front := show._rig._walls[0].global_basis.z * 4.0
	var room := Vector3(wall.x, v.xf.origin.y + 2.6, wall.z) + front
	_look(room, Vector3(wall.x, wall.y - 0.8, wall.z))
	show.set_process(false)
	for k: int in 4:
		for step: int in 30:
			show._rig.show_moment(show._title, 20_000 + k * 36_000 + step * 50, false, 3)
			await get_tree().process_frame
		var image := get_tree().root.get_texture().get_image()
		image.save_jpg(FILM + "nah_%s_%d.jpg" % [v.model.get_file(), k], 0.9)
	show.set_process(true)
