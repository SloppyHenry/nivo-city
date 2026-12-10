class_name PlayerRemoval
extends RefCounted
## Removes a player for good when the owner deleted their account on this server (request
## from the website, delivered by the admin service as `konto_loeschen`).


## Drops [param player_id] from [param core] with character, money and position; true if the
## player existed. The world file loses the row with the next save.
static func run(core: ServerCore, player_id: String) -> bool:
	core.leave(player_id)
	if not core._players.erase(player_id):
		return false
	core.dirty = true
	return true
