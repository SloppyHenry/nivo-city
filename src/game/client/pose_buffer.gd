class_name PoseBuffer
extends RefCounted
## Reported positions of another player, smoothed over time: a state slightly in the
## past is shown, interpolated between two reports.

## This many reports are kept.
const KEEP := 12
## Longer pauses mean standing still, not slow gliding.
const MAX_GAP := 0.25
## Larger jumps are not interpolated.
const SNAP_DISTANCE := 20.0

## Entries {t: float, pos: Vector2, yaw: float}, oldest first.
var _samples: Array[Dictionary] = []


func add(time: float, pos: Vector2, yaw: float) -> void:
	if not _samples.is_empty():
		var last: Dictionary = _samples[-1]
		if time - float(last["t"]) > MAX_GAP:
			_samples.append(
				{"t": time - MovementThrottle.INTERVAL, "pos": last["pos"], "yaw": last["yaw"]}
			)
		if (last["pos"] as Vector2).distance_to(pos) > SNAP_DISTANCE:
			_samples.clear()
	_samples.append({"t": time, "pos": pos, "yaw": yaw})
	while _samples.size() > KEEP:
		_samples.pop_front()


func is_empty() -> bool:
	return _samples.is_empty()


## Position {pos, yaw} at time [param time]; {} without a report.
func sample(time: float) -> Dictionary:
	if _samples.is_empty():
		return {}
	var before: Dictionary = _samples[0]
	for after: Dictionary in _samples:
		if float(after["t"]) <= time:
			before = after
			continue
		var span := float(after["t"]) - float(before["t"])
		var part := 0.0 if span <= 0.0 else clampf((time - float(before["t"])) / span, 0.0, 1.0)
		return {
			"pos": (before["pos"] as Vector2).lerp(after["pos"], part),
			"yaw": lerp_angle(float(before["yaw"]), float(after["yaw"]), part),
		}
	return {"pos": before["pos"], "yaw": before["yaw"]}
