class_name PositionBroadcast
extends RefCounted
## `mitspieler` broadcast: every logged-in player learns the positions of all others who
## are on foot or in a car and in the same place ([ServerPlace]), at most ten times per
## second and after [constant REFRESH] at the latest even without changes. Whoever is alone gets nothing.

const INTERVAL := 0.1
const REFRESH := 1.0

var _wait: float = 0.0
var _stereos := StereoBroadcast.new()
## Per receiver: {liste: Array, age: float} of the last send.
var _sent: Dictionary[String, Dictionary] = {}


## Due messages to the players in [param players] after [param delta] seconds.
func tick(delta: float, players: Array[PlayerRecord]) -> Array[Dictionary]:
	var out := _stereos.tick(delta, players)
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
	_stereos.forget(player_id)


static func _visible(players: Array[PlayerRecord]) -> Array:
	var out: Array = []
	for p: PlayerRecord in players:
		if not p.has_position:
			continue
		var entry := {
			"id": p.id,
			"name": p.name,
			"x": snappedf(p.position.x, 0.01),
			"z": snappedf(p.position.y, 0.01),
			"yaw": snappedf(p.yaw, 0.001),
			"modus": p.mode,
			"ort": p.place.duplicate(),
		}
		entry.merge(SwimRules.entry_fields(p))
		if p.jumps > 0:
			entry[JumpRules.FLAG] = p.jumps
		if p.mode == PlayerModeSwitch.Mode.AUTO and not p.taken_car.is_empty():
			entry["wagen"] = p.taken_car.duplicate()
		out.append(entry)
	return out
