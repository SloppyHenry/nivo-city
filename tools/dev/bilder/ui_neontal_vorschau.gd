extends SceneTree
## Erzeugt das Vorschaubild der mitgelieferten Karte Neontal (einmalig):
## godot --headless --path . -s res://tools/dev/bilder/ui_neontal_vorschau.gd


func _init() -> void:
	var map := MapStore.load_map(MapSource.NEONTAL_DIR)
	if map == null:
		print("Neontal nicht ladbar")
		quit(1)
		return
	var img := MapPreview.render(map)
	var err := img.save_png("res://resources/karten/neontal/vorschau.png")
	print("Vorschau gespeichert: ", err)
	quit(0 if err == OK else 1)
