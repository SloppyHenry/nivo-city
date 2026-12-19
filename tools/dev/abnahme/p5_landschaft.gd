extends SceneTree
## Landscape generator in a window: every template with two seeds (pictures far, river
## source near, river mouth near, town core), checks (rivers fall and end well, the ground
## under the streets stays, no river under a house, streets and houses follow), undo, and
## the dialog with the gamepad in the Steam Deck profile (1280×800). Pictures go to
## `.tmp/shots/p5_*.png`.
##   godot --path . --script tools/dev/abnahme/p5_landschaft.gd [-- schnell|dialog]
## "schnell": one seed per template; "dialog": only the dialog part. Output
## "P5 ok|FEHLER <Name>", measurements "P5 MESSUNG …", last line "P5 ERGEBNIS n/m".
## Untyped; the run (`p5_run.gd`) is loaded once the world stands.


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_go()


func _go() -> void:
	while current_scene == null or current_scene.get_node_or_null("BuildMode") == null:
		await process_frame
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var runner: RefCounted = load("res://tools/dev/abnahme/p5_run.gd").new()
	var quick := OS.get_cmdline_user_args().has("schnell")
	var code: int = await runner.call("run", self, quick)
	quit(code)
