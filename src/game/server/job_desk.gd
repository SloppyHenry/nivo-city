class_name JobDesk
extends RefCounted
## The server's counter for NPC orders and mini-games (docs/concepts/INVENTORY_JOBS.md): asks
## [LifeRules], books pay through [LifeDesk]. Called only by [LifeDesk].

const ORDER_ACTIONS := ["annehmen", "abgeben", "abbrechen"]


static func handles(type: String) -> bool:
	return type == LifeMessage.NPC_AUFTRAG


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var now: int = core.wall_clock.call()
	var action := str(msg["aktion"])
	var order := str(msg["auftrag"])
	if not action in ORDER_ACTIONS or order.length() > LifeDesk.MAX_ID:
		return [GameMessage.error(LifeDesk.ERR_LIFE, "Auftrag unbrauchbar", msg)]
	var result := LifeRules.npc_order(player.leben, action, order, now)
	return LifeDesk.take_result(core, msg, player, result)
