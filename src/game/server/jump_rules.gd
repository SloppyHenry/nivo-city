class_name JumpRules
extends RefCounted
## Jumps on foot over the network: a client numbers its jumps (`spruenge`) and reports the last
## number with its movements. The server counts the new ones, at most as many as a figure can
## jump, and passes its own count on in the `mitspieler` list. Older games send and show none.

## Feature flag in the state snapshot, and field of the report and of the list.
const FLAG := "spruenge"
## Numbers start again after this one.
const ROUND := 1000


## Books the jump number in [param msg] for [param player] at [param time] (s).
static func take(player: PlayerRecord, msg: Dictionary, mode: int, time: float) -> void:
	if not msg.has(FLAG) or not ClassDB.class_exists(AvatarSwim.NATIVE):
		return
	var number := posmod(int(msg[FLAG]), ROUND)
	var since := time - player.jumped_at
	var dry := player.posture == AvatarSwim.Posture.DRY
	if (
		mode == PlayerModeSwitch.Mode.FUSS
		and dry
		and ClassDB.class_call_static(
			AvatarSwim.NATIVE, &"new_jump", number, player.jump_number, since
		)
	):
		player.jumps = (player.jumps + 1) % ROUND
		player.jumped_at = time
	player.jump_number = number
