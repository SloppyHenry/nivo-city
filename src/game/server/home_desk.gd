class_name HomeDesk
extends RefCounted
## Server counter for apartment furnishing (`HomeRules`): handles fetching any player's
## apartment, applying validated owner edits, booking CR, and broadcasting live updates
## to every player currently inside that apartment.

const ERR_HOME := "wohnung"
const UNAVAILABLE_TEXT := "Auf diesem Server nicht verfügbar"


static func handles(type: String) -> bool:
	return type in HomeMessage.REQUESTS


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	if not HomeRules.available():
		return [GameMessage.error(ERR_HOME, UNAVAILABLE_TEXT, msg)]
	if FlatDesk.handles(str(msg["typ"])):
		return FlatDesk.answer(core, msg, player)
	match str(msg["typ"]):
		HomeMessage.WOHNUNG_HOLEN:
			return _fetch(core, msg, player)
		HomeMessage.WOHNUNG_AENDERN:
			return _change(core, msg, player)
	return [GameMessage.error(ERR_HOME, "Unbekannte Anfrage", msg)]


static func _fetch(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var owner := str(msg["besitzer"]).strip_edges()
	if owner.is_empty():
		owner = player.id
	if owner.length() > ServerCore.MAX_ID_LENGTH:
		return [GameMessage.error(ERR_HOME, "Ungültige Wohnungs-ID", msg)]
	if core.record(owner) == null:
		return [GameMessage.error(ERR_HOME, "Diese Wohnung gibt es nicht", msg)]
	var typ := _type_for(core, owner, str(msg.get("typ_wunsch", "")))
	var res := HomeRules.ensure(core.homes_state, owner, typ)
	var stand: Dictionary = res.get("stand", {})
	if stand.is_empty():
		return [GameMessage.error(ERR_HOME, UNAVAILABLE_TEXT, msg)]
	# Only the owner creates the apartment; a visitor sees the starter state without storing it.
	if owner == player.id and res.get("wohnungen", {}) != core.homes_state:
		core.homes_state = res["wohnungen"]
		core.dirty = true
	var reply := HomeMessage.state(player.id, owner, stand)
	reply["anfrage_id"] = int(msg["anfrage_id"])
	return [reply]


static func _change(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var owner := player.id
	var typ := _type_for(core, owner, str(msg.get("typ_wunsch", "")))
	var res := HomeRules.apply(core.homes_state, owner, typ, msg["aktion"], player.wallet.cash)
	var err := str(res.get("fehler", ""))
	if not err.is_empty() or not res.get("stand") is Dictionary:
		return [GameMessage.error(ERR_HOME, err if not err.is_empty() else UNAVAILABLE_TEXT, msg)]
	var cost := int(res.get("kosten", 0))
	var refund := int(res.get("erstattung", 0))
	if cost > 0 and not player.wallet.book(-cost, "wohnung", core.clock.seconds):
		return [GameMessage.error(ERR_HOME, "Dafür reicht dein Bargeld nicht", msg)]
	var out: Array[Dictionary] = []
	if cost > 0:
		out.append(GameMessage.money_changed(player.id, player.wallet.to_dict(), -cost, "wohnung"))
	if refund > 0 and player.wallet.pay_out(refund, "wohnung_verkauf", core.clock.seconds):
		out.append(
			GameMessage.money_changed(player.id, player.wallet.to_dict(), refund, "wohnung_verkauf")
		)
	core.homes_state = res["wohnungen"]
	core.dirty = true
	var stand: Dictionary = res["stand"]
	var reply := HomeMessage.state(player.id, owner, stand)
	reply["anfrage_id"] = int(msg["anfrage_id"])
	out.append(reply)
	out.append_array(_broadcast(core, owner, stand, player.id))
	return out


## Sends the updated apartment state to every other online player inside [param owner]'s home.
static func _broadcast(
	core: ServerCore, owner: String, stand: Dictionary, skip_id: String
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var target := ServerPlace.home_of(owner)
	for other: PlayerRecord in core.records():
		if not other.connected or other.id == skip_id:
			continue
		if ServerPlace.same(other.place, target):
			out.append(HomeMessage.state(other.id, owner, stand))
	return out


static func _type_for(core: ServerCore, owner: String, wish: String) -> String:
	if not wish.is_empty():
		return wish
	var rec := core.record(owner)
	if rec != null:
		var house := ServerHomes.home_id(rec.leben)
		if not house.is_empty():
			return _kind_from_house(house)
	return HomeRules.DEFAULT_TYPE


static func _kind_from_house(house_id: String) -> String:
	var group := house_id.get_slice("/", 0)
	match group:
		"haeuser":
			return "innen/wohnen/loft"
		"altstadt", "hinterhoefe":
			return "innen/wohnen/wg_zimmer"
		"wolkenkratzer":
			return "innen/wohnen/penthouse"
		_:
			return HomeRules.DEFAULT_TYPE
