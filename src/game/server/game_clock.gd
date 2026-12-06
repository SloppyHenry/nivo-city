class_name GameClock
extends RefCounted
## The server's game clock. It counts game seconds: real seconds without pauses.
## The time of day follows from that via [method SaveGame.clock_hours] (starts at 21:00, one
## game hour per minute).

const MAX_SECONDS := 1.0e9

var seconds: float = 0.0
var paused: bool = false


## Advances by [param delta] seconds, except while paused.
func advance(delta: float) -> void:
	if not paused and delta > 0.0:
		seconds = minf(seconds + delta, MAX_SECONDS)


## Time of day in hours (0 to 24).
func hours() -> float:
	return SaveGame.clock_hours(seconds)


## Running number of the game minute (one per game second); changes with the display.
func minute() -> int:
	return int(seconds)


## Section `uhr` in the state and save game.
func to_dict() -> Dictionary:
	return {"sekunden": seconds}


## Takes over the state from a validated `uhr` section.
func restore(clock: Dictionary) -> void:
	seconds = clampf(float(clock.get("sekunden", 0.0)), 0.0, MAX_SECONDS)
