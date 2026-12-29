extends SceneTree
## Tries out the ruin of the power station in the game on a small map of its own: every door,
## the scaffolds through the dome, the roof and the fallen tower on foot, every lever, pictures.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/kraftwerk/ruine_probe.gd [part …]
## Parts: tueren, wege, geraete, sitze, raeume, bilder, zeit (default: all).
## Names of houses after them limit tueren, wege and geraete.
## Pictures: `.tmp/shots/ruine/`. End: "RUINE ERGEBNIS ok|FEHLER".


func _initialize() -> void:
	var lauf := load("res://tools/dev/kraftwerk/ruine_probe_lauf.gd") as GDScript
	var run := lauf.new() as Node
	root.add_child(run)
	(load("res://tools/dev/innenraum/innen_start.gd") as GDScript).call(&"isolate", "user://ruine/")
	(load("res://tools/dev/kraftwerk/ruine_karte.gd") as GDScript).call(&"use")
	change_scene_to_file("res://src/world/world.tscn")
	await run.call(&"start")
	quit()
