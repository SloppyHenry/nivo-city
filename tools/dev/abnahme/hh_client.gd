extends "res://tools/dev/abnahme/g1b_client.gd"
## End to end: two players in one home, both use its furniture and the light switch.
##   godot --headless --path . --script tools/dev/abnahme/hh_start.gd -- --role wirtin|gast --port N
## See hh_e2e.sh. Output like g1b_client ("E2E ok|FEHLER …").

const FRIDGE := "kuehlschrank"

## Last room state per owner, last answer about a visit.
var _rooms: Dictionary = {}
var _visit: Dictionary = {}


func _run() -> void:
	var role := str(_args.get("role", "wirtin"))
	if await _join(str(_args.get("name", "Anna"))):
		_client.home_received.connect(
			func(owner: String, stand: Dictionary) -> void: _rooms[owner] = stand
		)
		_client.taxi_answered.connect(
			func(msg: Dictionary) -> void:
				if str(msg["typ"]) == HomeMessage.BESUCH_STAND:
					_visit = msg["besuch"]
		)
		_walking = true
		if role == "wirtin":
			await _host()
		else:
			await _guest()
	if _client != null:
		_client.leave()
		await _pause(0.5)
	print("E2E ENDE %s Fehler: %d" % [role, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


## Anna lets Ben in, opens the fridge and later finds what Ben did.
func _host() -> void:
	var me := _client.state.player_id
	_check("Anna sieht Ben", await _wait(60.0, func() -> bool: return _others.has("ben")))
	await _pause(2.0)
	_client.place = ServerPlace.home_of(me)
	_client.request_home()
	_check("Anna in ihrer Wohnung", await _wait(10.0, func() -> bool: return _rooms.has(me)))
	var rang := func() -> bool: return str(_visit.get("ergebnis", "")) == "klingelt"
	_check("es klingelt", await _wait(30.0, rang), str(_visit))
	_ask_visit("einlassen", {"besucher": str(_visit.get("besucher", ""))})
	_check("Anna sieht Ben drinnen", await _wait(20.0, func() -> bool: return _others.has("ben")))
	await _pause(2.0)
	_use(me, _uid(me, FRIDGE), _door())
	_check("Annas Kühlschrank ist auf", await _wait(5.0, _open_at(me, true)))
	_check("Ben hat das Licht ausgemacht", await _wait(20.0, _dark_at(me, true)))
	_check("Ben hat den Kühlschrank zugemacht", await _wait(10.0, _open_at(me, false)))
	_use(me, HomeLights.DOOR, "licht")
	_check("Anna macht das Licht an", await _wait(5.0, _dark_at(me, false)))
	_check("Ben sitzt", await _wait(10.0, func() -> bool: return _seat_taken(me)))
	_check("nichts abgelehnt", _rejected.is_empty(), str(_rejected))
	_use(me, _seat(me), "")
	var refused := func() -> bool: return _rejected.has(HomeUseDesk.ERR_USE)
	_check("Bens Platz ist für Anna besetzt", await _wait(5.0, refused), str(_rejected))
	_check("Bens Platz wird frei", await _wait(20.0, func() -> bool: return not _seat_taken(me)))


## Ben rings, comes in, sees Anna's fridge open and uses things himself.
func _guest() -> void:
	_check("Ben sieht Anna", await _wait(60.0, func() -> bool: return _others.has("anna")))
	var anna := str(_others.get("anna", {}).get("id", ""))
	_check("Anna geht hinein", await _wait(30.0, func() -> bool: return not _others.has("anna")))
	await _pause(1.0)
	_use(anna, HomeLights.DOOR, "licht")
	var refused := func() -> bool: return _rejected.has(HomeUseDesk.ERR_USE)
	_check("von draußen geht kein Schalter", await _wait(5.0, refused), str(_rejected))
	_rejected.clear()
	_ask_visit("klingeln", {"besitzer": anna})
	var inside := func() -> bool: return str(_visit.get("ergebnis", "")) == "herein"
	_check("Ben darf herein", await _wait(30.0, inside), str(_visit))
	_client.place = ServerPlace.home_of(anna)
	_client.request_home(anna)
	_check("Ben bekommt die Wohnung", await _wait(10.0, func() -> bool: return _rooms.has(anna)))
	_check("Ben sieht Anna drinnen", await _wait(10.0, func() -> bool: return _others.has("anna")))
	_check("Ben sieht den offenen Kühlschrank", await _wait(20.0, _open_at(anna, true)))
	await _pause(1.0)
	_use(anna, HomeLights.DOOR, "licht")
	_check("Ben macht das Licht aus", await _wait(5.0, _dark_at(anna, true)))
	_use(anna, _uid(anna, FRIDGE), _door())
	_check("Ben macht den Kühlschrank zu", await _wait(5.0, _open_at(anna, false)))
	_check("Ben sieht Annas Licht wieder an", await _wait(10.0, _dark_at(anna, false)))
	_use(anna, _seat(anna), "")
	_check("Ben setzt sich", await _wait(5.0, func() -> bool: return _seat_taken(anna)))
	await _pause(4.0)
	_check("nichts abgelehnt", _rejected.is_empty(), str(_rejected))


func _use(owner: String, uid: String, part: String) -> void:
	_client.request(
		func(id: int, me: String) -> Dictionary:
			return HomeMessage.use_part(id, me, owner, uid, part)
	)


func _ask_visit(action: String, fields: Dictionary) -> void:
	_client.request(
		func(id: int, me: String) -> Dictionary: return HomeMessage.visit(id, me, action, fields)
	)


func _pause(seconds: float) -> void:
	await _wait(seconds, func() -> bool: return false)


## Uid of the first piece of [param owner]'s home used as [param use].
func _uid(owner: String, use: String) -> String:
	for m: Dictionary in (_rooms.get(owner, {}) as Dictionary).get("moebel", []):
		if str(HomeUseDesk.usage().get(str(m["teil"]), "")) == use:
			return str(m["uid"])
	return ""


func _seat(owner: String) -> String:
	return _uid(owner, "sitzen")


func _seat_taken(owner: String) -> bool:
	var taken: Dictionary = (_rooms.get(owner, {}) as Dictionary).get("belegt", {})
	return taken.has(_seat(owner))


## First control of the fridge in the starter home.
func _door() -> String:
	for owner: String in _rooms:
		for m: Dictionary in _rooms[owner].get("moebel", []):
			if str(HomeUseDesk.usage().get(str(m["teil"]), "")) == FRIDGE:
				return str(HomeParts.controls(str(m["teil"]))[0]["id"])
	return ""


func _open_at(owner: String, wanted: bool) -> Callable:
	return func() -> bool:
		var parts: Dictionary = (_rooms.get(owner, {}) as Dictionary).get("teile", {})
		return (_door() in parts.get(_uid(owner, FRIDGE), [])) == wanted


func _dark_at(owner: String, wanted: bool) -> Callable:
	return func() -> bool:
		var dark: Array = (_rooms.get(owner, {}) as Dictionary).get("dunkel", [])
		return dark.is_empty() != wanted
