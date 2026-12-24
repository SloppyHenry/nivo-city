class_name ParkingDesk
extends RefCounted
## Server counter of the parking sites (docs/concepts/PARKING.md): buttons at the barriers and
## the machine, who drives in and out, where the cars stand, and the state for everyone. The
## rules are in Rust ([ParkingSites]); this books the money and passes the news on.

const ERR_PARKING := "parken"
const REASON := "parken"
const MAX_ID := 120
## The own car stands farther than this (m) from where it was: the tow service took it.
const TOWED_M := 15.0
const _AUTO := PlayerModeSwitch.Mode.AUTO


static func handles(type: String) -> bool:
	return type in ParkingMessage.REQUESTS


## Takes over the sites among [param placements]; cars that already stand there take their bays.
static func share(core: ServerCore, placements: Array[GlbPlacement]) -> void:
	var sites := ParkingSites.of(core)
	if sites == null:
		return
	sites.place(ParkingGround.lifted(placements, CityBuildings.PLAN))
	settle_in(core, sites)


## Own cars standing in a bay the state does not know yet.
static func settle_in(core: ServerCore, sites: ParkingSites) -> void:
	for player: PlayerRecord in core.records():
		var car := ParkingSites.OWN + player.id
		var spot := _spot_of(player)
		sites.stood[player.id] = spot
		if spot != Vector2.INF and not sites.native.call(&"has_bay", car):
			sites.native.call(&"park", car, spot, NAN, sites.size_of(car).x, core.clock.seconds)


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var sites := ParkingSites.of(core)
	var type := str(msg["typ"])
	if sites == null:
		return _refused(msg, LifeDesk.UNAVAILABLE_TEXT)
	var now := core.clock.seconds
	if type == ParkingMessage.PARKEN_HOLEN:
		return [_with_id(_state(sites, player, sites.view(), now), msg)]
	var site := str(msg["anlage"])
	if site.length() > MAX_ID:
		return _refused(msg, "Diese Parkanlage gibt es nicht")
	if type != ParkingMessage.PARKEN_ZAHLEN and not _drives(player):
		return _refused(msg, "Dafür musst du im Auto sitzen")
	var car := sites.car_of(player, now)
	sites.act(player, car)
	var at := player.position
	var text := ""
	match type:
		ParkingMessage.PARKEN_EINFAHRT:
			sites.sizes[car] = _size(msg)
			text = sites.native.call(&"enter", site, at, player.drive_y, _size(msg), now)
		ParkingMessage.PARKEN_ZAHLEN:
			text = sites.native.call(&"pay", site, at, now)
		ParkingMessage.PARKEN_AUSFAHRT:
			text = sites.native.call(&"leave", site, at, player.drive_y, now)
	var result := ParkingSites.parse(text)
	var error := str(result.get("fehler", LifeDesk.UNAVAILABLE_TEXT))
	if not error.is_empty():
		return _refused(msg, error)
	core.dirty = true
	var out := _book(core, player, result["zahlung"])
	out.push_front(_with_id(_state(sites, player, sites.view(), now), msg))
	return out


## After an accepted position of [param player].
static func moved(core: ServerCore, player: PlayerRecord) -> Array[Dictionary]:
	var sites := ParkingSites.of(core)
	if sites == null or sites.count == 0:
		return []
	var out: Array[Dictionary] = []
	var now := core.clock.seconds
	var car := (ParkingSites.LENT if player.borrowed_car else ParkingSites.OWN) + player.id
	if _drives(player):
		var from := player.last_position if player.last_mode == _AUTO else player.position
		sites.driving[player.id] = car
		sites.heights[car] = player.drive_y
		sites.act(player, car)
		var text: String = sites.native.call(
			&"drive", from, player.position, player.drive_y, sites.size_of(car).x, now
		)
		for event: Dictionary in ParkingSites.events(text):
			out.append_array(_book(core, player, event["zahlung"]))
	elif sites.driving.has(player.id):
		_got_out(sites, player, now)
	out.append_array(_own_car(core, sites, player, now))
	return out


## The driver got out. The own car follows with its exact place ([method _own_car]).
static func _got_out(sites: ParkingSites, player: PlayerRecord, now: float) -> void:
	var car := sites.driving[player.id]
	sites.driving.erase(player.id)
	if car.begins_with(ParkingSites.LENT):
		var length := sites.size_of(car).x
		sites.native.call(&"park", car, player.last_position, sites.height_of(car), length, now)


## Looks whether the own car stands somewhere else than before: parked or towed.
static func _own_car(
	core: ServerCore, sites: ParkingSites, player: PlayerRecord, now: float
) -> Array[Dictionary]:
	var spot := _spot_of(player)
	var before: Vector2 = sites.stood.get(player.id, Vector2.INF)
	if spot == before:
		return []
	sites.stood[player.id] = spot
	if spot == Vector2.INF:
		return []
	var car := ParkingSites.OWN + player.id
	var out: Array[Dictionary] = []
	if before != Vector2.INF and before.distance_to(spot) > TOWED_M:
		sites.act(player, car)
		var result := ParkingSites.parse(sites.native.call(&"towed", now))
		out = _book(core, player, result["zahlung"])
		sites.heights.erase(car)
	sites.native.call(&"park", car, spot, sites.height_of(car), sites.size_of(car).x, now)
	core.dirty = true
	return out


## Moves the barriers, frees blocked lanes and tells everyone what changed.
static func tick(core: ServerCore, delta: float) -> Array[Dictionary]:
	var none: Array[Dictionary] = []
	var sites := ParkingSites.of(core)
	if sites == null or sites.count == 0:
		return none
	var now := core.clock.seconds
	_forget_absent(core, sites, now)
	var walkers := PackedVector3Array()
	for p: PlayerRecord in core.online():
		if p.has_position and p.mode == PlayerModeSwitch.Mode.FUSS and p.place.is_empty():
			walkers.append(Vector3(p.position.x, p.height, p.position.y))
	var text: String = sites.native.call(&"tick", delta, now, walkers)
	var out := none
	for event: Dictionary in ParkingSites.events(text):
		out.append_array(_cleared(core, sites, event))
	if sites.native.call(&"take_changed"):
		var view := sites.view()
		for p: PlayerRecord in core.online():
			out.append(_state(sites, p, view, now))
	return out


## Cars of players who left the game: the own one stands where it was, a borrowed one is gone.
static func _forget_absent(core: ServerCore, sites: ParkingSites, now: float) -> void:
	for id: String in sites.driving.keys():
		var player := core.record(id)
		if player != null and player.connected:
			continue
		var car := sites.driving[id]
		sites.driving.erase(id)
		if player == null or car.begins_with(ParkingSites.LENT):
			sites.native.call(&"gone", car)
			continue
		var length := sites.size_of(car).x
		sites.native.call(&"park", car, player.position, sites.height_of(car), length, now)


## A car stood in the lane and goes into a bay, free of charge.
static func _cleared(core: ServerCore, sites: ParkingSites, event: Dictionary) -> Array[Dictionary]:
	var car := str(event["auto"])
	var own := car.begins_with(ParkingSites.OWN)
	var player := core.record(car.get_slice(":", 1))
	var none: Array[Dictionary] = []
	if player == null:
		return none
	var out := none
	if own:
		var at := Vector2(float(event["x"]), float(event["z"]))
		var wall: int = core.wall_clock.call()
		var result := OwnCarRules.park_at(player.leben, at, float(event["yaw"]), at, wall)
		out = LifeDesk.take(core, player, result)
		sites.stood[player.id] = at
		core.profiles.changed(player, core.online())
	core.dirty = true
	if not player.connected:
		return none
	out.append(ParkingMessage.moved(player.id, "eigen" if own else "geliehen", event))
	return out


## Tickets, open rests and bays for the save; {} if there are none.
static func save(core: ServerCore) -> Dictionary:
	var sites := ParkingSites.of(core)
	var data := {} if sites == null else sites.save()
	var used := func(part: Variant) -> bool: return not part.is_empty()
	return data if data.values().any(used) else {}


static func restore(core: ServerCore, data: Variant) -> void:
	var sites := ParkingSites.of(core)
	if sites != null:
		sites.restore(data)


## Books a payment `{bar, konto, offen}`.
static func _book(core: ServerCore, player: PlayerRecord, payment: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var cash := int(payment["bar"])
	var bank := int(payment["konto"])
	if cash + bank <= 0 or not player.wallet.charge(cash, bank, REASON, core.clock.seconds):
		return out
	core.dirty = true
	out.append(
		GameMessage.money_changed(player.id, player.wallet.to_dict(), -(cash + bank), REASON)
	)
	return out


static func _state(
	sites: ParkingSites, player: PlayerRecord, view: Array, now: float
) -> Dictionary:
	return ParkingMessage.state(player.id, view, sites.ticket(player, now))


static func _drives(player: PlayerRecord) -> bool:
	return player.has_position and player.mode == _AUTO


static func _spot_of(player: PlayerRecord) -> Vector2:
	var spot := OwnCarRules.parked_spot(player.leben)
	return Vector2(float(spot["x"]), float(spot["z"])) if not spot.is_empty() else Vector2.INF


static func _size(msg: Dictionary) -> Vector3:
	var car := ParkingSites.CAR_SIZE
	var size := Vector3(
		float(msg.get("laenge", car.x)),
		float(msg.get("breite", car.y)),
		float(msg.get("hoehe", car.z))
	)
	return size.clamp(Vector3.ONE, ParkingSites.MAX_SIZE) if size.is_finite() else car


static func _with_id(out: Dictionary, msg: Dictionary) -> Dictionary:
	out["anfrage_id"] = int(msg["anfrage_id"])
	return out


static func _refused(msg: Dictionary, text: String) -> Array[Dictionary]:
	return [GameMessage.error(ERR_PARKING, text, msg)]
