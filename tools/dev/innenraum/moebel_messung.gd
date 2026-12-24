extends SceneTree
## Houses with a furniture list in a window: pictures and frame times of their fullest floor,
## empty, from the list ([HouseFurniture]) and with one node per piece.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/innenraum/moebel_messung.gd \
##     [<folder with house GLBs>] [ohne-einzeln]
## Default folder: `.tmp/haeuser`. Pictures: `.tmp/shots/moebelliste/`. Lines "MESSUNG …".


func _initialize() -> void:
	var run := (load("res://tools/dev/innenraum/moebel_messung_lauf.gd") as GDScript).new() as Node
	root.add_child(run)
	await run.call(&"start")
	quit()
