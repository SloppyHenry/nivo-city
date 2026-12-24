class_name StageDesk
extends RefCounted
## Server counter of the desks for light and sound in clubs and halls ([StageMessage]): only
## whoever has the place at the desk ([NightDesk]) may set anything, and Rust limits every value
## (native/rust/src/show/console.rs). Once the place is free the show runs by itself again.

const NATIVE := &"ConsoleNative"
const ERR_DESK := "pult"
const META := &"pulte"
## Changes of one desk taken within a second; the network may bring several at once.
const MOST_A_SECOND := 16
## Farther (ms) from the programme of the server a heard position isn't believed.
const HEARD_MS := 2500
## A wish is never longer than this (characters).
const MOST := 600


static func handles(type: String) -> bool:
	return type in StageMessage.REQUESTS


## What a place of kind [param art] controls: 1 light, 2 sound, 3 both, 0 nothing.
static func reach(art: String) -> int:
	if not ClassDB.class_exists(NATIVE):
		return 0
	return ClassDB.class_call_static(NATIVE, &"reach", art)


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var house := str(msg["haus"])
	var key := str(int(msg["platz"]))
	var venue: NightVenues.Venue = null
	var shops := ShopDesk.shops_of(core)
	if shops != null and shops.venues != null and house.length() <= NightDesk.MAX_ID:
		venue = shops.venues.venue(house)
	var mine: Dictionary = NightDesk.taken(core).get(house, {})
	if venue == null or str(mine.get(key, "")) != player.id:
		return [GameMessage.error(ERR_DESK, "Du stehst an keinem Pult", msg)]
	var wish := JSON.stringify(msg["aenderung"])
	var desk: Dictionary = _all(core).get(house, {}).get(key, {})
	var now := now_ms(core)
	var second := floori(now / 1000.0)
	var count := int(desk.get("anzahl", 0)) + 1 if int(desk.get("sekunde", -1)) == second else 1
	if wish.length() > MOST or count > MOST_A_SECOND:
		return [GameMessage.error(ERR_DESK, "Einen Moment", msg)]
	var art := str(venue.stands[int(key)]["art"])
	var play := _music(core, house, int(msg["gehoert_ms"]))
	var raw: Variant = ClassDB.class_call_static(
		NATIVE, &"change", str(desk.get("roh", "")), wish, art, now, play[0], play[1]
	)
	var result: Dictionary = JSON.parse_string(str(raw))
	if not str(result["fehler"]).is_empty():
		return [GameMessage.error(ERR_DESK, str(result["fehler"]), msg)]
	var all := _all(core)
	if not all.has(house):
		all[house] = {}
	all[house][key] = {
		"wer": player.id,
		"roh": result["pult"],
		"offen": result["offen"],
		"sekunde": second,
		"anzahl": count,
	}
	return _tell(core)


## Clock of the desks (ms): the server clock, which players know as [member GameClient.server_time].
static func now_ms(core: ServerCore) -> int:
	return int(core.clock.seconds * 1000.0)


## All desks somebody has set, for [param player_id].
static func state(core: ServerCore, player_id: String) -> Dictionary:
	var out := {}
	for house: String in _all(core):
		out[house] = {}
		for key: String in _all(core)[house]:
			var desk: Dictionary = _all(core)[house][key]
			out[house][key] = {"wer": desk["wer"], "stand": desk["offen"]}
	return StageMessage.state(player_id, out)


## Presses at a desk with their place in the beat, for games there (`Press` in console.rs).
static func presses(core: ServerCore, house: String, stand: int) -> Array:
	var desk: Dictionary = _all(core).get(house, {}).get(str(stand), {})
	var raw: Variant = JSON.parse_string(str(desk.get("roh", "{}")))
	return (raw as Dictionary).get("ereignisse", []) if raw is Dictionary else []


## Forgets desks whose player has left the place; tells everybody if there were any.
static func prune(core: ServerCore) -> Array[Dictionary]:
	var none: Array[Dictionary] = []
	var all := _all(core)
	var gone := false
	for house: String in all.keys():
		var stands: Dictionary = NightDesk.taken(core).get(house, {})
		for key: String in all[house].keys():
			if str(stands.get(key, "")) != str(all[house][key]["wer"]):
				all[house].erase(key)
				gone = true
		if all[house].is_empty():
			all.erase(house)
	return _tell(core) if gone else none


## Track the house plays and the position in it, as heard at the desk if that can be true.
static func _music(core: ServerCore, house: String, heard: int) -> Array:
	var idle := MusicRules.sanitize({})
	var now: Dictionary = MusicRules.view(idle, MusicDesk.now_ms(core), house).get(
		"hintergrund", {}
	)
	var at := int(now.get("position_ms", 0))
	if heard >= 0 and absi(heard - at) <= HEARD_MS:
		at = heard
	return [str((now.get("laeuft", {}) as Dictionary).get("id", "")), at]


static func _all(core: ServerCore) -> Dictionary:
	if not core.has_meta(META):
		core.set_meta(META, {})
	return core.get_meta(META)


static func _tell(core: ServerCore) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: PlayerRecord in core.online():
		out.append(state(core, p.id))
	return out
