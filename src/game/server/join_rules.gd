class_name JoinRules
extends RefCounted
## Wer einer Runde beitreten darf: Token des Namens, gültiger Name, freier Platz.
## [param players] ist die Spielerliste von [ServerCore] (ID → [PlayerRecord]).


## false, wenn der Name schon ein Token hat und [param token] nicht dazu passt.
static func may_use(players: Dictionary, player_id: String, token: String) -> bool:
	var player: PlayerRecord = players.get(player_id)
	if player_id == GameMessage.LOCAL_PLAYER or player == null:
		return true
	return player.token_hash.is_empty() or PlayerToken.matches(token, player.token_hash)


## Warum [param player_id] nicht beitreten darf: {code, text}, sonst {}.
## Der lokale Spieler darf immer.
static func refusal(
	players: Dictionary, player_id: String, name: String, max_guests: int
) -> Dictionary:
	if player_id == GameMessage.LOCAL_PLAYER:
		return {}
	var problem := PlayerName.problem(name)
	if problem.is_empty() and PlayerName.id_of(name) != player_id:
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


## true, wenn der Verbundene [param id] die ID oder den Namen [param wanted] trägt.
static func _answers_to(players: Dictionary, id: String, wanted: String) -> bool:
	return id == wanted or PlayerName.id_of((players[id] as PlayerRecord).name) == wanted


## IDs der verbundenen Spieler.
static func _ids(players: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for player: PlayerRecord in players.values():
		if player.connected:
			out.append(player.id)
	return out
