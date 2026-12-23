class_name CinemaDesk
extends RefCounted
## Server counter for the cinemas: hands changes of PC and phone to the halls in Rust
## (`CinemaHalls`, native/rust/src/cinema) and tells everybody in the hall. The halls hang on the
## [ServerCore] as meta data and are not saved. The admin can switch all cinemas off
## ([constant KEY_ON]).

const NATIVE := &"CinemaHalls"
const ERR_CINEMA := "kino"
const KEY_ON := "kino"
const META := &"cinema_halls"
const META_OFF := &"cinema_off"
const UNAVAILABLE_TEXT := "Kinos sind auf diesem Server nicht verfügbar"
const PLACE_TEXT := "Geh zuerst in einen Kinosaal"
const STEP := 0.5

## Milliseconds of the running film; tests set their own.
static var now_ms: Callable = Time.get_ticks_msec


static func handles(type: String) -> bool:
	return type in CinemaMessage.REQUESTS


## Takes over the admin's switch; missing or wrong values keep what was set.
static func apply_admin(core: ServerCore, values: Dictionary) -> void:
	if values.get(KEY_ON) is bool:
		core.set_meta(META_OFF, not values[KEY_ON])


static func available(core: ServerCore) -> bool:
	return ClassDB.class_exists(NATIVE) and not bool(core.get_meta(META_OFF, false))


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	if not available(core):
		return [GameMessage.error(ERR_CINEMA, UNAVAILABLE_TEXT, msg)]
	var halls := _halls(core)
	if str(msg["typ"]) == CinemaMessage.KINO_HOLEN:
		return _stands(halls, [player.id])
	if not player.connected or not player.has_position:
		return [GameMessage.error(ERR_CINEMA, PLACE_TEXT, msg)]
	var viewers: PackedStringArray = halls.call(&"viewers_with", player.id)
	var wish: Dictionary = msg["aenderung"]
	if str(wish.get("aktion", "")) == "verlassen":
		halls.call(&"leave", player.id)
		return _stands(halls, viewers)
	var text := JSON.stringify(wish)
	var error: String = halls.call(
		&"change", player.id, player.name, player.position, text, now_ms.call()
	)
	if not error.is_empty():
		return [GameMessage.error(ERR_CINEMA, error, msg)]
	return _stands(halls, _joined(viewers, halls.call(&"viewers_with", player.id)))


## Twice a second: starts the next films and drops viewers who are gone.
static func tick(core: ServerCore, delta: float) -> Array[Dictionary]:
	if not core.has_meta(META):
		return []
	var halls := _halls(core)
	var since := float(halls.get_meta(&"since", 0.0)) + delta
	halls.set_meta(&"since", since if since < STEP else 0.0)
	if since < STEP:
		return []
	var told: PackedStringArray = halls.call(&"settle", now_ms.call())
	var closed := not available(core)
	for player: PlayerRecord in core.records():
		var viewers: PackedStringArray = halls.call(&"viewers_with", player.id)
		if viewers.is_empty():
			continue
		var here: bool = halls.call(&"is_plausible", player.id, player.position)
		if closed or not player.connected or not here:
			halls.call(&"leave", player.id)
			told = _joined(told, viewers)
	return _stands(halls, told)


static func _halls(core: ServerCore) -> RefCounted:
	if not core.has_meta(META):
		core.set_meta(META, ClassDB.instantiate(NATIVE))
	return core.get_meta(META)


static func _stands(halls: RefCounted, players: PackedStringArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in players:
		var hall: Variant = JSON.parse_string(halls.call(&"view", id, now_ms.call()))
		out.append(CinemaMessage.stand(id, hall if hall is Dictionary else {}))
	return out


static func _joined(a: PackedStringArray, b: PackedStringArray) -> PackedStringArray:
	var out := a.duplicate()
	for id: String in b:
		if not out.has(id):
			out.append(id)
	return out
