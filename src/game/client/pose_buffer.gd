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
## Reports that come late or bundled leave the shown figure behind. It makes up for that over
## several frames: at most this factor of its reported speed plus this much (m/s).
const CATCH_UP := 1.25
const CATCH_UP_EXTRA := 3.0
## Further behind than this many metres and this many seconds of its way, it was put elsewhere.
const PUT_DISTANCE := 5.0
const PUT_TIME := 0.6
## The reported speed is measured over this long, never over less than the second value (s).
const SPEED_TIME := 1.0
const SPEED_TIME_MIN := 0.7

## Entries {t: float, pos: Vector2, yaw: float}, oldest first.
var _samples: Array[Dictionary] = []
## The time [method follow] showed last, and what {pos, yaw}.
var shown_at := 0.0
var _shown: Dictionary = {}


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


## The reports count from another origin now, [param by] further (next car of a train).
func shift(by: Vector2) -> void:
	for s: Dictionary in _samples:
		s["pos"] = (s["pos"] as Vector2) + by
	if not _shown.is_empty():
		_shown["pos"] = (_shown["pos"] as Vector2) + by


func is_empty() -> bool:
	return _samples.is_empty()


## Forgets everything: the next report is shown at once (got in, got out).
func clear() -> void:
	_samples.clear()
	_shown = {}


## Like [method sample] for a [param time] that goes on from call to call, but never faster
## than a figure catching up; someone who was put elsewhere is there at once.
func follow(time: float) -> Dictionary:
	var target := sample(time)
	if target.is_empty():
		return {}
	var speed := _speed()
	var step := (speed * CATCH_UP + CATCH_UP_EXTRA) * maxf(time - shown_at, 0.0)
	shown_at = time
	if not _shown.is_empty():
		var way := (_shown["pos"] as Vector2).distance_to(target["pos"])
		if way > step and way <= maxf(PUT_DISTANCE, speed * PUT_TIME):
			var part := step / way
			target["pos"] = (_shown["pos"] as Vector2).lerp(target["pos"], part)
			target["yaw"] = lerp_angle(float(_shown["yaw"]), float(target["yaw"]), part)
	_shown = target
	return target


## Reported speed of late (m/s).
func _speed() -> float:
	var newest: Dictionary = _samples[-1]
	var way := 0.0
	var oldest := newest
	for i: int in range(_samples.size() - 2, -1, -1):
		if float(newest["t"]) - float(_samples[i]["t"]) > SPEED_TIME:
			break
		way += (_samples[i]["pos"] as Vector2).distance_to(oldest["pos"])
		oldest = _samples[i]
	return way / maxf(float(newest["t"]) - float(oldest["t"]), SPEED_TIME_MIN)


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
