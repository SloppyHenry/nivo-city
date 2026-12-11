extends SceneTree
## Navigation in the real game: starts the world in play mode, checks the HUD minimap, opens
## the big map (M), sets a goal with a real mouse click, walks the route with the figure,
## leaves it once (new route), and arrives. Takes pictures on the way.
##   godot --path . --resolution 1280x720 --script tools/dev/navi/navi_spiel.gd
## Images: user://navi_spiel/*.png. End: "NAVI SPIEL ERGEBNIS ok|FEHLER (n)".

const SHOTS := "user://navi_spiel/"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", SHOTS)
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var lauf: Node = (load("res://tools/dev/navi/navi_spiel_lauf.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start")
	quit()
