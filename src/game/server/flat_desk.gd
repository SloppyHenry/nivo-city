class_name FlatDesk
extends RefCounted
## Server counter for the apartments of every building (Rust `eigentum.rs`): buying from
## the NPC owner, own use, renting out, selling, and who owns what in a house.
## An apartment belongs to at most one player; the rest belong to NPCs.

const ERR_FLAT := "wohnung"
const ACTIONS: Array[String] = ["kaufen", "eigenbedarf", "vermieten", "verkaufen"]
const MAX_ADDRESS := 120
const TAKEN_TEXT := "Die Wohnung gehört schon jemandem"


static func handles(type: String) -> bool:
	return (
		type in [HomeMessage.WOHNUNG_HANDELN, HomeMessage.HAUS_HOLEN, HomeMessage.IMMOBILIEN_HOLEN]
	)


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	if str(msg["typ"]) == HomeMessage.HAUS_HOLEN:
		return [_house(core, msg, player)]
	if str(msg["typ"]) == HomeMessage.IMMOBILIEN_HOLEN:
		return [_market(core, msg, player)]
	var action := str(msg["aktion"])
	var address := str(msg["adresse"])
	if not action in ACTIONS or address.is_empty() or address.length() > MAX_ADDRESS:
		return [GameMessage.error(ERR_FLAT, "Wohnung unbrauchbar", msg)]
	if action == "kaufen" and not owner_of(core, address).is_empty():
		return [GameMessage.error(ERR_FLAT, TAKEN_TEXT, msg)]
	var now: int = core.wall_clock.call()
	var premium := premium_of(core, player.id, address)
	var cash := player.wallet.cash
	var result := LifeRules.flat_action(player.leben, action, address, cash, now, premium)
	if result.is_empty():
		return [GameMessage.error(ERR_FLAT, HomeDesk.UNAVAILABLE_TEXT, msg)]
	result["grund"] = "wohnung_kauf"
	var out := LifeDesk.take_result(core, msg, player, result)
	for m: Dictionary in out:
		if m["typ"] == GameMessage.FEHLER:
			m["code"] = ERR_FLAT
	if str(result.get("fehler", "")).is_empty():
		var house := address.get_slice("#", 0)
		for other: PlayerRecord in core.records():
			if other.connected and other != player:
				out.append(_state(core, other.id, house))
	return out


## Player record id owning [param address]; "" if an NPC owns it.
## Percent more on rent and sale for the furnishing of [param address] (its home value).
static func premium_of(core: ServerCore, player_id: String, address: String) -> int:
	var parts: Array = HomeRules.house_storeys(address).map(
		func(s: Dictionary) -> String: return str(s["adresse"])
	)
	var best := 0
	for part: String in parts if not parts.is_empty() else [address]:  # the best storey counts
		var value := HomeValueDesk.value_of(core, "%s|%s" % [player_id, part], player_id)
		best = maxi(best, int((value.get("wirkung", {}) as Dictionary).get("aufschlag", 0)))
	return best


static func owner_of(core: ServerCore, address: String) -> String:
	for rec: PlayerRecord in core.records():
		for e: Variant in rec.leben.get("eigentum", []):
			if e is Dictionary and str((e as Dictionary).get("adresse", "")) == address:
				return rec.id
	return ""


static func _house(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Dictionary:
	var house := str(msg["haus"])
	if house.length() > ServerPlace.MAX_ID:
		return GameMessage.error(ERR_FLAT, "Haus unbrauchbar", msg)
	var out := _state(core, player.id, house)
	out["anfrage_id"] = int(msg["anfrage_id"])
	return out


static func _market(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Dictionary:
	var house := str(msg["haus"])
	if core.flat_market == null or house.length() > ServerPlace.MAX_ID:
		return GameMessage.error(ERR_FLAT, "Immobilienmarkt nicht verfügbar", msg)
	var list := (
		core.flat_market.overview(core, player.id)
		if house.is_empty()
		else core.flat_market.flats(core, house, player.id)
	)
	return {
		"typ": HomeMessage.IMMOBILIEN,
		"spieler_id": player.id,
		"haus": house,
		"liste": list,
		"anfrage_id": int(msg["anfrage_id"]),
	}


## {adresse: {besitzer, besitzer_id, stand, mieter, bis}} of the players' apartments in
## [param house]; one that moved here also has its own `preis` and `miete`.
static func sold_in(core: ServerCore, house: String) -> Dictionary:
	var flats := {}
	for rec: PlayerRecord in core.records():
		for e: Variant in rec.leben.get("eigentum", []):
			if not e is Dictionary:
				continue
			var d := e as Dictionary
			var address := str(d.get("adresse", ""))
			if address.get_slice("#", 0) == house:
				flats[address] = {
					"besitzer": rec.name,
					"besitzer_id": rec.id,
					"stand": str(d.get("stand", "")),
					"mieter": str(d.get("mieter", "")),
					"bis": int(d.get("bis", 0)),
				}
				if not str(d.get("wert", "")).is_empty():
					# Moved here from another house: price and rent stayed ([HomeMove]).
					flats[address]["preis"] = int(d.get("preis", 0))
					flats[address]["miete"] = int(d.get("miete", 0))
	return flats


static func _state(core: ServerCore, to_player: String, house: String) -> Dictionary:
	var out := {
		"typ": HomeMessage.HAUS_STAND,
		"spieler_id": to_player,
		"haus": house,
		"wohnungen": sold_in(core, house),
	}
	var locks := DoorDesk.of_house(core, core.record(to_player), house)
	if not locks.is_empty():
		out["schloss"] = locks
	return out
