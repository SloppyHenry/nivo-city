class_name WeatherDesk
extends RefCounted
## Server counter for the weather settings: the local player (host, single player)
## and the admin service ([ServerSettingsFile]) may change them. The new settings
## go to everyone with the next state.

const ERR := "wetter"
const DENIED := "Nur der Host stellt das Wetter ein"
## Game seconds per game hour.
const HOUR := 60.0
## Last manual order number from the admin service (it repeats its values).
static var _last_order: int = -1


static func handles(type: String) -> bool:
	return type == WeatherMessage.WETTER_SETZEN


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	if player.id != GameMessage.LOCAL_PLAYER:
		return [GameMessage.error(ERR, DENIED, msg)]
	apply(core, msg["wetter"], msg.get("manuell"))
	return broadcast(core)


## Takes over [param settings]; [param manual] {lage, stunden} starts or ends a
## manual situation now, null keeps the current one.
static func apply(core: ServerCore, settings: Variant, manual: Variant = null) -> void:
	var old: Dictionary = core.clock.weather
	var out := WeatherSettings.sanitize(settings)
	if not (settings is Dictionary and (settings as Dictionary).has("seed")):
		out["seed"] = old.get("seed", out["seed"])
	out.erase("manuell")
	if manual is Dictionary:
		var start := _manual_now(core.clock.seconds, manual)
		if not start.is_empty():
			out["manuell"] = start
	elif old.has("manuell"):
		out["manuell"] = old["manuell"]
	core.clock.weather = out
	core.dirty = true


## Admin service: `wetter` settings plus `wetter_manuell` {lage, stunden, nr};
## a manual order applies once per new `nr`.
static func apply_admin(core: ServerCore, values: Dictionary) -> void:
	if not values.has("wetter"):
		return
	var order: Variant = values.get("wetter_manuell")
	var manual: Variant = null
	if order is Dictionary and int((order as Dictionary).get("nr", -1)) != _last_order:
		_last_order = int(order["nr"])
		manual = order
	apply(core, values["wetter"], manual)


## The state (with the clock and its weather) for every connected player.
static func broadcast(core: ServerCore) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in core.connected_ids():
		out.append(GameMessage.state(id, core.state_of(id, false)))
	return out


static func _manual_now(now: float, manual: Dictionary) -> Dictionary:
	var situation := str(manual.get("lage", ""))
	if not situation in WeatherSettings.SITUATIONS:
		return {}
	var hours := float(manual.get("stunden", 0.0))
	var until := now + hours * HOUR if hours > 0.0 else -1.0
	return {"lage": situation, "ab": now, "bis": until}
