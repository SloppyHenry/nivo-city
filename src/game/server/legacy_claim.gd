class_name LegacyClaim
extends RefCounted
## Übernahme der G1c-Spieler (ID = Name, Schutz per [PlayerToken]) in Konten (G1d).
## Wer sich mit dem alten Namen registriert, bekommt Geld, Lage und Figur des alten Spielers,
## wenn sein alter Schlüssel passt oder der alte Spieler nie einen hatte.


## Der alte Spieler zum Nick; null, wenn es keinen gibt.
static func old_record(players: Dictionary, nick: String) -> PlayerRecord:
	var id := PlayerName.id_of(nick)
	if id.begins_with(AccountStore.PREFIX):
		return null
	return players.get(id)


## true, wenn [param nick] einem alten Spieler gehört, dessen Schlüssel nicht passt.
static func blocked(players: Dictionary, nick: String, old_key: String) -> bool:
	var old := old_record(players, nick)
	if old == null or old.token_hash.is_empty():
		return false
	return not PlayerToken.matches(old_key, old.token_hash)


## Den alten Spieler unter der Konto-ID weiterführen.
static func move(players: Dictionary, nick: String, account_id: String) -> bool:
	var old := old_record(players, nick)
	if old == null or old.connected or players.has(account_id):
		return false
	players.erase(old.id)
	old.id = account_id
	old.token_hash = ""
	players[account_id] = old
	return true
