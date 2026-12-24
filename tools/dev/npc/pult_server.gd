extends "res://tools/dev/npc/lokal_server.gd"
## Server of `pult_zwei.sh`: players start in front of the techno club. Once both are inside
## (file `innen_<name>`) it sets them next to the desk; it would refuse such a jump of theirs.

const DIR := "res://.tmp/nacht_zwei/"

var _spot := Vector2.ZERO


func _go() -> void:
	await super()
	for who: String in ["Anna", "Ben"]:
		while not FileAccess.file_exists(DIR + "innen_" + who):
			await create_timer(0.5).timeout
	for p: Object in current_scene.get("host").call("server_core").call("online"):
		p.set("position", _spot)
	print("PULT Server: beide am Pult")
	FileAccess.open(DIR + "gesetzt", FileAccess.WRITE).close()


func _venue(_crowd: Object) -> Array:
	var city: Node = current_scene.get_node("ServerCity")
	var map: GDScript = load("res://src/game/shops/shop_map.gd")
	var core: Object = current_scene.get("host").call("server_core")
	var desk: GDScript = load("res://src/game/server/shop_desk.gd")
	for v: Object in desk.call("shops_of", core).get("venues").get("list"):
		if str(v.get("model")) == "nachtleben/techno_club":
			var stands: Array = v.get("stands")
			for i: int in stands.size():
				if str(stands[i]["art"]) == "dj":
					var spot: Vector3 = v.call("spot", i)
					_spot = Vector2(spot.x + 0.3, spot.z)
	for b: Object in city.get("buildings"):
		if "%s/%s" % [b.get("group"), b.get("model")] == "nachtleben/techno_club":
			var door: Dictionary = map.call("entrance", b)
			var out: Vector2 = door["dir"]
			return [CLUB, Vector2(door["pos"].x, door["pos"].z), out, out.orthogonal() * 0.1]
	return []
