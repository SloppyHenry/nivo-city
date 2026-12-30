class_name HomeDesk
extends RefCounted
## Server counter for apartment furnishing (`HomeRules`): handles fetching any player's
## apartment, applying validated owner edits, booking CR, and broadcasting live updates
## to every player currently inside that apartment.

const ERR_HOME := "wohnung"
const UNAVAILABLE_TEXT := "Auf diesem Server nicht verfügbar"
## Actions that leave the room as it is: visitors get no update.
const ROOM_KEPT := [
	"kaufen",
	"lager_verkaufen",
	"sitzung_ende",
	"paket_kaufen",
	"tageskauf",
	"vorlage_speichern",
	"vorlage_loeschen",
	"vorlage_teilen",
]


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
		HomeMessage.MOEBEL_NUTZEN:
			return HomeUseDesk.answer(core, msg, player)
		HomeMessage.BESUCH:
			return HomeVisitDesk.answer(core, msg, player)
		HomeMessage.MOEBEL_KATALOG_HOLEN, HomeMessage.WOHNUNGEN_HOLEN, HomeMessage.WOHNUNG_PRUEFEN:
			return [HomePhone.answer(core, msg, player)]
	return [GameMessage.error(ERR_HOME, "Unbekannte Anfrage", msg)]


static func _fetch(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var owner := str(msg["besitzer"]).strip_edges()
	if owner.is_empty():
		owner = player.id
	if owner.length() > ServerCore.MAX_ID_LENGTH:
		return [GameMessage.error(ERR_HOME, "Ungültige Wohnungs-ID", msg)]
	if core.record(owner) == null:
		return [GameMessage.error(ERR_HOME, "Diese Wohnung gibt es nicht", msg)]
	var open := FlatDoors.is_whole(str(msg.get("adresse", "")))  # everybody may walk in there
	if not open and not HomeVisitDesk.may_enter(core, player, owner):
		return [GameMessage.error(ERR_HOME, "Klingel erst: du bist nicht eingeladen", msg)]
	var home := where(core, core.record(owner), msg)
	if not str(home["fehler"]).is_empty():
		return [GameMessage.error(ERR_HOME, str(home["fehler"]), msg)]
	var res := HomeRules.ensure(core.homes_state, str(home["schluessel"]), str(home["typ"]))
	var stand: Dictionary = res.get("stand", {})
	if stand.is_empty():
		return [GameMessage.error(ERR_HOME, UNAVAILABLE_TEXT, msg)]
	# Only the owner creates the apartment; a visitor sees the starter state without storing it.
	if owner == player.id and res.get("wohnungen", {}) != core.homes_state:
		core.homes_state = res["wohnungen"]
		core.dirty = true
	var reply := HomeMessage.state(player.id, owner, stand)
	reply["anfrage_id"] = int(msg["anfrage_id"])
	reply["adresse"] = str(home["adresse"])
	HomeValueDesk.attach(core, reply, str(home["schluessel"]), player.id)
	var out: Array[Dictionary] = [reply]
	if owner == player.id:
		reply["lager"] = res.get("lager", [])
		out.append_array(HomeMove.settle_rebuild(core, player, res))
		if res.get("neue_raeume") is Dictionary:
			reply["neue_raeume"] = res["neue_raeume"]
			out.append_array(HomeMove.settle_new_rooms(core, player, res["neue_raeume"]))
	return out


static func _change(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var action: Dictionary = msg["aktion"]
	if str(action.get("art", "")) == "vorlage_teilen" and not _is_contact(player, action):
		return [GameMessage.error(ERR_HOME, "Teilen geht nur mit Kontakten", msg)]
	if str(action.get("art", "")) == "tageskauf":
		# The server's day decides which offer is valid, never the client.
		action["tag"] = int(core.wall_clock.call()) / HomeValueDesk.SECONDS_PER_DAY
	if str(action.get("art", "")) == "kaufen":
		# Here only online; the furniture shop buys through [ShopDesk] at the counter.
		action["weg"] = "online"
	return book(core, msg, player, action, "wohnung")


## Applies [param action] for [param player] (own apartment and storage), books the money
## under [param why] and answers with the new state; visitors inside see the room change.
static func book(
	core: ServerCore, msg: Dictionary, player: PlayerRecord, action: Dictionary, why: String
) -> Array[Dictionary]:
	var owner := player.id
	var home := where(core, player, msg)
	if not str(home["fehler"]).is_empty():
		return [GameMessage.error(ERR_HOME, str(home["fehler"]), msg)]
	var key := str(home["schluessel"])
	var res := HomeRules.apply(core.homes_state, key, str(home["typ"]), action, player.wallet.cash)
	var err := str(res.get("fehler", ""))
	if not err.is_empty() or not res.get("stand") is Dictionary:
		return [GameMessage.error(ERR_HOME, err if not err.is_empty() else UNAVAILABLE_TEXT, msg)]
	var cost := int(res.get("kosten", 0))
	var refund := int(res.get("erstattung", 0))
	if cost > 0 and not player.wallet.book(-cost, why, core.clock.seconds):
		return [GameMessage.error(ERR_HOME, "Dafür reicht dein Bargeld nicht", msg)]
	var out: Array[Dictionary] = []
	if cost > 0:
		out.append(GameMessage.money_changed(player.id, player.wallet.to_dict(), -cost, why))
	if refund > 0 and player.wallet.pay_out(refund, "wohnung_verkauf", core.clock.seconds):
		out.append(
			GameMessage.money_changed(player.id, player.wallet.to_dict(), refund, "wohnung_verkauf")
		)
	core.homes_state = res["wohnungen"]
	core.dirty = true
	var stand: Dictionary = res["stand"]
	var reply := HomeMessage.state(player.id, owner, stand)
	reply["anfrage_id"] = int(msg["anfrage_id"])
	reply["lager"] = res.get("lager", [])
	reply["adresse"] = str(home["adresse"])
	reply["ziele"] = res.get("ziele", [])
	HomeValueDesk.attach(core, reply, key, player.id)
	(reply["stand"] as Dictionary)["bericht"] = res.get("bericht")
	out.append_array(HomeValueDesk.pay_goals(core, player, reply["ziele"]))
	out.append(reply)
	# Visitors of bought apartments follow on their next visit (only the home and the houses one
	# walks into are live).
	var probe := bool(action.get("probe", false))
	if not str(action.get("art", "")) in ROOM_KEPT and not probe:
		if key == owner:
			out.append_array(broadcast(core, owner, stand, player.id))
		elif FlatDoors.is_whole(str(home["adresse"])):
			out.append_array(_tell_house(core, str(home["adresse"]), stand, player.id))
	return out


## The furnishing [param stand] of the house [param address] of [param owner] for everybody else
## who is in there.
static func _tell_house(
	core: ServerCore, address: String, stand: Dictionary, owner: String
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for other: PlayerRecord in core.records():
		var there := str(other.place.get("gebaeude", "")) == address.get_slice("#", 0)
		if other.connected and other.id != owner and there:
			var msg := HomeMessage.state(other.id, owner, stand)
			msg["adresse"] = address
			out.append(msg)
	return out


## Sends the updated apartment state to every other online player inside [param owner]'s home.
static func broadcast(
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


static func _is_contact(player: PlayerRecord, action: Dictionary) -> bool:
	for k: Variant in player.leben.get("kontakte", []):
		if k is Dictionary and str((k as Dictionary).get("id", "")) == str(action.get("an", "")):
			return true
	return false


## Which home of [param rec] a message means (`adresse`, "" = the home they live in):
## `{schluessel, typ, adresse, fehler}` with the storage key and room model.
static func where(core: ServerCore, rec: PlayerRecord, msg: Dictionary) -> Dictionary:
	var address := str(msg.get("adresse", "")).strip_edges()
	var out := {"adresse": address, "schluessel": rec.id, "typ": "", "fehler": ""}
	if address.is_empty():
		out["typ"] = type_for(core, rec.id, str(msg.get("typ_wunsch", "")))
		return out
	var room := HomeRules.flat_room(rec.leben, rec.id, address, str(msg.get("typ_wunsch", "")))
	out.merge(room, true)
	return out


static func type_for(core: ServerCore, owner: String, wish: String) -> String:
	if not wish.is_empty():
		return wish
	var rec := core.record(owner)
	if rec != null:
		var house := ServerHomes.home_id(rec.leben)
		if not house.is_empty():
			return kind_of_house(house)
	return HomeRules.DEFAULT_TYPE


## Room model of the assigned apartments in house [param house_id].
static func kind_of_house(house_id: String) -> String:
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
