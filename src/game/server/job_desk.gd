class_name JobDesk
extends RefCounted
## The server's counter for NPC orders and mini-games (docs/concepts/INVENTORY_JOBS.md): asks
## [LifeRules], books pay through [LifeDesk]. Called only by [LifeDesk].

const ORDER_ACTIONS := ["annehmen", "abgeben", "abbrechen"]
const GAME_ACTIONS := ["starten", "beenden"]
const ITEM_ACTIONS := ["wegwerfen", "verkaufen", "benutzen"]
## Most served orders accepted from a client.
const MAX_SERVED := 8


static func handles(type: String) -> bool:
	return type in [LifeMessage.NPC_AUFTRAG, LifeMessage.MINISPIEL, LifeMessage.GEGENSTAND_AKTION]


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	if str(msg["typ"]) == LifeMessage.MINISPIEL:
		return _play(core, msg, player)
	if str(msg["typ"]) == LifeMessage.GEGENSTAND_AKTION:
		return _item(core, msg, player)
	var now: int = core.wall_clock.call()
	var action := str(msg["aktion"])
	var order := str(msg["auftrag"])
	if not action in ORDER_ACTIONS or order.length() > LifeDesk.MAX_ID:
		return [GameMessage.error(LifeDesk.ERR_LIFE, "Auftrag unbrauchbar", msg)]
	var result := LifeRules.npc_order(player.leben, action, order, now)
	return LifeDesk.take_result(core, msg, player, result)


static func _item(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var action := str(msg["aktion"])
	var item := str(msg["gegenstand"])
	var count := int(msg["anzahl"])
	if not action in ITEM_ACTIONS or item.length() > LifeDesk.MAX_ID or count < 1:
		return [GameMessage.error(LifeDesk.ERR_LIFE, "Gegenstand unbrauchbar", msg)]
	var now: int = core.wall_clock.call()
	var seen := action == "benutzen" and _is_food(core, player, item)
	var result := LifeRules.item_action(player.leben, action, item, count, now)
	var out := LifeDesk.take_result(core, msg, player, result)
	if seen and not out.is_empty() and out[-1]["typ"] != GameMessage.FEHLER:
		out.append_array(NightDesk.drinks(core, player, item))
	return out


## Whether everybody sees how [param item] is eaten or drunk.
static func _is_food(core: ServerCore, player: PlayerRecord, item: String) -> bool:
	for p: Dictionary in LifeDesk.view(core, player).get("inventar", []):
		if str(p["id"]) == item:
			return str(p.get("nutzen", "")) in ["essen", "trinken"]
	return false


static func _play(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var action := str(msg["aktion"])
	var game := str(msg["spiel"])
	var served: Array = msg["antworten"]
	if not action in GAME_ACTIONS or game.length() > LifeDesk.MAX_ID or served.size() > MAX_SERVED:
		return [GameMessage.error(LifeDesk.ERR_LIFE, "Minispiel unbrauchbar", msg)]
	var now: int = core.wall_clock.call()
	var result := LifeRules.minigame(player.leben, action, game, served, now)
	return LifeDesk.take_result(core, msg, player, result)
