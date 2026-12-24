extends SceneTree
## Seats, beds and basins of a house in the real game: the test house ([code]testhaus.gd[/code])
## takes the place of the post offices; a player sits down, lies down, walks down the steps into
## the basin, swims and climbs out, all through input and server.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/innenraum/moebel_spiel.gd
## Pictures: `.tmp/shots/moebel/`. End: "MOEBEL ERGEBNIS ok|FEHLER".


func _initialize() -> void:
	var run := (load("res://tools/dev/innenraum/moebel_spiel_lauf.gd") as GDScript).new() as Node
	root.add_child(run)
	(load("res://tools/dev/innenraum/innen_start.gd") as GDScript).call(
		&"isolate", "user://moebel/"
	)
	run.call(&"swap_house")
	change_scene_to_file("res://src/world/world.tscn")
	await run.call(&"start")
	quit()
