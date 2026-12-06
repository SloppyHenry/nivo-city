extends SceneTree
## Checks after an aborted run: all slots can be read without errors, every
## existing save is either fully valid or reported as damaged,
## and a valid save can be loaded (check the structure).


func _initialize() -> void:
	SaveGame.root = "user://spielstaende_absturz"
	var bad := 0
	for e: Dictionary in SaveGame.list():
		var state := "leer"
		if not bool(e["leer"]):
			state = "ok" if bool(e["ok"]) else "beschädigt"
		print("PLATZ ", e["slot"], " ", state)
		if state == "ok":
			var d: Dictionary = e["daten"]
			if SaveGame.sanitize(d).is_empty():
				bad += 1
	print("ABSTURZ PRÜFUNG ", "OK" if bad == 0 else "FEHLER")
	quit(bad)
