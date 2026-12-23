extends SceneTree
## One of the two games of `nacht_zwei.sh`: joins the server like from the menu, stands in
## front of the club, notes once per second whom it shows there and takes pictures at the
## same moments as the other one.
##   … --script tools/dev/npc/nacht_gast.gd -- --port N --name Anna
## Result: `.tmp/nacht_zwei/<name>.json` and `<name>_<k>.png`. Untyped, see nacht_server.gd.

const DIR := "res://.tmp/nacht_zwei/"
## Seconds noted, and between two pictures.
const LONG := 45.0
const EVERY := 15

var _cam := Camera3D.new()
var _name := ""


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var port := int(args[1])
	_name = args[3]
	await _join(port)
	var mirror: Node = null
	for _k: int in 200:
		await create_timer(1.0).timeout
		mirror = root.find_child("TrafficMirror", true, false)
		if mirror != null and mirror.get("active"):
			break
	if mirror == null or not mirror.get("active"):
		print("NACHT FEHLER %s: kein Verkehr vom Server" % _name)
		quit(1)
		return
	print("NACHT %s: verbunden" % _name)
	await _watch(mirror)
	quit()


func _join(port: int) -> void:
	var konto: GDScript = load("res://tools/dev/abnahme/e2e_konto_netz.gd")
	var account: Dictionary = await konto.call("account", root, "ws://127.0.0.1:%d" % port, _name)
	var context: Variant = load("res://src/game/game_context.gd")
	context.set("net_mode", 1)
	context.set("net_name", _name)
	context.set("net_address", "127.0.0.1")
	context.set("net_port", port)
	context.set("net_account", account)
	load("res://src/game/save_launcher.gd").call("begin", "")


func _watch(mirror: Node) -> void:
	var at: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "ort.json"))
	var door := Vector2(at["x"], at["z"])
	var out := Vector3(at["ox"], 0.0, at["oz"])
	var side := Vector3(at["sx"], 0.0, at["sz"])
	var life: Node = mirror.get("life")
	life.add_child(_cam)
	await create_timer(40.0).timeout  # time for the evening to get going, and for the other one
	var modes := root.find_child("PlayerModeSwitch", true, false)
	if modes == null or not mirror.get("active"):
		print("NACHT FEHLER %s: Verbindung verloren" % _name)
		return
	var y: float = modes.get("avatar").global_position.y
	var eye := Vector3(door.x, y + 2.8, door.y) + out * 5.0 + side * 6.0
	_cam.look_at_from_position(eye, Vector3(door.x, y + 1.0, door.y) + out)
	_cam.make_current()
	var notes := []
	var shot := -1
	var until := Time.get_unix_time_from_system() + LONG
	while Time.get_unix_time_from_system() < until:
		var now := Time.get_unix_time_from_system()
		notes.append([now, _people(mirror, life, door)])
		if int(now) / EVERY != shot:
			shot = int(now) / EVERY
			if DisplayServer.get_name() != "headless":
				root.get_texture().get_image().save_png("%s%s_%d.png" % [DIR, _name, shot])
		var next := floorf(now * 2.0 + 1.0) / 2.0
		while Time.get_unix_time_from_system() < next:
			await process_frame
	var file := FileAccess.open("%s%s.json" % [DIR, _name], FileAccess.WRITE)
	file.store_string(JSON.stringify(notes))
	file.close()


## Per person shown within 20 m of the door: place, pose and reaction as displayed.
func _people(mirror: Node, life: Node, door: Vector2) -> Dictionary:
	var out := {}
	var list: Array = life.get("citizens").get("citizens")
	var states: Dictionary = mirror.get("_people")
	for i: int in list.size():
		var c: Node3D = list[i]
		var p := Vector2(c.global_position.x, c.global_position.z)
		if c.visible and p.distance_to(door) < 20.0 and states.has(i):
			var flags := int((states[i]["to"] as Vector4).w)
			out[str(i)] = [p.x, p.y, flags & 224, (flags >> 8) & 31]
	return out
