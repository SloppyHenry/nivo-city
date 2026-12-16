class_name GameClock
extends RefCounted
## The server's game clock. It counts game seconds: real seconds without pauses.
## The time of day follows from that via [method SaveGame.clock_hours] (starts at 21:00, one
## game hour per minute).

const MAX_SECONDS := 1.0e9

var seconds: float = 0.0
var paused: bool = false
## Weather settings ([WeatherSettings]); travel and save with the clock.
var weather: Dictionary = WeatherSettings.preset()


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


## Weather values now (see [method WeatherSettings.sample]).
func weather_now() -> Dictionary:
	return WeatherSettings.sample(seconds, weather)


## Section `uhr` in the state and save game (with the weather settings).
func to_dict() -> Dictionary:
	return {"sekunden": seconds, "wetter": weather}


## Takes over the state from a validated `uhr` section.
func restore(clock: Dictionary) -> void:
	seconds = clampf(float(clock.get("sekunden", 0.0)), 0.0, MAX_SECONDS)
	weather = WeatherSettings.sanitize(clock.get("wetter"))
