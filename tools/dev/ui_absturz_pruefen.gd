extends SceneTree
## Prüft nach einem abgebrochenen Lauf: alle Plätze lassen sich ohne Fehler lesen, jeder
## vorhandene Stand ist entweder vollständig gültig oder wird als beschädigt gemeldet,
## und ein gültiger Stand lässt sich laden (Struktur prüfen).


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
