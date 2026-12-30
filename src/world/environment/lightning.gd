class_name Lightning
extends RefCounted
## Follows the lightning strikes of the weather ([method WeatherSettings.strikes]) along the
## server clock: every strike is reported once, also when the synced clock steps back a little.

## A larger step than this (s) is a jump of the clock (join, loading): nothing is made up for.
const JUMP_S := 2.0

var _seen := -1.0


## Strikes since the last call, up to clock second [param now], for a listener at [param ear].
func advance(now: float, settings: Dictionary, ear: Vector3) -> Array:
	if _seen < 0.0 or absf(now - _seen) > JUMP_S:
		_seen = now
		return []
	if now <= _seen:
		return []
	var from := _seen
	_seen = now
	return WeatherSettings.strikes(from, now, settings, Vector2(ear.x, ear.z))


## The next call starts afresh.
func skip() -> void:
	_seen = -1.0
