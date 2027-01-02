class_name SwimRules
extends RefCounted
## Swimming and diving over the network: a client that knows them reports `haltung`
## ([enum AvatarSwim.Posture]) and `hoehe` (feet) with every movement; the server checks the
## height against its own water ([WaterQuery], only on Neontal, where it knows the water)
## and passes both on in the `mitspieler` list. Older clients report neither: their figures
## count as walking, and the other players' water decides how they look.

## Feature flag in the state snapshot: this server takes `haltung` and `hoehe`.
const FLAG := "wasser"
## Heights beyond this are refused anyway (m).
const LIMIT := 1000.0
## Off by less than this (m), a reported height is that of the deck.
const DECK_OFF := 0.5


## Reported posture of [param msg] (DRY without one).
static func posture_of(msg: Dictionary) -> int:
	return clampi(int(msg.get("haltung", 0)), AvatarSwim.Posture.DRY, AvatarSwim.Posture.HEADER)


## Books the movement [param msg] for [param player] and takes over posture and height if they
## fit the water there; an implausible one counts as walking (no rejection, no jump back).
## [param city] tells the levels of the streets.
static func move(
	player: PlayerRecord,
	msg: Dictionary,
	pos: Vector2,
	mode: int,
	time: float,
	city: CityLife = null
) -> void:
	player.move_to(pos, float(msg["yaw"]), mode, time)
	var p := posture_of(msg)
	var y := float(msg.get("hoehe", NAN))
	if mode != PlayerModeSwitch.Mode.FUSS or not plausible(p, y, pos):
		p = AvatarSwim.Posture.DRY
	player.posture = p
	player.drive_y = y if mode == PlayerModeSwitch.Mode.AUTO and absf(y) < LIMIT else NAN
	var high := p != AvatarSwim.Posture.DRY or on_deck(y, pos)
	player.height = y if high or (player.by_ride and absf(y) < LIMIT) else NAN
	if mode == PlayerModeSwitch.Mode.AUTO:
		player.car_y = player.drive_y
		player.height = RoadLevels.of(city, pos, player.drive_y)
	JumpRules.take(player, msg, mode, time)


## Whether feet at height [param y] stand on a deck above the water ([WalkDecks]).
static func on_deck(y: float, pos: Vector2) -> bool:
	return absf(WalkDecks.height_at(pos.x, pos.y, y) - y) < DECK_OFF


## May a figure in posture [param p] stand at height [param y] at [param pos]?
static func plausible(p: int, y: float, pos: Vector2) -> bool:
	if p == AvatarSwim.Posture.DRY:
		return true
	if is_nan(y) or absf(y) > LIMIT:
		return false
	if not MapSource.active_dir.is_empty() or not ClassDB.class_exists(AvatarSwim.NATIVE):
		return true  # editor maps: the server does not know their water
	var w := WaterQuery.at(pos)
	return ClassDB.class_call_static(AvatarSwim.NATIVE, &"plausible", p, y, w.level, w.bed)


## Fastest movement in [param mode] for a figure in posture [param p] (m/s), [param scooter] =
## with an underwater scooter.
static func max_speed(mode: int, p: int, scooter := false) -> float:
	var land := MovementRules.max_speed(mode)
	if mode != PlayerModeSwitch.Mode.FUSS or p < AvatarSwim.Posture.SWIM:
		return land
	if not ClassDB.class_exists(AvatarSwim.NATIVE):
		return land
	if scooter:
		return ClassDB.class_call_static(AvatarSwim.NATIVE, &"scooter_speed", true)
	return ClassDB.class_call_static(AvatarSwim.NATIVE, &"max_speed", p, land)


## Fields for the `mitspieler` entry of [param player] (the height only in the water, on decks
## and where streets lie above each other).
static func entry_fields(player: PlayerRecord) -> Dictionary:
	if player.posture == AvatarSwim.Posture.DRY and is_nan(player.height):
		return {"haltung": AvatarSwim.Posture.DRY}
	return {"haltung": player.posture, "hoehe": snappedf(player.height, 0.01)}
