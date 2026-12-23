class_name MovementThrottle
extends RefCounted
## Throttles movement reports to at most ten per second. If a report is waiting, the
## newer one replaces it; if the mode changes in between, both stay so the server sees
## the change.

## Minimum interval between two reports in seconds.
const INTERVAL := 0.1
## At most this many mode changes wait.
const MAX_WAITING := 4

var _waiting: Array[Dictionary] = []
var _pause: float = 0.0


## Records the position {pos, yaw, mode, jump, swim}; [param jump] = the player was put there,
## [param swim] = {haltung, hoehe} in the water ([MovementExtras]).
func offer(pos: Vector2, yaw: float, mode: int, jump: bool = false, swim := {}) -> void:
	var report := {"pos": pos, "yaw": yaw, "mode": mode, "jump": jump, "swim": swim}
	if not _waiting.is_empty() and int(_waiting[-1]["mode"]) == mode:
		report["jump"] = jump or bool(_waiting[-1]["jump"])
		_waiting[-1] = report
		return
	_waiting.append(report)
	if _waiting.size() > MAX_WAITING:
		_waiting.pop_front()


## Discards waiting reports (the figure was moved).
func clear() -> void:
	_waiting.clear()


## Counts [param delta] seconds and returns the next due report, otherwise {}.
func take(delta: float) -> Dictionary:
	_pause -= delta
	if _pause > 0.0 or _waiting.is_empty():
		return {}
	_pause = INTERVAL
	return _waiting.pop_front()
