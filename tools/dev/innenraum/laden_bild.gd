extends SceneTree
## Pictures of the shop rooms for their panes from afar ([ShopPictures]): one per model, business
## and room, with its depth. Run it again after changing furniture lists or rooms; a test tells.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/innenraum/laden_bild.gd
## Needs a window. Writes assets/textures/shops/rooms.png and rooms.json.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var lauf: Node = (load("res://tools/dev/innenraum/laden_bild_lauf.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start")
	quit()
