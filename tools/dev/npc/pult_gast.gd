extends "res://tools/dev/npc/lokal_gast.gd"
## One of the two games of `pult_zwei.sh`: Anna takes the DJ desk of the techno club, Ben stands
## beside it. Both note scene and server time: they must see the same show, and only
## Anna may set the desk. Result: `.tmp/nacht_zwei/show_<name>`, pictures and "LOKAL …" lines.

var _show: Node
var _play: Node
var _house := ""


func _watch(mirror: Node) -> void:
	_modes = root.find_child("PlayerModeSwitch", true, false)
	_use = root.find_child("NachtNutzen", true, false)
	_show = root.find_child("Lichtshow", true, false)
	_play = root.find_child("Pult", true, false)
	await _together("da")
	var stand := await _at_desk()
	await _together("drin")
	if _name == "Anna":
		_use.call("_ask", _house, stand)
		await create_timer(2.0).timeout
		_check(_play.call("is_open"), "Anna steht am Pult")
	await _notes("auto", 40)
	if _name == "Ben":
		_foreign_wish()
		await create_timer(1.0).timeout
		_check(_desk_light().is_empty(), "Ben darf das Pult nicht verstellen")
	await _together("fremd")
	if _name == "Anna":
		_play.call("_change", "licht", "farbe", 0)
		_play.get("card").call("pick_scene", 4)
	await create_timer(1.5).timeout
	_check(str(_show.get("scene")) == "Drop", "sieht Drop: %s" % _show.get("scene"))
	await _notes("pult", 20)
	await _picture("drop")
	await _together("gesehen")
	if _name == "Anna":
		_play.get("card").call("toggle_dark")
	await create_timer(1.0).timeout
	_check(str(_show.get("scene")) == "Blackout", "sieht Blackout: %s" % _show.get("scene"))
	await _picture("blackout")
	await _together("dunkel")
	if _name == "Anna":
		_use.call("escape_close")
	await create_timer(1.5).timeout
	_check(_desk_light().is_empty(), "Automatik, nachdem Anna weg ist")
	await _together("ende")
	var mirror_ok: bool = mirror.get("active")
	_check(mirror_ok, "Verbindung hält")


## Through the door, then to the desk once the server has set the player there
## (pult_server.gd). Returns the stand.
func _at_desk() -> int:
	var spot := Vector3.INF
	var stand := -1
	for v: Object in _use.get("venues").get("list"):
		if str(v.get("model")) == "nachtleben/techno_club":
			_house = v.get("id")
			stand = _dj(v)
			spot = v.call("spot", stand)
	var av := _modes.get("avatar") as Node3D
	var at: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "ort.json"))
	var door := Vector2(at["x"], at["z"])
	var out := Vector2(at["ox"], at["oz"])
	await _walk(door + out * 1.5)
	await create_timer(6.0).timeout
	await _walk(door - out * 2.5)
	await create_timer(3.0).timeout
	print("LOKAL %s: in der Tür %s" % [_name, av.position])
	_store("innen_" + _name, 1)
	for k: int in 300:
		if FileAccess.file_exists(DIR + "gesetzt"):
			break
		await create_timer(0.1).timeout
	av.position.y = spot.y
	av.call("place", Vector2(spot.x + 0.3, spot.z), 0.0)
	await create_timer(3.0).timeout
	_check(av.position.distance_to(spot) < 1.2, "am Pult: %s, Platz %s" % [av.position, spot])
	return stand


static func _dj(venue: Object) -> int:
	var stands: Array = venue.get("stands")
	for i: int in stands.size():
		if str(stands[i]["art"]) == "dj":
			return i
	return -1


func _foreign_wish() -> void:
	var message: GDScript = load("res://src/game/net/stage_message.gd")
	var i := _dj(_use.get("venues").call("venue", _house))
	var place := {"haus": _house, "platz": i}
	var wish := {"licht": {"blackout": true}}
	_use.get("client").call(
		"request",
		func(id: int, me: String) -> Dictionary:
			return message.call("change", id, me, place, wish, -1)
	)


func _desk_light() -> String:
	return _play.get("link").call("light", _house)


func _notes(label: String, count: int) -> void:
	var out := []
	for k: int in count:
		out.append([_use.get("life").get("clock").call(), _show.get("scene"), _show.get("_title")])
		await create_timer(0.25).timeout
	_store("show_%s_%s" % [label, _name], out)


func _picture(label: String) -> void:
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s%s_%s.png" % [DIR, _name, label])
