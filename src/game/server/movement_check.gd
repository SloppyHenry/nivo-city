class_name MovementCheck
extends RefCounted
## Checks reported paths against a distance budget per player: it fills at the
## maximum speed ([MovementRules]) up to at most [constant BURST] seconds of travel. There are no
## allowances per report, otherwise many reports would allow jumping arbitrarily far.

## At most this many seconds of travel can be saved up (batched reports).
const BURST := 1.0
## The allowance for getting in and out is granted at most this often.
const SWITCH_PAUSE := 2.0
## Budget after joining: the figure stands next to the saved spot.
const JOIN_BUDGET := MovementRules.SLACK + MovementRules.SWITCH_SLACK


## On join: from now on the path counts from the player's spot.
static func join(player: PlayerRecord, time: float) -> void:
	MetroRules.land(player)
	player.budget = JOIN_BUDGET
	player.seen_at = time
	player.switched_at = -SWITCH_PAUSE
	player.taxi_m = 0.0


## true if the path to [param pos] in mode [param mode] is plausible; books it then.
## [param posture] is the reported one ([SwimRules]): swimmers are slower than runners.
## [param place] is the reported one: in a train the way inside it counts ([MetroRules]).
static func allow(
	player: PlayerRecord, pos: Vector2, mode: int, time: float, posture := 0, place: Variant = null
) -> bool:
	var tow := DiveGear.tows(player.avatar)
	var speed := maxf(
		SwimRules.max_speed(player.mode, player.posture, tow),
		SwimRules.max_speed(mode, posture, tow)
	)
	if is_inf(speed):
		player.budget = MovementRules.SLACK
		return true
	var fill := speed * MovementRules.TOLERANCE
	var full := maxf(fill * BURST + MovementRules.SLACK, player.budget)
	var budget := minf(player.budget + fill * maxf(time - player.seen_at, 0.0), full)
	var switching := mode != player.mode and time - player.switched_at >= SWITCH_PAUSE
	if switching:
		budget += MovementRules.SWITCH_SLACK
	var way := MetroRules.way(player, pos, place)
	if way > budget:
		return false
	player.budget = budget - way
	if switching:
		player.switched_at = time
	return true
