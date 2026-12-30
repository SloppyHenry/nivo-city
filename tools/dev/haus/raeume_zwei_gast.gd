extends "res://tools/dev/haus/haus_zwei_gast.gd"
## One of the two games of `raeume_zwei.sh`: both walk through the open street door. Anna finds her
## old furniture in the storage and puts two pieces up, Ben sees them and her, only Anna furnishes.

const OLD_PIECES := 5

var _house: Node


func _watch(mirror: Node) -> void:
	_modes = root.find_child("PlayerModeSwitch", true, false)
	_game = root.find_child("InteriorGame", true, false)
	_flat = root.find_child("GekaufteWohnung", true, false)
	_house = root.find_child("HausEinrichtung", true, false)
	var at: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "ort.json"))
	var door := Vector2(at["x"], at["z"])
	var out := Vector2(at["ox"], at["oz"])
	var address := str(_load_note("haus.json")[0])
	await _together("da")
	await _walk(door + out * 1.5)
	for k: int in 240:
		if (
			str(_house.get("address")) == address
			and not (_house.get("states") as Dictionary).is_empty()
		):
			break
		await create_timer(0.5).timeout
	_check(str(_house.get("address")) == address, "Haus erkannt: %s" % [_house.get("address")])
	await _walk(door - out * 2.6)
	await create_timer(3.0).timeout
	var here := str((_game.get("place") as Dictionary).get("gebaeude", ""))
	_check(here == address.get_slice("#", 0), "steht im Haus: %s" % here)
	await _together("drin")
	if _name == "Anna":
		_check(_stored() == OLD_PIECES, "%d alte Möbel im Lager" % _stored())
		await _put_up(address)
	_store("eingerichtet_" + _name, 1)
	await _wait_for_note("eingerichtet_Anna")
	await create_timer(3.0).timeout
	_check(_standing(address) == PIECES.size(), "sieht %d Möbel" % _standing(address))
	var seen := 0
	for f: Node3D in (_game.get("others").get("_figures") as Dictionary).values():
		seen += 1 if f.is_visible_in_tree() else 0
	_check(seen == 1, "sieht den anderen im Haus (%d)" % seen)
	_check(str(_house.get("_verb")).is_empty() == (_name == "Ben"), "Einrichten nur für Anna")
	root.get_texture().get_image().save_png("%s%s_haus.png" % [DIR, _name])
	await _together("gesehen")
	if _name == "Anna":
		_house.call("open_editor")
		await create_timer(2.0).timeout
		_check(_game.get("editor").get("active"), "Einrichtung offen")
		root.get_texture().get_image().save_png("%s%s_einrichten.png" % [DIR, _name])
		_game.get("editor").call("close")
	await _walk(door + out * 3.0)
	await create_timer(1.0).timeout
	_check((_game.get("place") as Dictionary).is_empty(), "wieder draußen")
	_check(bool(mirror.get("active")), "Verbindung hält")
	await _together("ende")


func _client() -> Object:
	return root.find_child("GameSession", true, false).get("client")


func _stored() -> int:
	var sum := 0
	for d: Dictionary in _client().get("state").get("storage"):
		sum += int(d["anzahl"])
	return sum


func _standing(address: String) -> int:
	var looks: Dictionary = _house.get("_shown")
	return (looks[address].get("piece_nodes") as Dictionary).size() if looks.has(address) else 0


func _put_up(address: String) -> void:
	var message: GDScript = load("res://src/game/net/home_message.gd")
	for piece: String in PIECES:
		for spot: int in 120:
			if _standing(address) > PIECES.find(piece):
				break
			var action := {"art": "setzen", "teil": piece, "rot": 0}
			action.merge({"x": (spot % 10) * 0.55 - 2.5, "z": floorf(spot / 10.0) * 0.5 - 4.5})
			_client().call(
				"request",
				func(id: int, me: String) -> Dictionary:
					var msg: Dictionary = message.call("change", id, me, action, "")
					msg["adresse"] = address
					return msg
			)
			await create_timer(0.3).timeout
