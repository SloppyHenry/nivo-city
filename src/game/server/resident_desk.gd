class_name ResidentDesk
extends RefCounted
## Server counter for residents of the street: talking to one ([ResidentMessage]) makes them
## a contact; every simulation tick the relationships of the players on the street go into
## the crowd simulation and its judgements of accidents come back ([RelationRules]). The
## decisions are Rust's (`bewohner.rs`, `beziehung.rs`); this only passes them on.

const ERR := "bewohner"
const REACH := 6.0
const NOT_FOUND := "Dieser Bewohner wurde nicht gefunden"
const TOO_FAR := "Dieser Bewohner ist zu weit weg"
const NO_GIFT := "Das ist kein Geschenk"
const THANKS := "Für mich? Danke, das ist lieb!"
const NOT_HERE := "Hier gibt es keine Bewohner"

## The city whose crowd answers; set by [StreetDesk] (the server core knows no world).
static var life: CityLife = null


static func handles(type: String) -> bool:
	return type in ResidentMessage.REQUESTS


## The crowd simulation of the host, null if there is none (menu, tests).
static func crowd_of(city: CityLife) -> Object:
	if not is_instance_valid(city) or city.citizens == null or city.citizens.crowd == null:
		return null
	return city.citizens.crowd if city.citizens.crowd.has_method(&"resident_index") else null


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var key := str(msg["bewohner"])
	if key.begins_with(StaffPlan.KEY):
		return StaffDesk.answer(core, msg, player)
	var crowd := crowd_of(life)
	if crowd == null or not RelationRules.available() or player == null:
		return [GameMessage.error(ERR, NOT_HERE, msg)]
	var i: int = crowd.call(&"resident_index", key)
	var card: Variant = null if i < 0 else JSON.parse_string(str(crowd.call(&"resident_card", i)))
	if not card is Dictionary:
		return [GameMessage.error(ERR, NOT_FOUND, msg)]
	if not _near(card, player):
		return [GameMessage.error(ERR, TOO_FAR, msg)]
	var fresh := RelationRules.know(player.beziehungen, key, core.wall_clock.call())
	var given := gift(core, msg, player, key)
	if not given.is_empty() and given[-1]["typ"] == GameMessage.FEHLER:
		return given
	var state := RelationRules.state(player.beziehungen, key)
	var wish := str(crowd.call(&"ask_wish", player.id, i))
	var out: Array[Dictionary] = [
		{
			"typ": ResidentMessage.BEWOHNER_ANTWORT,
			"anfrage_id": int(msg["anfrage_id"]),
			"spieler_id": player.id,
			"bewohner": key,
			"name": str(card["name"]),
			"tut": str(card["tut"]),
			"beziehung": int(state.get("wert", 0)),
			"wort": str(state.get("wort", "neutral")),
			"neu": 1 if fresh else 0,
			"wunsch": wish if given.is_empty() else THANKS,
		}
	]
	out.append_array(given)
	if fresh:
		out.append(contact_news(core, player))
	return out


## Takes the present of [param msg] out of the inventory; [param key] likes the giver more by
## what it is worth as a present. Empty without a present, one error if it does not work.
static func gift(
	core: ServerCore, msg: Dictionary, player: PlayerRecord, key: String
) -> Array[Dictionary]:
	var item := str(msg.get("geschenk", ""))
	if item.is_empty():
		return []
	var worth := 0
	for p: Dictionary in LifeDesk.view(core, player).get("inventar", []):
		if str(p["id"]) == item:
			worth = int(p.get("geschenk", 0))
	if worth <= 0:
		return [GameMessage.error(ERR, NO_GIFT, msg)]
	var now: int = core.wall_clock.call()
	var gone := LifeRules.item_action(player.leben, "wegwerfen", item, 1, now)
	var out := LifeDesk.take(core, player, gone)
	out.append_array(change(core, player, key, worth))
	return out


## Tells the apps of [param player] about a new contact at once.
static func contact_news(core: ServerCore, player: PlayerRecord) -> Dictionary:
	core.dirty = true
	return LifeMessage.changed(player.id, LifeDesk.view(core, player))


## True if the resident of [param card] stands within [constant REACH] of [param player].
static func _near(card: Dictionary, player: PlayerRecord) -> bool:
	var pos: Array = card.get("pos", [])
	return (
		player.has_position
		and pos.size() == 2
		and Vector2(pos[0], pos[1]).distance_to(player.position) <= REACH
	)


## Known residents of [param player] as contacts in the section [param view] sent to the apps.
static func add_contacts(view: Dictionary, player: PlayerRecord) -> void:
	if player.beziehungen.is_empty() or not RelationRules.available():
		return
	var list: Array = view.get("kontakte", [])
	list.append_array(RelationRules.contacts(player.beziehungen))
	view["kontakte"] = list


## Hands the relationships of the players on the street to the crowd simulation and books
## what it judged since the last call (accidents in sight). Whoever became friendlier writes.
static func tick(core: ServerCore, city: CityLife) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var crowd := crowd_of(city)
	if crowd == null or not RelationRules.available():
		return out
	var at := PackedVector2Array()
	var maps: Array = []
	var on_street: Array[PlayerRecord] = []
	for p: PlayerRecord in StreetDesk.on_street(core.records()):
		at.append(p.position)
		maps.append(RelationRules.values(p.beziehungen))
		on_street.append(p)
	crowd.call(&"set_regards", at, maps)
	var changes: Array = crowd.call(&"take_regard_changes", on_street.size())
	for k: int in mini(changes.size(), on_street.size()):
		for key: Variant in changes[k] as Dictionary:
			out.append_array(change(core, on_street[k], str(key), int(changes[k][key])))
	return out


## Changes how resident [param key] stands with [param player]; a new friend sends a message.
static func change(
	core: ServerCore, player: PlayerRecord, key: String, by: int
) -> Array[Dictionary]:
	var now: int = core.wall_clock.call()
	var text := RelationRules.change(player.beziehungen, key, by, now)
	core.dirty = true
	if text.is_empty():
		return []
	return PhoneDesk.note(core, player, key, text)
