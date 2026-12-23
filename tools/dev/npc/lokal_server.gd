extends "res://tools/dev/npc/nacht_server.gd"
## Server of `lokal_zwei.sh`: like nacht_server.gd, new players start in front of the pub
## [constant PUB].

const PUB := "nachtleben/kneipe_altstadt"


func _venue(_crowd: Object) -> Array:
	var city: Node = current_scene.get_node("ServerCity")
	var map: GDScript = load("res://src/game/shops/shop_map.gd")
	for b: Object in city.get("buildings"):
		if "%s/%s" % [b.get("group"), b.get("model")] == PUB:
			var door: Dictionary = map.call("entrance", b)
			var out: Vector2 = door["dir"]
			var at := Vector2(door["pos"].x, door["pos"].z)
			return [BAR, at, out, out.orthogonal() * 0.1]
	return []
