class_name WeatherSound
extends Node
## Sounds of the weather: rain and wind loops that swell with the weather and
## the thunder of every strike ([Thunder]). Ambience bus.

const BUS := &"Ambience"
## Below this the loops are silent (dB).
const SILENT_DB := -60.0
## Seconds rain and wind take to fade at the door.
const DOOR_FADE_S := 0.6

## The player is inside a building: rain and wind are silent.
var indoors := false
var _outside := 1.0
var _rain := LoopPlayer.new()
var _wind := LoopPlayer.new()
var _thunder := Thunder.new()


func _ready() -> void:
	add_child(_rain)
	add_child(_wind)
	add_child(_thunder)
	_rain.start_loop(SoundPaths.RAIN, BUS, SILENT_DB)
	_wind.start_loop(SoundPaths.WIND, BUS, SILENT_DB)


## Loudness from the current weather: [param rain] and [param wind] 0..1.
func show_weather(rain: float, wind: float) -> void:
	_rain.volume_db = level(rain * _outside, SoundPaths.RAIN_DB)
	_wind.volume_db = level(wind * wind * _outside, SoundPaths.WIND_DB)


## Lightning is possible now or soon.
func expect_thunder() -> void:
	_thunder.prepare()


## A flash was seen: its thunder follows with the speed of sound.
func thunder(strike: Dictionary) -> void:
	_thunder.add_strike(strike)


func _process(delta: float) -> void:
	_outside = move_toward(_outside, 0.0 if indoors else 1.0, delta / DOOR_FADE_S)
	_thunder.outside = _outside


## dB for [param amount] 0..1 at full level [param full_db].
static func level(amount: float, full_db: float) -> float:
	if amount <= 0.01:
		return SILENT_DB
	return maxf(full_db + linear_to_db(amount), SILENT_DB)
