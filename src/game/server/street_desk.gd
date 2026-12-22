class_name StreetDesk
extends RefCounted
## What happens in the street between players, people and cars, on every host (single player,
## listen server, dedicated server): tells the crowd simulation who is out and how it rains,
## carries breakdowns and emergency calls between crowd and traffic and books what came of
## small jobs ([code]wishes.rs[/code]). All decisions are Rust's.

const INTERVAL := 0.2
## Booking reason of jobs and of fines.
const REASON := "bewohner:%s"
const FINE := "bussgeld"

var life: CityLife
var _wait := 0.0


func _init(p_life: CityLife) -> void:
	life = p_life


## Players outside, wherever they are connected from.
static func on_street(players: Array[PlayerRecord]) -> Array[PlayerRecord]:
	return players.filter(
		func(p: PlayerRecord) -> bool: return p.connected and p.has_position and p.place.is_empty()
	)


## Due messages after [param delta] seconds.
func tick(delta: float, core: ServerCore) -> Array[Dictionary]:
	_wait += delta
	if _wait < INTERVAL:
		return []
	var passed := _wait
	_wait = 0.0
	var crowd := ResidentDesk.crowd_of(life)
	if crowd == null:
		return []
	ResidentDesk.life = life
	CarImpact.hand_walls(life, crowd)  # nobody plays a scene inside a house
	var out := ResidentDesk.tick(core, life)
	_send_players(crowd, on_street(core.records()), passed)
	crowd.call(&"set_rain", float(core.clock.weather_now().get("regen", 0.0)))
	if life.vehicles != null and life.vehicles.sim != null:
		link(crowd, life.vehicles.sim)
	var list: Variant = JSON.parse_string(str(crowd.call(&"take_outcomes")))
	for o: Variant in list if list is Array else []:
		out.append_array(settle(core, o))
	return out


func _send_players(crowd: Object, players: Array[PlayerRecord], passed: float) -> void:
	var ids := PackedStringArray()
	var at := PackedVector2Array()
	var modes := PackedByteArray()
	for p: PlayerRecord in players:
		ids.append(p.id)
		at.append(p.position)
		modes.append(p.mode)
	crowd.call(&"set_players", ids, at, modes, passed)


## Breakdowns go to the traffic, which answers with the car; emergency calls bring cars.
static func link(crowd: Object, traffic: Object) -> void:
	var events: PackedFloat32Array = crowd.call(&"take_street_events")
	for k: int in range(0, events.size() - 3, 4):
		var at := Vector2(events[k + 1], events[k + 2])
		var car: Vector2 = traffic.call(&"street_event", at, events[k + 3])
		if events[k + 3] > 0.0:
			crowd.call(&"street_car", int(events[k]), car)
	crowd.call(&"set_units", traffic.call(&"emergency", crowd.call(&"emergency_calls")))


## Books outcome [param o] of the simulation and tells the player.
static func settle(core: ServerCore, o: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var player := core.record(str(o["spieler"]))
	if player == null:
		return out
	var money := _book(core, player, int(o["geld"]), str(o["art"]))
	if money != 0:
		var why := FINE if money < 0 else REASON % o["art"]
		out.append(GameMessage.money_changed(player.id, player.wallet.to_dict(), money, why))
	var key := str(o["bewohner"])
	if int(o["beziehung"]) != 0 and not key.is_empty():
		RelationRules.know(player.beziehungen, key, core.wall_clock.call())
		out.append_array(ResidentDesk.change(core, player, key, int(o["beziehung"])))
	if int(o["ansehen"]) != 0 or int(o["strassenruf"]) != 0:
		var now: int = core.wall_clock.call()
		var life_now := LifeRules.change_reputation(
			player.leben, int(o["ansehen"]), int(o["strassenruf"]), now
		)
		out.append_array(LifeDesk.take(core, player, life_now))
	out.append(_message(player.id, o, money))
	return out


## Pays or fines; a fine takes at most the cash there is. Returns what was booked.
static func _book(core: ServerCore, player: PlayerRecord, amount: int, kind: String) -> int:
	if amount == 0:
		return 0
	var done := false
	if amount > 0:
		done = player.wallet.pay_out(amount, REASON % kind, core.clock.seconds)
	else:
		amount = -mini(-amount, player.wallet.cash)
		done = player.wallet.book(amount, FINE, core.clock.seconds)
	core.dirty = core.dirty or done
	return amount if done else 0


static func _message(id: String, o: Dictionary, money: int) -> Dictionary:
	var out := {
		"typ": ResidentMessage.BEWOHNER_AUFTRAG,
		"spieler_id": id,
		"art": str(o["art"]),
		"stand": str(o["stand"]),
		"text": str(o["text"]),
		"geld": money,
	}
	if not str(o["bewohner"]).is_empty():
		out["bewohner"] = str(o["bewohner"])
	var to: Variant = o.get("ziel")
	if to is Array and (to as Array).size() == 2:
		out["x"] = float(to[0])
		out["z"] = float(to[1])
	return out
