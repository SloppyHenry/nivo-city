extends SceneTree
## Pictures of single houses ([GuestPictures]) and a home with chosen motifs, without a city.
##   godot --path . --resolution 1280x720 \
##     --script tools/dev/start.gd -- res://tools/dev/innenraum/gemaelde_bilder.gd
## Images: .tmp/shots/gemaelde/*.jpg. End: "GEMAELDE ERGEBNIS".

const SHOTS := "res://.tmp/shots/gemaelde/"
const HOME := "innen/wohnen/einzimmer"
## [house, picture, camera, goal] in model space.
const VIEWS: Array = [
	["wahrzeichen/museum", "museum_foyer_rechts", Vector3(1.5, 1.9, -17.5), Vector3(14, 2.2, -8.9)],
	[
		"wahrzeichen/museum",
		"museum_foyer_links",
		Vector3(-1.5, 1.9, -17.5),
		Vector3(-14, 2.2, -8.9)
	],
	["wahrzeichen/museum", "museum_saal_rechts", Vector3(15, 1.9, 13.5), Vector3(15, 2.1, 24.1)],
	["wahrzeichen/museum", "museum_saal_links", Vector3(-15, 1.9, 13.5), Vector3(-15, 2.1, 24.1)],
	["wahrzeichen/museum", "museum_nah", Vector3(4.4, 1.9, -13.0), Vector3(4.4, 2.0, -8.9)],
	["wahrzeichen/museum", "museum_fresko", Vector3(-14.2, 1.9, -12.4), Vector3(-14.2, 2.0, -8.9)],
	["wahrzeichen/museum", "museum_saal", Vector3(1.0, 1.9, 14.0), Vector3(0, 2.2, 24.1)],
	["wahrzeichen/museum", "museum_tuer_rechts", Vector3(14, 1.9, 1.0), Vector3(14, 2.0, -8.6)],
	["wahrzeichen/museum", "museum_tuer_links", Vector3(-14, 1.9, 1.0), Vector3(-14, 2.0, -8.6)],
	["wahrzeichen/museum", "museum_saal_tuer", Vector3(0, 1.9, 2.5), Vector3(0, 2.0, -8.6)],
]
## Distance and offset of the camera to a swapped frame (m).
const AWAY := Vector3(0.5, 0.2, -1.9)

var _streamer: InteriorStreamer
var _stage: Node3D
var _cam := Camera3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOTS))
	var view := (
		(load("res://src/world/environment/pixel_viewport.tscn") as PackedScene).instantiate()
	)
	root.add_child(view)
	_stage = Node3D.new()
	view.get_node("SubViewport").add_child(_stage)
	var sky := WorldEnvironment.new()
	sky.set_script(load("res://src/world/environment/night_environment.gd"))
	_stage.add_child(sky)
	_streamer = InteriorStreamer.new()
	_streamer.loader.catalog = InteriorCatalog.load_file()
	_stage.add_child(_streamer)
	_cam.fov = 65.0
	_stage.add_child(_cam)
	_cam.make_current()
	for v: Array in VIEWS:
		await _view(v[0], v[1], v[2], v[3])
	for key: String in GuestPictures.houses():
		for o: Array in (GuestPictures.houses()[key] as Dictionary).get("tausch", []):
			await _spot(key, o)
	await _home()
	print("GEMAELDE ERGEBNIS fertig")
	quit()


func _room(key: String) -> InteriorRoom:
	for i: int in _streamer.site_count():
		if _streamer.site_key(i) == key:
			return _streamer.room_of(i)
	var at := Vector3(400.0 * _streamer.site_count(), 0.0, 0.0)
	var site := _streamer.open_at(key, Transform3D(Basis(), at))
	var end := Time.get_ticks_msec() + 60000
	while _streamer.room_of(site) == null and Time.get_ticks_msec() < end:
		await process_frame
	return _streamer.room_of(site)


func _view(key: String, label: String, at: Vector3, goal: Vector3) -> void:
	var room := await _room(key)
	if room == null:
		print("GEMAELDE FEHLER kein Raum ", key)
		return
	_cam.global_position = room.to_global(at)
	_cam.look_at(room.to_global(goal))
	await create_timer(2.5).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(SHOTS + label + ".jpg", 0.9)


func _spot(key: String, o: Array) -> void:
	var room := await _room(key)
	if room == null:
		print("GEMAELDE FEHLER kein Raum ", key)
		return
	for g: Dictionary in room.model.pieces:
		if g["motiv"] == o[3]:
			var xf: Transform3D = g["xfs"][0]
			var goal := xf * Vector3(0, 0.4, 0)
			await _view(key, key.get_file(), goal + xf.basis * AWAY, goal)


func _home() -> void:
	var room := await _room(HOME)
	var stand := HomeRules.view({}, "lokal", HOME)
	var steps: Array = []
	var next := int(stand["naechste_id"])
	for f: Array in [
		["bild_poster_neon", 0.9, "fund_huendin_kubismus"],
		["wandbild_solide", 2.4, "fund_huendin_weizenfeld"]
	]:
		var put := {"art": "setzen", "teil": f[0], "x": -3.41, "y": 1.4, "z": f[1], "rot": 3}
		put["wand"] = "-x"
		steps.append(put)
		steps.append({"art": "motiv", "uid": "m%d" % next, "motiv": f[2]})
		next += 1
	var made := HomeRules.check(stand, steps, 9999)
	print("GEMAELDE Wohnung ", made["fehler"])
	for i: int in range(0, steps.size(), 2):
		var piece := (steps[i] as Dictionary).duplicate()
		piece.merge(steps[i + 1] as Dictionary, true)
		(stand["moebel"] as Array).append(piece)
	HomeFurnishing.new().apply(room, stand)
	await _view(HOME, "wohnung", Vector3(0.0, 1.8, 1.4), Vector3(-3.4, 1.6, 1.7))
