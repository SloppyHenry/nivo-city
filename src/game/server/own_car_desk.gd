class_name OwnCarDesk
extends RefCounted
## Server counter for the own car (Roadmap phase 16): getting in (only the owner, close by),
## leaving it with its facing, the tow service to a free kerb spot near home, and that the car
## stands somewhere after a join or a lost connection. Everyone else learns where it stands with
## the next `profil` ([ProfileBroadcast]). Rules in Rust ([OwnCarRules]).

const ERR_CAR := "auto"
const TOW_REASON := "abschleppen"
const NO_SPOT_TEXT := "Kein freier Stellplatz in der Nähe"
## Distance (m) to the player where no kerb spot exists.
const NO_KERB_ASIDE := 5.0
## Room (local xz, m) the car needs there, and how far it may move to find it.
const CAR_ROOM := Rect2(-1.6, -3.2, 3.2, 6.4)
const ASIDE_REACH := 40.0
## Back in the car left standing: from this far (m) at most (long vehicles; both report late).
const LEFT_REACH := 20.0
const _AUTO := PlayerModeSwitch.Mode.AUTO
const REQUESTS := [
	MobilMessage.AUTO_EINSTEIGEN,
	MobilMessage.AUTO_ABSTELLEN,
	MobilMessage.AUTO_HOLEN,
	MobilMessage.AUTO_ORTEN,
]


static func handles(type: String) -> bool:
	return type in REQUESTS


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var now: int = core.wall_clock.call()
	var result := {}
	match str(msg["typ"]):
		MobilMessage.AUTO_EINSTEIGEN:
			# A borrowed car (or a refused own one) leaves the own car where it stands.
			player.borrowed_car = true
			player.boarding = 0
			var why := _refusal(core, msg, player)
			if not why.is_empty():
				player.taken_car = {}
				return [GameMessage.error(TakenTraffic.ERR_GONE, why, msg)]
			_take_over(core, msg, player)
			if int(msg["eigen"]) == 0:
				player.boarding = MovementThrottle.MAX_WAITING
				return []
			result = OwnCarRules.board(player.leben, player.position, now)
		MobilMessage.AUTO_ABSTELLEN:
			var at := Vector2(float(msg["x"]), float(msg["z"]))
			var yaw := float(msg["yaw"])
			result = OwnCarRules.park_at(player.leben, at, yaw, player.position, now)
			var sites := ParkingSites.of(core)
			if sites != null:
				OwnCarRules.set_level(result, sites.height_of(ParkingSites.OWN + player.id))
			if not ParkingDecks.covers(at):
				OwnCarRules.set_below(result, RoadLevels.of(core.city, at, player.car_y))
		MobilMessage.AUTO_HOLEN:
			return _tow(core, msg, player, now)
		MobilMessage.AUTO_ORTEN:
			return _locate(msg, player)
	if result.is_empty():
		return [GameMessage.error(ERR_CAR, LifeDesk.UNAVAILABLE_TEXT, msg)]
	if str(result.get("fehler", "")).is_empty() and str(msg["typ"]) == MobilMessage.AUTO_EINSTEIGEN:
		player.borrowed_car = false
		player.boarding = MovementThrottle.MAX_WAITING
		player.taken_car = {}
	return _taken(core, msg, player, result)


## After an accepted position: a car that is neither driven nor parked (join, lost connection)
## is parked where it was last seen, a brand-new one or one in a house at a free kerb spot.
## Reports on foot that were still waiting when the player got in ([MovementThrottle]) do not
## count as having got out again.
static func moved(core: ServerCore, player: PlayerRecord) -> Array[Dictionary]:
	if _in_car(player):
		player.boarding = 0
	elif player.boarding > 0:
		player.boarding -= 1
		return []
	_leave_standing(core, player)
	if player.borrowed_car and not _in_car(player) and player.last_mode != _AUTO:
		player.borrowed_car = false
	var own := OwnCarRules.car(player.leben)
	if _driving_own(player) or own.is_empty():
		return []
	var now: int = core.wall_clock.call()
	var parked := bool(own.get("abgestellt", false))
	if parked and not _in_house(core, player):
		return []
	var near := OwnCarRules.tow_reference(player.leben, player.position, now)
	if parked:
		near = Vector2(float(own["x"]), float(own["z"]))
	var spot := _free_spot(core, player, near)
	if spot == Vector3.INF:
		spot = _aside(core, player)
	var result := (
		OwnCarRules.resettle(player.leben, spot, now)
		if parked
		else OwnCarRules.settle_parked(player.leben, spot, now)
	)
	# With the next tick: an accepted movement itself stays without an answer.
	core.profiles.add(LifeDesk.take(core, player, result))
	core.profiles.changed(player, core.online())
	return []


## Once per loaded record: does the parked own car stand in a house or on its steps? The map may
## have changed since. Car parks are no houses.
static func _in_house(core: ServerCore, player: PlayerRecord) -> bool:
	if player.car_checked or core.walls == null:
		return false
	player.car_checked = true
	var spot := OwnCarRules.parked_spot(player.leben)
	var at := Vector2(float(spot["x"]), float(spot["z"]))
	if ParkingDecks.covers(at):
		return false
	return ParkedSpotFilter.in_house(core.walls, at, float(spot["yaw"]))


## Takes the car [param msg] names out of the traffic; the reason if the player can't have it.
static func _refusal(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> String:
	if core.city == null or int(msg["eigen"]) == 1:
		return ""
	if not msg.has(TakenCar.NUMBER):
		return "" if _back_in(msg, player) else TakenTraffic.UNKNOWN_TEXT
	return TakenTraffic.take(core.city, int(msg[TakenCar.NUMBER]), player.position)


## Whether [param msg] without a number means the car the player took before: left standing
## close by, or got out of so shortly ago that the server still has them in it.
static func _back_in(msg: Dictionary, player: PlayerRecord) -> bool:
	if int(msg.get("wieder", 0)) != 1:
		return false
	var left := player.left_car
	if left.is_empty():
		return player.taken_car.has(TakenCar.NUMBER)
	return player.position.distance_to(Vector2(left["x"], left["z"])) <= LEFT_REACH


## Notes the car taken over from the traffic that [param msg] names ([TakenCar]).
static func _take_over(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> void:
	var before := player.taken_car if player.left_car.is_empty() else player.left_car
	player.taken_car = TakenCar.clean(msg.get("wagen")) if int(msg["eigen"]) == 0 else {}
	var again := int(msg.get("wieder", 0)) == 1
	var number: int = msg.get(TakenCar.NUMBER, before.get(TakenCar.NUMBER, -1) if again else -1)
	if core.city != null and number >= 0 and int(msg["eigen"]) == 0:
		player.taken_car[TakenCar.NUMBER] = number
	if again and not player.left_car.is_empty():
		player.left_car = {}
		core.profiles.changed(player, core.online())


## Out of a car taken over: it stands where it was last driven; one left before is gone.
static func _leave_standing(core: ServerCore, player: PlayerRecord) -> void:
	if player.taken_car.is_empty() or _in_car(player) or player.last_mode != _AUTO:
		return
	player.left_car = player.taken_car
	player.taken_car = {}
	var at := {"x": player.last_position.x, "z": player.last_position.y, "yaw": player.last_yaw}
	var level := RoadLevels.of(core.city, player.last_position, player.car_y)
	if not is_nan(level):
		at["hoehe"] = snappedf(level, 0.01)
	player.left_car.merge(at, true)
	core.profiles.changed(player, core.online())


## Without a kerb spot (a map without streets): beside the player, not on top of them and
## never in a house or its doorway.
static func _aside(core: ServerCore, player: PlayerRecord) -> Vector3:
	var side := Vector2(cos(player.yaw), -sin(player.yaw)) * NO_KERB_ASIDE
	var at := player.position + side
	if core.walls != null and ClassDB.class_exists(BuildingSnap.NATIVE):
		var taken := core.walls.polys()
		if core.mobil != null:
			taken.append_array(core.mobil.kept_free)
		var free: PackedVector2Array = ClassDB.class_call_static(
			BuildingSnap.NATIVE,
			&"free_spot",
			at,
			rad_to_deg(player.yaw),
			CAR_ROOM,
			PackedFloat32Array(),
			taken,
			ASIDE_REACH
		)
		at = at if free.is_empty() else free[0]
	return Vector3(at.x, at.y, player.yaw)


## Tow service: to the free kerb spot nearest home (or the player), paid from cash.
static func _tow(
	core: ServerCore, msg: Dictionary, player: PlayerRecord, now: int
) -> Array[Dictionary]:
	if _driving_own(player):
		return [GameMessage.error(ERR_CAR, "Du fährst gerade dein Auto", msg)]
	var near := OwnCarRules.tow_reference(player.leben, player.position, now)
	var spot := _free_spot(core, player, near)
	if spot == Vector3.INF:
		return [GameMessage.error(ERR_CAR, NO_SPOT_TEXT, msg)]
	var result := OwnCarRules.tow(player.leben, spot, player.wallet.cash, now)
	if result.is_empty():
		return [GameMessage.error(ERR_CAR, LifeDesk.UNAVAILABLE_TEXT, msg)]
	result["grund"] = TOW_REASON
	return _taken(core, msg, player, result)


## Where the own car is {x, z, yaw, geparkt, modell}: parked, or with its driver.
static func _locate(msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var own := OwnCarRules.car(player.leben)
	if own.is_empty():
		return [GameMessage.error(ERR_CAR, "Du hast kein Auto", msg)]
	var parked := bool(own.get("abgestellt", false))
	var at := Vector2(float(own["x"]), float(own["z"]))
	var yaw := float(own.get("yaw", 0.0))
	if not parked and _driving_own(player):
		at = player.position
		yaw = player.yaw
	var spot := {
		"x": at.x, "z": at.y, "yaw": yaw, "geparkt": int(parked), "modell": str(own["modell"])
	}
	return [
		{
			"typ": MobilMessage.AUTO_ORT,
			"anfrage_id": int(msg["anfrage_id"]),
			"spieler_id": player.id,
			"ort": spot,
		}
	]


## Without a word from the game a car counts as the own one (as before this counter).
static func _driving_own(player: PlayerRecord) -> bool:
	return player.connected and _in_car(player) and not player.borrowed_car


static func _in_car(player: PlayerRecord) -> bool:
	return player.mode == _AUTO


static func _free_spot(core: ServerCore, player: PlayerRecord, near: Vector2) -> Vector3:
	if core.mobil == null:
		return Vector3.INF
	var density := ParkingSetting.server.density if ParkingSetting.server.enabled else 0.0
	var reach := OwnCarRules.TOW_RANGE
	var taken := _others(core, player)
	var spot := core.mobil.free_kerb_spot(near, reach, OwnCarRules.PARK_SEED, density, taken)
	if spot == Vector3.INF and not taken.is_empty():
		spot = core.mobil.free_kerb_spot(near, reach, OwnCarRules.PARK_SEED, density)
	return spot


## Where the own cars of the other players stand, also of those who are away.
static func _others(core: ServerCore, player: PlayerRecord) -> PackedVector2Array:
	var out := PackedVector2Array()
	for other: PlayerRecord in core.records():
		var spot := OwnCarRules.parked_spot(other.leben) if other != player else {}
		if not spot.is_empty():
			out.append(Vector2(float(spot["x"]), float(spot["z"])))
	return out


## Takes over [param result] and tells the others where the car stands now.
static func _taken(
	core: ServerCore, msg: Dictionary, player: PlayerRecord, result: Dictionary
) -> Array[Dictionary]:
	var before := OwnCarRules.parked_spot(player.leben)
	var error := str(result.get("fehler", ""))
	if not error.is_empty():
		return [GameMessage.error(ERR_CAR, error, msg)]
	var out := LifeDesk.take_result(core, msg, player, result)
	if OwnCarRules.parked_spot(player.leben) != before:
		core.profiles.changed(player, core.online())
	return out
