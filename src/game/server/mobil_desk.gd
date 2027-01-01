class_name MobilDesk
extends RefCounted
## The server's counter for the electric car, charging and navigation
## (docs/concepts/PHASE4_MOBIL.md): counts the metres driven, parks the car when the player gets
## out, charges at stations and keeps each player's route. Rules in Rust ([LifeRules],
## [MobilNet]); called by [LifeDesk] and [ServerCore].

const UNAVAILABLE_TEXT := "Auf diesem Server nicht verfügbar"
const TAKEN_TEXT := "Hier lädt schon ein anderes Auto"
## Driven metres are booked once this many have come together (1 % of the battery).
const FLUSH_M := 200.0
## The route is checked against the position at most this often (s).
const CHECK_SECONDS := 1.0
## Off the route, a new one is computed at most this often (s).
const REROUTE_SECONDS := 3.0
const MAX_NAME := 40


## Station that charges the car of [param life], "" without a charge.
static func charging_at(life: Dictionary) -> String:
	var running: Variant = life.get("ladung")
	return str(running.get("saeule", "")) if running is Dictionary else ""


## Does the car of somebody else who is here charge at [param station]?
static func taken(core: ServerCore, player: PlayerRecord, station: String) -> bool:
	return core.online().any(
		func(p: PlayerRecord) -> bool: return p != player and charging_at(p.leben) == station
	)


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var type := str(msg["typ"])
	var now: int = core.wall_clock.call()
	if type in BoatMessage.REQUESTS:
		return core.boats.answer(msg, player)
	if OwnCarDesk.handles(type):
		return OwnCarDesk.answer(core, msg, player)
	if type == MobilMessage.LADEN_BEENDEN:
		return LifeDesk.take_result(core, msg, player, LifeRules.end_charge(player.leben, now))
	if core.mobil == null:
		return _refused(msg, UNAVAILABLE_TEXT)
	match type:
		MobilMessage.LADEN_STARTEN:
			var station := core.mobil.station(str(msg["saeule"]))
			if station.is_empty():
				return _refused(msg, "Diese Ladesäule gibt es nicht")
			if taken(core, player, str(station["id"])):
				return _refused(msg, TAKEN_TEXT)
			var cash := player.wallet.cash
			var result := LifeRules.start_charge(player.leben, station, cash, now)
			return LifeDesk.take_result(core, msg, player, result)
		MobilMessage.STADTPLAN_HOLEN:
			var plan := core.mobil.plan()
			plan["saeulen"] = core.mobil.stations()
			plan["tarif"] = LifeRules.car_rates()
			return [_reply(MobilMessage.STADTPLAN, msg, "plan", plan)]
		MobilMessage.GEBAEUDE_HOLEN:
			var part := core.mobil.buildings(int(msg["teil"]))
			return [_reply(MobilMessage.GEBAEUDE, msg, "teil", part)]
		MobilMessage.ORT_HOLEN:
			return [_reply(MobilMessage.ORT, msg, "ort", player.spot_dict())]
		MobilMessage.NAVI_ZIEL:
			return _set_goal(core, msg, player)
		MobilMessage.TAXI_ANGEBOT, MobilMessage.TAXI_FAHRT:
			return TaxiDesk.answer(core, msg, player)
	return _refused(msg, "Keine Anfrage: %s" % type)


## After an accepted position: books driven metres, parks the car on getting out, follows the
## route.
static func moved(core: ServerCore, player: PlayerRecord, time: float) -> Array[Dictionary]:
	core.boats.moved(player)
	var out: Array[Dictionary] = []
	var was := player.last_mode
	var from := player.last_position
	var car := PlayerModeSwitch.Mode.AUTO
	var now: int = core.wall_clock.call()
	# Only the own car books metres and is parked ([OwnCarDesk]); borrowed cars stay out.
	if was == car and not player.borrowed_car:
		# A tuned car drains faster with stronger motors and slower with a bigger battery.
		var tuned := TuningRules.values(player.car) if not player.car.is_empty() else {}
		var drain := float(tuned.get("verbrauch", 1.0)) / float(tuned.get("akku", 1.0))
		player.drive_m += from.distance_to(player.position) * drain
		if player.mode != car or player.drive_m >= FLUSH_M:
			var at := player.position if player.mode == car else from
			var result := LifeRules.drive(player.leben, player.drive_m, at, now)
			player.drive_m = 0.0
			out.append_array(LifeDesk.take(core, player, result))
		if player.mode != car:
			out.append_array(LifeDesk.take(core, player, LifeRules.park(player.leben, from, now)))
			player.borrowed_car = false
			core.profiles.changed(player, core.online())
	elif player.mode == car:
		player.drive_m = 0.0
	out.append_array(OwnCarDesk.moved(core, player))
	out.append_array(ParkingDesk.moved(core, player))
	out.append_array(_follow(core, player, time))
	out.append_array(MusicDesk.moved(core, player))
	return out


## [param state] with the running route as `navi` ({} without one), so a game or app that
## (re)connects shows the same route as the others, and the parked-car setting `parken`.
static func with_route(state: Dictionary, player: PlayerRecord) -> Dictionary:
	state["navi"] = player.navi
	state["parken"] = ParkingSetting.server.to_dict()  # parked city cars ([OwnCar])
	return state


static func _follow(core: ServerCore, player: PlayerRecord, time: float) -> Array[Dictionary]:
	if player.navi.is_empty() or time - player.navi_checked < CHECK_SECONDS:
		return []
	player.navi_checked = time
	var check := MobilNet.on_route(player.navi["punkte"], player.position)
	if check[2] > 0.5:
		var done := {"ziel": player.navi["ziel"], "angekommen": 1}
		player.navi = {}
		return [MobilMessage.route(player.id, done)]
	if check[3] < 0.5 or core.mobil == null or time - player.navi_routed < REROUTE_SECONDS:
		return []
	player.navi_routed = time
	var goal: Dictionary = player.navi["ziel"]
	var to := Vector2(float(goal["x"]), float(goal["z"]))
	var way := core.mobil.route(player.position, to)
	if way.is_empty():
		return []
	way["ziel"] = goal
	player.navi = way
	return [MobilMessage.route(player.id, way)]


static func _set_goal(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	if int(msg.get("loeschen", 0)) == 1:
		player.navi = {}
		return [_with_id(MobilMessage.route(player.id, {}), msg)]
	if not msg.has("x") or not msg.has("z"):
		return _refused(msg, "Ziel fehlt")
	if not player.has_spot:
		return _refused(msg, "Dein Standort ist unbekannt")
	var to := Vector2(float(msg["x"]), float(msg["z"]))
	var way := core.mobil.route(player.position, to)
	if way.is_empty():
		return _refused(msg, "Dorthin führt keine Straße")
	var goal := {"x": to.x, "z": to.y}
	var name := str(msg.get("name", "")).strip_edges().left(MAX_NAME)
	if not name.is_empty():
		goal["name"] = name
	way["ziel"] = goal
	player.navi = way
	return [_with_id(MobilMessage.route(player.id, way), msg)]


static func _reply(type: String, msg: Dictionary, key: String, value: Dictionary) -> Dictionary:
	return {
		"typ": type,
		"anfrage_id": int(msg["anfrage_id"]),
		"spieler_id": str(msg["spieler_id"]),
		key: value,
	}


static func _with_id(out: Dictionary, msg: Dictionary) -> Dictionary:
	out["anfrage_id"] = int(msg["anfrage_id"])
	return out


static func _refused(msg: Dictionary, text: String) -> Array[Dictionary]:
	return [GameMessage.error(LifeDesk.ERR_LIFE, text, msg)]
