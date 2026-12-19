class_name PetDesk
extends RefCounted
## Server counter for pets: asks [PetRules], charges the adoption fee, keeps the sections
## `tiere` and `leben` (food comes from the inventory) and shows the pet along to everyone
## ([ProfileBroadcast]). The phone app fetches and changes pets here too; after every change
## `haustier_stand` goes out, so the apps of the account follow changes made in the game.
## Called only by [LifeDesk].

const ERR_PET := "tier"
const MAX_TEXT := 40
const NO_CASH := "Dafür reicht dein Bargeld nicht"
const UNUSABLE := "Anfrage unbrauchbar"
const ONLY_IN_GAME := "Das geht nur im Spiel"
const REASON := "tierheim"


static func handles(type: String) -> bool:
	return type in PetMessage.REQUESTS


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	if not PetRules.available() or player == null:
		return [GameMessage.error(ERR_PET, PetRules.UNAVAILABLE_TEXT, msg)]
	if str(msg["typ"]) == PetMessage.HAUSTIER_HOLEN:
		return [stand(core, player, int(msg["anfrage_id"]))]
	var ask := request_of(msg)
	if ask.has("fehler"):
		return [GameMessage.error(ERR_PET, str(ask["fehler"]), msg)]
	var now: int = core.wall_clock.call()
	var pet := str(msg["tier"])
	var result := PetRules.act(player.tiere, player.leben, ask["aktion"], pet, ask["wunsch"], now)
	if result.is_empty():
		return [GameMessage.error(ERR_PET, PetRules.UNAVAILABLE_TEXT, msg)]
	if not str(result.get("fehler", "")).is_empty():
		return [GameMessage.error(ERR_PET, str(result["fehler"]), msg)]
	return _take(core, msg, player, result)


## {aktion, wunsch} for the rules from a game or phone request; {fehler} if unusable.
static func request_of(msg: Dictionary) -> Dictionary:
	var wish := {}
	var action := str(msg["aktion"])
	if str(msg["typ"]) == PetMessage.HAUSTIER_AENDERN:
		if not action in PetMessage.PHONE_ACTIONS:
			return {"fehler": ONLY_IN_GAME}
		wish["wert"] = str(msg.get("wert", ""))
		action = "handy_" + action
	else:
		for key: String in PetMessage.WISH_KEYS:
			if msg.has(key):
				wish[key] = msg[key]
		if not action in PetRules.ACTIONS:
			return {"fehler": UNUSABLE}
	var texts := [str(msg["tier"])]
	for key: String in ["art", "name", "gegenstand", "wert"]:
		texts.append(str(wish.get(key, "")))
	if not texts.all(func(t: String) -> bool: return t.length() <= MAX_TEXT):
		return {"fehler": UNUSABLE}
	return {"aktion": action, "wunsch": wish}


## The pets of [param player] for the apps.
static func stand(core: ServerCore, player: PlayerRecord, request_id: int = -1) -> Dictionary:
	var now: int = core.wall_clock.call()
	var out := PetMessage.stand(player.id, PetRules.phone(player.tiere, player.leben, now))
	if request_id >= 0:
		out["anfrage_id"] = request_id
	return out


static func _take(
	core: ServerCore, msg: Dictionary, player: PlayerRecord, result: Dictionary
) -> Array[Dictionary]:
	var cost := int(result.get("kosten", 0))
	if cost > 0 and not player.wallet.book(-cost, REASON, core.clock.seconds):
		return [GameMessage.error(ERR_PET, NO_CASH, msg)]
	var out: Array[Dictionary] = []
	if cost > 0:
		var paid := GameMessage.money_changed(player.id, player.wallet.to_dict(), -cost, REASON)
		paid["anfrage_id"] = int(msg["anfrage_id"])
		out.append(paid)
	var now: int = core.wall_clock.call()
	var shown_before := PetRules.shown(player.tiere, now)
	player.tiere = result["tiere"]
	if result.get("leben") is Dictionary:
		player.leben = result["leben"]
	core.dirty = true
	if PetRules.shown(player.tiere, now) != shown_before:
		core.profiles.changed(player, core.online())
	out.append(GameMessage.state(player.id, core.state_of(player.id)))
	out.append(stand(core, player, int(msg["anfrage_id"])))
	return out
