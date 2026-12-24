extends "res://tools/dev/npc/nacht_server.gd"
## Server of `laden_zwei.sh`: noon, new players start in front of the supermarket.

const HOUSE := "stadtbauten/supermarkt"
const NOON := 900.0


func _go() -> void:
	await super()
	current_scene.get("host").call("server_core").get("clock").set("seconds", NOON)


func _venue(_crowd: Object) -> Array:
	var city: Node = current_scene.get_node("ServerCity")
	var map: Object = load("res://src/game/shops/shop_map.gd").call("of", city.get("buildings"))
	for site: Dictionary in map.get("sites"):
		if map.call("model_of", str(site["id"])) == HOUSE:
			var out := Vector2(site["ox"], site["oz"])
			return [BAR, Vector2(site["x"], site["z"]), out, out.orthogonal() * 0.1]
	return []
