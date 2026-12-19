class_name HomePhone
extends RefCounted
## Answers of [HomeDesk] for the phone apps "Nivo Shop" and "Einrichten": the furniture
## catalog of the online way with the own storage, the own apartments, and the dry run of
## a furnishing action. Both come from
## the Rust rules (`wohnung_handy.rs`); they only go to the asking app.


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Dictionary:
	var out := {"spieler_id": player.id, "anfrage_id": int(msg["anfrage_id"])}
	if str(msg["typ"]) == HomeMessage.MOEBEL_KATALOG_HOLEN:
		out["typ"] = HomeMessage.MOEBEL_KATALOG
		out["katalog"] = HomeRules.phone_catalog(storage(core, player.id))
	elif str(msg["typ"]) == HomeMessage.WOHNUNG_PRUEFEN:
		out["typ"] = HomeMessage.WOHNUNG_PRUEFUNG
		out["ergebnis"] = check(core, player, msg["aktion"], msg)
	else:
		out["typ"] = HomeMessage.WOHNUNGEN_LISTE
		var typ := HomeDesk.type_for(core, player.id, "")
		var flats := HomeRules.phone_flats(LifeDesk.view(core, player), typ)
		out["liste"] = flats.get("liste", [])
	return out


## Dry run of [param action] on the own apartment and storage: `{fehler, kosten, erstattung}`.
static func check(
	core: ServerCore, player: PlayerRecord, action: Dictionary, msg: Dictionary = {}
) -> Dictionary:
	var home := HomeDesk.where(core, player, msg)
	if not str(home["fehler"]).is_empty():
		return {"fehler": home["fehler"], "kosten": 0, "erstattung": 0}
	var stand := HomeRules.view(core.homes_state, str(home["schluessel"]), str(home["typ"]))
	var store := storage(core, player.id)
	return HomeRules.check(stand, [action], player.wallet.cash, store)


## The furniture storage of [param player_id] as stored in the world (`wohnungen.lager`).
static func storage(core: ServerCore, player_id: String) -> Array:
	var all: Dictionary = core.homes_state.get("lager", {})
	var own: Variant = all.get(player_id, [])
	return own if own is Array else []
