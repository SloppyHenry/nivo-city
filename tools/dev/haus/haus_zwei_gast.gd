extends "res://tools/dev/npc/lokal_gast.gd"
## One of the two games of `haus_zwei.sh`: Anna furnishes her house, Ben walks in through the
## street door, sees her and her furniture, and cannot furnish.

const LOADING_S := 120.0
const PIECES := ["stuhl_holz", "pflanze_monstera"]

var _game: Node
var _flat: Node


func _watch(mirror: Node) -> void:
	_modes = root.find_child("PlayerModeSwitch", true, false)
	_game = root.find_child("InteriorGame", true, false)
	_flat = root.find_child("GekaufteWohnung", true, false)
	var address := str(_load_note("haus.json")[0])
	await _together("da")
	await create_timer(3.0).timeout
	if _name == "Ben":
		await _wait_for_note("eingerichtet_Anna")
	if not await _enter(address):
		_store("eingerichtet_" + _name, 1)
		return
	if _name == "Anna":
		await _furnish()
	_store("eingerichtet_" + _name, 1)
	await _together("drin")
	await create_timer(4.0).timeout
	var pieces: Dictionary = _flat.get("furnishing").get("piece_nodes")
	_check(pieces.size() == PIECES.size(), "sieht %d Möbel" % pieces.size())
	var figures: Dictionary = _game.get("others").get("_figures")
	var seen := 0
	for f: Node3D in figures.values():
		seen += 1 if f.is_visible_in_tree() else 0
	_check(seen == 1, "sieht den anderen im Haus (%d)" % seen)
	_check(str(_flat.get("_verb")).is_empty() == (_name == "Ben"), "Einrichten nur für Anna")
	root.get_texture().get_image().save_png("%s%s_haus.png" % [DIR, _name])
	await _together("gesehen")
	_game.get("flats").call("leave", _modes.get("avatar"))
	await create_timer(3.0).timeout
	_check(not bool(_game.get("flats").call("is_inside")), "wieder draußen")
	_check(bool(mirror.get("active")), "Verbindung hält")
	await _together("ende")


func _wait_for_note(label: String) -> void:
	for k: int in 2400:
		if FileAccess.file_exists(DIR + label):
			return
		await create_timer(0.1).timeout


## Walks to the street door and presses F there.
func _enter(address: String) -> bool:
	var doors: Object = _game.get("flats").get("house_doors")
	var door := {}
	for k: int in int(LOADING_S * 2.0):
		for d: Dictionary in doors.get("_list"):
			if d["adresse"] == address:
				door = d
		if not door.is_empty():
			break
		await create_timer(0.5).timeout
	if door.is_empty():
		_check(false, "Haus nicht gefunden: " + address)
		return false
	var at: Vector3 = door["welt"]
	var rein: Vector3 = door["welt_rein"]
	await _walk(Vector2(at.x, at.z) - Vector2(rein.x, rein.z) * 1.2)
	await create_timer(2.0).timeout
	var press := InputEventAction.new()
	press.action = "interact"
	press.pressed = true
	Input.parse_input_event(press)
	for k: int in 60:
		await create_timer(0.5).timeout
		if _game.get("flats").call("is_inside") and not bool(_game.get("flats").get("busy")):
			_check(true, "im Haus von Anna")
			return true
	_check(false, "Tür bleibt zu, Hinweis: %s" % [_game.get("flats").call("hint", door)])
	return false


## Two pieces wherever the rules find room, through the server like the editor does.
func _furnish() -> void:
	await create_timer(3.0).timeout
	var client: Object = root.find_child("GameSession", true, false).get("client")
	var message: GDScript = load("res://src/game/net/home_message.gd")
	var typ := str(_flat.get("typ"))
	var where := str(_flat.get("address"))
	for piece: String in PIECES:
		for spot: int in 48:
			var have := (_flat.get("furnishing").get("piece_nodes") as Dictionary).size()
			if have > PIECES.find(piece):
				break
			var action := {"art": "setzen", "teil": piece, "rot": 0}
			action.merge({"x": (spot % 8) * 0.6 - 2.1, "z": (spot / 8) * 0.8 - 2.0})
			client.call(
				"request",
				func(id: int, me: String) -> Dictionary:
					var msg: Dictionary = message.call("change", id, me, action, typ)
					msg["adresse"] = where
					return msg
			)
			await create_timer(0.3).timeout
