class_name OwnCarDesk
extends RefCounted
## Server counter for the own car (Roadmap phase 16): getting in (only the owner, close by),
## leaving it with its facing, the tow service to a free kerb spot near home, and that the car
## stands somewhere after a join or a lost connection. Everyone else learns where it stands with
## the next `profil` ([ProfileBroadcast]). Rules in Rust ([OwnCarRules]).

const ERR_CAR := "auto"
const TOW_REASON := "abschleppen"
const NO_SPOT_TEXT := "Kein freier Stellplatz in der Nähe"
const _AUTO := PlayerModeSwitch.Mode.AUTO


static func handles(type: String) -> bool:
	return (
		type in [MobilMessage.AUTO_EINSTEIGEN, MobilMessage.AUTO_ABSTELLEN, MobilMessage.AUTO_HOLEN]
	)


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var now: int = core.wall_clock.call()
	var result := {}
	match str(msg["typ"]):
		MobilMessage.AUTO_EINSTEIGEN:
			# A borrowed car (or a refused own one) leaves the own car where it stands.
			player.borrowed_car = true
			if int(msg["eigen"]) == 0:
				return []
			result = OwnCarRules.board(player.leben, player.position, now)
		MobilMessage.AUTO_ABSTELLEN:
			var at := Vector2(float(msg["x"]), float(msg["z"]))
			var yaw := float(msg["yaw"])
			result = OwnCarRules.park_at(player.leben, at, yaw, player.position, now)
		MobilMessage.AUTO_HOLEN:
			return _tow(core, msg, player, now)
	if result.is_empty():
		return [GameMessage.error(ERR_CAR, LifeDesk.UNAVAILABLE_TEXT, msg)]
	if str(result.get("fehler", "")).is_empty() and str(msg["typ"]) == MobilMessage.AUTO_EINSTEIGEN:
		player.borrowed_car = false
	return _taken(core, msg, player, result)


## After an accepted position: a car that is neither driven nor parked (join, lost connection)
## is parked where it was last seen, a brand-new one at a free kerb spot.
static func moved(core: ServerCore, player: PlayerRecord) -> Array[Dictionary]:
	if player.borrowed_car and not _in_car(player) and player.last_mode != _AUTO:
		player.borrowed_car = false
	var own := OwnCarRules.car(player.leben)
	if _driving_own(player) or own.is_empty() or bool(own.get("abgestellt", false)):
		return []
	var spot := _free_spot(core, player, core.wall_clock.call())
	if spot == Vector3.INF:
		spot = Vector3(player.position.x, player.position.y, player.yaw)
	var result := OwnCarRules.settle_parked(player.leben, spot, core.wall_clock.call())
	var out := LifeDesk.take(core, player, result)
	core.profiles.changed(player, core.online())
	return out


## Tow service: to the free kerb spot nearest home (or the player), paid from cash.
static func _tow(
	core: ServerCore, msg: Dictionary, player: PlayerRecord, now: int
) -> Array[Dictionary]:
	if _driving_own(player):
		return [GameMessage.error(ERR_CAR, "Du fährst gerade dein Auto", msg)]
	var spot := _free_spot(core, player, now)
	if spot == Vector3.INF:
		return [GameMessage.error(ERR_CAR, NO_SPOT_TEXT, msg)]
	var result := OwnCarRules.tow(player.leben, spot, player.wallet.cash, now)
	if result.is_empty():
		return [GameMessage.error(ERR_CAR, LifeDesk.UNAVAILABLE_TEXT, msg)]
	result["grund"] = TOW_REASON
	return _taken(core, msg, player, result)


## Without a word from the game a car counts as the own one (as before this counter).
static func _driving_own(player: PlayerRecord) -> bool:
	return _in_car(player) and not player.borrowed_car


static func _in_car(player: PlayerRecord) -> bool:
	return player.mode == _AUTO


static func _free_spot(core: ServerCore, player: PlayerRecord, now: int) -> Vector3:
	if core.mobil == null:
		return Vector3.INF
	var near := OwnCarRules.tow_reference(player.leben, player.position, now)
	return core.mobil.free_kerb_spot(near, OwnCarRules.TOW_RANGE, OwnCarRules.PARK_SEED)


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
