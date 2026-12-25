extends "res://tools/dev/haus/haus_zwei_server.gd"
## Server of `raeume_zwei.sh`: the house brings its own rooms, and Anna furnished it before it had
## them: her pieces are in the storage as soon as the world is read.

const OLD_PIECES := 5


func _with_rooms() -> bool:
	return true


func _give(player: Object) -> void:
	var known: Array = (player.get("leben") as Dictionary).get("eigentum", [])
	super(player)
	if not known.is_empty():
		return
	var pieces := []
	for i: int in OLD_PIECES:
		pieces.append({"uid": "m%d" % i, "teil": "stuhl_holz", "x": i * 0.7, "y": 0.05, "z": 1.0})
	var old := {"typ": "wohnung:%s~8.0x12.0" % _house, "masse": 2, "rev": 3, "moebel": pieces}
	var key := "%s|%s" % [player.get("id"), _house]
	var rules: GDScript = load("res://src/game/server/home_rules.gd")
	var core: Object = current_scene.get("host").call("server_core")
	core.set("homes_state", rules.call("sanitize", {"eintraege": {key: old}, "lager": {}}))
