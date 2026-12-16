class_name MovementRules
extends RefCounted
## Rough plausibility check of reported movements: maximum speed per mode.
## The bird view is the free camera, not a figure: any distance counts from and to it.

## Allowance on top of the maximum speed (fluctuating frame times).
const TOLERANCE := 1.25
## Tolerance per report in m (physics steps, collisions).
const SLACK := 1.5
## Extra tolerance for getting in and out in m.
const SWITCH_SLACK := 10.0


static func is_mode(mode: int) -> bool:
	return PlayerModeSwitch.Mode.values().has(mode)


## Why [param player] may not be at [param pos] in [param mode] at all; "" if nothing is against it.
## How fast they got there is up to [MovementCheck].
static func refusal(player: PlayerRecord, pos: Vector2, mode: int, may_fly: bool) -> String:
	if mode == PlayerModeSwitch.Mode.VOGEL and not may_fly:
		return "Der Vogel ist im Mehrspieler abgeschaltet"
	if absf(pos.x) >= SaveGame.LIMIT or absf(pos.y) >= SaveGame.LIMIT:
		return "Außerhalb der Welt"
	if mode == PlayerModeSwitch.Mode.TAXI:
		if player.taxi_m <= 0.0 or player.taxi_m < player.position.distance_to(pos):
			return "Keine bezahlte Taxifahrt"
	return ""


## Maximum speed in m/s; unlimited in the bird view.
static func max_speed(mode: int) -> float:
	match mode:
		PlayerModeSwitch.Mode.FUSS:
			return AvatarController.RUN_SPEED
		PlayerModeSwitch.Mode.AUTO, PlayerModeSwitch.Mode.TAXI:
			return CarPhysics.MAX_SPEED
		_:
			return INF


## Largest plausible distance in m after [param seconds] from mode [param from] to [param to].
static func reach(from: int, to: int, seconds: float) -> float:
	var speed := maxf(max_speed(from), max_speed(to))
	if is_inf(speed):
		return INF
	var extra := SWITCH_SLACK if from != to else 0.0
	return speed * maxf(seconds, 0.0) * TOLERANCE + SLACK + extra
