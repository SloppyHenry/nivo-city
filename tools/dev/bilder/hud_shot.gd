extends SceneTree
## The in-game HUD in all three styles (Neon, Gedämpft, Schlicht) with a taken order and a
## running shift.
##   godot --path . --resolution 1280x720 --script tools/dev/bilder/hud_shot.gd
## Images: user://hud_shot/*.png. End: "HUD SHOT fertig".

const SHOTS := "user://hud_shot/"

var _client: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", SHOTS)
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	for i: int in 6000:
		await process_frame
		var w := current_scene
		if w != null and w.has_node("GameClient") and w.get_node("GameClient").state.welcomed:
			_client = w.get_node("GameClient")
			break
	if _client == null:
		print("HUD SHOT FEHLER")
		quit(1)
		return
	await create_timer(2.0).timeout
	_client.call(&"request_shift", "pommesbude")
	await create_timer(1.0).timeout
	var styles := {"neon": 0, "gedaempft": 1, "schlicht": 2}
	for key: String in styles:
		# Settings is an autoload: reached by node, the script compiles before it exists.
		var settings := root.get_node("Settings")
		settings.data.display.hud_style = styles[key]
		settings.changed.emit(&"display")
		await create_timer(0.5).timeout
		var img := root.get_texture().get_image()
		img.save_png(SHOTS + key + ".png")
		print("BILD ", ProjectSettings.globalize_path(SHOTS + key + ".png"))
	print("HUD SHOT fertig")
	quit()
