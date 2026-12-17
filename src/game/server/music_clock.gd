class_name MusicClock
extends RefCounted
## Starts the next track when one ends ([member PlayerRecord.music_due_ms]): the server sends
## the new `musik_stand` to the PC and every phone of the account. Checked twice a second.

const STEP := 0.5

var _since: float = 0.0


func tick(core: ServerCore, delta: float) -> Array[Dictionary]:
	_since += delta
	if _since < STEP:
		return []
	_since = 0.0
	var now := MusicDesk.now_ms(core)
	var out: Array[Dictionary] = []
	for player: PlayerRecord in core.records():
		if player.music_due_ms <= 0 or player.music_due_ms > now:
			continue
		player.music_due_ms = 0
		var changed := MusicDesk.settle(core, player)
		out.append_array(changed if not changed.is_empty() else [MusicDesk.stand(core, player)])
	return out
