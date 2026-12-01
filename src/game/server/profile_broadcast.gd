class_name ProfileBroadcast
extends RefCounted
## Sammelt die Nachrichten `profil`: Beim Beitritt erfahren alle die neue Figur und der
## Neue die der anderen, später jede Änderung. [method take] holt sie zum Versand ab.

var _outbox: Array[Dictionary] = []


## [param player] ist beigetreten; [param online] sind alle Verbundenen (auch er selbst).
func joined(player: PlayerRecord, online: Array[PlayerRecord]) -> void:
	changed(player, online)
	for other: PlayerRecord in online:
		if other.id != player.id:
			_outbox.append(_about(player.id, other))


## Die Figur von [param player] an alle anderen.
func changed(player: PlayerRecord, online: Array[PlayerRecord]) -> void:
	for other: PlayerRecord in online:
		if other.id != player.id:
			_outbox.append(_about(other.id, player))


## Verwirft Post an einen Spieler, der gegangen ist.
func forget(player_id: String) -> void:
	_outbox = _outbox.filter(func(m: Dictionary) -> bool: return m["spieler_id"] != player_id)


func take() -> Array[Dictionary]:
	var out := _outbox
	_outbox = []
	return out


static func _about(recipient: String, player: PlayerRecord) -> Dictionary:
	return GameMessage.profile(recipient, player.id, player.name, player.avatar.duplicate(true))
