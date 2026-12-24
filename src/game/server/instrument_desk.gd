class_name InstrumentDesk
extends RefCounted
## Passes on what a player plays on an organ or a piano ([InstrumentMessage]) to everybody
## near, if they really sit at one ([NightDesk]).

## Farther away (m) nobody hears it.
const HEARD_M := 120.0


static func handles(type: String) -> bool:
	return type in InstrumentMessage.REQUESTS


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seat := seat_of(core, player.id)
	var steps := InstrumentMessage.decode(str(msg["ablauf"]))
	var stop := int(msg["register"])
	if seat.is_empty() or steps.is_empty() or stop < 0 or stop >= InstrumentTones.STOPS.size():
		return out
	for p: PlayerRecord in core.online():
		if p.id != player.id and p.position.distance_to(player.position) <= HEARD_M:
			out.append(InstrumentMessage.heard(p.id, player.id, seat, msg))
	return out


## [house id, stand] of the instrument [param who] sits at, [] for none.
static func seat_of(core: ServerCore, who: String) -> Array:
	var shops := ShopDesk.shops_of(core)
	if shops == null or shops.venues == null:
		return []
	var taken := NightDesk.taken(core)
	for house: String in taken:
		for key: String in taken[house]:
			if str(taken[house][key]) != who:
				continue
			var v := shops.venues.venue(house)
			var ok := v != null and int(key) < v.stands.size()
			if ok and not str(v.stands[int(key)].get("instrument", "")).is_empty():
				return [house, int(key)]
	return []
