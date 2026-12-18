class_name PetDesk
extends RefCounted
## Server counter for pets: asks [PetRules], charges the adoption fee, keeps the sections
## `tiere` and `leben` (food comes from the inventory) and shows the pet along to everyone
## ([ProfileBroadcast]). Called only by [LifeDesk].

const ERR_PET := "tier"
const MAX_TEXT := 40
const NO_CASH := "Dafür reicht dein Bargeld nicht"
const REASON := "tierheim"


static func handles(type: String) -> bool:
	return type in PetMessage.REQUESTS


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	if not PetRules.available():
		return [GameMessage.error(ERR_PET, PetRules.UNAVAILABLE_TEXT, msg)]
	var action := str(msg["aktion"])
	var wish := {}
	for key: String in PetMessage.WISH_KEYS:
		if msg.has(key):
			wish[key] = msg[key]
	if not action in PetRules.ACTIONS or not _short(msg, wish):
		return [GameMessage.error(ERR_PET, "Anfrage unbrauchbar", msg)]
	var now: int = core.wall_clock.call()
	var result := PetRules.act(player.tiere, player.leben, action, str(msg["tier"]), wish, now)
	if result.is_empty():
		return [GameMessage.error(ERR_PET, PetRules.UNAVAILABLE_TEXT, msg)]
	if not str(result.get("fehler", "")).is_empty():
		return [GameMessage.error(ERR_PET, str(result["fehler"]), msg)]
	var cost := int(result.get("kosten", 0))
	if cost > 0 and not player.wallet.book(-cost, REASON, core.clock.seconds):
		return [GameMessage.error(ERR_PET, NO_CASH, msg)]
	var out: Array[Dictionary] = []
	if cost > 0:
		var paid := GameMessage.money_changed(player.id, player.wallet.to_dict(), -cost, REASON)
		paid["anfrage_id"] = int(msg["anfrage_id"])
		out.append(paid)
	var shown_before := PetRules.shown(player.tiere, now)
	player.tiere = result["tiere"]
	if result.get("leben") is Dictionary:
		player.leben = result["leben"]
	core.dirty = true
	if PetRules.shown(player.tiere, now) != shown_before:
		core.profiles.changed(player, core.online())
	out.append(GameMessage.state(player.id, core.state_of(player.id)))
	return out


static func _short(msg: Dictionary, wish: Dictionary) -> bool:
	var texts := [str(msg["tier"]), str(wish.get("art", "")), str(wish.get("name", ""))]
	texts.append(str(wish.get("gegenstand", "")))
	return texts.all(func(t: String) -> bool: return t.length() <= MAX_TEXT)
