extends "res://tools/dev/abnahme/p17_run.gd"
## Window test of editor package 17 (--script, untyped): map settings (time of day, weather,
## border), the border in the game (scenery, soft border), "Hier starten" and "Veröffentlichen"
## against a mocked admin service. Each part once with mouse/keys and once with the gamepad.
## Steam Deck profile: environment variable SteamDeck=1 (the window stays as it is).
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/abnahme/p17_karte_einstellungen.gd
## Output "P17 ok|FEHLER <Name>", pictures in .tmp/shots/p17_*.png, last line "P17 ERGEBNIS n/m".

const Parts := preload("res://tools/dev/abnahme/p17_parts.gd")
const TEST_NAME := "P17 Probe"

var map: Object = null
var maps: Object = null


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	await frames(320)
	bm = current_scene.get_node_or_null("BuildMode") if current_scene != null else null
	if bm == null:
		check("Szene geladen", false)
		_finish()
		return
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	Spaet.of("FernStore").path = "user://p17_fern_server.json"  # leaves the real "Meine Server" alone
	deck = bm.get("dock").get("ui_scale") > 1.0
	print("P17 Profil: %s" % ("Steam Deck" if deck else "Desktop"))
	map = bm.get("map")
	maps = bm.get("maps")
	var id: String = maps.get("session").call("save_as", TEST_NAME)
	check("Testkarte gespeichert", not id.is_empty(), id)
	await Parts.settings(self)
	await Parts.border(self)
	await Parts.here(self)
	await Parts.publish(self)
	Spaet.of("MapLibrary").delete_map(id)
	DirAccess.remove_absolute(Spaet.of("FernStore").path)
	_finish()


func _finish() -> void:
	print("P17 ERGEBNIS %d/%d" % [ok, total])
	quit(0 if ok == total else 1)
