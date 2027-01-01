extends SceneTree
## Tries out the power station, its gates, the towpath and the forest on the city map itself.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/kraftwerk/kraftwerk_stadt.gd [part …]
## Parts: tueren, geraete, aufzug, tor (as in kraftwerk_probe.gd), sitzen, wege, kanal.
## Pictures: `.tmp/shots/kraftwerk/`. End: "KRAFTWERK ERGEBNIS ok|FEHLER".


func _initialize() -> void:
	var lauf := load("res://tools/dev/kraftwerk/kraftwerk_stadt_lauf.gd") as GDScript
	var run := lauf.new() as Node
	root.add_child(run)
	(load("res://tools/dev/innenraum/innen_start.gd") as GDScript).call(
		&"isolate", "user://kraftwerk_stadt/"
	)
	SceneRouter.go_to(SceneRouter.BUILD_WORLD)  # as the menu does: with terrain and water
	await run.call(&"start")
	quit()
