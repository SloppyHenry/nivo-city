class_name StereoBroadcast
extends RefCounted
## Tells players inside a building where the loud cars in the street are ([CarStereo]): they do
## not see the drivers outside ([PositionBroadcast]) but hear the music through the walls. Sent
## twice a second at most and only on a change; nobody gets anything without loud cars.

const INTERVAL := 0.5
## A little more than the largest stereo reaches ([constant CarStereo.REACH]), in m.
const NEAR := 55.0

var _wait: float = 0.0
## Receiver -> the list sent last.
var _sent: Dictionary[String, Array] = {}


## Due messages to the players in [param players] after [param delta] seconds.
func tick(delta: float, players: Array[PlayerRecord]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	_wait -= delta
	if _wait > 0.0:
		return out
	_wait = INTERVAL
	var loud := players.filter(func(p: PlayerRecord) -> bool: return not p.car_music.is_empty())
	if loud.is_empty() and _sent.is_empty():
		return out
	for player: PlayerRecord in players:
		var list := [] if ServerPlace.same(player.place, {}) else _around(player, loud)
		if list == _sent.get(player.id, []):
			continue
		_sent[player.id] = list
		if list.is_empty():
			_sent.erase(player.id)
		out.append({"typ": MusicMessage.AUTO_MUSIK_NAH, "spieler_id": player.id, "liste": list})
	return out


func forget(player_id: String) -> void:
	_sent.erase(player_id)


static func _around(player: PlayerRecord, loud: Array[PlayerRecord]) -> Array:
	var out: Array = []
	for p: PlayerRecord in loud:
		if p != player and p.position.distance_to(player.position) < NEAR:
			out.append(
				{"id": p.id, "x": snappedf(p.position.x, 0.5), "z": snappedf(p.position.y, 0.5)}
			)
	return out
