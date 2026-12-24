extends SceneTree
## One run with a picture of every pub, bar and club inside and of what is special there: light
## show, desk, stage, a bathroom upstairs, neon sign, bottles; then sits down in three houses.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/npc/nacht_abnahme.gd
## Pictures: `.tmp/shots/abnahme/`. End: "ABNAHME ERGEBNIS ok|FEHLER".


func _initialize() -> void:
	var run := (load("res://tools/dev/npc/nacht_abnahme_lauf.gd") as GDScript).new() as Node
	root.add_child(run)
	(load("res://tools/dev/innenraum/innen_start.gd") as GDScript).call(&"isolate", "user://nacht/")
	change_scene_to_file("res://src/world/world.tscn")
	await run.call(&"start")
	quit()
