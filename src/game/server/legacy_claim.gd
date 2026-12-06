class_name LegacyClaim
extends RefCounted
## Takeover of old players (ID = name, protected by [PlayerToken]) into accounts.
## Whoever registers with the old name gets the old player's money, position and figure
## if their old key matches or the old player never had one.


## The old player for the nick; null if there is none.
static func old_record(players: Dictionary, nick: String) -> PlayerRecord:
	var id := PlayerName.id_of(nick)
	if AccountStore.is_account_id(id):
		return null
	return players.get(id)


## true if [param nick] belongs to an old player whose key doesn't match.
static func blocked(players: Dictionary, nick: String, old_key: String) -> bool:
	var old := old_record(players, nick)
	if old == null or old.token_hash.is_empty():
		return false
	return not PlayerToken.matches(old_key, old.token_hash)


## Continues the old player under the account ID.
static func move(players: Dictionary, nick: String, account_id: String) -> bool:
	var old := old_record(players, nick)
	if old == null or old.connected or players.has(account_id):
		return false
	players.erase(old.id)
	old.id = account_id
	old.token_hash = ""
	players[account_id] = old
	return true
