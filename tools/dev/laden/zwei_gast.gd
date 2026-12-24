extends "res://tools/dev/npc/lokal_gast.gd"
## One of the two games of `laden_zwei.sh`: both empty the same shelf, see each other's
## baskets, Ben pays, Anna walks out without paying.

## So long (ms) the shop may take to load on a busy machine.
const LOADING := 120000

var _shop: Node


func _watch(mirror: Node) -> void:
	_modes = root.find_child("PlayerModeSwitch", true, false)
	_use = root.find_child("Einkaufen", true, false)
	await _together("da")
	await _go_in()
	if _shop == null:
		return
	await _together("drin")
	var i := await _empty_the_shelf()
	await _together("leer")
	await create_timer(1.0).timeout
	var got := {}
	for who: String in ["Anna", "Ben"]:
		got[who] = int(_load_note("genommen_" + who)[0])
	var room := int(_shop.call("compartment", i)["platz"])
	_check(got["Anna"] + got["Ben"] == room, "jedes Stück nur einmal: %s von %d" % [got, room])
	_check(int(_shop.get("goods").call("left", i)) == 0, "Fach leer")
	_check((_shop.get("customers") as Dictionary).size() == 2, "sieht beide Kunden")
	if DisplayServer.get_name() != "headless":
		root.get_texture().get_image().save_png("%s%s_laden.png" % [DIR, _name])
	await _together("gesehen")
	var plan: Dictionary = _shop.get("plan")
	if _name == "Ben":
		await _pay(plan)
	await _together("bezahlt")
	if _name == "Anna":
		var door: Array = plan["tuer"]
		await _to(float(door[0]), float(door[1]) + 1.0)
		await _to(float(door[0]), float(door[1]) - 3.0)
	await create_timer(3.0).timeout
	await _together("draussen")
	_check((_shop.get("customers") as Dictionary).is_empty(), "Alarm: Korb wieder leer")
	var left := int(_shop.get("goods").call("left", i))
	_check(left >= got["Anna"], "Annas Ware wieder im Regal (%d)" % left)
	_check(bool(mirror.get("active")), "Verbindung hält")
	await _together("ende")


func _go_in() -> void:
	if DisplayServer.get_name() == "headless":
		_announce_houses()
	var from := Time.get_ticks_msec()
	while _shop == null and Time.get_ticks_msec() - from < LOADING:
		var views: Dictionary = _use.get("rooms").get("_views")
		if not views.is_empty():
			_shop = views.values()[0]
		await create_timer(0.3).timeout
	if _shop == null:
		var at: Vector3 = _modes.get("avatar").global_position
		var rooms: Array = Array(_use.get("rooms").get("streamer").call("loaded"))
		print("LOKAL FEHLER %s: kein Laden geladen, steht bei %s, Häuser %s" % [_name, at, rooms])
		return
	print("LOKAL %s: Laden nach %d ms" % [_name, Time.get_ticks_msec() - from])
	var door: Array = _shop.get("plan")["tuer"]
	var aside := 0.4 if _name == "Anna" else -0.4
	await _to(float(door[0]) + aside, float(door[1]) - 1.5)
	await _to(float(door[0]) + aside, float(door[1]) + 1.0)
	await create_timer(1.0).timeout
	_check(_use.get("shop") == _shop, "im Laden")


## Without a window the places of the houses cannot be read back from their MultiMeshes
## ([InteriorCityScan]); the map of the shops knows those that matter here.
func _announce_houses() -> void:
	var map: Object = _use.get("rooms").get("map")
	var interiors := root.find_child("InteriorGame", true, false)
	for site: Dictionary in map.get("sites"):
		var id := str(site["id"])
		interiors.call("add_building", map.call("model_of", id), map.call("frame_of", id))


## Both take a basket and reach for the same compartment at the same time: the closest one to
## the door that one of them alone could nearly empty.
func _empty_the_shelf() -> int:
	var plan: Dictionary = _shop.get("plan")
	var door: Array = plan["tuer"]
	var best := 0
	var best_d := INF
	for i: int in (plan["faecher"] as Array).size():
		var c: Dictionary = plan["faecher"][i]
		var d := Vector2(float(c["x"]) - float(door[0]), float(c["z"]) - float(door[1])).length()
		var most := int((_shop.get("wares") as Dictionary)[str(c["ware"])]["max"])
		if d < best_d and not bool(c["bedient"]) and int(c["platz"]) < most * 2:
			best = i
			best_d = d
	var stack: Array = plan["koerbe"][0]
	_put(Vector2(float(stack[0]), float(stack[1])))
	await create_timer(1.0).timeout
	_use.call("_ask", "korb", 0)
	await create_timer(1.0).timeout
	var c: Dictionary = plan["faecher"][best]
	var out := Vector2(0, -1).rotated(-deg_to_rad(float(c["grad"])))
	var aside := out.orthogonal() * (0.4 if _name == "Anna" else -0.4)
	_put(Vector2(float(c["x"]), float(c["z"])) + out * 0.9 + aside)
	await create_timer(1.0).timeout
	await _together("greifen")
	for k: int in 14:
		_use.call("_ask", "nehmen", best)
		await create_timer(0.15).timeout
	await create_timer(1.0).timeout
	var mine: Dictionary = (_shop.get("customers") as Dictionary).get(_use.call("me"), {})
	_store("genommen_" + _name, [(mine.get("stuecke", []) as Array).size()])
	return best


func _pay(plan: Dictionary) -> void:
	var till: Dictionary = plan["kassen"][0]
	_put(Vector2(float(till["kunde"][0]), float(till["kunde"][1])))
	await create_timer(1.0).timeout
	_use.call("_ask", "auflegen", 0)
	await create_timer(0.5).timeout
	for k: int in 14:
		_use.call("_ask", "scannen", 0)
		await create_timer(0.15).timeout
	_use.call("_ask", "bezahlen", -1)
	await create_timer(1.0).timeout
	var mine: Dictionary = (_shop.get("customers") as Dictionary).get(_use.call("me"), {})
	_check((mine.get("stuecke", []) as Array).is_empty(), "bezahlt")


## Walks to (x, z) of the shop's plan.
func _to(x: float, z: float) -> void:
	var at := (_shop as Node3D).to_global(Vector3(x, 0, z))
	await _walk(Vector2(at.x, at.z))


func _put(local: Vector2) -> void:
	var at := (_shop as Node3D).to_global(Vector3(local.x, 0, local.y))
	_use.get("client").set("jump_next", true)
	_modes.get("avatar").call("place", Vector2(at.x, at.z), 0.0)
