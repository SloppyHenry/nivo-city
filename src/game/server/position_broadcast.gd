class_name PositionBroadcast
extends RefCounted
## Rundsendung `mitspieler`: Jeder angemeldete Spieler erfährt die Lage aller anderen, die
## zu Fuß oder im Auto und am selben Ort ([ServerPlace]) sind, höchstens zehnmal je
## Sekunde und spätestens nach [constant REFRESH] auch ohne Änderung. Wer allein ist, bekommt nichts.

const INTERVAL := 0.1
const REFRESH := 1.0

var _wait: float = 0.0
## Je Empfänger: {liste: Array, age: float} der letzten Sendung.
var _sent: Dictionary[String, Dictionary] = {}


## Fällige Nachrichten an die Spieler aus [param players] nach [param delta] Sekunden.
func tick(delta: float, players: Array[PlayerRecord]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in _sent.values():
		entry["age"] += delta
	_wait -= delta
	if _wait > 0.0:
		return out
	_wait = maxf(_wait + INTERVAL, 0.0)
	var shown := _visible(players)
	for player: PlayerRecord in players:
		var others := shown.filter(
			func(e: Dictionary) -> bool:
				return e["id"] != player.id and ServerPlace.same(e.get("ort", {}), player.place)
		)
		var last: Dictionary = _sent.get(player.id, {"liste": [], "age": 0.0})
		var changed: bool = others != last["liste"]
		var stale: bool = not others.is_empty() and float(last["age"]) >= REFRESH
		if changed or stale:
			_sent[player.id] = {"liste": others, "age": 0.0}
			out.append(GameMessage.players(player.id, others))
	return out


## Vergisst, was an [param player_id] ging (Verlassen).
func forget(player_id: String) -> void:
	_sent.erase(player_id)


static func _visible(players: Array[PlayerRecord]) -> Array:
	var out: Array = []
	for p: PlayerRecord in players:
		if p.has_position and p.mode != PlayerModeSwitch.Mode.VOGEL:
			(
				out
				. append(
					{
						"id": p.id,
						"name": p.name,
						"x": snappedf(p.position.x, 0.01),
						"z": snappedf(p.position.y, 0.01),
						"yaw": snappedf(p.yaw, 0.001),
						"modus": p.mode,
						"ort": p.place.duplicate(),
					}
				)
			)
	return out
