extends SceneTree
## Pictures of fixed places in the running game, with the terrain and the water of the map:
## `licht_orte.gd` starts the plain world, which has neither. Needs a window.
##   godot --path . --resolution 1280x720 --script tools/dev/start.gd -- \
##     res://tools/dev/bilder/orte_im_spiel.gd tag=nachher orte=res://tools/dev/bilder/kanal_orte.json
## Pictures: `.tmp/shots/spiel/<tag>_<place>.png`. End: "ORTE ENDE".

const OUT := "res://.tmp/shots/spiel/"
const WORLD := "res://src/build/build_world.tscn"
## Frames until the city around a place is loaded, and frames measured afterwards.
const SETTLE := 150
const MEASURE := 60

var _args := {"tag": "bild", "orte": "res://tools/dev/bilder/kanal_orte.json"}
var _cam := Camera3D.new()


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.contains("="):
			_args[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	Engine.set_meta(&"weather_forced", "klar")
	change_scene_to_file(WORLD)
	_run()


func _run() -> void:
	while current_scene == null or current_scene.get_node_or_null("BuildMode") == null:
		await process_frame
	AudioServer.set_bus_mute(0, true)
	var build: Node = current_scene.get_node("BuildMode")
	while not build.get("roads").get("store").call("is_ready"):
		await process_frame
	# As `WorldLoader` does: a map with terrain draws its streets last of all.
	while not build.get("roads").call("is_settled") or build.get("terrain").call("is_busy"):
		await process_frame
	await _frames(90)
	build.get("visuals").get("overlay").set("visible", false)
	_cam.fov = 60.0
	_cam.far = 3000.0
	current_scene.find_child("Scene3D", true, false).add_child(_cam)
	build.call("enter_play")
	await _frames(300)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var places: Array = JSON.parse_string(FileAccess.get_file_as_string(str(_args["orte"])))
	for place: Dictionary in places:
		await _picture(place)
	print("ORTE ENDE")
	quit()


func _picture(place: Dictionary) -> void:
	var eye := _vec(place["eye"])
	_cam.look_at_from_position(eye, _vec(place["to"]))
	_cam.make_current()
	await _frames(SETTLE)
	var from := Time.get_ticks_usec()
	await _frames(MEASURE)
	var ms := float(Time.get_ticks_usec() - from) / 1000.0 / MEASURE
	await RenderingServer.frame_post_draw
	var file := "%s%s_%s.png" % [OUT, _args["tag"], place["name"]]
	_cam.get_viewport().get_texture().get_image().save_png(file)
	print("ORTE %-24s ms=%.1f" % [place["name"], ms])


func _frames(count: int) -> void:
	for i: int in count:
		await process_frame


static func _vec(v: Array) -> Vector3:
	return Vector3(float(v[0]), float(v[1]), float(v[2]))
