class_name JoinRules
extends RefCounted
## Who may join a session: account session, valid name, free slot.
## [param players] is the player list of [ServerCore] (ID → [PlayerRecord]).


## true if [param player_id] may join with session [param token]. With accounts
## every guest needs a valid session; without accounts (null) the name alone counts.
static func signed_in(accounts: AccountService, player_id: String, token: String) -> bool:
	if player_id == GameMessage.LOCAL_PLAYER or accounts == null:
		return true
	return accounts.session_ok(player_id, token)


## Why [param player_id] may not join: {code, text}, otherwise {}.
## The local player always may.
static func refusal(
	players: Dictionary, player_id: String, name: String, max_guests: int
) -> Dictionary:
	if player_id == GameMessage.LOCAL_PLAYER:
		return {}
	# Account nicks are already validated at registration.
	var by_name := not (AccountStore.is_account_id(player_id) or is_central_id(player_id))
	var problem := PlayerName.problem(name) if by_name else ""
	if problem.is_empty() and by_name and PlayerName.id_of(name) != player_id:
		problem = "Name und Spieler-ID passen nicht zusammen"
	if not problem.is_empty():
		return {"code": ServerCore.ERR_NAME, "text": problem}
	var taken := _ids(players).any(
		func(id: String) -> bool: return _answers_to(players, id, player_id)
	)
	if taken:
		return {
			"code": ServerCore.ERR_NAME_TAKEN, "text": "Der Name „%s“ ist schon in der Runde" % name
		}
	var guests := _ids(players).filter(
		func(id: String) -> bool: return id != GameMessage.LOCAL_PLAYER
	)
	var known_full := not players.has(player_id) and players.size() >= ServerCore.MAX_KNOWN
	if guests.size() >= max_guests or known_full:
		return {"code": ServerCore.ERR_FULL, "text": "Der Server ist voll"}
	return {}


## Account of the coordinator, as the admin service names it: `k<number>`.
static func is_central_id(id: String) -> bool:
	return id.begins_with("k") and id.substr(1).is_valid_int() and not id.substr(1, 1) in ["+", "-"]


## true if connected player [param id] has the ID or name [param wanted].
static func _answers_to(players: Dictionary, id: String, wanted: String) -> bool:
	return id == wanted or PlayerName.id_of((players[id] as PlayerRecord).name) == wanted


## IDs of the connected players.
static func _ids(players: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for player: PlayerRecord in players.values():
		if player.connected:
			out.append(player.id)
	return out
