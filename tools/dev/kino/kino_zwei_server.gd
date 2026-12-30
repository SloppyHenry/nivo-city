extends SceneTree
## Dedicated server for `kino_zwei.sh` on the map with both cinemas. It sets a player down where
## its game asks for it (`<name>_platz.json`), as the way into the halls is tried by
## `kino_probe.gd`. Untyped: game classes load after the autoloads.

const DIR := "res://.tmp/kino_zwei/"
const EVENING := 1410.0

var _asked := {}


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	await process_frame
	load("res://src/build/maps/map_library.gd").set("root", "user://karten_e2e")
	var card: GDScript = load("res://tools/dev/kino/kino_karte.gd")
	card.call("use")
	change_scene_to_file("res://src/game/server/dedicated_server.tscn")
	while current_scene == null or current_scene.get("host") == null:
		await process_frame
	var life: Node = current_scene.get_node("ServerCity").get("life")
	while life.call("pending_units") > 0:
		await process_frame
	var core: Object = current_scene.get("host").call("server_core")
	(core.get("homes") as Array).clear()
	core.get("clock").set("seconds", EVENING)
	var lumo: Dictionary = card.get("LUMO")
	core.set("spawn", {"x": lumo["x"] - 6.0, "z": lumo["z"], "yaw": 0.0, "modus": 0})
	FileAccess.open(DIR + "bereit", FileAccess.WRITE).store_string("1")
	while true:
		core.get("clock").set("seconds", EVENING)
		for player: Object in core.call("records"):
			_set_down(player)
		await create_timer(0.1).timeout


func _set_down(player: Object) -> void:
	var file := "%s%s_platz.json" % [DIR, player.get("name")]
	if not FileAccess.file_exists(file):
		return
	var text := FileAccess.get_file_as_string(file)
	var spot: Variant = JSON.parse_string(text)
	if _asked.get(file) == text or not spot is Dictionary:
		return
	_asked[file] = text
	player.set("position", Vector2(spot["x"], spot["z"]))
	# A message from the old place may still be on its way: back and forth stays allowed.
	player.set("budget", 1000.0)
	print("KINO %s steht bei %s" % [player.get("name"), player.get("position")])
	FileAccess.open(file.replace("_platz.json", "_da"), FileAccess.WRITE).store_string(text)
