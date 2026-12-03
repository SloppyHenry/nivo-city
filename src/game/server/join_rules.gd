class_name JoinRules
extends RefCounted
## Wer einer Runde beitreten darf: Sitzung des Kontos, gültiger Name, freier Platz.
## [param players] ist die Spielerliste von [ServerCore] (ID → [PlayerRecord]).


## true, wenn [param player_id] mit der Sitzung [param token] beitreten darf. Mit Konten
## braucht jeder Gast eine gültige Sitzung; ohne Konten (null) gilt der Name allein.
static func signed_in(accounts: AccountService, player_id: String, token: String) -> bool:
	if player_id == GameMessage.LOCAL_PLAYER or accounts == null:
		return true
	return accounts.session_ok(player_id, token)


## Warum [param player_id] nicht beitreten darf: {code, text}, sonst {}.
## Der lokale Spieler darf immer.
static func refusal(
	players: Dictionary, player_id: String, name: String, max_guests: int
) -> Dictionary:
	if player_id == GameMessage.LOCAL_PLAYER:
		return {}
	# Konto-Nicks sind schon bei der Registrierung geprüft.
	var by_name := not player_id.begins_with(AccountStore.PREFIX)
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
