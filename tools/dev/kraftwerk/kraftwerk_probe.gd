extends SceneTree
## Tries out the power station in the game on a small map of its own: every door on foot, the
## hoist to all stops, a car through the gate, pictures by day, night and snow, frame times.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/kraftwerk/kraftwerk_probe.gd [part …]
## Parts: fenster, tueren, geraete, raeume, aufzug, tor, bilder, licht, zeit (default: all).
## Names of houses after them limit tueren and geraete.
## Pictures: `.tmp/shots/kraftwerk/`. End: "KRAFTWERK ERGEBNIS ok|FEHLER".


func _initialize() -> void:
	var lauf := load("res://tools/dev/kraftwerk/kraftwerk_fenster_lauf.gd") as GDScript
	var run := lauf.new() as Node
	root.add_child(run)
	(load("res://tools/dev/innenraum/innen_start.gd") as GDScript).call(
		&"isolate", "user://kraftwerk/"
	)
	(load("res://tools/dev/kraftwerk/kraftwerk_karte.gd") as GDScript).call(&"use")
	change_scene_to_file("res://src/world/world.tscn")
	await run.call(&"start")
	quit()
