class_name DoorDesk
extends RefCounted
## The server's word on locked doors (rules in Rust, `tuerschloss.rs`): apartment doors, the
## street door of a home that is sold whole, and the stairs of a shop house. Shops and the
## stairwells of apartment houses stay open.
##
## Off unless the admin sets [constant KEY]: as long as nobody answers the bell, a locked door
## has no way in. While it is off no message mentions locks and every door works as without them.
##
## Opening a door is [method open]: for one visitor, or for everybody with a broken lock.

const KEY := "schloesser"
const NATIVE := &"DoorLockNative"
## Section of the world and the save.
const SECTION := "tueren"
const LOCKED_TEXT := "Die Tür ist abgeschlossen"
const META_ON := &"door_locks"
const META_DOORS := &"open_doors"


static func is_on(core: ServerCore) -> bool:
	return bool(core.get_meta(META_ON, false)) and ClassDB.class_exists(NATIVE)


static func set_on(core: ServerCore, on: bool) -> void:
	core.set_meta(META_ON, on)


## Takes over [constant KEY] from the admin's [param values]; missing or wrong keeps what was set.
static func apply_admin(core: ServerCore, values: Dictionary) -> void:
	var on: Variant = values.get(KEY)
	if on is bool:
		set_on(core, on)


## The doors that somebody opened, for the save; {} if there are none.
static func save(core: ServerCore) -> Dictionary:
	return core.get_meta(META_DOORS, {})


static func restore(core: ServerCore, raw: Variant) -> void:
	var doors := {}
	if raw is Dictionary and ClassDB.class_exists(NATIVE):
		doors = _parse(
			ClassDB.class_call_static(NATIVE, &"sanitize", JSON.stringify(raw), _now(core))
		)
	core.set_meta(META_DOORS, doors)


## Opens door [param address] for [param seconds]: for [param player_id], or with "" for everybody
## because the lock is broken. Whoever comes in gets no other right. False without such a door.
static func open(core: ServerCore, address: String, player_id: String, seconds: int) -> bool:
	if not ClassDB.class_exists(NATIVE):
		return false
	var now := _now(core)
	var raw := JSON.stringify(save(core))
	var out := str(
		ClassDB.class_call_static(NATIVE, &"open", raw, address, player_id, now, now + seconds)
	)
	if out.is_empty():
		return false
	core.set_meta(META_DOORS, _parse(out))
	core.dirty = true
	return true


## Whether door [param address] is open for [param player]: `{offen, grund, bis}`; {} while the
## locks are off or for an address that is none.
static func verdict(core: ServerCore, player: PlayerRecord, address: String) -> Dictionary:
	if not is_on(core):
		return {}
	var question := JSON.stringify(_question(core, player, address.get_slice("#", 0)))
	var raw := JSON.stringify(save(core))
	return _parse(ClassDB.class_call_static(NATIVE, &"verdict", raw, address, question))


## The doors of [param house] locked for [param player]: `{zu: [address], bis}`; {} while the
## locks are off.
static func of_house(core: ServerCore, player: PlayerRecord, house: String) -> Dictionary:
	if not is_on(core) or player == null:
		return {}
	var question := JSON.stringify(_question(core, player, house))
	return _parse(
		ClassDB.class_call_static(NATIVE, &"locked", JSON.stringify(save(core)), question)
	)


## Why [param player] cannot be where the movement [param msg] puts them, "" if they can: behind
## the locked door of a house that is a home as a whole. Whoever is in there already may go on.
## Flats are not seen here, the server only knows the floor of their building.
static func refusal(core: ServerCore, player: PlayerRecord, msg: Dictionary) -> String:
	if not is_on(core):
		return ""
	var place := ServerPlace.of(msg.get("ort"))
	var model := str(place.get("gebaeude", "")).get_slice("@", 0)
	if not _is_private(place, model):
		return ""
	if place["gebaeude"] == player.place.get("gebaeude") and _is_private(player.place, model):
		return ""
	var levels := FlatDoors.house_levels(model)
	var address := FlatDoors.address(str(place["gebaeude"]), 0, levels)
	return "" if bool(verdict(core, player, address).get("offen", true)) else LOCKED_TEXT


## Whether [param place] lies behind the lock of a whole house of [param model]: every floor of a
## home, the floors above the shop of a shop house.
static func _is_private(place: Dictionary, model: String) -> bool:
	if place.is_empty() or FlatDoors.house_levels(model) <= 0:
		return false
	return int(place["stock"]) > 0 or HouseKind.of(model) != HouseKind.SHOP


## Everything the rules need to know about [param house] and [param player].
static func _question(core: ServerCore, player: PlayerRecord, house: String) -> Dictionary:
	var sold := FlatDesk.sold_in(core, house)
	for address: String in sold:
		var owner := str(sold[address]["besitzer_id"])
		sold[address]["darf"] = HomeVisitDesk.may_enter(core, player, owner)
	return {
		"haus": house,
		"zaehlung": FlatMarket.doors_of(house.get_slice("@", 0)),
		"verkauft": sold,
		"spieler": player.id,
		"heim": ServerHomes.home_id(player.leben),
		"gast": _visits_resident(core, player, house),
		"jetzt": _now(core),
	}


## Whether a player who lives in [param house] lets [param player] in.
static func _visits_resident(core: ServerCore, player: PlayerRecord, house: String) -> bool:
	for rec: PlayerRecord in core.records():
		var home := ServerHomes.home_id(rec.leben)
		if rec == player or not ClassDB.class_call_static(NATIVE, &"same_house", home, house):
			continue
		if HomeVisitDesk.may_enter(core, player, rec.id):
			return true
	return false


static func _now(core: ServerCore) -> int:
	return int(core.wall_clock.call())


static func _parse(text: Variant) -> Dictionary:
	var data: Variant = JSON.parse_string(str(text))
	return data if data is Dictionary else {}
