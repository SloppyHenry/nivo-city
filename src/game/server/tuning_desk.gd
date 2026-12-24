class_name TuningDesk
extends RefCounted
## Server counter for the car workshop: checks a wished build ([TuningRules]), charges the
## price, stores the build in the profile and shows it to everyone ([ProfileBroadcast]). A build
## of another type buys that car or takes it out of the garage; the present one goes in.

const ERR_TUNING := "tuning"


static func handles(type: String) -> bool:
	return type in TuningMessage.REQUESTS


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	if not TuningRules.available():
		return [GameMessage.error(ERR_TUNING, TuningRules.UNAVAILABLE_TEXT, msg)]
	var wish := TuningRules.sanitize(msg["bauplan"])
	var why := TuningRules.problem(wish)
	if not why.is_empty():
		return [GameMessage.error(ERR_TUNING, why, msg)]
	var swap := TuningRules.swap(player.car, player.garage, wish)
	var cost := int(swap["kosten"])
	if cost > 0 and not player.wallet.book(-cost, "werkstatt", core.clock.seconds):
		return [GameMessage.error(ERR_TUNING, "Dafür reicht dein Bargeld nicht", msg)]
	var out: Array[Dictionary] = []
	if cost > 0:
		var paid := GameMessage.money_changed(
			player.id, player.wallet.to_dict(), -cost, "werkstatt"
		)
		paid["anfrage_id"] = int(msg["anfrage_id"])
		out.append(paid)
	if wish != player.car:
		player.car = wish
		player.garage = swap["garage"]
		OwnCarRules.change_type(player.leben, TuningRules.car_type(wish))
		core.dirty = true
		core.profiles.changed(player, core.online())
	out.append(GameMessage.state(player.id, core.state_of(player.id)))
	return out
