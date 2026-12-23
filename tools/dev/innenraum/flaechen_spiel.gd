extends SceneTree
## Different floors, wallpapers and ceilings in the rooms of a real apartment in the game, and
## choosing them in the furnishing editor.
##   godot --path . --resolution 1280x720 --script tools/dev/innenraum/flaechen_spiel.gd
## Images: .tmp/shots/textur/f_*.png. End: "TEXTUR ERGEBNIS".

const SHOTS := "res://.tmp/shots/textur/"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", SHOTS)
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var lauf: Node = (load("res://tools/dev/innenraum/flaechen_spiel_lauf.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start")
	quit()
