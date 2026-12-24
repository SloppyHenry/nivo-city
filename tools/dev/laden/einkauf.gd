extends SceneTree
## Shopping without a menu in the real game: supermarket, shop with a service counter, clothes
## shop and electronics, each from the door to the till, by keyboard and mouse or by pad.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/laden/einkauf.gd [form …]
## Pictures: `.tmp/shots/laden/`. End: "EINKAUF ERGEBNIS ok|FEHLER".


func _initialize() -> void:
	var run := (load("res://tools/dev/laden/einkauf_lauf.gd") as GDScript).new() as Node
	root.add_child(run)
	(load("res://tools/dev/innenraum/innen_start.gd") as GDScript).call(&"isolate", "user://laden/")
	change_scene_to_file("res://src/world/world.tscn")
	await run.call(&"start")
	quit()
