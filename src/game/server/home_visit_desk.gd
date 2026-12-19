class_name HomeVisitDesk
extends RefCounted
## Visits (`besuch`, Rust `einrichtung_besuch.rs`): ringing at another player's home, the owner
## opening or inviting (in the game or on the phone), who may come in, and ratings. A visitor
## let in gets `besuch_stand` with `ergebnis` "herein" and the owner's house to go there; the
## owner gets "klingelt" with the visitor's name. A first rating gives the owner standing.

const ERR_VISIT := "besuch"
const ACTIONS := ["klingeln", "einlassen", "recht", "bewerten"]


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var action := str(msg["aktion"])
	if not action in ACTIONS:
		return [GameMessage.error(ERR_VISIT, "Unbekannte Besuchs-Aktion", msg)]
	var owner_id := player.id if action in ["einlassen", "recht"] else str(msg.get("besitzer", ""))
	if action == "klingeln" and owner_id.is_empty():
		owner_id = resident(core, str(msg.get("haus", "")), player.id)
	var visitor_id := str(msg.get("besucher", "")) if action == "einlassen" else player.id
	var owner := core.record(owner_id)
	if owner == null or (action == "einlassen" and core.record(visitor_id) == null):
		return [GameMessage.error(ERR_VISIT, "Hier wohnt niemand von den Mitspielern", msg)]
	if action == "bewerten" and not was_inside(core, player, owner_id):
		return [GameMessage.error(ERR_VISIT, "Bewerten geht nach einem Besuch", msg)]
	var res := visit(core, owner, action, visitor_id, str(msg.get("wert", "")))
	if not str(res.get("fehler", "")).is_empty() or not res.has("wohnungen"):
		return [GameMessage.error(ERR_VISIT, str(res.get("fehler", "Geht nicht")), msg)]
	core.homes_state = res["wohnungen"]
	core.dirty = true
	var out: Array[Dictionary] = []
	match action:
		"klingeln":
			var herein := bool(res["herein"])
			out.append(_state(core, player.id, owner, "herein" if herein else "wartet", ""))
			if not herein:
				out.append(_state(core, owner.id, owner, "klingelt", player.id))
		"einlassen":
			out.append(_state(core, visitor_id, owner, "herein", ""))
			out.append(_state(core, owner.id, owner, "eingelassen", visitor_id))
		"recht":
			out.append(_state(core, owner.id, owner, "recht", ""))
		"bewerten":
			out.append(_state(core, player.id, owner, "bewertet", ""))
			if bool(res.get("erste", false)):
				out.append_array(_standing(core, owner))
	out[0]["anfrage_id"] = int(msg["anfrage_id"])
	return out


## A player other than [param me] living in house [param house] (online first), "" if none.
static func resident(core: ServerCore, house: String, me: String) -> String:
	var found := ""
	for rec: PlayerRecord in core.records():
		if rec.id == me or house.is_empty() or ServerHomes.home_id(rec.leben) != house:
			continue
		if rec.connected:
			return rec.id
		found = rec.id if found.is_empty() else found
	return found


## Runs [param action] of the Rust visit rules on [param owner]'s home.
## [param keep]: false only asks (a missing home is not created in the world).
static func visit(
	core: ServerCore,
	owner: PlayerRecord,
	action: String,
	visitor: String,
	value: String,
	keep := true
) -> Dictionary:
	var contact := false
	for entry: Variant in owner.leben.get("kontakte", []):
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == visitor:
			contact = true
	var now := int(core.wall_clock.call())
	var typ := HomeDesk.type_for(core, owner.id, "")
	var homes: Dictionary = HomeRules.ensure(core.homes_state, owner.id, typ).get("wohnungen", {})
	if keep and not homes.is_empty():
		core.homes_state = homes
	return HomeRules.visit(homes, owner.id, action, visitor, contact, value, now)


## Whether [param player] may come into [param owner_id]'s home now.
static func may_enter(core: ServerCore, player: PlayerRecord, owner_id: String) -> bool:
	var owner := core.record(owner_id)
	if owner == null or owner_id == player.id:
		return owner != null
	return bool(visit(core, owner, "darf", player.id, "", false).get("herein", false))


static func was_inside(core: ServerCore, player: PlayerRecord, owner_id: String) -> bool:
	return (
		ServerPlace.same(player.place, ServerPlace.home_of(owner_id))
		or may_enter(core, player, owner_id)
	)


static func _state(
	core: ServerCore, to: String, owner: PlayerRecord, result: String, visitor: String
) -> Dictionary:
	var stand: Dictionary = (core.homes_state.get("eintraege", {}) as Dictionary).get(owner.id, {})
	var visitor_rec := core.record(visitor)
	return (
		HomeMessage
		. visit_state(
			to,
			{
				"besitzer": owner.id,
				"besitzer_name": owner.name,
				"haus": ServerHomes.home_id(owner.leben),
				"ergebnis": result,
				"besucher": visitor,
				"besucher_name": visitor_rec.name if visitor_rec != null else "",
				"recht": str(stand.get("besuch", "kontakte")),
			}
		)
	)


static func _standing(core: ServerCore, owner: PlayerRecord) -> Array[Dictionary]:
	var value := HomeRules.home_value(core.homes_state, owner.id, owner.id)
	var amount := int((value.get("wirkung", {}) as Dictionary).get("besuch_ruf", 1))
	var res := LifeRules.gain_standing(owner.leben, amount, int(core.wall_clock.call()))
	if not res.get("leben") is Dictionary:
		return []
	owner.leben = res["leben"]
	return [LifeMessage.changed(owner.id, LifeDesk.view(core, owner))]
