class_name SaveLauncher
extends RefCounted
## Starts the game world from a validated save: picks the map (Neontal if the map is
## missing), prepares hints, switches the scene.


## [param data] must have gone through [method SaveGame.sanitize].
static func start(data: Dictionary) -> void:
	var karte: Dictionary = data["karte"]
	var dir := SaveGame.map_dir(karte)
	var state := SaveGame.map_state(data)
	var notice := ""
	if state == SaveGame.MapCheck.MISSING:
		dir = MapSource.NEONTAL_DIR
		notice = (
			"Die Karte „%s“ gibt es nicht mehr – es gilt Nivo."
			% MapSource.display_name(str(karte["name"]))
		)
	elif state == SaveGame.MapCheck.CHANGED:
		notice = (
			"Die Karte „%s“ wurde seit dem Speichern geändert."
			% MapSource.display_name(str(karte["name"]))
		)
	GameContext.reset()
	GameContext.play_only = true
	GameContext.pending_save = data
	GameContext.notice = notice
	begin(dir)


## Starts the game world on map [param dir] ("" or the Neontal folder = Neontal).
static func begin(dir: String) -> void:
	MapSource.active_dir = "" if dir == MapSource.NEONTAL_DIR else dir
	MapSource.reset()
	GameContext.play_only = true
	if SceneRouter.is_inside_tree():
		SceneRouter.go_to(SceneRouter.BUILD_WORLD)
