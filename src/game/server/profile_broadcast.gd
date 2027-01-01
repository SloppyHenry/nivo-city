class_name ProfileBroadcast
extends RefCounted
## Collects the `profil` messages: on join everyone learns the new figure and the
## newcomer learns the others', later every change. [method take] picks them up for sending.

var _outbox: Array[Dictionary] = []


## [param player] joined; [param online] are all connected players (including them).
func joined(player: PlayerRecord, online: Array[PlayerRecord]) -> void:
	changed(player, online)
	for other: PlayerRecord in online:
		if other.id != player.id:
			_outbox.append(_about(player.id, other))


## The figure of [param player] to all others.
func changed(player: PlayerRecord, online: Array[PlayerRecord]) -> void:
	for other: PlayerRecord in online:
		if other.id != player.id:
			_outbox.append(_about(other.id, player))


## Further mail for the next [method take].
func add(messages: Array[Dictionary]) -> void:
	_outbox.append_array(messages)


## Discards mail to a player who left.
func forget(player_id: String) -> void:
	_outbox = _outbox.filter(func(m: Dictionary) -> bool: return m["spieler_id"] != player_id)


## Rejection of an unusable figure in [param msg]; [] if it is fine or missing.
static func refusal(msg: Dictionary) -> Array[Dictionary]:
	if not msg.has("avatar") or not AvatarCheck.clean(msg["avatar"]).is_empty():
		return []
	var why := AvatarCheck.problem(msg["avatar"])
	return [GameMessage.error(ServerCore.ERR_AVATAR, "Figur abgelehnt: %s" % why, msg)]


func take() -> Array[Dictionary]:
	var out := _outbox
	_outbox = []
	return out


## The standing cars of [param player]: the own one {x, z, yaw, laedt: station that charges it}
## and, as `fremd`, the last one taken over from the traffic ([TakenCar]); {} without any or
## once they left.
static func standing(player: PlayerRecord) -> Dictionary:
	if not player.connected:
		return {}
	var out := OwnCarRules.parked_spot(player.leben)
	var station := MobilDesk.charging_at(player.leben)
	if not out.is_empty() and not station.is_empty():
		out["laedt"] = station
	if not player.left_car.is_empty():
		out["fremd"] = player.left_car.duplicate()
	return out


static func _about(recipient: String, player: PlayerRecord) -> Dictionary:
	var out := GameMessage.profile(recipient, player.id, player.name, player.avatar.duplicate(true))
	if not player.car.is_empty():
		out["auto"] = player.car.duplicate(true)  # car build ([TuningRules])
	if player.headphones_worn:
		out["avatar"]["kopfhoerer"] = 1  # music on foot ([AvatarHeadphones])
	if player.connected and not player.car_music.is_empty():
		out["auto_musik"] = player.car_music.duplicate()
	var parked := standing(player)
	if not parked.is_empty():
		out["geparkt"] = parked  # where the own car stands ([OwnCarDesk]), and `fremd`
	var pet := PetRules.shown(player.tiere)
	if not pet.is_empty():
		out["avatar"]["tier"] = pet  # pet along ([PetOthers])
	return out
