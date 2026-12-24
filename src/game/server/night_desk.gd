class_name NightDesk
extends RefCounted
## Server counter of the pubs and clubs: who has which seat, spot on the dance floor or pool
## table ([NightVenues]). One stand per player, only close to it, and not where a guest is
## ([NightMessage]). Kept in memory only: nobody sits there after a restart.

const ERR_NIGHT := "nacht"
## The dance floor: only while the house is open.
const DANCE := "tanzflaeche"
## Shop kinds at the counters of these houses.
const COUNTERS: PackedStringArray = ["bar", "club"]
## So close (m) to the stand the player has to be; the client offers it much closer.
const REACH_M := 5.0
## Farther away (m) than this a stand is no longer theirs.
const LEFT_M := 8.0
const MAX_ID := 64
const META := &"nacht_belegt"


static func handles(type: String) -> bool:
	return type in NightMessage.REQUESTS


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var shops := ShopDesk.shops_of(core)
	var house := str(msg["haus"])
	var stand := int(msg["platz"])
	if stand < 0 and house.is_empty():
		return [NightMessage.state(player.id, taken(core)), StageDesk.state(core, player.id)]
	if stand < 0:
		return leave(core, player.id)
	var venue: NightVenues.Venue = null
	if shops != null and shops.venues != null and house.length() <= MAX_ID:
		venue = shops.venues.venue(house)
	var why := "Diesen Platz gibt es nicht"
	if venue != null and stand < venue.stands.size():
		why = refusal(core, venue, stand, player)
	if not why.is_empty():
		return [GameMessage.error(ERR_NIGHT, why, msg)]
	_clear(core, player.id)
	var all := taken(core)
	if not all.has(house):
		all[house] = {}
	all[house][str(stand)] = player.id
	return _tell(core)


## Why [param player] may not take stand [param i] of [param venue]; "" if they may.
static func refusal(
	core: ServerCore, venue: NightVenues.Venue, i: int, player: PlayerRecord
) -> String:
	var spot := venue.spot(i)
	var here := Vector2(spot.x, spot.z)
	if not bool(venue.stands[i]["frei"]):
		return "Das ist nichts für Gäste"
	if not player.has_position or player.position.distance_to(here) > REACH_M:
		return "Dafür musst du näher heran"
	var art := str(venue.stands[i]["art"])
	if (art == DANCE or StageDesk.reach(art) > 0) and venue.open(core.clock.hours()) <= 0.0:
		return "Hier ist gerade geschlossen"
	_free_stale(core, venue)
	var mine: Dictionary = taken(core).get(venue.id, {})
	if str(mine.get(str(i), player.id)) != player.id:
		return "Hier ist schon jemand"
	if StageDesk.reach(art) > 0:
		return ""  # Whoever works there makes room.
	var used := PackedInt32Array()
	for key: String in mine:
		used.append(int(key))
	var rain := NightVenues.wet(core.clock.weather_now())
	var guests := venue.guests(core.clock.seconds, core.clock.hours(), rain, used)
	for k: int in range(0, guests.size(), 4):
		if int(guests[k]) == i:
			return "Hier ist schon jemand"
	return ""


## {house id: {stand: player id}}.
static func taken(core: ServerCore) -> Dictionary:
	if not core.has_meta(META):
		core.set_meta(META, {})
	return core.get_meta(META)


## [param player_id] gets up (also when they disconnect).
static func leave(core: ServerCore, player_id: String) -> Array[Dictionary]:
	var none: Array[Dictionary] = []
	return _tell(core) if _clear(core, player_id) else none


## [param player] has ordered [param ware] at a counter: everybody sees them drink or eat.
static func drinks(core: ServerCore, player: PlayerRecord, ware: String) -> Array[Dictionary]:
	return _tell(core, player.id, ware)


static func _clear(core: ServerCore, player_id: String) -> bool:
	var all := taken(core)
	for house: String in all.keys():
		var stands: Dictionary = all[house]
		for key: String in stands.keys():
			if str(stands[key]) == player_id:
				stands.erase(key)
				if stands.is_empty():
					all.erase(house)
				return true
	return false


## Stands of players who have gone away without a word.
static func _free_stale(core: ServerCore, venue: NightVenues.Venue) -> void:
	for key: String in (taken(core).get(venue.id, {}) as Dictionary).keys():
		var who := str(taken(core).get(venue.id, {}).get(key, ""))
		var p := core.record(who)
		var spot := venue.spot(int(key))
		var here := Vector2(spot.x, spot.z)
		if p == null or not p.connected or p.position.distance_to(here) > LEFT_M:
			_clear(core, who)


static func _tell(core: ServerCore, drinker := "", ware := "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: PlayerRecord in core.online():
		out.append(NightMessage.state(p.id, taken(core).duplicate(true), drinker, ware))
	out.append_array(StageDesk.prune(core))
	return out
