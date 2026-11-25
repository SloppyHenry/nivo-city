class_name SaveLauncher
extends RefCounted
## Startet die Spielwelt aus einem geprüften Spielstand: Karte wählen (bei fehlender Karte
## Neontal), Hinweise vorbereiten, Szene wechseln.


## [param data] muss durch [method SaveGame.sanitize] gegangen sein.
static func start(data: Dictionary) -> void:
	var karte: Dictionary = data["karte"]
	var dir := SaveGame.map_dir(karte)
	var state := SaveGame.map_state(data)
	var notice := ""
	if state == SaveGame.MapCheck.MISSING:
		dir = MapSource.NEONTAL_DIR
		notice = "Die Karte „%s“ gibt es nicht mehr – es gilt Neontal." % str(karte["name"])
	elif state == SaveGame.MapCheck.CHANGED:
		notice = "Die Karte „%s“ wurde seit dem Speichern geändert." % str(karte["name"])
	GameContext.reset()
	GameContext.play_only = true
	GameContext.pending_save = data
	GameContext.notice = notice
	begin(dir)


## Spielwelt auf die Karte [param dir] ("" oder Neontal-Ordner = Neontal) starten.
static func begin(dir: String) -> void:
	MapSource.active_dir = "" if dir == MapSource.NEONTAL_DIR else dir
	MapSource.reset()
	GameContext.play_only = true
	if SceneRouter.is_inside_tree():
		SceneRouter.go_to(SceneRouter.BUILD_WORLD)
