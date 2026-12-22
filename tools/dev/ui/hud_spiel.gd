extends SceneTree
## The HUD in the real game: starts the world in play mode, checks the offer lamp, the clock
## symbol and the battery, opens and closes the orders menu (J) with real keys.
##   godot --path . --resolution 1280x720 --script tools/dev/ui/hud_spiel.gd
## Images: res://.tmp/shots/hud-spiel/*.png. End: "HUD SPIEL ERGEBNIS ok|FEHLER (n)".

const SHOTS := "res://.tmp/shots/hud-spiel/"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", SHOTS)
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var lauf: Node = (load("res://tools/dev/ui/hud_spiel_lauf.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start")
	quit()
